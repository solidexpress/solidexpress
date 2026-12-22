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
#include <vector>

using namespace godot;

namespace sx_godot {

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

}  // namespace sx_godot
