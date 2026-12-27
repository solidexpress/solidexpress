#pragma once
// Simulator Stage A types. Strict JSON units: mm, N, MPa, g, deg.
// No Godot types.

#include <array>
#include <cmath>
#include <optional>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "sx/ids.hpp"

namespace sx::sim {

constexpr double kPi = 3.14159265358979323846;
constexpr double kGMps2 = 9.81;
// 1 cm physics unit (Jolt): 10 mm per unit, gravity 981 units/s².
constexpr double kMmPerPhysicsUnit = 10.0;
constexpr double kJoltGravity = 981.0;

enum class Frame { Print, AsPlaced };

const char* to_string(Frame f);
Frame frame_from_string(const std::string& s);

struct StudyId {
    EntityId id;
    std::string str() const { return id.str(); }
    static StudyId generate() { return StudyId{EntityId::generate()}; }
};

struct Vec3 {
    double x = 0.0;
    double y = 0.0;
    double z = 0.0;
    std::array<double, 3> arr() const { return {x, y, z}; }
};

inline Vec3 vec3_from(const std::array<double, 3>& a) { return {a[0], a[1], a[2]}; }

// volume_mm3 × density_g_cm3 / 1000 → grams.
inline double mass_g_from_mm3(double volume_mm3, double density_g_cm3) {
    return volume_mm3 * density_g_cm3 / 1000.0;
}
inline double rad_from_deg(double d) { return d * kPi / 180.0; }
inline double deg_from_rad(double r) { return r * 180.0 / kPi; }
inline double mm_to_physics(double mm) { return mm / kMmPerPhysicsUnit; }
inline double physics_to_mm(double u) { return u * kMmPerPhysicsUnit; }

void to_json(nlohmann::json& j, const StudyId& s);
void from_json(const nlohmann::json& j, StudyId& s);
void to_json(nlohmann::json& j, const Vec3& v);
void from_json(const nlohmann::json& j, Vec3& v);
void to_json(nlohmann::json& j, const Frame& f);
void from_json(const nlohmann::json& j, Frame& f);

struct StabilityBody {
    EntityId id;
    std::string material;
};

void to_json(nlohmann::json& j, const StabilityBody& b);
void from_json(const nlohmann::json& j, StabilityBody& b);

struct StabilityInput {
    std::vector<EntityId> bodies;
    Frame frame = Frame::AsPlaced;
    Vec3 gravity_dir{0.0, 0.0, -1.0};
    double contact_tol_mm = 0.05;
    std::optional<std::string> material;
};

void to_json(nlohmann::json& j, const StabilityInput& in);
void from_json(const nlohmann::json& j, StabilityInput& in);

struct RestPose {
    Vec3 normal{0.0, 0.0, 1.0};
    Vec3 origin{};
    double area_mm2 = 0.0;
    double margin_mm = 0.0;
    double tip_angle_deg = 0.0;
    double com_height_mm = 0.0;
};

void to_json(nlohmann::json& j, const RestPose& p);
void from_json(const nlohmann::json& j, RestPose& p);

struct StabilityReport {
    StudyId study;
    double mass_g = 0.0;
    double volume_mm3 = 0.0;
    Vec3 com{};
    std::vector<Vec3> support_polygon;  // CCW 2D on the support plane (x,y,z world)
    bool stable = false;
    double margin_mm = 0.0;
    double tip_angle_deg = 0.0;
    Vec3 tip_edge_a{};
    Vec3 tip_edge_b{};
    double critical_accel_g = 0.0;
    double com_height_mm = 0.0;
    std::vector<RestPose> rest_poses;
    std::string tall_part_heuristic;
    std::string verdict;  // stable | unstable | balanced/rolls
    Frame frame = Frame::AsPlaced;
    std::string material;
};

void to_json(nlohmann::json& j, const StabilityReport& r);
void from_json(const nlohmann::json& j, StabilityReport& r);

struct MotionKeyframe {
    int frame = 0;
    double parameter = 0.0;
    double driven_parameter = 0.0;
    bool clash = false;
    double min_clearance_mm = 0.0;
};

void to_json(nlohmann::json& j, const MotionKeyframe& k);
void from_json(const nlohmann::json& j, MotionKeyframe& k);

struct MotionReport {
    EntityId joint;
    double from = 0.0;
    double to = 0.0;
    int steps = 24;
    std::vector<MotionKeyframe> keyframes;
    std::optional<int> first_clash_frame;
    double first_clash_parameter = 0.0;
    std::string message;
};

void to_json(nlohmann::json& j, const MotionReport& r);
void from_json(const nlohmann::json& j, MotionReport& r);

struct DropBody {
    EntityId id;
    std::vector<double> vertices_mm;  // xyz triplets (print-mesh / hull)
    double mass_g = 0.0;
    Vec3 com{};
    std::array<double, 9> inertia{};  // about COM, g·mm² row-major
};

void to_json(nlohmann::json& j, const DropBody& b);
void from_json(const nlohmann::json& j, DropBody& b);

struct DropInput {
    std::vector<EntityId> bodies;
    Frame frame = Frame::Print;
    double height_mm = 50.0;
    double impulse_scale = 1.1;  // Push = critical_accel * impulse_scale
};

void to_json(nlohmann::json& j, const DropInput& in);
void from_json(const nlohmann::json& j, DropInput& in);

struct DropPayload {
    std::vector<DropBody> parts;
    double height_mm = 50.0;
    double gravity_physics = kJoltGravity;
    double mm_per_unit = kMmPerPhysicsUnit;
    double critical_accel_g = 0.0;
    std::string note;  // V-HACD follow-up lives in sim-architecture.md
};

void to_json(nlohmann::json& j, const DropPayload& p);
void from_json(const nlohmann::json& j, DropPayload& p);

struct QuickReport {
    std::string kind;
    double value = 0.0;
    std::string unit;
    double oracle = 0.0;
    std::string material;
    nlohmann::json extra = nlohmann::json::object();
};

void to_json(nlohmann::json& j, const QuickReport& r);
void from_json(const nlohmann::json& j, QuickReport& r);

std::string dump_canonical(const nlohmann::json& j);

}  // namespace sx::sim
