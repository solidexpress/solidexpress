#include "sx/offset_clearance.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRep_Builder.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <map>

#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

namespace sx {
namespace {

gp_Dir outward_normal(const TopoDS_Face& face) {
    BRepAdaptor_Surface surf(face);
    gp_Dir dir(0, 0, 1);
    if (surf.GetType() == GeomAbs_Plane) {
        dir = surf.Plane().Axis().Direction();
        if (face.Orientation() == TopAbs_REVERSED) dir.Reverse();
        return dir;
    }
    const double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
    const double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
    gp_Pnt p;
    gp_Vec du, dv;
    surf.D1(u, v, p, du, dv);
    gp_Vec n = du.Crossed(dv);
    if (n.Magnitude() < 1e-12) return dir;
    dir = gp_Dir(n);
    if (face.Orientation() == TopAbs_REVERSED) dir.Reverse();
    return dir;
}

bool offset_body_faces(Document& doc, const EntityId& body_id, const std::vector<EntityId>& faces,
                       double signed_dist, std::string* err) {
    const Body* b = doc.body(body_id);
    if (!b) {
        if (err) *err = "missing body";
        return false;
    }
    if (std::abs(signed_dist) < 1e-12) return true;
    BRep_Builder builder;
    TopoDS_Compound tools;
    builder.MakeCompound(tools);
    int nprism = 0;
    for (const auto& face : faces) {
        TopoDS_Shape fs = doc.resolve(face);
        if (fs.IsNull() || fs.ShapeType() != TopAbs_FACE) {
            if (err) *err = "unknown face";
            return false;
        }
        const TopoDS_Face face_shape = TopoDS::Face(fs);
        gp_Vec vec(outward_normal(face_shape));
        vec *= signed_dist;
        TopoDS_Shape prism = BRepPrimAPI_MakePrism(face_shape, vec).Shape();
        if (prism.IsNull()) {
            if (err) *err = "offset prism failed";
            return false;
        }
        builder.Add(tools, prism);
        ++nprism;
    }
    if (nprism == 0) return true;
    TopoDS_Shape result;
    if (signed_dist >= 0.0) {
        BRepAlgoAPI_Fuse fuse(b->shape, tools);
        if (!fuse.IsDone()) {
            if (err) *err = "offset fuse failed";
            return false;
        }
        result = fuse.Shape();
    } else {
        BRepAlgoAPI_Cut cut(b->shape, tools);
        if (!cut.IsDone()) {
            if (err) *err = "offset cut failed";
            return false;
        }
        result = cut.Shape();
    }
    if (result.IsNull() || !shape::is_valid(result) || shape::count(result).solids < 1 ||
        shape::volume(result) <= 0.0) {
        if (err) *err = "offset destroyed the solid";
        return false;
    }
    doc.replace_body_shape(body_id, result);
    return true;
}

}  // namespace

OffsetClearanceResult offset_faces_clearance(Document& doc, const OffsetClearanceRequest& req) {
    OffsetClearanceResult out;
    out.fit = req.fit;
    out.unit = PrinterFitProfile::kFitsUnit;

    double dist = 0.0;
    if (req.distance_mm.has_value() && req.fit.empty()) {
        dist = *req.distance_mm;
    } else if (!req.fit.empty()) {
        auto fc = parse_fit_class(req.fit);
        if (!fc) {
            out.code = "fit.unknown";
            out.message = "unknown fit class";
            return out;
        }
        dist = doc.active_fit_profile().fit_mm(*fc);
        out.fit = to_string(*fc);
    } else if (req.distance_mm.has_value()) {
        dist = *req.distance_mm;
    } else {
        out.code = "fit.missing";
        out.message = "fit name or distance_mm required";
        return out;
    }
    out.distance_mm = dist;
    const double signed_dist = req.inward ? -std::abs(dist) : dist;

    std::vector<EntityId> faces = req.faces;
    std::sort(faces.begin(), faces.end(),
              [](const EntityId& a, const EntityId& b) { return a.str() < b.str(); });
    faces.erase(std::unique(faces.begin(), faces.end()), faces.end());
    if (faces.empty()) {
        out.code = "face.missing";
        out.message = "no faces";
        return out;
    }

    std::vector<EntityId> unknown;
    std::map<std::string, std::pair<EntityId, std::vector<EntityId>>> by_body;
    for (const auto& f : faces) {
        auto ref = doc.find_subshape(f);
        if (!ref || ref->kind != EntityKind::Face) {
            unknown.push_back(f);
            continue;
        }
        by_body[ref->body.str()].second.push_back(f);
        by_body[ref->body.str()].first = ref->body;
    }
    if (!unknown.empty()) {
        out.code = "face.unknown";
        out.message = "unknown faces";
        out.ids = unknown;
        return out;
    }

    for (auto& [key, group] : by_body) {
        std::string err;
        if (!offset_body_faces(doc, group.first, group.second, signed_dist, &err)) {
            out.code = (err.find("destroyed") != std::string::npos) ? "offset.destroyed"
                                                                    : "offset.failed";
            out.message = err;
            out.ids = group.second;
            return out;
        }
        out.faces.insert(out.faces.end(), group.second.begin(), group.second.end());
    }
    out.ok = true;
    out.code = "";
    out.message = "";
    out.ids = out.faces;
    return out;
}

nlohmann::json offset_clearance_json(const OffsetClearanceResult& r) {
    nlohmann::json faces = nlohmann::json::array();
    for (const auto& id : r.faces) faces.push_back(id.str());
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.message},
            {"ids", ids},
            {"faces", faces},
            {"distance_mm", r.distance_mm},
            {"fit", r.fit},
            {"unit", r.unit}};
}

}  // namespace sx
