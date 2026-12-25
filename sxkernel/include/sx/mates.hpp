#pragma once
// Assembly mates between component instances (and ground bodies).
//
// v1 is a sequential, closed-form placer (no iterative solver): applying a
// mate computes the rigid transform that moves instance B onto the mated
// geometry of reference A, in insertion order. This matches how simple
// assemblies behave in mainstream CAD for the common cases (plane-on-plane,
// pin-in-hole) and leaves an AI-first/iterative solver as a later backend
// swap, mirroring the sketch SolverBackend seam.
//
// Mate references: `face_*` is a face EntityId of a SOURCE BODY. When the
// paired `instance_*` id is non-null the face is evaluated under that
// instance's placement; when null, the face's own body placement (world) is
// used — that is the "ground" side. `instance_b` must be a real instance:
// it is the side that moves.

#include <array>
#include <optional>
#include <string>
#include <vector>

#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx {

class Document;

enum class MateType {
    Fixed,            // locks instance_b where it is (no-op on apply)
    PlaneCoincident,  // face planes opposed, signed gap = offset
    PlaneParallel,    // face normals parallel; translation left free
    Concentric,       // cylindrical face axes colinear (axial slide free)
    Tangent,          // cylinder axis ∥ plane, axis-to-plane distance = radius
    Fastened,         // Onshape-style: implicit connectors, all 6 DOF
    EdgeCoincident,   // linear edges colinear; slide along the edge stays free
    Distance,         // planar gap = offset; optional min/max hard stops
    Angle,            // planar angle (deg) = offset; optional min/max hard stops
};

// Local frame inferred from a face (Onshape implicit mate connector).
struct MateConnector {
    EntityId id;
    EntityId instance;  // null => ground / source body
    EntityId face;
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> z_dir{0, 0, 1};
    std::array<double, 3> x_dir{1, 0, 0};
    std::string name;
};

void to_json(nlohmann::json& j, const MateConnector& c);
void from_json(const nlohmann::json& j, MateConnector& c);

// Implicit connector on a planar face (Z = outward normal, origin = mid)
// or cylindrical face (Z = axis, origin = axis point).
std::optional<MateConnector> implicit_connector(const Document& doc,
                                                const EntityId& instance,
                                                const EntityId& face);

const char* to_string(MateType t);
MateType mate_type_from_string(const std::string& s);

struct Mate {
    EntityId id;
    MateType type = MateType::PlaneCoincident;
    EntityId instance_a;  // null => face_a is on a grounded body
    EntityId face_a;
    EntityId instance_b;  // the moved side; must be an instance
    EntityId face_b;
    double offset = 0.0;  // PlaneCoincident/Distance: signed gap along A's normal
                          // Angle: degrees between face normals
    // Named fit (press/snug/slide/free). When set, Distance/Coincident gap is
    // 2 × PrinterFitProfile per-side clearance (both faces).
    std::string fit;
    bool flip = false;    // PlaneCoincident: align normals instead of opposing
                          // Tangent: opposite side of the plane
    double limit_min = 0.0;
    double limit_max = 0.0;
    bool has_limits = false;
    std::string name;
};

void to_json(nlohmann::json& j, const Mate& m);
void from_json(const nlohmann::json& j, Mate& m);

struct MatePlane {
    gp_Pnt point;
    gp_Dir normal;
};
struct MateAxis {
    gp_Pnt point;
    gp_Dir dir;
};

// World-space plane / cylinder axis of a mate reference (face under the
// instance placement, or as-is when instance id is null). nullopt when the
// face is missing or not the right surface type.
std::optional<MatePlane> mate_plane(const Document& doc, const EntityId& instance,
                                    const EntityId& face);
std::optional<MateAxis> mate_axis(const Document& doc, const EntityId& instance,
                                  const EntityId& face);

// World-space line of a linear edge under the instance placement. Nullopt
// when the id is missing or not a line (faces must not silently match).
std::optional<MateAxis> mate_line(const Document& doc, const EntityId& instance,
                                  const EntityId& edge);

// Moves instance_b so the mate is satisfied (A stays put). Returns false when
// references are invalid or geometry is of the wrong type.
bool apply_mate(Document& doc, const Mate& m);

// Gauss-Seidel: apply every mate until instance motion per pass is < 1e-9
// or 16 passes. False if a mate fails to apply or the last pass still moves.
bool solve_mates(Document& doc);

}  // namespace sx
