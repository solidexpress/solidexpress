#include "sx_document.hpp"
#include "sx_document_internal.hpp"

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
#include "sx_sketch.hpp"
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

using namespace godot;

namespace sx_godot {
SxDocument::SxDocument() : doc_(std::make_unique<sx::Document>()) {}
bool SxDocument::export_step(const String& path) {
    std::string err;
    bool ok = sx::interop::export_step(*doc_, to_std(path), &err);
    if (!ok) sx::log::error("export_step: " + err);
    return ok;
}
bool SxDocument::export_stl(const String& path, bool binary) {
    std::string err;
    bool ok = sx::interop::export_stl(*doc_, to_std(path), binary, &err);
    if (!ok) sx::log::error("export_stl: " + err);
    return ok;
}
PackedStringArray SxDocument::import_step(const String& path) {
    PackedStringArray out;
    std::string err;
    auto ids = sx::interop::import_step(*doc_, to_std(path), &err);
    if (ids.empty() && !err.empty()) sx::log::error("import_step: " + err);
    for (const auto& id : ids) out.push_back(to_gd(id.str()));
    return out;
}
PackedStringArray SxDocument::import_stl(const String& path) {
    PackedStringArray out;
    std::string err;
    auto ids = sx::interop::import_stl(*doc_, to_std(path), &err);
    if (ids.empty() && !err.empty()) sx::log::error("import_stl: " + err);
    for (const auto& id : ids) out.push_back(to_gd(id.str()));
    return out;
}
bool SxDocument::save(const String& path) {
    std::string err;
    bool ok = sx::save_sxp(*doc_, to_std(path), &err);
    if (!ok) sx::log::error("save failed: " + err);
    return ok;
}
bool SxDocument::load(const String& path) {
    std::string err;
    bool ok = sx::load_sxp(*doc_, to_std(path), &err);
    if (!ok) sx::log::error("load failed: " + err);
    return ok;
}
Dictionary SxDocument::insert_sxp(const String& path, const Vector3& translation) {
    Dictionary out;
    sx::InsertSxpResult result;
    std::string err;
    bool ok = sx::insert_sxp(*doc_, to_std(path),
                             {translation.x, translation.y, translation.z}, &result, &err);
    out["ok"] = ok;
    out["error"] = to_gd(err);
    PackedStringArray bodies;
    PackedStringArray instances;
    for (const auto& id : result.body_ids) bodies.push_back(to_gd(id.str()));
    for (const auto& id : result.instance_ids) instances.push_back(to_gd(id.str()));
    out["body_ids"] = bodies;
    out["instance_ids"] = instances;
    if (!ok) sx::log::error("insert_sxp failed: " + err);
    return out;
}
Dictionary SxDocument::sxp_component_info(const String& path) const {
    Dictionary out;
    auto info = sx::sxp_component_info(to_std(path));
    out["ok"] = info.ok;
    out["error"] = to_gd(info.error);
    PackedStringArray ids;
    PackedStringArray names;
    PackedFloat32Array vols;
    for (size_t i = 0; i < info.body_ids.size(); ++i) {
        ids.push_back(to_gd(info.body_ids[i]));
        names.push_back(to_gd(info.body_names[i]));
        vols.push_back(info.volumes[i]);
    }
    out["body_ids"] = ids;
    out["body_names"] = names;
    out["volumes"] = vols;
    return out;
}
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
    const sx::Joint* j = doc_->joint(jid);
    return j != nullptr && sx::apply_joint(*doc_, *j, j->value);
}
int SxDocument::solve_joints() { return sx::solve_joints(*doc_); }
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
static Dictionary report_to_dict(const sx::PrintReport& r) {
    Dictionary d;
    d["min_wall"] = r.min_wall;
    d["overhang_area"] = r.overhang_area;
    d["height"] = r.height;
    d["bbox_x"] = r.bbox_x;
    d["bbox_y"] = r.bbox_y;
    d["fits_bed"] = r.fits_bed;
    d["wall_ok"] = r.wall_ok;
    d["overhang_ok"] = r.overhang_ok;
    d["digest"] = to_gd(r.digest);
    // Wave 6.3 paint data
    {
        PackedStringArray thin;
        for (const auto& id : r.thin_faces) thin.push_back(to_gd(id.str()));
        d["thin_faces"] = thin;
        Dictionary over_by_face;
        for (const auto& p : r.overhang_face_areas) {
            over_by_face[to_gd(p.first.str())] = p.second;
        }
        d["overhang_face_area"] = over_by_face;
    }
    return d;
}
Dictionary SxDocument::print_analyze(const String& body_id) {
    sx::EntityId id = parse_id(body_id);
    if (id.is_null() && !doc_->body_ids().empty()) id = doc_->body_ids().front();
    return report_to_dict(sx::print_analyze(*doc_, id));
}
Dictionary SxDocument::print_orient(const String& body_id) {
    sx::EntityId id = parse_id(body_id);
    if (id.is_null() && !doc_->body_ids().empty()) id = doc_->body_ids().front();
    return report_to_dict(sx::print_orient(*doc_, id));
}
void SxDocument::set_print_min_wall(double mm) {
    sx::PrintSetup s = doc_->print_setup();
    s.min_wall = mm;
    doc_->set_print_setup(s);
}
void SxDocument::set_print_setup(const Dictionary& setup) {
    sx::PrintSetup s = doc_->print_setup();
    if (setup.has("bed_x")) s.bed_x = double(setup["bed_x"]);
    if (setup.has("bed_y")) s.bed_y = double(setup["bed_y"]);
    if (setup.has("bed_z")) s.bed_z = double(setup["bed_z"]);
    if (setup.has("layer_height")) s.layer_height = double(setup["layer_height"]);
    if (setup.has("min_wall")) s.min_wall = double(setup["min_wall"]);
    if (setup.has("overhang_deg")) s.overhang_deg = double(setup["overhang_deg"]);
    if (setup.has("nozzle_mm")) {
        s.nozzle_mm = double(setup["nozzle_mm"]);
        // Default min wall tracks 3× nozzle unless the caller also set min_wall.
        if (!setup.has("min_wall") && s.nozzle_mm > 0.0) s.min_wall = 3.0 * s.nozzle_mm;
    }
    if (setup.has("material")) s.material = to_std(String(setup["material"]));
    if (setup.has("mesh_linear")) s.mesh_linear = double(setup["mesh_linear"]);
    if (setup.has("mesh_angular")) s.mesh_angular = double(setup["mesh_angular"]);
    doc_->set_print_setup(s);
}
Dictionary SxDocument::print_setup() const {
    const sx::PrintSetup& s = doc_->print_setup();
    Dictionary d;
    d["bed_x"] = s.bed_x;
    d["bed_y"] = s.bed_y;
    d["bed_z"] = s.bed_z;
    d["layer_height"] = s.layer_height;
    d["min_wall"] = s.min_wall;
    d["overhang_deg"] = s.overhang_deg;
    d["nozzle_mm"] = s.nozzle_mm;
    d["material"] = to_gd(s.material);
    d["mesh_linear"] = s.mesh_linear;
    d["mesh_angular"] = s.mesh_angular;
    PackedFloat64Array rot;
    rot.resize(9);
    for (int i = 0; i < 9; ++i) rot[i] = s.rot[static_cast<size_t>(i)];
    d["rot"] = rot;
    return d;
}
Array SxDocument::thread_table() const {
    Array out;
    for (const auto& t : sx::thread_table()) {
        Dictionary d;
        d["designation"] = to_gd(t.designation);
        d["major_diameter_mm"] = t.major_diameter_mm;
        d["pitch_mm"] = t.pitch_mm;
        d["minor_diameter_mm"] = t.minor_diameter_mm();
        d["thread_depth_mm"] = t.thread_depth_mm();
        out.push_back(d);
    }
    return out;
}
Dictionary SxDocument::thread_spec(const String& designation) const {
    Dictionary d;
    auto spec = sx::find_thread(to_std(designation));
    if (!spec) return d;
    d["designation"] = to_gd(spec->designation);
    d["major_diameter_mm"] = spec->major_diameter_mm;
    d["pitch_mm"] = spec->pitch_mm;
    d["minor_diameter_mm"] = spec->minor_diameter_mm();
    d["thread_depth_mm"] = spec->thread_depth_mm();
    return d;
}
bool SxDocument::export_3mf(const String& path) {
    std::string err;
    const bool ok = sx::interop::export_3mf(*doc_, to_std(path), &err);
    last_export_error_ = ok ? std::string() : err;
    return ok;
}
bool SxDocument::export_3mf_for_body(const String& body_id, const String& path) {
    std::string err;
    const bool ok = sx::interop::export_3mf_for_body(*doc_, parse_id(body_id), to_std(path), &err);
    last_export_error_ = ok ? std::string() : err;
    return ok;
}
String SxDocument::last_export_error() const {
    return to_gd(last_export_error_);
}
bool SxDocument::export_gltf(const String& path) {
    std::string err;
    return sx::interop::export_gltf(*doc_, to_std(path), &err);
}
bool SxDocument::export_drawing_svg(const String& path, double scale) {
    return sx::drawings::export_three_view_svg(*doc_, to_std(path), scale);
}
String SxDocument::ensure_drawing_sheet() {
    return to_gd(sx::ensure_drawing_sheet(*doc_).str());
}
String SxDocument::add_drawing_dim(const String& entity_a, const String& entity_b) {
    const sx::EntityId sheet = sx::ensure_drawing_sheet(*doc_);
    sx::EntityId view;
    if (const auto* s = doc_->drawing_sheet(sheet); s && !s->views.empty()) view = s->views.front().id;
    return to_gd(sx::add_drawing_dim(*doc_, sheet, view, parse_id(entity_a),
                                     entity_b.is_empty() ? sx::EntityId{} : parse_id(entity_b))
                     .str());
}
int SxDocument::refresh_drawing_dims() { return sx::refresh_drawing_dims(*doc_); }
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
Dictionary SxDocument::drawing_preview() const {
    Dictionary out;
    if (doc_->drawing_sheets().empty()) {
        const_cast<SxDocument*>(this)->ensure_drawing_sheet();
    }
    if (doc_->drawing_sheets().empty()) return out;
    const auto& sheet = doc_->drawing_sheets().front();
    out["title"] = to_gd(sheet.title);
    out["scale"] = sheet.scale;
    Array views;
    for (const auto& v : sheet.views) {
        Dictionary dv;
        dv["id"] = to_gd(v.id.str());
        dv["name"] = to_gd(v.name);
        dv["kind"] = to_gd(v.kind);
        dv["offset_x"] = v.offset_x;
        dv["offset_y"] = v.offset_y;
        auto proj = sx::project_drawing_view(*doc_, v);
        auto pack = [](const std::vector<sx::drawings::Polyline2>& pls) {
            Array a;
            for (const auto& pl : pls) {
                PackedVector2Array pv;
                for (const auto& p : pl) pv.push_back(Vector2(p[0], p[1]));
                a.push_back(pv);
            }
            return a;
        };
        dv["visible"] = pack(proj.visible);
        dv["hidden"] = pack(proj.hidden);
        dv["hatch"] = pack(sx::section_hatch(*doc_, v));
        views.push_back(dv);
    }
    out["views"] = views;
    Array dims;
    for (const auto& d : sheet.dims) {
        Dictionary dd;
        dd["id"] = to_gd(d.id.str());
        dd["value"] = d.value;
        dd["kind"] = to_gd(d.kind);
        dims.push_back(dd);
    }
    out["dims"] = dims;
    out["bom"] = bom_rows();
    Array welds;
    for (const auto& w : doc_->welds()) {
        Dictionary dw;
        dw["symbol"] = to_gd(w.symbol);
        dw["size"] = w.size;
        welds.push_back(dw);
    }
    out["welds"] = welds;
    return out;
}
bool SxDocument::export_drawing_dxf(const String& path) {
    std::string err;
    return sx::export_drawing_dxf(*doc_, to_std(path), &err);
}
bool SxDocument::export_drawing_pdf(const String& path) {
    if (doc_->drawing_sheets().empty()) sx::ensure_drawing_sheet(*doc_);
    std::vector<sx::drawings::PlacedView> views;
    if (!doc_->drawing_sheets().empty()) {
        for (const auto& v : doc_->drawing_sheets().front().views) {
            sx::drawings::PlacedView pv;
            pv.view = sx::project_drawing_view(*doc_, v);
            pv.label = v.name;
            pv.offset_x = v.offset_x;
            pv.offset_y = v.offset_y;
            views.push_back(pv);
        }
    }
    return sx::write_pdf(views, to_std(path), 1.0, "SOLIDEXPRESS");
}
int SxDocument::pdm_commit(const String& message) {
    sx::pdm_commit(*doc_, to_std(message));
    return static_cast<int>(doc_->pdm_entries().size());
}
Array SxDocument::pdm_log() const {
    Array out;
    for (const auto& e : sx::pdm_log(*doc_)) {
        Dictionary d;
        d["message"] = to_gd(e.message);
        d["revision"] = static_cast<int>(e.revision);
        out.push_back(d);
    }
    return out;
}
void SxDocument::_bind_methods() {
    ClassDB::bind_method(D_METHOD("add_box", "dx", "dy", "dz", "origin"), &SxDocument::add_box);
    ClassDB::bind_method(D_METHOD("add_cylinder", "radius", "height", "origin"), &SxDocument::add_cylinder);
    ClassDB::bind_method(D_METHOD("add_sphere", "radius", "origin"), &SxDocument::add_sphere);
    ClassDB::bind_method(D_METHOD("add_cone", "r1", "r2", "height", "origin"), &SxDocument::add_cone);
    ClassDB::bind_method(D_METHOD("add_torus", "major_r", "minor_r", "origin"), &SxDocument::add_torus);
    ClassDB::bind_method(D_METHOD("extrude_sketch", "sketch", "distance", "symmetric"), &SxDocument::extrude_sketch);
    ClassDB::bind_method(D_METHOD("revolve_sketch", "sketch", "axis_point", "axis_dir", "angle"), &SxDocument::revolve_sketch);
    ClassDB::bind_method(D_METHOD("delete_body", "body_id"), &SxDocument::delete_body);
    ClassDB::bind_method(D_METHOD("translate_body", "body_id", "delta"), &SxDocument::translate_body);
    ClassDB::bind_method(D_METHOD("push_pull", "face_id", "distance"), &SxDocument::push_pull);
    ClassDB::bind_method(D_METHOD("boolean_op", "target_body", "tool_body", "op", "keep_tool"), &SxDocument::boolean_op);
    ClassDB::bind_method(D_METHOD("fillet_edges", "edge_ids", "radius"), &SxDocument::fillet_edges);
    ClassDB::bind_method(D_METHOD("chamfer_edges", "edge_ids", "distance"), &SxDocument::chamfer_edges);
    ClassDB::bind_method(D_METHOD("mirror_body", "body_id", "plane_point", "plane_normal", "keep_original"), &SxDocument::mirror_body);
    ClassDB::bind_method(D_METHOD("linear_pattern", "body_id", "direction", "spacing", "count"), &SxDocument::linear_pattern);
    ClassDB::bind_method(D_METHOD("circular_pattern", "body_id", "axis_point", "axis_dir", "count", "total_angle"), &SxDocument::circular_pattern);
    ClassDB::bind_method(D_METHOD("rotate_body", "body_id", "axis_point", "axis_dir", "angle"), &SxDocument::rotate_body);
    ClassDB::bind_method(D_METHOD("shell_body", "faces_to_remove", "thickness"), &SxDocument::shell_body);
    ClassDB::bind_method(D_METHOD("offset_body", "body_id", "offset"), &SxDocument::offset_body);
    ClassDB::bind_method(D_METHOD("draft_faces", "face_ids", "angle_deg", "pull_dir", "neutral_point",
                                  "neutral_normal"),
                         &SxDocument::draft_faces);
    ClassDB::bind_method(D_METHOD("measure_distance", "a", "b"), &SxDocument::measure_distance);
    ClassDB::bind_method(D_METHOD("closest_point_on", "shape_id", "from"),
                         &SxDocument::closest_point_on);
    ClassDB::bind_method(D_METHOD("face_midpoint", "face_id"), &SxDocument::face_midpoint);
    ClassDB::bind_method(D_METHOD("face_pick_point", "face_id"), &SxDocument::face_pick_point);
    ClassDB::bind_method(D_METHOD("measure_bbox", "id"), &SxDocument::measure_bbox);
    ClassDB::bind_method(D_METHOD("measure_mass", "body_id"), &SxDocument::measure_mass);
    ClassDB::bind_method(D_METHOD("measure_edge_length", "edge_id"), &SxDocument::measure_edge_length);
    ClassDB::bind_method(D_METHOD("measure_face_area", "face_id"), &SxDocument::measure_face_area);
    ClassDB::bind_method(D_METHOD("measure_face_angle", "f1", "f2"), &SxDocument::measure_face_angle);
    ClassDB::bind_method(D_METHOD("export_step", "path"), &SxDocument::export_step);
    ClassDB::bind_method(D_METHOD("export_stl", "path", "binary"), &SxDocument::export_stl);
    ClassDB::bind_method(D_METHOD("import_step", "path"), &SxDocument::import_step);
    ClassDB::bind_method(D_METHOD("import_stl", "path"), &SxDocument::import_stl);
    ClassDB::bind_method(D_METHOD("get_edge_ids", "body_id"), &SxDocument::get_edge_ids);
    ClassDB::bind_method(D_METHOD("undo"), &SxDocument::undo);
    ClassDB::bind_method(D_METHOD("redo"), &SxDocument::redo);
    ClassDB::bind_method(D_METHOD("can_undo"), &SxDocument::can_undo);
    ClassDB::bind_method(D_METHOD("can_redo"), &SxDocument::can_redo);
    ClassDB::bind_method(D_METHOD("undo_labels"), &SxDocument::undo_labels);
    ClassDB::bind_method(D_METHOD("redo_labels"), &SxDocument::redo_labels);
    ClassDB::bind_method(D_METHOD("body_ids"), &SxDocument::body_ids);
    ClassDB::bind_method(D_METHOD("body_name", "body_id"), &SxDocument::body_name);
    ClassDB::bind_method(D_METHOD("rename_body", "body_id", "name"), &SxDocument::rename_body);
    ClassDB::bind_method(D_METHOD("set_body_color", "body_id", "color"), &SxDocument::set_body_color);
    ClassDB::bind_method(D_METHOD("get_body_color", "body_id"), &SxDocument::get_body_color);
    ClassDB::bind_method(D_METHOD("set_body_material", "body_id", "material"),
                         &SxDocument::set_body_material);
    ClassDB::bind_method(D_METHOD("body_material", "body_id"), &SxDocument::body_material);
    ClassDB::bind_method(D_METHOD("material_list"), &SxDocument::material_list);
    ClassDB::bind_method(D_METHOD("save_configuration", "name"), &SxDocument::save_configuration);
    ClassDB::bind_method(D_METHOD("activate_configuration", "name"),
                         &SxDocument::activate_configuration);
    ClassDB::bind_method(D_METHOD("remove_configuration", "name"),
                         &SxDocument::remove_configuration);
    ClassDB::bind_method(D_METHOD("configuration_list"), &SxDocument::configuration_list);
    ClassDB::bind_method(D_METHOD("active_configuration"), &SxDocument::active_configuration);
    ClassDB::bind_method(D_METHOD("body_volume", "body_id"), &SxDocument::body_volume);
    ClassDB::bind_method(D_METHOD("exactness_report", "body_id"), &SxDocument::exactness_report,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("revision"), &SxDocument::revision);
    ClassDB::bind_method(D_METHOD("kind"), &SxDocument::kind);
    ClassDB::bind_method(D_METHOD("set_kind", "kind"), &SxDocument::set_kind);
    ClassDB::bind_method(D_METHOD("get_mesh", "body_id"), &SxDocument::get_mesh);
    ClassDB::bind_method(D_METHOD("section_cap_mesh", "body_id", "point", "normal"),
                         &SxDocument::section_cap_mesh);
    ClassDB::bind_method(D_METHOD("get_face_ids", "body_id"), &SxDocument::get_face_ids);
    ClassDB::bind_method(D_METHOD("edges_of_face", "face_id"), &SxDocument::edges_of_face);
    ClassDB::bind_method(D_METHOD("sketch_region_at", "sketch", "face_id", "u", "v"),
                         &SxDocument::sketch_region_at);
    ClassDB::bind_method(D_METHOD("sketch_region_outlines", "sketch", "face_id"),
                         &SxDocument::sketch_region_outlines);
    ClassDB::bind_method(D_METHOD("get_edge_lines", "body_id"), &SxDocument::get_edge_lines);
    ClassDB::bind_method(D_METHOD("circles_on_plane", "origin", "x_dir", "y_dir"),
                         &SxDocument::circles_on_plane);
    ClassDB::bind_method(D_METHOD("pierce_uvs", "origin", "x_dir", "y_dir"),
                         &SxDocument::pierce_uvs);
    ClassDB::bind_method(D_METHOD("pick", "origin", "direction"), &SxDocument::pick);
    ClassDB::bind_method(D_METHOD("pick_body", "body_id", "origin", "direction"),
                         &SxDocument::pick_body);
    ClassDB::bind_method(D_METHOD("card_markdown", "entity_id"), &SxDocument::card_markdown);
    ClassDB::bind_method(D_METHOD("set_card_alias", "entity_id", "text"), &SxDocument::set_card_alias);
    ClassDB::bind_method(D_METHOD("set_card_notes", "entity_id", "text"), &SxDocument::set_card_notes);
    ClassDB::bind_method(D_METHOD("get_card_alias", "entity_id"), &SxDocument::get_card_alias);
    ClassDB::bind_method(D_METHOD("get_card_notes", "entity_id"), &SxDocument::get_card_notes);
    ClassDB::bind_method(D_METHOD("export_context"), &SxDocument::export_context);
    ClassDB::bind_method(D_METHOD("graph_features"), &SxDocument::graph_features);
    ClassDB::bind_method(D_METHOD("graph_warnings"), &SxDocument::graph_warnings);
    ClassDB::bind_method(D_METHOD("set_kernel_log", "path"), &SxDocument::set_kernel_log);
    ClassDB::bind_method(D_METHOD("graph_add_primitive", "kind", "a", "b", "c", "origin"), &SxDocument::graph_add_primitive);
    ClassDB::bind_method(D_METHOD("graph_add_sketch", "sketch"), &SxDocument::graph_add_sketch);
    ClassDB::bind_method(D_METHOD("graph_get_sketch", "fid"), &SxDocument::graph_get_sketch);
    ClassDB::bind_method(D_METHOD("graph_update_sketch", "fid", "sketch"),
                         &SxDocument::graph_update_sketch);
    ClassDB::bind_method(D_METHOD("sketch_add_external_edge", "sketch_id", "edge_id"),
                         &SxDocument::sketch_add_external_edge);
    ClassDB::bind_method(D_METHOD("graph_add_extrude", "sketch_fid", "distance", "symmetric", "op",
                                  "target_fid", "end", "thin_thickness", "thin_type", "flip_side",
                                  "selected_contours", "to_face", "draft_deg", "draft_inward"),
                         &SxDocument::graph_add_extrude, DEFVAL(String("blind")), DEFVAL(0.0),
                         DEFVAL(String("one_side")), DEFVAL(false), DEFVAL(Array()),
                         DEFVAL(String()), DEFVAL(0.0), DEFVAL(true));
    ClassDB::bind_method(D_METHOD("graph_add_revolve", "sketch_fid", "axis_point", "axis_dir", "angle", "op", "target_fid"), &SxDocument::graph_add_revolve);
    ClassDB::bind_method(D_METHOD("graph_add_sweep", "sketch_fid", "path"), &SxDocument::graph_add_sweep);
    ClassDB::bind_method(D_METHOD("graph_add_sweep_along_path", "sketch_fid", "path_fid",
                                  "guide_fids", "contact"),
                         &SxDocument::graph_add_sweep_along_path, DEFVAL(PackedStringArray()),
                         DEFVAL(false));
    ClassDB::bind_method(D_METHOD("graph_add_path", "sketch_fids", "mode"), &SxDocument::graph_add_path);
    ClassDB::bind_method(D_METHOD("graph_add_loft", "sketch_fids", "ruled", "guide_fids"),
                         &SxDocument::graph_add_loft, DEFVAL(PackedStringArray()));
    ClassDB::bind_method(D_METHOD("graph_add_fillet", "target_fid", "edge_ids", "radius"), &SxDocument::graph_add_fillet);
    ClassDB::bind_method(D_METHOD("graph_add_chamfer", "target_fid", "edge_ids", "distance"), &SxDocument::graph_add_chamfer);
    ClassDB::bind_method(D_METHOD("graph_add_hole", "target_fid", "type", "position", "direction",
                                  "diameter", "depth", "cb_diameter", "cb_depth", "cs_diameter",
                                  "cs_angle_deg"),
                         &SxDocument::graph_add_hole);
    ClassDB::bind_method(D_METHOD("graph_add_import_step", "path", "scale"),
                         &SxDocument::graph_add_import_step);
    ClassDB::bind_method(D_METHOD("graph_add_import_stl", "path", "scale"),
                         &SxDocument::graph_add_import_stl);
    ClassDB::bind_method(D_METHOD("export_3mf_for_body", "body_id", "path"),
                         &SxDocument::export_3mf_for_body);
    ClassDB::bind_method(D_METHOD("graph_add_boolean", "op", "target_fid", "tool_fid"),
                         &SxDocument::graph_add_boolean);
    ClassDB::bind_method(D_METHOD("graph_set_params", "fid", "params_json"), &SxDocument::graph_set_params);
    ClassDB::bind_method(D_METHOD("graph_set_params_no_regen", "fid", "params_json"),
                         &SxDocument::graph_set_params_no_regen);
    ClassDB::bind_method(D_METHOD("graph_set_suppressed", "fid", "suppressed"), &SxDocument::graph_set_suppressed);
    ClassDB::bind_method(D_METHOD("graph_remove", "fid"), &SxDocument::graph_remove);
    ClassDB::bind_method(D_METHOD("graph_move", "fid", "new_index"), &SxDocument::graph_move);
    ClassDB::bind_method(D_METHOD("graph_rename", "fid", "name"), &SxDocument::graph_rename);
    ClassDB::bind_method(D_METHOD("graph_rename_no_undo", "fid", "name"),
                         &SxDocument::graph_rename_no_undo);
    ClassDB::bind_method(D_METHOD("graph_set_rollback", "index"), &SxDocument::graph_set_rollback);
    ClassDB::bind_method(D_METHOD("graph_rollback"), &SxDocument::graph_rollback);
    ClassDB::bind_method(D_METHOD("graph_regenerate"), &SxDocument::graph_regenerate);
    ClassDB::bind_method(D_METHOD("set_variable", "name", "expr"), &SxDocument::set_variable);
    ClassDB::bind_method(D_METHOD("remove_variable", "name"), &SxDocument::remove_variable);
    ClassDB::bind_method(D_METHOD("last_graph_error"), &SxDocument::last_graph_error);
    ClassDB::bind_method(D_METHOD("list_variables"), &SxDocument::list_variables);
    ClassDB::bind_method(D_METHOD("save", "path"), &SxDocument::save);
    ClassDB::bind_method(D_METHOD("load", "path"), &SxDocument::load);
    ClassDB::bind_method(D_METHOD("insert_sxp", "path", "translation"), &SxDocument::insert_sxp);
    ClassDB::bind_method(D_METHOD("sxp_component_info", "path"), &SxDocument::sxp_component_info);
    ClassDB::bind_method(D_METHOD("add_datum_plane", "point", "normal"),
                         &SxDocument::add_datum_plane);
    ClassDB::bind_method(D_METHOD("add_datum_axis", "point", "dir"),
                         &SxDocument::add_datum_axis);
    ClassDB::bind_method(D_METHOD("add_datum_point", "p"), &SxDocument::add_datum_point);
    ClassDB::bind_method(D_METHOD("graph_add_datum_plane", "origin", "normal"),
                         &SxDocument::graph_add_datum_plane);
    ClassDB::bind_method(D_METHOD("graph_add_datum_axis", "point", "direction"),
                         &SxDocument::graph_add_datum_axis);
    ClassDB::bind_method(D_METHOD("graph_add_datum_point", "position"),
                         &SxDocument::graph_add_datum_point);
    ClassDB::bind_method(D_METHOD("datum_list"), &SxDocument::datum_list);
    ClassDB::bind_method(D_METHOD("remove_datum", "id"), &SxDocument::remove_datum);
    ClassDB::bind_method(D_METHOD("rename_datum", "id", "name"), &SxDocument::rename_datum);
    ClassDB::bind_method(D_METHOD("add_instance", "source_body", "translation", "rotation_axis",
                                  "rotation_angle_deg", "name"),
                         &SxDocument::add_instance);
    ClassDB::bind_method(D_METHOD("instance_list"), &SxDocument::instance_list);
    ClassDB::bind_method(D_METHOD("remove_instance", "id"), &SxDocument::remove_instance);
    ClassDB::bind_method(D_METHOD("set_instance_transform", "id", "translation", "rotation_axis",
                                  "rotation_angle_deg"),
                         &SxDocument::set_instance_transform);
    ClassDB::bind_method(D_METHOD("set_instance_fixed", "id", "fixed"),
                         &SxDocument::set_instance_fixed);
    ClassDB::bind_method(D_METHOD("add_mate", "type", "instance_a", "face_a", "instance_b",
                                  "face_b", "offset", "flip", "name"),
                         &SxDocument::add_mate);
    ClassDB::bind_method(D_METHOD("mate_list"), &SxDocument::mate_list);
    ClassDB::bind_method(D_METHOD("remove_mate", "id"), &SxDocument::remove_mate);
    ClassDB::bind_method(D_METHOD("solve_mates"), &SxDocument::solve_mates);
    ClassDB::bind_method(D_METHOD("implicit_connector", "instance", "face"),
                         &SxDocument::implicit_connector);
    ClassDB::bind_method(D_METHOD("connector_list"), &SxDocument::connector_list);
    ClassDB::bind_method(D_METHOD("add_joint", "type", "instance_a", "face_a", "instance_b",
                                  "face_b", "name"),
                         &SxDocument::add_joint);
    ClassDB::bind_method(D_METHOD("joint_list"), &SxDocument::joint_list);
    ClassDB::bind_method(D_METHOD("remove_joint", "id"), &SxDocument::remove_joint);
    ClassDB::bind_method(D_METHOD("set_joint_value", "id", "value"), &SxDocument::set_joint_value);
    ClassDB::bind_method(D_METHOD("solve_joints"), &SxDocument::solve_joints);
    ClassDB::bind_method(D_METHOD("explode_assembly", "factor"), &SxDocument::explode_assembly);
    ClassDB::bind_method(D_METHOD("is_exploded"), &SxDocument::is_exploded);
    ClassDB::bind_method(D_METHOD("pattern_instance", "instance", "count", "total_angle"),
                         &SxDocument::pattern_instance);
    ClassDB::bind_method(D_METHOD("graph_add_extrude_end", "sketch_fid", "distance", "end", "op",
                                  "target_fid"),
                         &SxDocument::graph_add_extrude_end);
    ClassDB::bind_method(D_METHOD("graph_add_fillet_var", "target_fid", "edge_ids", "radius",
                                  "radius2"),
                         &SxDocument::graph_add_fillet_var);
    ClassDB::bind_method(D_METHOD("graph_add_direct_edit", "target_fid", "kind", "face_id",
                                  "distance", "direction"),
                         &SxDocument::graph_add_direct_edit);
    ClassDB::bind_method(D_METHOD("graph_add_holes", "target_fid", "type", "positions", "direction",
                                  "diameter", "depth", "cb_diameter", "cb_depth", "cs_diameter",
                                  "cs_angle_deg"),
                         &SxDocument::graph_add_holes, DEFVAL(0.0), DEFVAL(0.0), DEFVAL(0.0),
                         DEFVAL(90.0));
    ClassDB::bind_method(D_METHOD("graph_add_shell", "target_fid", "face_ids", "thickness"),
                         &SxDocument::graph_add_shell);
    ClassDB::bind_method(D_METHOD("graph_add_draft", "target_fid", "face_ids", "angle_deg",
                                  "pull_dir", "neutral_point", "neutral_normal"),
                         &SxDocument::graph_add_draft);
    ClassDB::bind_method(D_METHOD("graph_add_offset", "target_fid", "offset"),
                         &SxDocument::graph_add_offset);
    ClassDB::bind_method(D_METHOD("graph_add_push_pull", "target_fid", "face_id", "distance"),
                         &SxDocument::graph_add_push_pull);
    ClassDB::bind_method(D_METHOD("graph_add_mirror", "target_fid", "plane_point", "plane_normal",
                                  "source_feature_ids", "exact_plane"),
                         &SxDocument::graph_add_mirror, DEFVAL(PackedStringArray()),
                         DEFVAL(PackedFloat64Array()));
    ClassDB::bind_method(D_METHOD("graph_add_linear_pattern", "target_fid", "direction", "spacing",
                                  "count"),
                         &SxDocument::graph_add_linear_pattern);
    ClassDB::bind_method(D_METHOD("graph_add_circular_pattern", "target_fid", "axis_point",
                                  "axis_dir", "count", "total_angle"),
                         &SxDocument::graph_add_circular_pattern);
    ClassDB::bind_method(D_METHOD("graph_add_thread", "target_fid", "major_radius", "pitch", "turns",
                                  "depth", "profile_angle_deg", "axis_point", "axis_dir"),
                         &SxDocument::graph_add_thread);
    ClassDB::bind_method(D_METHOD("graph_add_helix", "profile_radius", "helix_radius", "pitch",
                                  "turns", "left_handed", "axis_point", "axis_dir"),
                         &SxDocument::graph_add_helix);
    ClassDB::bind_method(D_METHOD("interference_volume", "body_a", "body_b"),
                         &SxDocument::interference_volume);
    ClassDB::bind_method(D_METHOD("import_dxf", "path"), &SxDocument::import_dxf);
    ClassDB::bind_method(D_METHOD("export_3mf", "path"), &SxDocument::export_3mf);
    ClassDB::bind_method(D_METHOD("last_export_error"), &SxDocument::last_export_error);
    ClassDB::bind_method(D_METHOD("export_gltf", "path"), &SxDocument::export_gltf);
    ClassDB::bind_method(D_METHOD("heal_report", "fid"), &SxDocument::heal_report);
    ClassDB::bind_method(
        D_METHOD("graph_add_rib", "target_fid", "sketch_fid", "thickness", "height", "flip"),
        &SxDocument::graph_add_rib, DEFVAL(false));
    ClassDB::bind_method(
        D_METHOD("graph_add_flange", "length", "thickness", "k_factor", "radius", "width"),
        &SxDocument::graph_add_flange, DEFVAL(30.0));
    ClassDB::bind_method(D_METHOD("graph_add_frame", "path", "profile_w", "profile_h"),
                         &SxDocument::graph_add_frame);
    ClassDB::bind_method(D_METHOD("run_query", "query"), &SxDocument::run_query);
    ClassDB::bind_method(D_METHOD("card_digest", "fid"), &SxDocument::card_digest);
    ClassDB::bind_method(D_METHOD("apply_rule", "when", "then"), &SxDocument::apply_rule);
    ClassDB::bind_method(D_METHOD("crank_slider_x", "crank", "rod", "theta"),
                         &SxDocument::crank_slider_x);
    ClassDB::bind_method(D_METHOD("sheet_flat_length", "leg1", "leg2", "thickness", "k_factor",
                                  "radius"),
                         &SxDocument::sheet_flat_length);
    ClassDB::bind_method(D_METHOD("cam_pocket", "x0", "y0", "x1", "y1", "depth", "stepover"),
                         &SxDocument::cam_pocket);
    ClassDB::bind_method(D_METHOD("cam_post_gcode", "points", "feed"), &SxDocument::cam_post_gcode);
    ClassDB::bind_method(D_METHOD("fea_cantilever", "force_n", "length_mm", "e_mpa", "width_mm",
                                  "thickness_mm"),
                         &SxDocument::fea_cantilever);
    ClassDB::bind_method(D_METHOD("catalog_fastener", "designation"),
                         &SxDocument::catalog_fastener);
    ClassDB::bind_method(D_METHOD("export_drawing_svg", "path", "scale"),
                         &SxDocument::export_drawing_svg);
    ClassDB::bind_method(D_METHOD("capture_context", "source_body", "name"),
                         &SxDocument::capture_context);
    ClassDB::bind_method(D_METHOD("is_context_stale", "context_id"), &SxDocument::is_context_stale);
    ClassDB::bind_method(D_METHOD("update_context", "context_id"), &SxDocument::update_context);
    ClassDB::bind_method(D_METHOD("graph_add_in_context", "context_id", "a", "b"),
                         &SxDocument::graph_add_in_context);
    ClassDB::bind_method(D_METHOD("context_list"), &SxDocument::context_list);
    ClassDB::bind_method(D_METHOD("ensure_drawing_sheet"), &SxDocument::ensure_drawing_sheet);
    ClassDB::bind_method(D_METHOD("add_drawing_dim", "entity_a", "entity_b"),
                         &SxDocument::add_drawing_dim, DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("refresh_drawing_dims"), &SxDocument::refresh_drawing_dims);
    ClassDB::bind_method(D_METHOD("bom_rows"), &SxDocument::bom_rows);
    ClassDB::bind_method(D_METHOD("drawing_preview"), &SxDocument::drawing_preview);
    ClassDB::bind_method(D_METHOD("export_drawing_dxf", "path"), &SxDocument::export_drawing_dxf);
    ClassDB::bind_method(D_METHOD("export_drawing_pdf", "path"), &SxDocument::export_drawing_pdf);
    ClassDB::bind_method(D_METHOD("graph_add_convert_sheet", "target_fid"),
                         &SxDocument::graph_add_convert_sheet);
    ClassDB::bind_method(D_METHOD("add_weld", "edge", "symbol", "size"), &SxDocument::add_weld);
    ClassDB::bind_method(D_METHOD("weld_list"), &SxDocument::weld_list);
    ClassDB::bind_method(D_METHOD("diagnose_feature", "fid"), &SxDocument::diagnose_feature);
    ClassDB::bind_method(D_METHOD("auto_dimension"), &SxDocument::auto_dimension);
    ClassDB::bind_method(D_METHOD("propose_chips"), &SxDocument::propose_chips);
    ClassDB::bind_method(D_METHOD("graph_add_user_csink", "target_fid", "pos", "diameter", "depth",
                                  "cs_diameter"),
                         &SxDocument::graph_add_user_csink);
    ClassDB::bind_method(D_METHOD("add_sketch3d", "points"), &SxDocument::add_sketch3d);
    ClassDB::bind_method(D_METHOD("convert_edges", "sketch_fid", "edge_ids"),
                         &SxDocument::convert_edges);
    ClassDB::bind_method(D_METHOD("pdm_commit", "message"), &SxDocument::pdm_commit);
    ClassDB::bind_method(D_METHOD("pdm_log"), &SxDocument::pdm_log);
    ClassDB::bind_method(D_METHOD("print_analyze", "body_id"), &SxDocument::print_analyze,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("print_orient", "body_id"), &SxDocument::print_orient,
                         DEFVAL(String()));
    ClassDB::bind_method(D_METHOD("print_setup"), &SxDocument::print_setup);
    ClassDB::bind_method(D_METHOD("set_print_setup", "setup"), &SxDocument::set_print_setup);
    ClassDB::bind_method(D_METHOD("set_print_min_wall", "mm"), &SxDocument::set_print_min_wall);
    ClassDB::bind_method(D_METHOD("thread_table"), &SxDocument::thread_table);
    ClassDB::bind_method(D_METHOD("thread_spec", "designation"), &SxDocument::thread_spec);
}

}  // namespace sx_godot
