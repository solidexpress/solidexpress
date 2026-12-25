#pragma once
// Material registry: SolidExpress display names + densities merged with
// simcore's unified cards (simcore_materials_json). Bodies reference a
// material by name or id.

#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include <nlohmann/json.hpp>

namespace sx::materials {

struct Material {
    std::string id;    // canonical slug (pla, petg, unspecified, …)
    std::string name;  // display name (PLA, PETG, Unspecified, …)
    double density_g_cm3 = 1.0;
    std::string category;  // polymer / metal / ""
    std::string standard;
    double youngs_modulus_mpa = 0.0;
    double poissons_ratio = 0.0;
    double yield_strength_mpa = 0.0;
    double ultimate_strength_mpa = 0.0;
    std::optional<double> hdt_c;
    std::optional<double> e_xy_mpa;
    std::optional<double> e_z_mpa;
    std::optional<double> sigma_t_xy_mpa;
    std::optional<double> sigma_t_z_mpa;
    std::optional<double> nu;
    nlohmann::json print_anisotropy = nullptr;
    nlohmann::json cnc_cutting = nullptr;
    std::string source;
    // Fields taken from TDS defaults / literature (not coupon-measured here).
    std::vector<std::string> assumed_fields;
};

// First entry is Unspecified (density 1.0 so mass == volume/1000 in grams).
const std::vector<Material>& standard();

std::optional<Material> find(const std::string& name_or_id);

nlohmann::json card_json(const Material& m);
nlohmann::json list_json();

// Loads simcore_materials_json and merges. Safe to call more than once.
void reload();

}  // namespace sx::materials
