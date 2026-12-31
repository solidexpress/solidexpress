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
#include <unordered_set>
#include <vector>

using namespace godot;

namespace sx_godot {

String SxDocument::add_primitive(sx::PrimitiveType type, double a, double b, double c,
                                 const Vector3& origin) {
    sx::PrimitiveParams p;
    p.type = type;
    p.a = a;
    p.b = b;
    p.c = c;
    p.placement.origin = {origin.x, origin.y, origin.z};
    auto cmd = std::make_unique<sx::AddPrimitiveCommand>(p);
    sx::AddPrimitiveCommand* raw = cmd.get();
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("add_primitive failed: ") + e.what());
        return {};
    }
    return to_gd(raw->created_body().str());
}
String SxDocument::add_box(double dx, double dy, double dz, const Vector3& origin) {
    return add_primitive(sx::PrimitiveType::Box, dx, dy, dz, origin);
}
String SxDocument::add_cylinder(double radius, double height, const Vector3& origin) {
    return add_primitive(sx::PrimitiveType::Cylinder, radius, height, 0, origin);
}
String SxDocument::add_sphere(double radius, const Vector3& origin) {
    return add_primitive(sx::PrimitiveType::Sphere, radius, 0, 0, origin);
}
String SxDocument::add_cone(double r1, double r2, double height, const Vector3& origin) {
    return add_primitive(sx::PrimitiveType::Cone, r1, r2, height, origin);
}
String SxDocument::add_torus(double major_r, double minor_r, const Vector3& origin) {
    return add_primitive(sx::PrimitiveType::Torus, major_r, minor_r, 0, origin);
}
String SxDocument::extrude_sketch(const Ref<SxSketch>& sketch, double distance,
                                  bool symmetric) {
    if (sketch.is_null()) return {};
    auto cmd = std::make_unique<sx::ExtrudeCommand>(sketch->sketch(), distance, symmetric);
    sx::ExtrudeCommand* raw = cmd.get();
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("extrude failed: ") + e.what());
        return {};
    }
    return to_gd(raw->created_body().str());
}
String SxDocument::revolve_sketch(const Ref<SxSketch>& sketch, const Vector2& axis_point,
                                  const Vector2& axis_dir, double angle) {
    if (sketch.is_null()) return {};
    auto cmd = std::make_unique<sx::RevolveCommand>(
        sketch->sketch(), std::array<double, 2>{axis_point.x, axis_point.y},
        std::array<double, 2>{axis_dir.x, axis_dir.y}, angle);
    sx::RevolveCommand* raw = cmd.get();
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("revolve failed: ") + e.what());
        return {};
    }
    return to_gd(raw->created_body().str());
}
bool SxDocument::delete_body(const String& body_id) {
    auto id = parse_id(body_id);
    if (id.is_null() || !doc_->body(id)) return false;
    try {
        stack_.push(*doc_, std::make_unique<sx::DeleteBodyCommand>(id));
    } catch (const std::exception& e) {
        sx::log::error(std::string("delete_body failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::translate_body(const String& body_id, const Vector3& delta) {
    auto id = parse_id(body_id);
    if (id.is_null() || !doc_->body(id)) return false;
    try {
        stack_.push(*doc_, std::make_unique<sx::TranslateBodyCommand>(
                               id, std::array<double, 3>{delta.x, delta.y, delta.z}));
    } catch (const std::exception& e) {
        sx::log::error(std::string("translate_body failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::push_pull(const String& face_id, double distance) {
    auto id = parse_id(face_id);
    if (id.is_null()) return false;
    try {
        stack_.push(*doc_, std::make_unique<sx::PushPullCommand>(id, distance));
    } catch (const std::exception& e) {
        sx::log::error(std::string("push_pull failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::boolean_op(const String& target_body, const String& tool_body,
                            const String& op, bool keep_tool) {
    auto target = parse_id(target_body);
    auto tool = parse_id(tool_body);
    std::string op_name = to_std(op);
    sx::BooleanOp bop;
    if (op_name == "fuse") bop = sx::BooleanOp::Fuse;
    else if (op_name == "cut") bop = sx::BooleanOp::Cut;
    else if (op_name == "common") bop = sx::BooleanOp::Common;
    else return false;
    try {
        stack_.push(*doc_, std::make_unique<sx::BooleanCommand>(target, tool, bop, keep_tool));
    } catch (const std::exception& e) {
        sx::log::error(std::string("boolean_op failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::fillet_edges(const PackedStringArray& edge_ids, double radius) {
    try {
        stack_.push(*doc_, std::make_unique<sx::FilletCommand>(parse_ids(edge_ids), radius));
    } catch (const std::exception& e) {
        sx::log::error(std::string("fillet failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::chamfer_edges(const PackedStringArray& edge_ids, double distance) {
    try {
        stack_.push(*doc_, std::make_unique<sx::ChamferCommand>(parse_ids(edge_ids), distance));
    } catch (const std::exception& e) {
        sx::log::error(std::string("chamfer failed: ") + e.what());
        return false;
    }
    return true;
}
String SxDocument::mirror_body(const String& body_id, const Vector3& plane_point,
                               const Vector3& plane_normal, bool keep_original) {
    auto cmd = std::make_unique<sx::MirrorBodyCommand>(
        parse_id(body_id), std::array<double, 3>{plane_point.x, plane_point.y, plane_point.z},
        std::array<double, 3>{plane_normal.x, plane_normal.y, plane_normal.z}, keep_original);
    sx::MirrorBodyCommand* raw = cmd.get();
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("mirror_body failed: ") + e.what());
        return {};
    }
    return to_gd(raw->created_body().str());
}
PackedStringArray SxDocument::linear_pattern(const String& body_id, const Vector3& direction,
                                             double spacing, int count) {
    auto cmd = std::make_unique<sx::LinearPatternCommand>(
        parse_id(body_id), std::array<double, 3>{direction.x, direction.y, direction.z},
        spacing, count);
    sx::LinearPatternCommand* raw = cmd.get();
    PackedStringArray out;
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("linear_pattern failed: ") + e.what());
        return out;
    }
    for (const auto& id : raw->created_bodies()) out.push_back(to_gd(id.str()));
    return out;
}
PackedStringArray SxDocument::circular_pattern(const String& body_id, const Vector3& axis_point,
                                               const Vector3& axis_dir, int count,
                                               double total_angle) {
    auto cmd = std::make_unique<sx::CircularPatternCommand>(
        parse_id(body_id), std::array<double, 3>{axis_point.x, axis_point.y, axis_point.z},
        std::array<double, 3>{axis_dir.x, axis_dir.y, axis_dir.z}, count, total_angle);
    sx::CircularPatternCommand* raw = cmd.get();
    PackedStringArray out;
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("circular_pattern failed: ") + e.what());
        return out;
    }
    for (const auto& id : raw->created_bodies()) out.push_back(to_gd(id.str()));
    return out;
}
bool SxDocument::rotate_body(const String& body_id, const Vector3& axis_point,
                             const Vector3& axis_dir, double angle) {
    try {
        stack_.push(*doc_, std::make_unique<sx::RotateBodyCommand>(
                               parse_id(body_id),
                               std::array<double, 3>{axis_point.x, axis_point.y, axis_point.z},
                               std::array<double, 3>{axis_dir.x, axis_dir.y, axis_dir.z}, angle));
    } catch (const std::exception& e) {
        sx::log::error(std::string("rotate_body failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::shell_body(const PackedStringArray& faces_to_remove, double thickness) {
    try {
        stack_.push(*doc_, std::make_unique<sx::ShellCommand>(parse_ids(faces_to_remove),
                                                              thickness));
    } catch (const std::exception& e) {
        sx::log::error(std::string("shell_body failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::offset_body(const String& body_id, double offset) {
    try {
        stack_.push(*doc_, std::make_unique<sx::OffsetBodyCommand>(parse_id(body_id), offset));
    } catch (const std::exception& e) {
        sx::log::error(std::string("offset_body failed: ") + e.what());
        return false;
    }
    return true;
}
bool SxDocument::draft_faces(const PackedStringArray& face_ids, double angle_deg,
                             const Vector3& pull_dir, const Vector3& neutral_point,
                             const Vector3& neutral_normal) {
    auto faces = parse_ids(face_ids);
    if (faces.empty()) return false;
    auto owner = doc_->owning_body(faces.front());
    if (!owner) return false;

    const double angle = angle_deg * M_PI / 180.0;
    const gp_Dir pull(pull_dir.x, pull_dir.y, pull_dir.z);
    const gp_Pln neutral(gp_Pnt(neutral_point.x, neutral_point.y, neutral_point.z),
                         gp_Dir(neutral_normal.x, neutral_normal.y, neutral_normal.z));

    auto cmd = std::make_unique<sx::DraftCommand>(*owner, std::move(faces), angle, pull,
                                                  neutral);
    // Fallible: only adopt into the undo stack when the algorithm succeeds.
    // try_execute mutates the doc; undo restores it so stack_.push can
    // re-execute cleanly (face ids are preserved by topological naming, so a
    // second try_execute without undo would clobber the undo snapshots).
    if (!cmd->try_execute(*doc_)) return false;
    cmd->undo(*doc_);
    try {
        stack_.push(*doc_, std::move(cmd));
    } catch (const std::exception& e) {
        sx::log::error(std::string("draft_faces failed: ") + e.what());
        return false;
    }
    return true;
}
Dictionary SxDocument::measure_distance(const String& a, const String& b) const {
    Dictionary out;
    auto r = sx::measure::min_distance(*doc_, parse_id(a), parse_id(b));
    if (!r) return out;
    out["distance"] = r->distance;
    out["point_a"] = Vector3(r->point_a[0], r->point_a[1], r->point_a[2]);
    out["point_b"] = Vector3(r->point_b[0], r->point_b[1], r->point_b[2]);
    return out;
}
Dictionary SxDocument::closest_point_on(const String& shape_id, const Vector3& from) const {
    Dictionary out;
    auto r = sx::measure::closest_point(*doc_, parse_id(shape_id),
                                        {from.x, from.y, from.z});
    if (!r) return out;
    out["distance"] = r->distance;
    out["point_a"] = Vector3(r->point_a[0], r->point_a[1], r->point_a[2]);
    out["point_b"] = Vector3(r->point_b[0], r->point_b[1], r->point_b[2]);
    return out;
}
Vector3 SxDocument::face_midpoint(const String& face_id) const {
    auto r = sx::measure::face_midpoint(*doc_, parse_id(face_id));
    if (!r) return Vector3();
    return Vector3((*r)[0], (*r)[1], (*r)[2]);
}
Vector3 SxDocument::face_pick_point(const String& face_id) const {
    auto r = sx::measure::face_pick_point(*doc_, parse_id(face_id));
    if (!r) return Vector3();
    return Vector3((*r)[0], (*r)[1], (*r)[2]);
}
Dictionary SxDocument::measure_bbox(const String& id) const {
    Dictionary out;
    auto r = sx::measure::bounding_box(*doc_, parse_id(id));
    if (!r) return out;
    out["min"] = Vector3(r->min[0], r->min[1], r->min[2]);
    out["max"] = Vector3(r->max[0], r->max[1], r->max[2]);
    return out;
}
Dictionary SxDocument::measure_mass(const String& body_id) const {
    Dictionary out;
    auto r = sx::measure::mass_properties(*doc_, parse_id(body_id));
    if (!r) return out;
    out["volume"] = r->volume;
    out["surface_area"] = r->surface_area;
    out["center_of_mass"] =
        Vector3(r->center_of_mass[0], r->center_of_mass[1], r->center_of_mass[2]);
    // Mass in grams from the body's material density (volume is mm^3).
    const sx::Body* b = doc_->body(parse_id(body_id));
    double density = 1.0;
    String mat_name = "Unspecified";
    if (b) {
        if (auto m = sx::materials::find(b->material)) {
            density = m->density_g_cm3;
            mat_name = to_gd(m->name);
        }
    }
    out["material"] = mat_name;
    out["density_g_cm3"] = density;
    out["mass_g"] = r->volume / 1000.0 * density;
    return out;
}
double SxDocument::measure_edge_length(const String& edge_id) const {
    return sx::measure::edge_length(*doc_, parse_id(edge_id));
}
double SxDocument::measure_face_area(const String& face_id) const {
    return sx::measure::face_area(*doc_, parse_id(face_id));
}
double SxDocument::measure_face_angle(const String& f1, const String& f2) const {
    auto r = sx::measure::angle_between_faces(*doc_, parse_id(f1), parse_id(f2));
    return r ? *r : -1.0;
}
bool SxDocument::undo() { return stack_.undo(*doc_); }
bool SxDocument::redo() { return stack_.redo(*doc_); }
bool SxDocument::can_undo() const { return stack_.can_undo(); }
bool SxDocument::can_redo() const { return stack_.can_redo(); }
PackedStringArray SxDocument::undo_labels() const {
    PackedStringArray out;
    for (const auto& s : stack_.labels()) out.push_back(to_gd(s));
    return out;
}
PackedStringArray SxDocument::redo_labels() const {
    PackedStringArray out;
    for (const auto& s : stack_.redo_labels()) out.push_back(to_gd(s));
    return out;
}
PackedStringArray SxDocument::body_ids() const {
    PackedStringArray out;
    for (const auto& id : doc_->body_ids()) out.push_back(to_gd(id.str()));
    return out;
}
String SxDocument::body_name(const String& body_id) const {
    const sx::Body* b = doc_->body(parse_id(body_id));
    return b ? to_gd(b->name) : String();
}
bool SxDocument::rename_body(const String& body_id, const String& name) {
    return doc_->rename_body(parse_id(body_id), to_std(name));
}
bool SxDocument::set_body_color(const String& body_id, const Color& color) {
    sx::Body* b = doc_->body_mut(parse_id(body_id));
    if (!b) return false;
    b->color = {color.r, color.g, color.b};
    doc_->bump_revision();
    return true;
}
Color SxDocument::get_body_color(const String& body_id) const {
    const sx::Body* b = doc_->body(parse_id(body_id));
    if (!b) return Color(0.66f, 0.67f, 0.70f);
    return Color(b->color[0], b->color[1], b->color[2]);
}
bool SxDocument::set_body_material(const String& body_id, const String& material) {
    return doc_->set_body_material(parse_id(body_id), to_std(material));
}
bool SxDocument::set_instance_material(const String& instance_id, const String& material) {
    return doc_->set_instance_material(parse_id(instance_id), to_std(material));
}
String SxDocument::body_material(const String& body_id) const {
    const sx::Body* b = doc_->body(parse_id(body_id));
    return b ? to_gd(b->material) : String();
}
static Dictionary material_to_dict(const sx::materials::Material& m) {
    Dictionary d;
    d["id"] = to_gd(m.id);
    d["name"] = to_gd(m.name);
    d["density_g_cm3"] = m.density_g_cm3;
    d["category"] = to_gd(m.category);
    d["standard"] = to_gd(m.standard);
    d["youngs_modulus_mpa"] = m.youngs_modulus_mpa;
    d["poissons_ratio"] = m.poissons_ratio;
    d["yield_strength_mpa"] = m.yield_strength_mpa;
    d["ultimate_strength_mpa"] = m.ultimate_strength_mpa;
    if (m.sigma_t_xy_mpa) d["sigma_t_xy_mpa"] = *m.sigma_t_xy_mpa;
    d["source"] = to_gd(m.source);
    if (m.hdt_c) d["hdt_c"] = *m.hdt_c;
    if (m.e_xy_mpa) d["E_xy"] = *m.e_xy_mpa;
    if (m.e_z_mpa) d["E_z"] = *m.e_z_mpa;
    if (m.sigma_t_xy_mpa) d["sigma_t"] = *m.sigma_t_xy_mpa;
    if (m.nu) d["nu"] = *m.nu;
    PackedStringArray assumed;
    for (const auto& f : m.assumed_fields) assumed.push_back(to_gd(f));
    d["assumed_fields"] = assumed;
    d["assumed"] = !m.assumed_fields.empty();
    if (!m.print_anisotropy.is_null()) d["print_anisotropy"] = to_gd(m.print_anisotropy.dump());
    if (!m.cnc_cutting.is_null()) d["cnc_cutting"] = to_gd(m.cnc_cutting.dump());
    return d;
}

Array SxDocument::material_list() const {
    Array out;
    for (const auto& m : sx::materials::standard()) out.push_back(material_to_dict(m));
    return out;
}
Dictionary SxDocument::material_card(const String& name_or_id) const {
    auto m = sx::materials::find(to_std(name_or_id));
    if (!m) return {};
    return material_to_dict(*m);
}
bool SxDocument::save_configuration(const String& name) {
    return doc_->save_configuration(to_std(name));
}
bool SxDocument::activate_configuration(const String& name) {
    if (!doc_->activate_configuration(to_std(name))) return false;
    doc_->graph().regenerate(*doc_);
    return true;
}
bool SxDocument::remove_configuration(const String& name) {
    return doc_->remove_configuration(to_std(name));
}
Array SxDocument::configuration_list() const {
    Array out;
    for (const auto& c : doc_->configurations()) {
        Dictionary d;
        d["name"] = to_gd(c.name);
        Dictionary vars;
        for (const auto& [var, expr] : c.variables) vars[to_gd(var)] = to_gd(expr);
        d["variables"] = vars;
        out.push_back(d);
    }
    return out;
}
String SxDocument::active_configuration() const {
    return to_gd(doc_->active_configuration());
}
double SxDocument::body_volume(const String& body_id) const {
    const sx::Body* b = doc_->body(parse_id(body_id));
    return b ? sx::shape::volume(b->shape) : 0.0;
}
String SxDocument::exactness_report(const String& body_id) const {
    if (body_id.is_empty()) return to_gd(sx::exactness::report(*doc_).dump());
    return to_gd(sx::exactness::report_body(*doc_, parse_id(body_id)).dump());
}
uint64_t SxDocument::revision() const { return doc_->revision(); }
String SxDocument::kind() const {
    return doc_->kind() == sx::Document::Kind::Assembly ? "assembly" : "part";
}
void SxDocument::set_kind(const String& kind) {
    doc_->set_kind(to_std(kind) == "assembly" ? sx::Document::Kind::Assembly
                                             : sx::Document::Kind::Part);
}
namespace {

void append_face_mesh(PackedVector3Array& positions, PackedVector3Array& normals,
                      PackedInt32Array& indices, const sx::FaceMesh& fm) {
    const size_t n = fm.positions.size() / 3;
    if (n == 0 || fm.indices.empty()) return;
    const int32_t base = static_cast<int32_t>(positions.size());
    const int64_t old = positions.size();
    positions.resize(old + static_cast<int64_t>(n));
    normals.resize(old + static_cast<int64_t>(n));
    for (size_t i = 0; i < n; ++i) {
        positions[old + static_cast<int64_t>(i)] =
            Vector3(fm.positions[3 * i], fm.positions[3 * i + 1], fm.positions[3 * i + 2]);
        normals[old + static_cast<int64_t>(i)] =
            Vector3(fm.normals[3 * i], fm.normals[3 * i + 1], fm.normals[3 * i + 2]);
    }
    const int64_t i0 = indices.size();
    indices.resize(i0 + static_cast<int64_t>(fm.indices.size()));
    for (size_t i = 0; i < fm.indices.size(); ++i)
        indices[i0 + static_cast<int64_t>(i)] = base + static_cast<int32_t>(fm.indices[i]);
}

Ref<ArrayMesh> mesh_from_faces(const std::vector<sx::FaceMesh>& faces,
                               const std::unordered_set<sx::EntityId>* filter) {
    Ref<ArrayMesh> mesh;
    mesh.instantiate();
    PackedVector3Array positions;
    PackedVector3Array normals;
    PackedInt32Array indices;
    for (const auto& fm : faces) {
        if (filter != nullptr && filter->find(fm.face) == filter->end()) continue;
        append_face_mesh(positions, normals, indices, fm);
    }
    if (positions.is_empty() || indices.is_empty()) return mesh;
    Array arrays;
    arrays.resize(Mesh::ARRAY_MAX);
    arrays[Mesh::ARRAY_VERTEX] = positions;
    arrays[Mesh::ARRAY_NORMAL] = normals;
    arrays[Mesh::ARRAY_INDEX] = indices;
    mesh->add_surface_from_arrays(Mesh::PRIMITIVE_TRIANGLES, arrays);
    return mesh;
}

}  // namespace

const sx::BodyMesh* SxDocument::cached_tessellation(const sx::EntityId& body_id) const {
    if (!doc_ || body_id.is_null() || !doc_->body(body_id)) return nullptr;
    const sx::Body* body = doc_->body(body_id);
    const uint64_t rev = doc_->revision();
    if (tess_cache_rev_ != rev) {
        tess_cache_.clear();
        tess_cache_fp_.clear();
        tess_cache_rev_ = rev;
    }
    std::string fp;
    auto add_kind = [&](sx::EntityKind k) {
        auto kit = body->subshape_ids.find(k);
        if (kit == body->subshape_ids.end()) return;
        for (const auto& id : kit->second) fp.append(id.str());
    };
    add_kind(sx::EntityKind::Face);
    add_kind(sx::EntityKind::Edge);
    auto it = tess_cache_.find(body_id);
    if (it != tess_cache_.end()) {
        auto fp_it = tess_cache_fp_.find(body_id);
        if (fp_it != tess_cache_fp_.end() && fp_it->second == fp) return &it->second;
        tess_cache_.erase(it);
    }
    try {
        tess_cache_[body_id] = sx::tessellate_body(*doc_, body_id);
        tess_cache_fp_[body_id] = std::move(fp);
    } catch (const std::exception& e) {
        sx::log::error(std::string("tessellate failed: ") + e.what());
        return nullptr;
    }
    return &tess_cache_[body_id];
}

Ref<ArrayMesh> SxDocument::get_mesh(const String& body_id) const {
    auto id = parse_id(body_id);
    const sx::BodyMesh* bm = cached_tessellation(id);
    if (!bm) {
        Ref<ArrayMesh> empty;
        empty.instantiate();
        return empty;
    }
    return mesh_from_faces(bm->faces, nullptr);
}

Ref<ArrayMesh> SxDocument::get_faces_mesh(const String& body_id,
                                         const PackedStringArray& face_ids) const {
    Ref<ArrayMesh> empty;
    empty.instantiate();
    if (face_ids.is_empty()) return empty;
    auto id = parse_id(body_id);
    const sx::BodyMesh* bm = cached_tessellation(id);
    if (!bm) return empty;
    std::unordered_set<sx::EntityId> want;
    want.reserve(static_cast<size_t>(face_ids.size()));
    for (int i = 0; i < face_ids.size(); ++i) {
        auto fid = parse_id(face_ids[i]);
        if (!fid.is_null()) want.insert(fid);
    }
    if (want.empty()) return empty;
    return mesh_from_faces(bm->faces, &want);
}
Ref<ArrayMesh> SxDocument::section_cap_mesh(const String& body_id, const Vector3& point,
                                           const Vector3& normal) const {
    Ref<ArrayMesh> mesh;
    mesh.instantiate();
    const sx::Body* b = doc_->body(parse_id(body_id));
    if (!b) return mesh;
    sx::SectionCapMesh cap = sx::section_cap(b->shape, point.x, point.y, point.z, normal.x, normal.y,
                                             normal.z);
    if (cap.empty()) return mesh;

    PackedVector3Array positions;
    PackedInt32Array indices;
    const size_t n = cap.positions.size() / 3;
    positions.resize(static_cast<int64_t>(n));
    for (size_t i = 0; i < n; ++i) {
        positions[static_cast<int64_t>(i)] = Vector3(cap.positions[3 * i], cap.positions[3 * i + 1],
                                                      cap.positions[3 * i + 2]);
    }
    indices.resize(static_cast<int64_t>(cap.indices.size()));
    for (size_t i = 0; i < cap.indices.size(); ++i)
        indices[static_cast<int64_t>(i)] = static_cast<int32_t>(cap.indices[i]);

    Array arrays;
    arrays.resize(Mesh::ARRAY_MAX);
    arrays[Mesh::ARRAY_VERTEX] = positions;
    arrays[Mesh::ARRAY_INDEX] = indices;
    mesh->add_surface_from_arrays(Mesh::PRIMITIVE_TRIANGLES, arrays);
    return mesh;
}
PackedStringArray SxDocument::get_face_ids(const String& body_id) const {
    PackedStringArray out;
    const sx::Body* b = doc_->body(parse_id(body_id));
    if (!b) return out;
    auto it = b->subshape_ids.find(sx::EntityKind::Face);
    if (it == b->subshape_ids.end()) return out;
    for (const auto& fid : it->second)
        out.push_back(to_gd(fid.str()));
    return out;
}
PackedStringArray SxDocument::edges_of_face(const String& face_id) const {
    PackedStringArray out;
    for (const auto& id : sx::edges_of_face(*doc_, parse_id(face_id)))
        out.push_back(to_gd(id.str()));
    return out;
}
PackedStringArray SxDocument::get_edge_ids(const String& body_id) const {
    PackedStringArray out;
    const sx::Body* b = doc_->body(parse_id(body_id));
    if (!b) return out;
    auto it = b->subshape_ids.find(sx::EntityKind::Edge);
    if (it == b->subshape_ids.end()) return out;
    for (const auto& eid : it->second)
        out.push_back(to_gd(eid.str()));
    return out;
}
Dictionary SxDocument::get_edge_lines(const String& body_id) const {
    Dictionary out;
    auto id = parse_id(body_id);
    const sx::BodyMesh* bm = cached_tessellation(id);
    if (!bm) return out;
    for (const auto& el : bm->edges) {
        PackedVector3Array pts;
        const size_t n = el.points.size() / 3;
        pts.resize(static_cast<int64_t>(n));
        for (size_t i = 0; i < n; ++i)
            pts[static_cast<int64_t>(i)] =
                Vector3(el.points[3 * i], el.points[3 * i + 1], el.points[3 * i + 2]);
        out[to_gd(el.edge.str())] = pts;
    }
    return out;
}
namespace {

sx::SketchPlane gd_plane(const Vector3& origin, const Vector3& x_dir, const Vector3& y_dir) {
    sx::SketchPlane pl;
    pl.origin = {origin.x, origin.y, origin.z};
    pl.x_dir = {x_dir.x, x_dir.y, x_dir.z};
    pl.y_dir = {y_dir.x, y_dir.y, y_dir.z};
    return pl;
}

}  // namespace
Array SxDocument::circles_on_plane(const Vector3& origin, const Vector3& x_dir,
                                   const Vector3& y_dir) const {
    Array out;
    if (!doc_) return out;
    for (const auto& c : sx::circles_on_plane(*doc_, gd_plane(origin, x_dir, y_dir))) {
        Dictionary row;
        row["edge"] = to_gd(c.edge.str());
        row["center"] = Vector3(static_cast<float>(c.center[0]), static_cast<float>(c.center[1]),
                                static_cast<float>(c.center[2]));
        row["radius"] = c.radius;
        out.push_back(row);
    }
    return out;
}
PackedVector2Array SxDocument::pierce_uvs(const Vector3& origin, const Vector3& x_dir,
                                          const Vector3& y_dir) const {
    PackedVector2Array out;
    if (!doc_) return out;
    for (const auto& uv : sx::pierce_uvs(*doc_, gd_plane(origin, x_dir, y_dir))) {
        out.push_back(Vector2(static_cast<float>(uv[0]), static_cast<float>(uv[1])));
    }
    return out;
}
static Dictionary pick_hit_dict(const std::optional<sx::PickHit>& hit) {
    Dictionary out;
    if (!hit) return out;
    out["body"] = to_gd(hit->body.str());
    out["face"] = to_gd(hit->face.str());
    out["point"] = Vector3(static_cast<float>(hit->point[0]),
                           static_cast<float>(hit->point[1]),
                           static_cast<float>(hit->point[2]));
    out["distance"] = hit->distance;
    return out;
}
Dictionary SxDocument::pick(const Vector3& origin, const Vector3& direction) const {
    if (!doc_) return {};
    return pick_hit_dict(sx::pick_ray(*doc_, {origin.x, origin.y, origin.z},
                                      {direction.x, direction.y, direction.z}));
}
Dictionary SxDocument::pick_body(const String& body_id, const Vector3& origin,
                                 const Vector3& direction) const {
    if (!doc_) return {};
    auto eid = parse_id(body_id);
    if (eid.is_null()) return {};
    return pick_hit_dict(sx::pick_ray_body(*doc_, eid, {origin.x, origin.y, origin.z},
                                           {direction.x, direction.y, direction.z}));
}
double SxDocument::interference_volume(const String& body_a, const String& body_b) const {
    auto v = sx::measure::interference_volume(*doc_, parse_id(body_a), parse_id(body_b));
    return v ? *v : -1.0;
}

}  // namespace sx_godot
