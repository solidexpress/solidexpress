#pragma once
// Assembly Kinematics & Interference (F9). One DOF solver over mates/joints,
// couplers, limits, as-built joints, and instance-aware clearance via simcore.

#include <array>
#include <optional>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"
#include "sx/joints.hpp"
#include "sx/mates.hpp"

namespace sx {

class Document;

enum class CouplerMode {
    RotToTrans,  // screw: mm per revolution
    RotToRot,    // gear
    TransToTrans,
};

const char* to_string(CouplerMode m);
CouplerMode coupler_mode_from_string(const std::string& s);

struct Coupler {
    EntityId id;
    EntityId driver;  // joint id
    EntityId driven;  // joint id
    double ratio = 1.0;
    CouplerMode mode = CouplerMode::RotToTrans;
    std::string name;
};

void to_json(nlohmann::json& j, const Coupler& c);
void from_json(const nlohmann::json& j, Coupler& c);

enum class PairClass { Clash, Coincident, Fit, Clear };
const char* to_string(PairClass c);

struct ClashPair {
    EntityId a;
    EntityId b;
    PairClass cls = PairClass::Clear;
    double distance_mm = 0.0;
    bool clash = false;
    std::array<double, 3> point_a{0, 0, 0};
    std::array<double, 3> point_b{0, 0, 0};
};

struct InterferenceReport {
    std::vector<ClashPair> pairs;
    std::vector<std::pair<EntityId, EntityId>> ignored;
    double fit_tolerance_mm = 0.5;
    double ignore_smaller_than_mm = 0.0;
};

struct ClashEvent {
    double parameter = 0.0;
    double driven_parameter = 0.0;
    ClashPair pair;
};

struct MotionStudy {
    EntityId joint;
    double from = 0.0;
    double to = 0.0;
    std::optional<ClashEvent> first_contact;
    std::vector<ClashEvent> events;
    std::string message;
};

// Couplers + joint limits + mates. Returns false if a mate/joint fails.
bool solve_aki(Document& doc);

// Driven joint follows the driver (and the inverse when `changed` is the driven).
void apply_couplers(Document& doc, const EntityId& changed = {});

// Joint from current instance transforms; applying value 0 (or the stored
// value) does not shift parts.
EntityId add_as_built_joint(Document& doc, JointType type, const MateConnector& a,
                            const MateConnector& b, const std::string& name);

double as_built_joint_value(JointType type, const MateConnector& a_world,
                            const MateConnector& b_world);

InterferenceReport instance_interference(const Document& doc,
                                         double ignore_smaller_than_mm = 0.0,
                                         double fit_tolerance_mm = 0.5);

std::optional<ClashPair> instance_clearance(const Document& doc, const EntityId& a,
                                            const EntityId& b);

// Isolated sweep: clones via .sxp, drives `joint` from `from` to `to`.
// Revolute/slider units match Joint::value (radians / mm).
MotionStudy sweep_joint(const Document& doc, const EntityId& joint, double from,
                        double to, double precision = 1e-3);

nlohmann::json interference_json(const InterferenceReport& r);
nlohmann::json motion_study_json(const MotionStudy& s);

// Concentric cylindrical faces: |Ra − Rb|. Used for the pin/bore oracle.
std::optional<double> concentric_cylinder_gap(const Document& doc, const EntityId& inst_a,
                                              const EntityId& inst_b);

}  // namespace sx
