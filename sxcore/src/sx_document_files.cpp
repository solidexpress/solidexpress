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

}  // namespace sx_godot
