#include "sx/print_profile.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>

namespace sx {
namespace {

std::string lower_copy(std::string_view s) {
    std::string o(s);
    for (char& c : o) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return o;
}

}  // namespace

const char* to_string(FitClass f) {
    switch (f) {
        case FitClass::Press:
            return "press";
        case FitClass::Snug:
            return "snug";
        case FitClass::Slide:
            return "slide";
        case FitClass::Free:
            return "free";
    }
    return "snug";
}

std::optional<FitClass> parse_fit_class(std::string_view s) {
    const std::string k = lower_copy(s);
    if (k == "press") return FitClass::Press;
    if (k == "snug") return FitClass::Snug;
    if (k == "slide") return FitClass::Slide;
    if (k == "free") return FitClass::Free;
    return std::nullopt;
}

double PrinterFitProfile::fit_mm(FitClass f) const {
    switch (f) {
        case FitClass::Press:
            return press_mm;
        case FitClass::Snug:
            return snug_mm;
        case FitClass::Slide:
            return slide_mm;
        case FitClass::Free:
            return free_mm;
    }
    return snug_mm;
}

double PrinterFitProfile::fit_mm(std::string_view name) const {
    auto f = parse_fit_class(name);
    return f ? fit_mm(*f) : 0.0;
}

double PrinterFitProfile::hole_diameter_addend_mm(FitClass f) const {
    return 2.0 * (fit_mm(f) + hole_compensation_mm);
}

PrinterFitProfile default_fit_profile() {
    return {};
}

std::vector<PrinterFitProfile> default_fit_profiles() {
    PrinterFitProfile pla;
    pla.id = "bambu_p1s:pla";
    pla.printer = "bambu_p1s";
    pla.filament = "pla";
    pla.label = "Bambu Lab P1S / PLA / 0.4 mm";
    pla.hole_compensation_mm = 0.10;

    PrinterFitProfile petg = pla;
    petg.id = "bambu_p1s:petg";
    petg.filament = "petg";
    petg.label = "Bambu Lab P1S / PETG / 0.4 mm";
    petg.hole_compensation_mm = 0.12;
    petg.overhang_limit_deg = 50.0;
    petg.max_bridge_mm = 8.0;
    return {pla, petg};
}

void to_json(nlohmann::json& j, const PrinterFitProfile& p) {
    j = nlohmann::json{{"id", p.id},
                       {"printer", p.printer},
                       {"filament", p.filament},
                       {"label", p.label},
                       {"press_mm", p.press_mm},
                       {"snug_mm", p.snug_mm},
                       {"slide_mm", p.slide_mm},
                       {"free_mm", p.free_mm},
                       {"hole_compensation_mm", p.hole_compensation_mm},
                       {"first_layer_chamfer_mm", p.first_layer_chamfer_mm},
                       {"overhang_limit_deg", p.overhang_limit_deg},
                       {"max_bridge_mm", p.max_bridge_mm},
                       {"min_wall_mm", p.min_wall_mm},
                       {"nozzle_mm", p.nozzle_mm},
                       {"layer_height_mm", p.layer_height_mm},
                       {"fits_unit", PrinterFitProfile::kFitsUnit}};
}

void from_json(const nlohmann::json& j, PrinterFitProfile& p) {
    if (!j.is_object()) return;
    if (j.contains("id")) p.id = j["id"].get<std::string>();
    if (j.contains("printer")) p.printer = j["printer"].get<std::string>();
    if (j.contains("filament")) p.filament = j["filament"].get<std::string>();
    if (j.contains("label")) p.label = j["label"].get<std::string>();
    auto num = [&](const char* k, double& dst) {
        if (j.contains(k) && j[k].is_number()) dst = j[k].get<double>();
    };
    num("press_mm", p.press_mm);
    num("snug_mm", p.snug_mm);
    num("slide_mm", p.slide_mm);
    num("free_mm", p.free_mm);
    if (j.contains("fits_per_side_mm") && j["fits_per_side_mm"].is_object()) {
        const auto& f = j["fits_per_side_mm"];
        if (f.contains("press")) p.press_mm = f["press"].get<double>();
        if (f.contains("snug")) p.snug_mm = f["snug"].get<double>();
        if (f.contains("slide")) p.slide_mm = f["slide"].get<double>();
        if (f.contains("free")) p.free_mm = f["free"].get<double>();
    }
    num("hole_compensation_mm", p.hole_compensation_mm);
    num("first_layer_chamfer_mm", p.first_layer_chamfer_mm);
    num("overhang_limit_deg", p.overhang_limit_deg);
    num("max_bridge_mm", p.max_bridge_mm);
    num("min_wall_mm", p.min_wall_mm);
    num("nozzle_mm", p.nozzle_mm);
    num("layer_height_mm", p.layer_height_mm);
    if (p.id.empty()) p.id = p.printer + ":" + p.filament;
}

nlohmann::json fit_profile_public_json(const PrinterFitProfile& p) {
    nlohmann::json j = p;
    j["fits_per_side_mm"] = {{"press", p.press_mm},
                             {"snug", p.snug_mm},
                             {"slide", p.slide_mm},
                             {"free", p.free_mm}};
    j["fits_label"] = "per side";
    j["press_range_mm"] = nlohmann::json::array({0.00, 0.05});
    return j;
}

}  // namespace sx
