#include "sx_document.hpp"
#include "sx_document_internal.hpp"
#include "sx_sketch.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <cctype>
#include "sx/section_cap.hpp"
#include "sx/commands_boolean.hpp"
#include "sx/commands_draft.hpp"
#include "sx/commands_dress.hpp"
#include "sx/commands_graph.hpp"
#include "sx/commands_hollow.hpp"
#include "sx/commands_sketch.hpp"
#include "sx/commands_transform.hpp"
#include <cmath>
#include <limits>
#include <optional>
#include <BRepAdaptor_Surface.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Quaternion.hxx>
#include <gp_Vec.hxx>
#include <type_traits>
#include <variant>
#include "sx/assembly_ops.hpp"
#include "sx/autodim.hpp"
#include "sx/cam.hpp"
#include "sx/catalog.hpp"
#include "sx/diagnose.hpp"
#include "sx/drawing_doc.hpp"
#include "sx/drawings.hpp"
#include "sx/dxf.hpp"
#include "sx/exactness.hpp"
#include "sx/fea.hpp"
#include "sx/aki.hpp"
#include "sx/joints.hpp"
#include "sx/pdf.hpp"
#include "sx/print.hpp"
#include "sx/query.hpp"
#include "sx/rules.hpp"
#include "sx/sheet_metal.hpp"
#include "sx/sketch3d.hpp"
#include "sx/specialized.hpp"
#include "sx/thread_standards.hpp"
#include "sx/user_feature.hpp"
#include "sx/xref.hpp"
#include "sx/materials.hpp"
#include "sx/mates.hpp"
#include "sx/measure.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/sketch_json.hpp"
#include "sx/sketch_regions.hpp"
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

#include "sx/cards.hpp"
#include "sx/context.hpp"
#include "sx/log.hpp"
#include "sx/pick.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sxp.hpp"
#include "sx/tessellate.hpp"

#include <array>
#include <exception>
#include <functional>
#include <string>
#include <vector>

using namespace godot;

namespace sx_godot {

static std::array<double, 4> axis_angle_to_quat(const Vector3& axis, double angle_deg) {
    gp_Vec ax(axis.x, axis.y, axis.z);
    if (ax.SquareMagnitude() < 1e-24) return {0, 0, 0, 1};
    ax.Normalize();
    gp_Quaternion q;
    q.SetVectorAndAngle(ax, angle_deg * M_PI / 180.0);
    return {q.X(), q.Y(), q.Z(), q.W()};
}
static void quat_to_axis_angle(const std::array<double, 4>& quat, Vector3& axis_out,
                               double& angle_deg_out) {
    gp_Quaternion q(quat[0], quat[1], quat[2], quat[3]);
    if (q.Norm() < 1e-12) {
        axis_out = Vector3(0, 0, 1);
        angle_deg_out = 0.0;
        return;
    }
    q.Normalize();
    gp_Vec ax;
    double angle = 0.0;
    q.GetVectorAndAngle(ax, angle);
    if (ax.SquareMagnitude() < 1e-24) {
        axis_out = Vector3(0, 0, 1);
        angle_deg_out = 0.0;
        return;
    }
    axis_out = Vector3(static_cast<float>(ax.X()), static_cast<float>(ax.Y()),
                       static_cast<float>(ax.Z()));
    angle_deg_out = angle * 180.0 / M_PI;
}
String SxDocument::add_instance(const String& source_body, const Vector3& translation,
                                const Vector3& rotation_axis, double rotation_angle_deg,
                                const String& name) {
    auto src = parse_id(source_body);
    if (src.is_null()) return {};
    auto quat = axis_angle_to_quat(rotation_axis, rotation_angle_deg);
    auto id = doc_->add_instance(src, {translation.x, translation.y, translation.z}, quat,
                                 to_std(name));
    return id.is_null() ? String() : to_gd(id.str());
}
Array SxDocument::instance_list() const {
    Array out;
    for (const auto& inst : doc_->instances()) {
        Dictionary d;
        d["id"] = to_gd(inst.id.str());
        d["source_body"] = to_gd(inst.source_body.str());
        d["name"] = to_gd(inst.name);
        d["translation"] =
            Vector3(static_cast<float>(inst.translation[0]),
                    static_cast<float>(inst.translation[1]),
                    static_cast<float>(inst.translation[2]));
        Vector3 axis;
        double angle_deg = 0.0;
        quat_to_axis_angle(inst.rotation_quat, axis, angle_deg);
        d["rotation_axis"] = axis;
        d["rotation_angle_deg"] = angle_deg;
        d["fixed"] = inst.fixed;
        d["source_path"] = to_gd(inst.source_path);
        out.push_back(d);
    }
    return out;
}
bool SxDocument::remove_instance(const String& id) {
    auto eid = parse_id(id);
    if (eid.is_null()) return false;
    return doc_->remove_instance(eid);
}
bool SxDocument::set_instance_transform(const String& id, const Vector3& translation,
                                        const Vector3& rotation_axis,
                                        double rotation_angle_deg) {
    auto eid = parse_id(id);
    if (eid.is_null()) return false;
    auto quat = axis_angle_to_quat(rotation_axis, rotation_angle_deg);
    return doc_->set_instance_transform(eid, {translation.x, translation.y, translation.z},
                                        quat);
}
bool SxDocument::set_instance_fixed(const String& id, bool fixed) {
    auto eid = parse_id(id);
    if (eid.is_null()) return false;
    return doc_->set_instance_fixed(eid, fixed);
}
String SxDocument::add_mate(const String& type, const String& instance_a, const String& face_a,
                            const String& instance_b, const String& face_b, double offset,
                            bool flip, const String& name) {
    sx::Mate m;
    try {
        m.type = sx::mate_type_from_string(to_std(type));
    } catch (const std::exception&) {
        return {};
    }
    m.instance_a = parse_id(instance_a);
    m.face_a = parse_id(face_a);
    m.instance_b = parse_id(instance_b);
    m.face_b = parse_id(face_b);
    m.offset = offset;
    m.flip = flip;
    m.name = to_std(name);
    auto id = doc_->add_mate(std::move(m));
    return id.is_null() ? String() : to_gd(id.str());
}
Array SxDocument::mate_list() const {
    Array out;
    for (const auto& m : doc_->mates()) {
        Dictionary d;
        d["id"] = to_gd(m.id.str());
        d["type"] = to_gd(sx::to_string(m.type));
        d["instance_a"] = m.instance_a.is_null() ? String() : to_gd(m.instance_a.str());
        d["face_a"] = m.face_a.is_null() ? String() : to_gd(m.face_a.str());
        d["instance_b"] = m.instance_b.is_null() ? String() : to_gd(m.instance_b.str());
        d["face_b"] = m.face_b.is_null() ? String() : to_gd(m.face_b.str());
        d["offset"] = m.offset;
        d["flip"] = m.flip;
        d["limit_min"] = m.limit_min;
        d["limit_max"] = m.limit_max;
        d["has_limits"] = m.has_limits;
        d["name"] = to_gd(m.name);
        out.push_back(d);
    }
    return out;
}
bool SxDocument::remove_mate(const String& id) {
    auto mid = parse_id(id);
    return !mid.is_null() && doc_->remove_mate(mid);
}
bool SxDocument::solve_mates() { return sx::solve_mates(*doc_); }
Dictionary SxDocument::implicit_connector(const String& instance, const String& face) const {
    Dictionary out;
    auto c = sx::implicit_connector(*doc_, parse_id(instance), parse_id(face));
    if (!c) return out;
    out["id"] = to_gd(c->id.str());
    out["instance"] = c->instance.is_null() ? String() : to_gd(c->instance.str());
    out["face"] = to_gd(c->face.str());
    out["origin"] = Vector3(c->origin[0], c->origin[1], c->origin[2]);
    out["z_dir"] = Vector3(c->z_dir[0], c->z_dir[1], c->z_dir[2]);
    out["x_dir"] = Vector3(c->x_dir[0], c->x_dir[1], c->x_dir[2]);
    out["name"] = to_gd(c->name);
    return out;
}
String SxDocument::add_joint(const String& type, const String& instance_a, const String& face_a,
                             const String& instance_b, const String& face_b, const String& name) {
    sx::Joint j;
    try {
        j.type = sx::joint_type_from_string(to_std(type));
    } catch (const std::exception&) {
        return {};
    }
    // Joints ride on connectors, so the two picked faces become the frames.
    // B is captured in the source body's own coordinates: apply_joint places
    // that frame onto A absolutely, so driving a value is repeatable.
    auto ca = sx::implicit_connector(*doc_, parse_id(instance_a), parse_id(face_a));
    auto cb = sx::implicit_connector(*doc_, sx::EntityId{}, parse_id(face_b));
    if (!ca || !cb) return {};
    j.a = *ca;
    j.b = *cb;
    j.b.instance = parse_id(instance_b);
    j.name = to_std(name);
    auto id = doc_->add_joint(std::move(j));
    if (id.is_null()) return {};
    const sx::Joint* stored = doc_->joint(id);
    if (stored) sx::apply_joint(*doc_, *stored, stored->value);
    return to_gd(id.str());
}
Array SxDocument::joint_list() const {
    Array out;
    for (const auto& j : doc_->joints()) {
        Dictionary d;
        d["id"] = to_gd(j.id.str());
        d["type"] = to_gd(sx::to_string(j.type));
        d["instance_b"] = j.b.instance.is_null() ? String() : to_gd(j.b.instance.str());
        d["face_a"] = j.a.face.is_null() ? String() : to_gd(j.a.face.str());
        d["face_b"] = j.b.face.is_null() ? String() : to_gd(j.b.face.str());
        d["value"] = j.value;
        d["unit"] = to_gd(sx::joint_unit(j.type));
        d["limit_min"] = j.limit_min;
        d["limit_max"] = j.limit_max;
        d["has_limits"] = j.has_limits;
        d["name"] = to_gd(j.name);
        out.push_back(d);
    }
    return out;
}
bool SxDocument::remove_joint(const String& id) {
    auto jid = parse_id(id);
    return !jid.is_null() && doc_->remove_joint(jid);
}
bool SxDocument::set_joint_value(const String& id, double value) {
    auto jid = parse_id(id);
    if (jid.is_null() || !doc_->set_joint_value(jid, value)) return false;
    sx::apply_couplers(*doc_, jid);
    return sx::solve_aki(*doc_);
}
int SxDocument::solve_joints() { return sx::solve_joints(*doc_); }
bool SxDocument::solve_aki() { return sx::solve_aki(*doc_); }
bool SxDocument::set_joint_limits(const String& id, double min, double max, bool enabled) {
    return doc_->set_joint_limits(parse_id(id), min, max, enabled);
}
bool SxDocument::set_mate_limits(const String& id, double min, double max, bool enabled) {
    return doc_->set_mate_limits(parse_id(id), min, max, enabled);
}
String SxDocument::add_as_built_joint(const String& type, const String& instance_a,
                                      const String& face_a, const String& instance_b,
                                      const String& face_b, const String& name) {
    sx::JointType jt;
    try {
        jt = sx::joint_type_from_string(to_std(type));
    } catch (const std::exception&) {
        return {};
    }
    auto ca = sx::implicit_connector(*doc_, parse_id(instance_a), parse_id(face_a));
    auto cb = sx::implicit_connector(*doc_, sx::EntityId{}, parse_id(face_b));
    if (!ca || !cb) return {};
    cb->instance = parse_id(instance_b);
    auto id = sx::add_as_built_joint(*doc_, jt, *ca, *cb, to_std(name));
    return id.is_null() ? String() : to_gd(id.str());
}
String SxDocument::add_coupler(const String& driver, const String& driven, double ratio,
                              const String& mode, const String& name) {
    sx::Coupler c;
    try {
        c.mode = sx::coupler_mode_from_string(to_std(mode));
    } catch (const std::exception&) {
        return {};
    }
    c.driver = parse_id(driver);
    c.driven = parse_id(driven);
    c.ratio = ratio;
    c.name = to_std(name);
    auto id = doc_->add_coupler(std::move(c));
    if (id.is_null()) return {};
    sx::apply_couplers(*doc_);
    sx::solve_joints(*doc_);
    return to_gd(id.str());
}
bool SxDocument::set_coupler(const String& id, double ratio, const String& mode) {
    auto cid = parse_id(id);
    sx::Coupler* c = doc_->coupler_mut(cid);
    if (!c) return false;
    try {
        c->mode = sx::coupler_mode_from_string(to_std(mode));
    } catch (const std::exception&) {
        return false;
    }
    c->ratio = ratio;
    sx::apply_couplers(*doc_);
    return sx::solve_aki(*doc_);
}
bool SxDocument::remove_coupler(const String& id) {
    return doc_->remove_coupler(parse_id(id));
}
Array SxDocument::coupler_list() const {
    Array out;
    for (const auto& c : doc_->couplers()) {
        Dictionary d;
        d["id"] = to_gd(c.id.str());
        d["driver"] = to_gd(c.driver.str());
        d["driven"] = to_gd(c.driven.str());
        d["ratio"] = c.ratio;
        d["mode"] = to_gd(sx::to_string(c.mode));
        d["name"] = to_gd(c.name);
        out.push_back(d);
    }
    return out;
}
static Dictionary clash_pair_dict(const sx::ClashPair& p) {
    Dictionary d;
    d["a"] = to_gd(p.a.str());
    d["b"] = to_gd(p.b.str());
    d["class"] = to_gd(sx::to_string(p.cls));
    d["distance_mm"] = p.distance_mm;
    d["clash"] = p.clash;
    d["point_a"] = Vector3(p.point_a[0], p.point_a[1], p.point_a[2]);
    d["point_b"] = Vector3(p.point_b[0], p.point_b[1], p.point_b[2]);
    return d;
}
Dictionary SxDocument::aki_interference(double ignore_smaller_than_mm,
                                        double fit_tolerance_mm) const {
    auto r = sx::instance_interference(*doc_, ignore_smaller_than_mm, fit_tolerance_mm);
    Dictionary out;
    Array pairs;
    for (const auto& p : r.pairs) pairs.push_back(clash_pair_dict(p));
    out["pairs"] = pairs;
    out["fit_tolerance_mm"] = r.fit_tolerance_mm;
    out["ignore_smaller_than_mm"] = r.ignore_smaller_than_mm;
    return out;
}
Dictionary SxDocument::aki_clearance(const String& a, const String& b) const {
    auto p = sx::instance_clearance(*doc_, parse_id(a), parse_id(b));
    if (!p) return {};
    return clash_pair_dict(*p);
}
Dictionary SxDocument::aki_sweep(const String& joint, double from, double to) const {
    auto s = sx::sweep_joint(*doc_, parse_id(joint), from, to, 1e-3);
    Dictionary out;
    out["joint"] = to_gd(s.joint.str());
    out["from"] = s.from;
    out["to"] = s.to;
    out["message"] = to_gd(s.message);
    if (s.first_contact) {
        Dictionary ev;
        ev["parameter"] = s.first_contact->parameter;
        ev["driven_parameter"] = s.first_contact->driven_parameter;
        ev["pair"] = clash_pair_dict(s.first_contact->pair);
        out["first_contact"] = ev;
    }
    return out;
}
Dictionary SxDocument::aki_fit_check() const {
    auto r = sx::instance_interference(*doc_, 0.0, 0.5);
    Dictionary out;
    if (r.pairs.empty()) return out;
    const sx::ClashPair* best = &r.pairs[0];
    for (const auto& p : r.pairs) {
        if (p.distance_mm < best->distance_mm) best = &p;
    }
    out["pair"] = clash_pair_dict(*best);
    Vector3 a(best->point_a[0], best->point_a[1], best->point_a[2]);
    Vector3 b(best->point_b[0], best->point_b[1], best->point_b[2]);
    Vector3 mid = (a + b) * 0.5;
    Vector3 n = b - a;
    if (n.length_squared() < 1e-12) n = Vector3(1, 0, 0);
    n.normalize();
    out["point"] = mid;
    out["normal"] = n;
    out["gap_mm"] = best->distance_mm;
    return out;
}
int SxDocument::explode_assembly(double factor) { return sx::explode(*doc_, factor); }
bool SxDocument::is_exploded() const { return sx::is_exploded(*doc_); }
PackedStringArray SxDocument::pattern_instance(const String& instance, int count,
                                               double total_angle) {
    PackedStringArray out;
    std::string err;
    for (const auto& id : sx::pattern_instance(*doc_, parse_id(instance), count, total_angle, &err))
        out.push_back(to_gd(id.str()));
    if (out.is_empty() && !err.empty()) sx::log::warn("pattern_instance: " + err);
    return out;
}
Array SxDocument::connector_list() const {
    Array out;
    for (const auto& c : doc_->connectors()) {
        Dictionary d;
        d["id"] = to_gd(c.id.str());
        d["instance"] = c.instance.is_null() ? String() : to_gd(c.instance.str());
        d["face"] = c.face.is_null() ? String() : to_gd(c.face.str());
        d["origin"] = Vector3(c.origin[0], c.origin[1], c.origin[2]);
        d["z_dir"] = Vector3(c.z_dir[0], c.z_dir[1], c.z_dir[2]);
        d["x_dir"] = Vector3(c.x_dir[0], c.x_dir[1], c.x_dir[2]);
        d["name"] = to_gd(c.name);
        out.push_back(d);
    }
    return out;
}
Array SxDocument::bom_rows() const {
    Array out;
    for (const auto& r : sx::bom_from_instances(*doc_)) {
        Dictionary d;
        d["item"] = r.item;
        d["name"] = to_gd(r.name);
        d["qty"] = r.qty;
        d["source"] = to_gd(r.source);
        out.push_back(d);
    }
    return out;
}

}  // namespace sx_godot
