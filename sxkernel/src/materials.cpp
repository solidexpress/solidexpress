#include "sx/materials.hpp"

#include <algorithm>
#include <cctype>
#include <mutex>
#include <unordered_map>

#include "sx/simcore_link.hpp"

namespace sx::materials {
namespace {

std::string lower_copy(std::string_view s) {
    std::string o(s);
    for (char& c : o) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return o;
}

std::string slugify(std::string_view name) {
    std::string o;
    o.reserve(name.size());
    for (char ch : name) {
        unsigned char c = static_cast<unsigned char>(ch);
        if (std::isalnum(c))
            o.push_back(static_cast<char>(std::tolower(c)));
        else if (c == ' ' || c == '-' || c == '/')
            o.push_back('_');
    }
    while (!o.empty() && o.back() == '_') o.pop_back();
    return o.empty() ? "unnamed" : o;
}

struct Seed {
    const char* name;
    const char* simcore_id;  // empty if SX-only
    double density;
};

// The historical 13 SolidExpress densities (display names are the API).
const Seed kSxSeeds[] = {
    {"Unspecified", "", 1.00},
    {"Aluminum", "al_6061_t6", 2.70},
    {"Cobalt Chrome", "", 8.30},
    {"Copper", "", 8.96},
    {"Inconel", "", 8.44},
    {"Nylon", "nylon_pa12", 1.14},
    {"PC", "", 1.20},
    {"PLA", "pla", 1.24},
    {"PPA", "", 1.20},
    {"Cast Iron Grey", "cast_iron_grey", 7.20},
    {"Steel", "steel", 7.85},
    {"Rubber Black", "rubber_black", 1.20},
    {"Stainless Steel", "ss_304", 8.00},
    {"Titanium", "ti_6al_4v", 4.43},
    {"Tool Steel", "steel_4140", 8.05},
    {"TPU", "tpu_95a", 1.21},
};

void overlay_simcore(Material& m, const nlohmann::json& card) {
    auto num = [&](const char* k) -> std::optional<double> {
        if (card.contains(k) && card[k].is_number()) return card[k].get<double>();
        return std::nullopt;
    };
    if (card.contains("id") && card["id"].is_string() && m.id.empty())
        m.id = card["id"].get<std::string>();
    if (card.contains("category") && card["category"].is_string())
        m.category = card["category"].get<std::string>();
    if (card.contains("standard") && card["standard"].is_string())
        m.standard = card["standard"].get<std::string>();
    if (card.contains("source") && card["source"].is_string())
        m.source = card["source"].get<std::string>();
    if (auto d = num("density_g_cm3")) m.density_g_cm3 = *d;
    if (auto v = num("youngs_modulus_mpa")) m.youngs_modulus_mpa = *v;
    if (auto v = num("poissons_ratio")) {
        m.poissons_ratio = *v;
        m.nu = v;
    }
    if (auto v = num("yield_strength_mpa")) m.yield_strength_mpa = *v;
    if (auto v = num("ultimate_strength_mpa")) m.ultimate_strength_mpa = *v;
    m.hdt_c = num("hdt_c");
    if (card.contains("print_anisotropy") && card["print_anisotropy"].is_object()) {
        m.print_anisotropy = card["print_anisotropy"];
        const auto& a = card["print_anisotropy"];
        auto an = [&](const char* k) -> std::optional<double> {
            if (a.contains(k) && a[k].is_number()) return a[k].get<double>();
            return std::nullopt;
        };
        m.e_xy_mpa = an("e_xy_mpa");
        if (!m.e_xy_mpa) m.e_xy_mpa = an("xy_youngs_modulus_mpa");
        m.e_z_mpa = an("e_z_mpa");
        if (!m.e_z_mpa) m.e_z_mpa = an("z_youngs_modulus_mpa");
        m.sigma_t_xy_mpa = an("sigma_t_xy_mpa");
        if (!m.sigma_t_xy_mpa) m.sigma_t_xy_mpa = an("xy_tensile_strength_mpa");
        m.sigma_t_z_mpa = an("sigma_t_z_mpa");
        if (!m.sigma_t_z_mpa) m.sigma_t_z_mpa = an("z_tensile_strength_mpa");
        if (an("nu_assumed")) {
            m.nu = an("nu_assumed");
            m.poissons_ratio = *m.nu;
        }
        if (a.contains("source") && a["source"].is_string() && m.source.empty())
            m.source = a["source"].get<std::string>();
    }
    if (card.contains("cnc_cutting") && !card["cnc_cutting"].is_null())
        m.cnc_cutting = card["cnc_cutting"];

    m.assumed_fields.clear();
    const std::string src = lower_copy(m.source);
    auto mark = [&](const char* field, bool yes) {
        if (yes) m.assumed_fields.emplace_back(field);
    };
    // Poisson's ratio is literature / nu_assumed, not a Bambu TDS number.
    mark("nu", m.nu.has_value());
    if (m.print_anisotropy.is_object() && m.print_anisotropy.contains("nu_assumed"))
        mark("nu", true);
    // HDT/E/sigma from TDS cards are flagged assumed (simulation defaults).
    if (m.print_anisotropy.is_object()) {
        mark("E_xy", m.e_xy_mpa.has_value());
        mark("E_z", m.e_z_mpa.has_value());
        mark("sigma_t", m.sigma_t_xy_mpa.has_value() || m.sigma_t_z_mpa.has_value());
        mark("HDT", m.hdt_c.has_value() ||
                        (m.print_anisotropy.contains("hdt_045_c") &&
                         !m.print_anisotropy["hdt_045_c"].is_null()));
    }
    std::sort(m.assumed_fields.begin(), m.assumed_fields.end());
    m.assumed_fields.erase(std::unique(m.assumed_fields.begin(), m.assumed_fields.end()),
                           m.assumed_fields.end());
    (void)src;
}

nlohmann::json load_simcore_cards() {
    SimcoreBuf buf{};
    if (simcore_materials_json(&buf) != SIMCORE_OK || buf.data == nullptr) {
        simcore_buf_free(&buf);
        return nlohmann::json::array();
    }
    std::string text(reinterpret_cast<const char*>(buf.data), buf.len);
    simcore_buf_free(&buf);
    try {
        auto j = nlohmann::json::parse(text);
        if (j.is_array()) return j;
        if (j.is_object() && j.contains("materials")) return j["materials"];
    } catch (...) {
    }
    return nlohmann::json::array();
}

struct Registry {
    std::vector<Material> table;
    std::unordered_map<std::string, size_t> by_key;

    void index(size_t i) {
        const Material& m = table[i];
        auto add = [&](const std::string& k) {
            if (!k.empty()) by_key.emplace(k, i);
        };
        add(m.name);
        add(m.id);
        add(lower_copy(m.name));
        add(lower_copy(m.id));
    }
};

Registry g_reg;
std::once_flag g_once;

void build_registry() {
    g_reg.table.clear();
    g_reg.by_key.clear();
    const auto sc = load_simcore_cards();
    std::unordered_map<std::string, nlohmann::json> sc_by_id;
    for (const auto& card : sc) {
        if (!card.is_object() || !card.contains("id")) continue;
        sc_by_id[card["id"].get<std::string>()] = card;
    }

    for (const auto& seed : kSxSeeds) {
        Material m;
        m.name = seed.name;
        m.id = seed.simcore_id[0] ? seed.simcore_id : slugify(seed.name);
        m.density_g_cm3 = seed.density;
        auto it = sc_by_id.find(m.id);
        if (it != sc_by_id.end()) {
            overlay_simcore(m, it->second);
            it->second["_used"] = true;
        }
        g_reg.table.push_back(std::move(m));
        g_reg.index(g_reg.table.size() - 1);
    }

    // Simcore cards that are not one of the 13 (PETG, ABS, ASA, PA-CF, …).
    std::vector<nlohmann::json> extra;
    for (auto& [id, card] : sc_by_id) {
        if (card.contains("_used")) continue;
        extra.push_back(card);
    }
    std::sort(extra.begin(), extra.end(), [](const nlohmann::json& a, const nlohmann::json& b) {
        return a.value("id", "") < b.value("id", "");
    });
    for (const auto& card : extra) {
        Material m;
        m.id = card.value("id", "");
        m.name = card.value("name", m.id);
        // Prefer a short alias for common filaments.
        if (m.id == "petg") m.name = "PETG";
        else if (m.id == "abs") m.name = "ABS";
        else if (m.id == "asa") m.name = "ASA";
        else if (m.id == "pa_cf") m.name = "PA-CF";
        overlay_simcore(m, card);
        g_reg.table.push_back(std::move(m));
        g_reg.index(g_reg.table.size() - 1);
    }

    // Extra aliases for MCP / UI.
    auto alias = [&](const char* key, const char* id) {
        auto it = g_reg.by_key.find(id);
        if (it != g_reg.by_key.end()) g_reg.by_key.emplace(key, it->second);
    };
    alias("PETG", "petg");
    alias("ABS", "abs");
    alias("ASA", "asa");
    alias("PA-CF", "pa_cf");
    alias("PA_CF", "pa_cf");
    alias("nylon", "nylon_pa12");
}

void ensure() { std::call_once(g_once, build_registry); }

}  // namespace

const std::vector<Material>& standard() {
    ensure();
    return g_reg.table;
}

std::optional<Material> find(const std::string& name_or_id) {
    ensure();
    auto it = g_reg.by_key.find(name_or_id);
    if (it != g_reg.by_key.end()) return g_reg.table[it->second];
    it = g_reg.by_key.find(lower_copy(name_or_id));
    if (it != g_reg.by_key.end()) return g_reg.table[it->second];
    return std::nullopt;
}

nlohmann::json card_json(const Material& m) {
    nlohmann::json j{{"id", m.id},
                     {"name", m.name},
                     {"density_g_cm3", m.density_g_cm3},
                     {"category", m.category},
                     {"standard", m.standard},
                     {"youngs_modulus_mpa", m.youngs_modulus_mpa},
                     {"poissons_ratio", m.poissons_ratio},
                     {"yield_strength_mpa", m.yield_strength_mpa},
                     {"ultimate_strength_mpa", m.ultimate_strength_mpa},
                     {"source", m.source},
                     {"assumed_fields", m.assumed_fields}};
    if (m.hdt_c) j["hdt_c"] = *m.hdt_c;
    if (m.e_xy_mpa) j["E_xy"] = *m.e_xy_mpa;
    if (m.e_z_mpa) j["E_z"] = *m.e_z_mpa;
    if (m.sigma_t_xy_mpa) j["sigma_t"] = *m.sigma_t_xy_mpa;
    if (m.sigma_t_z_mpa) j["sigma_t_z"] = *m.sigma_t_z_mpa;
    if (m.nu) {
        j["nu"] = *m.nu;
        j["nu_flag"] = "assumed";
    }
    if (!m.print_anisotropy.is_null()) j["print_anisotropy"] = m.print_anisotropy;
    if (!m.cnc_cutting.is_null()) j["cnc_cutting"] = m.cnc_cutting;
    return j;
}

nlohmann::json list_json() {
    nlohmann::json a = nlohmann::json::array();
    for (const auto& m : standard()) a.push_back(card_json(m));
    return a;
}

void reload() {
    g_reg = {};
    build_registry();
}

}  // namespace sx::materials
