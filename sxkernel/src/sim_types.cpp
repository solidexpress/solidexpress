#include "sx/sim_types.hpp"

namespace sx::sim {
namespace {

template <typename T>
T get_or(const nlohmann::json& j, const char* k, T fallback) {
    if (!j.contains(k) || j[k].is_null()) return fallback;
    return j[k].get<T>();
}

Vec3 vec_from_json(const nlohmann::json& j) {
    Vec3 v;
    if (j.is_array() && j.size() >= 3) {
        v.x = j[0].get<double>();
        v.y = j[1].get<double>();
        v.z = j[2].get<double>();
        return v;
    }
    if (j.is_object()) {
        v.x = get_or(j, "x", 0.0);
        v.y = get_or(j, "y", 0.0);
        v.z = get_or(j, "z", 0.0);
    }
    return v;
}

nlohmann::json vec_to_json(const Vec3& v) { return nlohmann::json::array({v.x, v.y, v.z}); }

EntityId id_from_json(const nlohmann::json& j) {
    if (j.is_string()) {
        try {
            return EntityId::from_string(j.get<std::string>());
        } catch (...) {
            return {};
        }
    }
    return {};
}

}  // namespace

const char* to_string(Frame f) { return f == Frame::Print ? "print" : "as_placed"; }

Frame frame_from_string(const std::string& s) {
    if (s == "print" || s == "Print") return Frame::Print;
    return Frame::AsPlaced;
}

void to_json(nlohmann::json& j, const StudyId& s) { j = s.str(); }
void from_json(const nlohmann::json& j, StudyId& s) { s.id = id_from_json(j); }

void to_json(nlohmann::json& j, const Vec3& v) { j = vec_to_json(v); }
void from_json(const nlohmann::json& j, Vec3& v) { v = vec_from_json(j); }

void to_json(nlohmann::json& j, const Frame& f) { j = to_string(f); }
void from_json(const nlohmann::json& j, Frame& f) {
    f = frame_from_string(j.is_string() ? j.get<std::string>() : "");
}

void to_json(nlohmann::json& j, const StabilityBody& b) {
    j = nlohmann::json{{"id", b.id.str()}, {"material", b.material}};
}
void from_json(const nlohmann::json& j, StabilityBody& b) {
    if (j.contains("id")) b.id = id_from_json(j["id"]);
    b.material = get_or(j, "material", std::string{});
}

void to_json(nlohmann::json& j, const StabilityInput& in) {
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : in.bodies) ids.push_back(id.str());
    j = nlohmann::json{{"bodies", ids},
                       {"frame", to_string(in.frame)},
                       {"gravity_dir", in.gravity_dir},
                       {"contact_tol_mm", in.contact_tol_mm}};
    if (in.material) j["material"] = *in.material;
}
void from_json(const nlohmann::json& j, StabilityInput& in) {
    in.bodies.clear();
    if (j.contains("bodies") && j["bodies"].is_array()) {
        for (const auto& x : j["bodies"]) in.bodies.push_back(id_from_json(x));
    }
    if (j.contains("frame")) from_json(j["frame"], in.frame);
    if (j.contains("gravity_dir")) from_json(j["gravity_dir"], in.gravity_dir);
    in.contact_tol_mm = get_or(j, "contact_tol_mm", 0.05);
    if (j.contains("material") && j["material"].is_string())
        in.material = j["material"].get<std::string>();
}

void to_json(nlohmann::json& j, const RestPose& p) {
    j = nlohmann::json{{"normal", p.normal},
                       {"origin", p.origin},
                       {"area_mm2", p.area_mm2},
                       {"margin_mm", p.margin_mm},
                       {"tip_angle_deg", p.tip_angle_deg},
                       {"com_height_mm", p.com_height_mm}};
}
void from_json(const nlohmann::json& j, RestPose& p) {
    if (j.contains("normal")) from_json(j["normal"], p.normal);
    if (j.contains("origin")) from_json(j["origin"], p.origin);
    p.area_mm2 = get_or(j, "area_mm2", 0.0);
    p.margin_mm = get_or(j, "margin_mm", 0.0);
    p.tip_angle_deg = get_or(j, "tip_angle_deg", 0.0);
    p.com_height_mm = get_or(j, "com_height_mm", 0.0);
}

void to_json(nlohmann::json& j, const StabilityReport& r) {
    nlohmann::json poly = nlohmann::json::array();
    for (const auto& p : r.support_polygon) poly.push_back(p);
    nlohmann::json poses = nlohmann::json::array();
    for (const auto& p : r.rest_poses) poses.push_back(p);
    j = nlohmann::json{{"study", r.study},
                       {"mass_g", r.mass_g},
                       {"volume_mm3", r.volume_mm3},
                       {"com", r.com},
                       {"support_polygon", poly},
                       {"stable", r.stable},
                       {"margin_mm", r.margin_mm},
                       {"tip_angle_deg", r.tip_angle_deg},
                       {"tip_edge", nlohmann::json::array({r.tip_edge_a, r.tip_edge_b})},
                       {"critical_accel_g", r.critical_accel_g},
                       {"com_height_mm", r.com_height_mm},
                       {"rest_poses", poses},
                       {"tall_part_heuristic", r.tall_part_heuristic},
                       {"verdict", r.verdict},
                       {"frame", r.frame},
                       {"material", r.material}};
}
void from_json(const nlohmann::json& j, StabilityReport& r) {
    if (j.contains("study")) from_json(j["study"], r.study);
    r.mass_g = get_or(j, "mass_g", 0.0);
    r.volume_mm3 = get_or(j, "volume_mm3", 0.0);
    if (j.contains("com")) from_json(j["com"], r.com);
    r.support_polygon.clear();
    if (j.contains("support_polygon") && j["support_polygon"].is_array()) {
        for (const auto& p : j["support_polygon"]) {
            Vec3 v;
            from_json(p, v);
            r.support_polygon.push_back(v);
        }
    }
    r.stable = get_or(j, "stable", false);
    r.margin_mm = get_or(j, "margin_mm", 0.0);
    r.tip_angle_deg = get_or(j, "tip_angle_deg", 0.0);
    if (j.contains("tip_edge") && j["tip_edge"].is_array() && j["tip_edge"].size() >= 2) {
        from_json(j["tip_edge"][0], r.tip_edge_a);
        from_json(j["tip_edge"][1], r.tip_edge_b);
    }
    r.critical_accel_g = get_or(j, "critical_accel_g", 0.0);
    r.com_height_mm = get_or(j, "com_height_mm", 0.0);
    r.rest_poses.clear();
    if (j.contains("rest_poses") && j["rest_poses"].is_array()) {
        for (const auto& p : j["rest_poses"]) {
            RestPose pose;
            from_json(p, pose);
            r.rest_poses.push_back(pose);
        }
    }
    r.tall_part_heuristic = get_or(j, "tall_part_heuristic", std::string{});
    r.verdict = get_or(j, "verdict", std::string{});
    if (j.contains("frame")) from_json(j["frame"], r.frame);
    r.material = get_or(j, "material", std::string{});
}

void to_json(nlohmann::json& j, const MotionKeyframe& k) {
    j = nlohmann::json{{"frame", k.frame},
                       {"parameter", k.parameter},
                       {"driven_parameter", k.driven_parameter},
                       {"clash", k.clash},
                       {"min_clearance_mm", k.min_clearance_mm}};
}
void from_json(const nlohmann::json& j, MotionKeyframe& k) {
    k.frame = get_or(j, "frame", 0);
    k.parameter = get_or(j, "parameter", 0.0);
    k.driven_parameter = get_or(j, "driven_parameter", 0.0);
    k.clash = get_or(j, "clash", false);
    k.min_clearance_mm = get_or(j, "min_clearance_mm", 0.0);
}

void to_json(nlohmann::json& j, const MotionReport& r) {
    nlohmann::json kf = nlohmann::json::array();
    for (const auto& k : r.keyframes) kf.push_back(k);
    j = nlohmann::json{{"joint", r.joint.str()},
                       {"from", r.from},
                       {"to", r.to},
                       {"steps", r.steps},
                       {"keyframes", kf},
                       {"first_clash_parameter", r.first_clash_parameter},
                       {"message", r.message}};
    if (r.first_clash_frame) j["first_clash_frame"] = *r.first_clash_frame;
}
void from_json(const nlohmann::json& j, MotionReport& r) {
    if (j.contains("joint")) r.joint = id_from_json(j["joint"]);
    r.from = get_or(j, "from", 0.0);
    r.to = get_or(j, "to", 0.0);
    r.steps = get_or(j, "steps", 24);
    r.keyframes.clear();
    if (j.contains("keyframes") && j["keyframes"].is_array()) {
        for (const auto& k : j["keyframes"]) {
            MotionKeyframe mk;
            from_json(k, mk);
            r.keyframes.push_back(mk);
        }
    }
    if (j.contains("first_clash_frame") && !j["first_clash_frame"].is_null())
        r.first_clash_frame = j["first_clash_frame"].get<int>();
    r.first_clash_parameter = get_or(j, "first_clash_parameter", 0.0);
    r.message = get_or(j, "message", std::string{});
}

void to_json(nlohmann::json& j, const DropBody& b) {
    j = nlohmann::json{{"id", b.id.str()},
                       {"vertices_mm", b.vertices_mm},
                       {"mass_g", b.mass_g},
                       {"com", b.com},
                       {"inertia", b.inertia}};
}
void from_json(const nlohmann::json& j, DropBody& b) {
    if (j.contains("id")) b.id = id_from_json(j["id"]);
    if (j.contains("vertices_mm") && j["vertices_mm"].is_array())
        b.vertices_mm = j["vertices_mm"].get<std::vector<double>>();
    b.mass_g = get_or(j, "mass_g", 0.0);
    if (j.contains("com")) from_json(j["com"], b.com);
    if (j.contains("inertia") && j["inertia"].is_array() && j["inertia"].size() == 9) {
        for (int i = 0; i < 9; ++i) b.inertia[static_cast<size_t>(i)] = j["inertia"][i].get<double>();
    }
}

void to_json(nlohmann::json& j, const DropInput& in) {
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : in.bodies) ids.push_back(id.str());
    j = nlohmann::json{{"bodies", ids},
                       {"frame", in.frame},
                       {"height_mm", in.height_mm},
                       {"impulse_scale", in.impulse_scale}};
}
void from_json(const nlohmann::json& j, DropInput& in) {
    in.bodies.clear();
    if (j.contains("bodies") && j["bodies"].is_array()) {
        for (const auto& x : j["bodies"]) in.bodies.push_back(id_from_json(x));
    }
    if (j.contains("frame")) from_json(j["frame"], in.frame);
    in.height_mm = get_or(j, "height_mm", 50.0);
    in.impulse_scale = get_or(j, "impulse_scale", 1.1);
}

void to_json(nlohmann::json& j, const DropPayload& p) {
    nlohmann::json parts = nlohmann::json::array();
    for (const auto& b : p.parts) parts.push_back(b);
    j = nlohmann::json{{"parts", parts},
                       {"height_mm", p.height_mm},
                       {"gravity_physics", p.gravity_physics},
                       {"mm_per_unit", p.mm_per_unit},
                       {"critical_accel_g", p.critical_accel_g},
                       {"note", p.note}};
}
void from_json(const nlohmann::json& j, DropPayload& p) {
    p.parts.clear();
    if (j.contains("parts") && j["parts"].is_array()) {
        for (const auto& x : j["parts"]) {
            DropBody b;
            from_json(x, b);
            p.parts.push_back(b);
        }
    }
    p.height_mm = get_or(j, "height_mm", 50.0);
    p.gravity_physics = get_or(j, "gravity_physics", kJoltGravity);
    p.mm_per_unit = get_or(j, "mm_per_unit", kMmPerPhysicsUnit);
    p.critical_accel_g = get_or(j, "critical_accel_g", 0.0);
    p.note = get_or(j, "note", std::string{});
}

void to_json(nlohmann::json& j, const QuickReport& r) {
    j = nlohmann::json{{"kind", r.kind},
                       {"value", r.value},
                       {"unit", r.unit},
                       {"oracle", r.oracle},
                       {"material", r.material},
                       {"extra", r.extra}};
}
void from_json(const nlohmann::json& j, QuickReport& r) {
    r.kind = get_or(j, "kind", std::string{});
    r.value = get_or(j, "value", 0.0);
    r.unit = get_or(j, "unit", std::string{});
    r.oracle = get_or(j, "oracle", 0.0);
    r.material = get_or(j, "material", std::string{});
    if (j.contains("extra")) r.extra = j["extra"];
}

std::string dump_canonical(const nlohmann::json& j) { return j.dump(); }

}  // namespace sx::sim
