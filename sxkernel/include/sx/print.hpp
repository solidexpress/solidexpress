#pragma once
// Print-first setup and analysis (docs/survey/print-first.md).
// Orientation lives on the document; the design solid is not silently rotated.

#include <array>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include <gp_Trsf.hxx>
#include <nlohmann/json.hpp>

#include "sx/ids.hpp"
#include "sx/print_profile.hpp"

namespace sx {

class Document;

struct PrintSetup {
    double bed_x = 220.0;
    double bed_y = 220.0;
    double bed_z = 250.0;
    double layer_height = 0.2;
    double min_wall = 1.2;
    double overhang_deg = 45.0;
    double nozzle_mm = 0.4;
    std::string material = "PLA";
    // Body → print-space rotation, row-major 3×3. Identity = design +Z is up.
    std::array<double, 9> rot{1, 0, 0, 0, 1, 0, 0, 0, 1};
    // Isolated-copy mesh for STL/3MF. Display tessellation is separate.
    double mesh_linear = 0.01;   // mm chord
    double mesh_angular = 0.1;   // rad
    bool thread_flank_exemption = true;
};

struct WallViolation {
    EntityId body;
    EntityId face;
    double thickness_mm = 0.0;
    std::array<double, 3> position{0, 0, 0};
};

struct BedFaceCandidate {
    EntityId body;
    EntityId face;
    double area_mm2 = 0.0;
    double stability = 0.0;  // area * (1 - offset of centroid from bbox centre / half-diag)
    std::array<double, 3> normal{0, 0, 1};
    std::array<double, 3> centroid{0, 0, 0};
};

struct PrintClearancePair {
    EntityId a;
    EntityId b;
    std::string cls;  // clash | too_tight | ok
    double distance_mm = 0.0;
    std::array<double, 3> point_a{0, 0, 0};
    std::array<double, 3> point_b{0, 0, 0};
    EntityId face_a;
    EntityId face_b;
};

// Named PrintChecks exemption. thread_flank classifies Tr/ISO down-faces
// as "thread flank" without dropping them from the overhang list.
struct PrintExemptionRule {
    std::string id = "thread_flank";
    std::string label = "thread flank";
    bool enabled = true;
};

struct OverhangFace {
    EntityId body;
    EntityId face;
    double area_mm2 = 0.0;
    double slope_deg = 0.0;  // from vertical
    std::string exemption;   // "" or "thread flank"
};

struct PrintReport {
    double min_wall = 0.0;
    double overhang_area = 0.0;
    double height = 0.0;
    double bbox_x = 0.0;
    double bbox_y = 0.0;
    bool fits_bed = true;
    bool wall_ok = true;
    bool overhang_ok = true;
    std::string digest;
    std::vector<EntityId> thin_faces;
    std::vector<std::pair<EntityId, double>> overhang_face_areas;
    std::vector<OverhangFace> overhang_faces;
    double support_area_pct = 0.0;
    int overhang_face_count = 0;
    double total_face_area = 0.0;
    std::vector<WallViolation> wall_violations;
    std::vector<BedFaceCandidate> bed_faces;
    std::vector<PrintClearancePair> clearance;
    std::vector<PrintExemptionRule> exemptions{{}};
};

PrintReport print_analyze(const Document& doc, const EntityId& body);
PrintReport print_analyze_with(const Document& doc, const EntityId& body, const PrintSetup& setup);
PrintReport print_orient(Document& doc, const EntityId& body);

// Document-wide checks (all bodies). overhang_deg < 0 uses PrintSetup / profile.
PrintReport print_check_overhangs(const Document& doc, double overhang_deg = -1.0);
PrintReport print_check_min_wall(const Document& doc, double min_wall_mm = -1.0);
std::vector<BedFaceCandidate> print_detect_bed_faces(const Document& doc);
std::vector<PrintClearancePair> print_check_clearance(const Document& doc);
// Perimeter edges of bed-touching faces (print-space Z at the AABB min).
std::vector<EntityId> print_bed_edges(const Document& doc);

// Writes PrintSetup.rot so the named face lies on the bed (−Z in print space).
bool print_set_orientation_face(Document& doc, const EntityId& face);
bool print_set_orientation_rot(Document& doc, const std::array<double, 9>& rot);

gp_Trsf print_rotation_trsf(const PrintSetup& s);

nlohmann::json print_report_json(const PrintReport& r);

void to_json(nlohmann::json& j, const PrintSetup& s);
void from_json(const nlohmann::json& j, PrintSetup& s);

}  // namespace sx
