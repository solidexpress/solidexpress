#pragma once
// Rung-12 needle-nose pliers: pin + two identical half-lap handles on a
// revolute (0°..30°). Kernel fixtures; Walk 12 rebuilds the same stages
// through CommandBus. Inch sizes convert with ExactValue kMmPerInch.

#include <cmath>
#include <string>
#include <string_view>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/exact_value.hpp"
#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr double kPlierPinD = (3.0 / 8.0) * kMmPerInch;     // Ø3/8"
inline constexpr double kPlierPinH = (1.0 / 2.0) * kMmPerInch;     // 1/2"
inline constexpr double kPlierHeadD = (3.0 / 4.0) * kMmPerInch;    // Ø3/4"
inline constexpr double kPlierHeadR = 0.5 * kPlierHeadD;
inline constexpr double kPlierThick = (1.0 / 2.0) * kMmPerInch;    // 1/2"
inline constexpr double kPlierLap = (1.0 / 4.0) * kMmPerInch;      // 1/4"
inline constexpr double kPlierHoleD = (3.0 / 8.0) * kMmPerInch;    // Ø3/8"
inline constexpr double kPlierHandleLen = 4.0 * kMmPerInch;        // 4"
inline constexpr double kPlierHandleW = 1.0 * kMmPerInch;          // 1"
inline constexpr double kPlierArcR = 8.0 * kMmPerInch;             // R8"
inline constexpr double kPlierInnerR = 5.0 * kMmPerInch;           // R5 swell
inline constexpr double kPlierThin = 0.3 * kMmPerInch;             // 0.3"
inline constexpr double kPlierNose = (1.0 / 8.0) * kMmPerInch;     // 1/8"
inline constexpr double kPlierFillet = 0.1 * kMmPerInch;           // 0.1"
inline constexpr double kPlierSerrPitch = (1.0 / 32.0) * kMmPerInch;
inline constexpr int kPlierSerrCount = 32;
inline constexpr double kPlierSerrAngleDeg = 45.0;
inline constexpr double kPlierThetaMaxDeg = 30.0;
inline constexpr double kPlierTipX = 1.0 * kMmPerInch;  // nose tip from pin

// One handle fixed; the other rotates θ about the pin. Inner faces meet on
// y = 0 at θ = 0, so the tip opening is L * sin(θ).
inline double pliers_tip_gap_mm(double theta_deg) {
    constexpr double kPi = 3.14159265358979323846;
    return kPlierTipX * std::sin(theta_deg * kPi / 180.0);
}

enum class PliersStage {
    Pin = 1,
    HeadSketch,
    HeadExtrude,
    HandleThin,
    Cuts,
    MirrorFillet,
    Serrations,
    Asm,
    Motion,
    Print,
};

struct PliersSweepRow {
    double theta_deg = 0.0;
    double tip_gap_mm = 0.0;
    double min_clearance_mm = 0.0;
    double interference_mm3 = 0.0;
};

struct PliersResult {
    EntityId pin;
    EntityId handle;
    EntityId handle_spline;
    EntityId inst_pin;
    EntityId inst_handle_a;
    EntityId inst_handle_b;
    EntityId revolute;
    EntityId head_sketch;
    std::vector<PliersSweepRow> sweep;
    std::string stage;
    std::string error;
    bool ok = false;
    bool print_variant = false;
};

PliersStage pliers_stage_from_string(std::string_view s);
const char* to_string(PliersStage s);

bool build_pliers(Document& doc, PliersStage stage, PliersResult* out, std::string* err);
nlohmann::json pliers_json(const PliersResult& r);
nlohmann::json pliers_dims_json();
nlohmann::json pliers_fine_detail_json(double nozzle_mm = 0.4);

}  // namespace sx
