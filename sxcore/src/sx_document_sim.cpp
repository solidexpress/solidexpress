#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include <algorithm>
#include <cmath>

#include "sx/print.hpp"
#include "sx/sim_drop.hpp"
#include "sx/sim_motion.hpp"
#include "sx/sim_quick.hpp"
#include "sx/sim_stability.hpp"
#include "sx/tessellate.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>

using namespace godot;

namespace sx_godot {
namespace {

Variant json_to_var(const nlohmann::json& j) {
    if (j.is_null()) return Variant();
    if (j.is_boolean()) return j.get<bool>();
    if (j.is_number_integer()) return static_cast<int64_t>(j.get<int64_t>());
    if (j.is_number_float()) return j.get<double>();
    if (j.is_string()) return to_gd(j.get<std::string>());
    if (j.is_array()) {
        Array a;
        a.resize(static_cast<int>(j.size()));
        int i = 0;
        for (const auto& x : j) a[i++] = json_to_var(x);
        return a;
    }
    if (j.is_object()) {
        Dictionary d;
        for (auto it = j.begin(); it != j.end(); ++it) d[to_gd(it.key())] = json_to_var(it.value());
        return d;
    }
    return Variant();
}

Dictionary json_to_dict(const nlohmann::json& j) {
    Variant v = json_to_var(j);
    return v.get_type() == Variant::DICTIONARY ? Dictionary(v) : Dictionary();
}

}  // namespace

Dictionary SxDocument::sim_stability(const PackedStringArray& bodies, const String& frame,
                                     const PackedFloat64Array& gravity, double contact_tol_mm,
                                     const String& material) const {
    sx::sim::StabilityInput in;
    in.bodies = parse_ids(bodies);
    in.frame = sx::sim::frame_from_string(to_std(frame));
    if (gravity.size() >= 3) {
        in.gravity_dir = {gravity[0], gravity[1], gravity[2]};
    }
    in.contact_tol_mm = contact_tol_mm;
    if (!material.is_empty()) in.material = to_std(material);
    auto r = sx::sim::analyze_stability(*doc_, in);
    return json_to_dict(nlohmann::json(r));
}

Dictionary SxDocument::sim_motion(const String& joint, double from, double to, int steps) const {
    sx::sim::MotionInput in;
    in.joint = parse_id(joint);
    in.from = from;
    in.to = to;
    in.steps = steps;
    auto r = sx::sim::run_motion(*doc_, in);
    return json_to_dict(nlohmann::json(r));
}

Dictionary SxDocument::sim_drop(const PackedStringArray& bodies, const String& frame,
                                double height_mm) const {
    sx::sim::DropInput in;
    in.bodies = parse_ids(bodies);
    in.frame = sx::sim::frame_from_string(to_std(frame));
    in.height_mm = height_mm;
    auto r = sx::sim::drop_payload(*doc_, in);
    return json_to_dict(nlohmann::json(r));
}

Dictionary SxDocument::sim_quick_cantilever(double force_n, double length_mm, double e_mpa,
                                            double width_mm, double thickness_mm) const {
    auto r = sx::sim::cantilever_check(force_n, length_mm, e_mpa, width_mm, thickness_mm, 0.3);
    return json_to_dict(nlohmann::json(r));
}

Dictionary SxDocument::sim_quick_hoop(double pressure_mpa, double radius_mm,
                                      double thickness_mm) const {
    auto r = sx::sim::hoop_check(pressure_mpa, radius_mm, thickness_mm);
    return json_to_dict(nlohmann::json(r));
}

Dictionary SxDocument::sim_quick_beam(double force_n, double length_mm, double e_mpa,
                                      double i_mm4) const {
    auto r = sx::sim::beam_deflection_check(force_n, length_mm, e_mpa, i_mm4);
    return json_to_dict(nlohmann::json(r));
}

PackedVector3Array SxDocument::print_mesh_points(const String& body_id) const {
    PackedVector3Array out;
    const auto& ps = doc_->print_setup();
    auto mesh = sx::tessellate_print(*doc_, parse_id(body_id), std::max(0.05, ps.mesh_linear),
                                     std::max(0.05, ps.mesh_angular));
    out.resize(static_cast<int>(mesh.positions.size() / 3));
    int n = 0;
    for (size_t i = 0; i + 2 < mesh.positions.size(); i += 3) {
        out.set(n++, Vector3(static_cast<float>(mesh.positions[i]),
                             static_cast<float>(mesh.positions[i + 1]),
                             static_cast<float>(mesh.positions[i + 2])));
    }
    return out;
}

}  // namespace sx_godot
