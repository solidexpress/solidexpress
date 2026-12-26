#pragma once
// Printer + filament fit profile. Clearances are always millimetres per side
// (radial), never an ambiguous diameter delta.

#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include <nlohmann/json.hpp>

namespace sx {

enum class FitClass { Press, Snug, Slide, Free };

const char* to_string(FitClass f);
std::optional<FitClass> parse_fit_class(std::string_view s);

// Default per-side clearances (mm). press is the midpoint of 0.00–0.05.
inline constexpr double kFitPressMm = 0.025;
inline constexpr double kFitSnugMm = 0.10;
inline constexpr double kFitSlideMm = 0.20;
inline constexpr double kFitFreeMm = 0.30;

struct PrinterFitProfile {
    std::string id = "bambu_p1s:pla";
    std::string printer = "bambu_p1s";
    std::string filament = "pla";
    std::string label = "Bambu Lab P1S / PLA / 0.4 mm";
    double press_mm = kFitPressMm;
    double snug_mm = kFitSnugMm;
    double slide_mm = kFitSlideMm;
    double free_mm = kFitFreeMm;
    double hole_compensation_mm = 0.10;       // per side / radial for printed bores
    double first_layer_chamfer_mm = 0.4;      // 0.4 mm × 45° elephant-foot
    double overhang_limit_deg = 45.0;
    double max_bridge_mm = 10.0;
    double min_wall_mm = 1.2;
    double nozzle_mm = 0.4;
    double layer_height_mm = 0.2;
    static constexpr const char* kFitsUnit = "mm per side";

    double fit_mm(FitClass f) const;
    double fit_mm(std::string_view name) const;
    // Diameter addend for a named fit: 2 × (fit + hole_compensation), both per side.
    double hole_diameter_addend_mm(FitClass f) const;
};

std::vector<PrinterFitProfile> default_fit_profiles();
PrinterFitProfile default_fit_profile();  // Bambu P1S / PLA / 0.4

void to_json(nlohmann::json& j, const PrinterFitProfile& p);
void from_json(const nlohmann::json& j, PrinterFitProfile& p);

nlohmann::json fit_profile_public_json(const PrinterFitProfile& p);

}  // namespace sx
