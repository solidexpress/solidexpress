#pragma once
// Print-in-place cone-knuckle hinge: two leaves, 55° cones, fit-driven
// gaps, bed-edge chamfer, as-built revolute 0..π.

#include <string>
#include <string_view>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

inline constexpr double kHingeLeafLengthMm = 36.0;
inline constexpr double kHingeLeafWidthMm = 28.0;
inline constexpr double kHingeLeafThicknessMm = 3.2;
inline constexpr int kHingeKnuckleCount = 3;
inline constexpr double kHingeKnuckleRadiusMm = 4.0;
inline constexpr double kHingeConeAngleDeg = 55.0;  // slope from vertical (print.cpp)
inline constexpr double kHingeFilletMm = 1.2;
inline constexpr double kHingeBedChamferMm = 0.8;

enum class HingeStage {
    Leaves = 1,
    Cone,
    Clearance,
    Fillet,
    BedChamfer,
    Joint,
    Sweep,
    Sim,
    Print,
};

struct HingeSweepRow {
    double theta_deg = 0.0;
    double min_clearance_mm = 0.0;
    double interference_mm3 = 0.0;
};

struct HingeResult {
    EntityId leaf_a;
    EntityId leaf_b;
    EntityId inst_a;
    EntityId inst_b;
    EntityId revolute;
    std::vector<EntityId> leaf_faces;
    std::vector<EntityId> cone_faces;
    std::vector<EntityId> bed_edges;
    std::vector<HingeSweepRow> sweep;
    double leaf_gap_mm = 0.0;
    double cone_gap_mm = 0.0;
    double cone_slope_deg = 0.0;
    double volume_a = 0.0;
    double volume_b = 0.0;
    double bbox_x = 0.0;
    double bbox_y = 0.0;
    double bbox_z = 0.0;
    std::string leaf_fit = "free";
    std::string cone_fit = "slide";
    std::string stage;
    std::string error;
    bool ok = false;
};

struct HingeParams {
    double leaf_length_mm = kHingeLeafLengthMm;
    double leaf_width_mm = kHingeLeafWidthMm;
    double leaf_thickness_mm = kHingeLeafThicknessMm;
    int knuckle_count = kHingeKnuckleCount;
    double knuckle_radius_mm = kHingeKnuckleRadiusMm;
    double cone_angle_deg = kHingeConeAngleDeg;
    double fillet_mm = kHingeFilletMm;
    double bed_chamfer_mm = kHingeBedChamferMm;
    std::string leaf_fit = "free";
    std::string cone_fit = "slide";
};

HingeStage hinge_stage_from_string(std::string_view s);
const char* to_string(HingeStage s);

HingeParams hinge_params_from_json(const nlohmann::json& j);
nlohmann::json hinge_dims_json();
nlohmann::json hinge_json(const HingeResult& r);

bool build_hinge(Document& doc, HingeStage stage, HingeResult* out, std::string* err);
bool build_hinge(Document& doc, HingeStage stage, const HingeParams& params, HingeResult* out,
                 std::string* err);

}  // namespace sx
