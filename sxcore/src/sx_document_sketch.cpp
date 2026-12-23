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

namespace {
Array outlines_to_array(const std::vector<sx::Sketch::ContourOutline>& regions) {
    Array out;
    for (const auto& region : regions) {
        Dictionary d;
        PackedVector2Array outer;
        outer.resize(static_cast<int>(region.outer.size()));
        for (int i = 0; i < outer.size(); ++i) {
            const auto& p = region.outer[static_cast<size_t>(i)];
            outer[i] = Vector2(p[0], p[1]);
        }
        Array holes;
        for (const auto& hole : region.holes) {
            PackedVector2Array hp;
            hp.resize(static_cast<int>(hole.size()));
            for (int i = 0; i < hp.size(); ++i) {
                const auto& p = hole[static_cast<size_t>(i)];
                hp[i] = Vector2(p[0], p[1]);
            }
            holes.push_back(hp);
        }
        d["outer"] = outer;
        d["holes"] = holes;
        d["area"] = region.area;
        d["min"] = Vector2(region.min[0], region.min[1]);
        d["size"] = Vector2(region.size[0], region.size[1]);
        d["center"] = Vector2(region.center[0], region.center[1]);
        out.push_back(d);
    }
    return out;
}

TopoDS_Shape host_face_of(const sx::Document& doc, const String& face_id) {
    if (face_id.is_empty()) return {};
    TopoDS_Shape host = doc.resolve(parse_id(face_id));
    if (host.IsNull() || host.ShapeType() != TopAbs_FACE) return {};
    return host;
}
}  // namespace
int SxDocument::sketch_region_at(const Ref<SxSketch>& sketch, const String& face_id, double u,
                                 double v) const {
    if (sketch.is_null() || !sketch->sketch()) return -1;
    auto arranged = sx::SketchRegions::arrange(*sketch->sketch(), host_face_of(*doc_, face_id));
    return arranged.containing_uv(*sketch->sketch(), u, v);
}
Array SxDocument::sketch_region_outlines(const Ref<SxSketch>& sketch, const String& face_id) const {
    if (sketch.is_null() || !sketch->sketch()) return Array();
    auto arranged = sx::SketchRegions::arrange(*sketch->sketch(), host_face_of(*doc_, face_id));
    return outlines_to_array(arranged.outlines(*sketch->sketch()));
}
String SxDocument::graph_add_sketch(const Ref<SxSketch>& sketch) {
    if (sketch.is_null()) return {};
    sx::EntityId fid;
    bool ok = apply_graph_edit("add sketch", [&] {
        sx::Feature f;
        f.type = sx::FeatureType::Sketch;
        f.sketch = sketch->sketch();
        fid = doc_->graph().add(std::move(f));
        return true;
    });
    return ok ? to_gd(fid.str()) : String();
}
Ref<SxSketch> SxDocument::graph_get_sketch(const String& fid) const {
    const sx::Feature* f = doc_->graph().feature(parse_id(fid));
    if (f == nullptr || f->type != sx::FeatureType::Sketch || !f->sketch) {
        return {};
    }
    // Deep copy so edits don't mutate the graph until graph_update_sketch.
    auto copy = sx::sketch_from_json(sx::sketch_to_json(*f->sketch));
    Ref<SxSketch> out;
    out.instantiate();
    out->adopt(std::move(copy));
    return out;
}
bool SxDocument::graph_update_sketch(const String& fid, const Ref<SxSketch>& sketch) {
    if (sketch.is_null()) return false;
    return apply_graph_edit("edit sketch", [&] {
        sx::Feature* f = doc_->graph().feature(parse_id(fid));
        if (f == nullptr || f->type != sx::FeatureType::Sketch) return false;
        f->sketch = sketch->sketch();
        return true;
    });
}
String SxDocument::sketch_add_external_edge(const String& sketch_id, const String& edge_id) {
    const sx::EntityId fid = parse_id(sketch_id);
    const sx::EntityId eid = parse_id(edge_id);
    sx::EntityId added;
    const bool ok = apply_graph_edit("convert edge", [&] {
        added = sx::add_external_edge(*doc_, fid, eid);
        return !added.is_null();
    });
    return ok ? to_gd(added.str()) : String();
}
String SxDocument::import_dxf(const String& path) {
    std::string err;
    auto id = sx::import_dxf_sketch(*doc_, to_std(path), &err);
    return id.is_null() ? String() : to_gd(id.str());
}
String SxDocument::add_sketch3d(const PackedVector3Array& points) {
    sx::Sketch3D s;
    for (int i = 0; i < points.size(); ++i) {
        const Vector3 p = points[i];
        s.points.push_back({p.x, p.y, p.z});
    }
    return to_gd(doc_->add_sketch3d(std::move(s)).str());
}
int SxDocument::convert_edges(const String& sketch_fid, const PackedStringArray& edge_ids) {
    std::vector<sx::EntityId> ids;
    for (int i = 0; i < edge_ids.size(); ++i) ids.push_back(parse_id(edge_ids[i]));
    std::string err;
    return sx::convert_edges_to_sketch(*doc_, parse_id(sketch_fid), ids, &err);
}

}  // namespace sx_godot
