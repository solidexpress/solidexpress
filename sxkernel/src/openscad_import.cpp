#include "sx/openscad_import.hpp"

#include "openscad_ast.hpp"

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/variables.hpp"

#include <fstream>
#include <sstream>

namespace sx {
namespace {

std::string read_file(const std::string& path, std::string* err) {
    std::ifstream in(path);
    if (!in) {
        if (err) *err = "cannot open " + path;
        return {};
    }
    std::ostringstream os;
    os << in.rdbuf();
    return os.str();
}

bool formula_is_numeric(const std::string& expr) {
    if (expr.empty() || expr == "undef" || expr == "true" || expr == "false") return true;
    if (expr.find('[') != std::string::npos || expr.find('{') != std::string::npos ||
        expr.find('#') != std::string::npos || expr.find('"') != std::string::npos)
        return false;
    try {
        eval_expression(expr, {});
        return true;
    } catch (const std::exception& e) {
        const char* w = e.what();
        std::string m = w ? w : "";
        if (m.find("unexpected character") != std::string::npos) return false;
        return true;
    }
}

void add_customizer_vars(FeatureGraph& g, const std::vector<oscad::CustomizerVar>& vars) {
    auto ensure = [&](const char* name, const char* expr) {
        if (!g.variables().contains(name)) g.variables().set(name, expr);
    };
    ensure("$t", "0");
    ensure("$preview", "1");
    ensure("$fn", "0");
    ensure("$fa", "12");
    ensure("$fs", "2");
    ensure("$vpd", "140");
    ensure("$vpf", "22.5");
    for (const auto& v : vars) {
        if (v.is_string || (v.meta.contains("type") && v.meta["type"] == "array")) {
            // String/array customizer values are substituted during flatten.
            // Do not feed them to the numeric VariableTable evaluator.
            continue;
        }
        std::string expr = v.expr.empty() ? "0" : v.expr;
        if (expr == "undef") expr = "undef";
        if (!formula_is_numeric(expr) && expr != "undef") continue;
        g.variables().set(v.name, expr);
        VariableMeta m;
        m.label = v.name;
        m.exposed = true;
        if (v.meta.contains("min") && v.meta["min"].is_number()) m.min = v.meta["min"].get<double>();
        if (v.meta.contains("max") && v.meta["max"].is_number()) m.max = v.meta["max"].get<double>();
        if (v.meta.contains("step") && v.meta["step"].is_number())
            m.step = v.meta["step"].get<double>();
        if (v.meta.contains("choices") && v.meta["choices"].is_array()) {
            for (const auto& c : v.meta["choices"]) m.choices.push_back(c);
        }
        if (v.meta.contains("label") && v.meta["label"].is_string())
            m.label = v.meta["label"].get<std::string>();
        g.variables().set_meta(v.name, std::move(m));
    }
}

Feature feature_from_json(const nlohmann::json& j) {
    Feature f;
    if (!j.is_object() || !j.contains("type") || !j["type"].is_string()) return f;
    try {
        f.type = feature_type_from_string(j["type"].get<std::string>());
    } catch (...) {
        f.type = FeatureType::Primitive;
    }
    f.name = j.value("name", std::string(to_string(f.type)));
    f.params = j.value("params", nlohmann::json::object());
    return f;
}

}  // namespace

OpenScadImportResult import_openscad(Document& doc, const std::string& source,
                                     const std::string& path) {
    OpenScadImportResult r;
    std::string src = source;
    if (src.empty()) {
        std::string err;
        src = read_file(path, &err);
        if (src.empty()) {
            r.code = "openscad.read";
            r.message = err.empty() ? "empty source" : err;
            return r;
        }
    }
    auto parsed = oscad::parse_openscad(src, path);
    if (!parsed.ok) {
        r.code = "openscad.parse";
        r.message = parsed.error;
        r.extra["line"] = parsed.line;
        return r;
    }
    oscad::flatten_modules(parsed.script);
    r.extra["modules"] = static_cast<int>(parsed.script.modules.size());
    r.extra["body_nodes"] = static_cast<int>(parsed.script.body.size());
    for (const auto& w : parsed.script.warnings) {
        OpenScadWarning ow;
        ow.code = "openscad.flatten";
        ow.message = w;
        r.warnings.push_back(std::move(ow));
    }
    auto low = oscad::lower_minkowski(parsed.script.body);
    r.minkowski.seen = low.seen;
    r.minkowski.lowered = low.lowered;
    r.minkowski.diagnostic = low.diagnostic;
    r.minkowski.tiers = low.tiers;
    for (const auto& w : low.warnings) {
        OpenScadWarning ow;
        ow.code = "openscad.minkowski";
        ow.message = w;
        r.warnings.push_back(std::move(ow));
    }

    add_customizer_vars(doc.graph(), parsed.script.variables);
    auto feats = oscad::emit_features(parsed.script.body);
    if (feats.empty()) {
        r.code = "openscad.empty";
        r.message = "no geometry after import";
        return r;
    }
    for (const auto& jf : feats) {
        Feature f = feature_from_json(jf);
        EntityId id = doc.graph().add(std::move(f));
        r.ids.push_back(id);
    }
    std::string err;
    if (!doc.graph().regenerate(doc, &err)) {
        r.ok = false;
        r.code = "openscad.regen";
        r.message = err.empty() ? "regenerate failed" : err;
        return r;
    }
    r.ok = true;
    r.code = "ok";
    r.message = "imported";
    r.extra["features"] = static_cast<int>(feats.size());
    r.extra["variables"] = static_cast<int>(parsed.script.variables.size());
    r.extra["minkowski_seen"] = r.minkowski.seen;
    r.extra["minkowski_lowered"] = r.minkowski.lowered;
    int bodies = 0;
    int solids = 0;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b) continue;
        ++bodies;
        if (shape::is_valid(b->shape) && shape::count(b->shape).solids >= 1) ++solids;
    }
    r.extra["bodies"] = bodies;
    r.extra["valid_solids"] = solids;
    return r;
}

nlohmann::json openscad_import_to_json(const OpenScadImportResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["ids"] = nlohmann::json::array();
    for (const auto& id : r.ids) j["ids"].push_back(id.str());
    j["warnings"] = nlohmann::json::array();
    for (const auto& w : r.warnings) {
        j["warnings"].push_back(nlohmann::json{{"code", w.code},
                                               {"message", w.message},
                                               {"line", w.line},
                                               {"node", w.node}});
    }
    j["minkowski"] = nlohmann::json{{"seen", r.minkowski.seen},
                                    {"lowered", r.minkowski.lowered},
                                    {"diagnostic", r.minkowski.diagnostic},
                                    {"tiers", r.minkowski.tiers}};
    j["extra"] = r.extra;
    return j;
}

}  // namespace sx
