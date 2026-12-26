#pragma once
// Print-in-place clearance gauge: five rotary/plug stations with known
// radial (per-side) gaps, plus calibration from a "0.25 freed" phrase.

#include <string>
#include <string_view>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"
#include "sx/print_profile.hpp"

namespace sx {

class Document;

inline constexpr double kGaugeGapsMm[] = {0.50, 0.40, 0.30, 0.20, 0.15};
inline constexpr int kGaugeGapCount = 5;
inline constexpr double kGaugeGapTolMm = 0.005;

struct ClearanceGaugeSpec {
    std::vector<double> gaps_mm = {0.50, 0.40, 0.30, 0.20, 0.15};
    double plug_radius_mm = 6.0;
    double plate_height_mm = 6.0;
    double pitch_mm = 22.0;
    double plate_margin_mm = 10.0;
    double plate_depth_mm = 32.0;
    bool include_coupon = true;
    std::string coupon_fit = "slide";
    double coupon_nominal_mm = 10.0;
};

struct GaugeStation {
    double gap_mm = 0.0;
    EntityId plug;
    double measured_mm = 0.0;
    bool ok = false;
};

struct ClearanceGaugeResult {
    EntityId feature;
    EntityId base;
    EntityId coupon;
    EntityId coupon_hole;
    std::vector<GaugeStation> stations;
};

struct FitCalibration {
    bool ok = false;
    double freed_gap_mm = 0.0;
    std::string phrase;
    std::string error;
    double press_mm = kFitPressMm;
    double snug_mm = kFitSnugMm;
    double slide_mm = kFitSlideMm;
    double free_mm = kFitFreeMm;
    double hole_compensation_mm = 0.10;
};

std::vector<double> default_gauge_gaps();
ClearanceGaugeSpec parse_gauge_spec(const nlohmann::json& j);

bool insert_clearance_gauge(Document& doc, const ClearanceGaugeSpec& spec,
                            ClearanceGaugeResult* out, std::string* err);
bool measure_gauge_gaps(const Document& doc, ClearanceGaugeResult* io,
                        double linear_mm = 0.001, double angular_rad = 0.05);

FitCalibration parse_fit_calibration(std::string_view text);
FitCalibration calibration_from_freed_gap(double freed_gap_mm);
void apply_calibration(PrinterFitProfile& p, const FitCalibration& cal);
nlohmann::json calibration_json(const FitCalibration& cal);

nlohmann::json gauge_result_json(const ClearanceGaugeResult& r);

}  // namespace sx
