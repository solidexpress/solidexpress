#include "ops.hpp"
#include "shell_open_half.hpp"
#include "topo_cue.h"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepClass3d_SolidClassifier.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <Geom_Surface.hxx>
#include <GeomAPI_ProjectPointOnSurf.hxx>
#include <GeomLProp_SLProps.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRep_Tool.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <GProp_GProps.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopTools_ListOfShape.hxx>
#include "sx/occt_types.hpp"
#include <BRepOffsetAPI_DraftAngle.hxx>
#include <BRepOffsetAPI_MakeOffset.hxx>
#include <BRepOffsetAPI_MakeOffsetShape.hxx>
#include <BRepOffsetAPI_MakeThickSolid.hxx>
#include <BRepOffset_Mode.hxx>
#include <GeomAbs_JoinType.hxx>
#include <Bnd_Box.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <Poly_Triangulation.hxx>
#include <TopLoc_Location.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shell.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Trsf.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Lin.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <limits>
#include <sstream>
#include <utility>
#include <vector>

#include "sx/shape_utils.hpp"
#include "sx/interop.hpp"
#include "sx/variables.hpp"
#include "sx/measure.hpp"
#include "sx/log.hpp"
#include "face_interior.hpp"

namespace sx::feature_ops {

namespace {

// A blend already sitting on this vertex ate part of the original wall.
// Add its radius back when it is smaller than the remaining edge, so a
// 2.5 mm slot with an R1 floor fillet still reports a 2.5 mm span (the
// straight remnant is 1.5). Profile cylinders larger than the edge, such
// as a slot end, are not blends of that edge.
double blend_radius_at(const TopoDS_Shape& body, const TopoDS_Vertex& vertex, double edge_len) {
    sx::occt::ShapeIndexedDataMapOfList ancestors;
    TopExp::MapShapesAndAncestors(body, TopAbs_VERTEX, TopAbs_FACE, ancestors);
    const int idx = ancestors.FindIndex(vertex);
    if (idx < 1) return 0.0;
    double extra = 0.0;
    const sx::occt::ShapeList& faces = ancestors.FindFromIndex(idx);
    for (const TopoDS_Shape& face_shape : faces) {
        if (face_shape.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(face_shape));
        double r = 0.0;
        if (surf.GetType() == GeomAbs_Cylinder)
            r = surf.Cylinder().Radius();
        else if (surf.GetType() == GeomAbs_Torus)
            r = surf.Torus().MinorRadius();
        else if (surf.GetType() == GeomAbs_Sphere)
            r = surf.Sphere().Radius();
        if (r > 1e-6 && r <= edge_len + 1e-4) extra = std::max(extra, r);
    }
    return extra;
}

double linear_length(const TopoDS_Edge& edge) {
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    return props.Mass();
}

// A corner blend is a circular arc of about a quarter turn. A slot-end
// semicircle (angle ~π) is the floor boundary, not a blend of the wall.
bool corner_blend_arc(const TopoDS_Edge& edge, double& radius) {
    BRepAdaptor_Curve curve(edge);
    const double angle = std::abs(curve.LastParameter() - curve.FirstParameter());
    // Quarter-turn only. A slot-end semicircle (parameter ~π) is the floor
    // boundary, not the wall the radius has to fit in.
    if (!(angle > 0.5 && angle < 2.2)) return false;
    if (curve.GetType() == GeomAbs_Circle) {
        radius = curve.Circle().Radius();
    } else if (curve.GetType() == GeomAbs_Ellipse) {
        // Rectangular-slot corners come back as a quarter ellipse whose minor
        // radius is the fillet that already ate the wall (major is the
        // corner diagonal, √2 r).
        radius = curve.Ellipse().MinorRadius();
    } else {
        return false;
    }
    return radius > 1e-6;
}

gp_Vec tangent_at_vertex(const TopoDS_Edge& edge, const TopoDS_Vertex& vertex) {
    BRepAdaptor_Curve curve(edge);
    const gp_Pnt vp = BRep_Tool::Pnt(vertex);
    double t = curve.FirstParameter();
    gp_Pnt p0;
    curve.D0(t, p0);
    if (p0.Distance(vp) > 1e-4) t = curve.LastParameter();
    gp_Pnt p;
    gp_Vec v;
    curve.D1(t, p, v);
    if (v.Magnitude() < 1e-12) return gp_Vec(0, 0, 0);
    v.Normalize();
    return v;
}

// Radius of a corner-blend arc leaving `vertex`, other than `skip`.
// Used when the straight remnant is shorter than the blend (R1 on both
// ends of a 2.5 mm wall leaves 0.5 mm), so blend_radius_at would drop it.
double corner_radius_at(const TopoDS_Shape& body, const TopoDS_Vertex& vertex,
                        const TopoDS_Edge& skip) {
    sx::occt::ShapeIndexedDataMapOfList ancestors;
    TopExp::MapShapesAndAncestors(body, TopAbs_VERTEX, TopAbs_EDGE, ancestors);
    const int idx = ancestors.FindIndex(vertex);
    if (idx < 1) return 0.0;
    double best = 0.0;
    const sx::occt::ShapeList& edges = ancestors.FindFromIndex(idx);
    for (const TopoDS_Shape& es : edges) {
        if (es.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge edge = TopoDS::Edge(es);
        if (edge.IsSame(skip) || BRep_Tool::Degenerated(edge)) continue;
        double radius = 0.0;
        if (!corner_blend_arc(edge, radius)) continue;
        best = std::max(best, radius);
    }
    return best;
}

double restored_blend_at(const TopoDS_Shape& body, const TopoDS_Vertex& vertex,
                         const TopoDS_Edge& edge, double edge_len);

// After a floor fillet the sharp wall edge is gone. The departure from the
// new floor boundary is the blend's quarter-circle; the original wall is
// that radius plus the straight remnant plus a blend on the far end.
double continuation_past_blend(const TopoDS_Shape& body, const TopoDS_Vertex& far,
                               const TopoDS_Edge& blend_arc, const gp_Vec& wall_dir) {
    if (wall_dir.SquareMagnitude() < 1e-12) return 0.0;
    sx::occt::ShapeIndexedDataMapOfList ancestors;
    TopExp::MapShapesAndAncestors(body, TopAbs_VERTEX, TopAbs_EDGE, ancestors);
    const int idx = ancestors.FindIndex(far);
    if (idx < 1) return 0.0;
    double best_align = 0.7;
    TopoDS_Edge chosen;
    bool found = false;
    const sx::occt::ShapeList& edges = ancestors.FindFromIndex(idx);
    for (const TopoDS_Shape& es : edges) {
        if (es.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge edge = TopoDS::Edge(es);
        if (edge.IsSame(blend_arc) || BRep_Tool::Degenerated(edge)) continue;
        const gp_Vec t = tangent_at_vertex(edge, far);
        if (t.SquareMagnitude() < 1e-12) continue;
        const double align = std::abs(t.Dot(wall_dir));
        if (align > best_align) {
            best_align = align;
            chosen = edge;
            found = true;
        }
    }
    if (!found) return 0.0;
    double radius = 0.0;
    if (corner_blend_arc(chosen, radius)) return radius;
    const double len = linear_length(chosen);
    if (len <= 1e-6) return 0.0;
    TopoDS_Vertex v1, v2;
    TopExp::Vertices(chosen, v1, v2);
    const gp_Pnt farp = BRep_Tool::Pnt(far);
    const TopoDS_Vertex other =
        BRep_Tool::Pnt(v1).Distance(farp) >= BRep_Tool::Pnt(v2).Distance(farp) ? v1 : v2;
    return len + restored_blend_at(body, other, chosen, len);
}

// Radius of a fillet face meeting `edge` at `vertex` when the straight
// remnant is shorter than the blend (R1 on both ends of a 2.5 mm wall
// leaves 0.5 mm). blend_radius_at drops that face because r > edge length,
// and the quarter-circle may not be the departure edge after a rebuild.
// A profile cylinder (slot end, axis along this edge) is not that blend.
double transverse_fillet_radius(const TopoDS_Shape& body, const TopoDS_Vertex& vertex,
                                const TopoDS_Edge& edge, double edge_len) {
    const gp_Vec along = tangent_at_vertex(edge, vertex);
    if (along.SquareMagnitude() < 1e-12) return 0.0;
    sx::occt::ShapeIndexedDataMapOfList ancestors;
    TopExp::MapShapesAndAncestors(body, TopAbs_VERTEX, TopAbs_FACE, ancestors);
    const int idx = ancestors.FindIndex(vertex);
    if (idx < 1) return 0.0;
    double best = 0.0;
    bool found = false;
    const sx::occt::ShapeList& faces = ancestors.FindFromIndex(idx);
    for (const TopoDS_Shape& face_shape : faces) {
        if (face_shape.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(face_shape));
        double r = 0.0;
        gp_Vec axis(0, 0, 0);
        if (surf.GetType() == GeomAbs_Cylinder) {
            r = surf.Cylinder().Radius();
            axis = gp_Vec(surf.Cylinder().Axis().Direction());
        } else if (surf.GetType() == GeomAbs_Torus) {
            r = surf.Torus().MinorRadius();
            axis = gp_Vec(surf.Torus().Axis().Direction());
        } else if (surf.GetType() == GeomAbs_Sphere) {
            r = surf.Sphere().Radius();
        } else {
            continue;
        }
        if (r <= edge_len + 1e-4) continue;
        // Larger than a corner that could have left this remnant (an R5
        // slot end against a 0.5 mm wall). The R1 blend is about twice
        // the remnant; a profile radius is many times larger.
        if (r > edge_len * 4.0 + 1e-6) continue;
        if (axis.SquareMagnitude() > 1e-12 && std::abs(axis.Normalized().Dot(along)) > 0.95)
            continue;
        if (!found || r < best) {
            best = r;
            found = true;
        }
    }
    return found ? best : 0.0;
}

// Put back the blend that already ate this end of `edge`. The straight
// remnant between an R1 floor fillet and an R1 top fillet is 0.5 mm, so
// the radius lives on the fillet face rather than on a longer edge.
double restored_blend_at(const TopoDS_Shape& body, const TopoDS_Vertex& vertex,
                         const TopoDS_Edge& edge, double edge_len) {
    const double blended = blend_radius_at(body, vertex, edge_len);
    const double corner = corner_radius_at(body, vertex, edge);
    double transverse = 0.0;
    if (blended <= 1e-6 && corner <= 1e-6)
        transverse = transverse_fillet_radius(body, vertex, edge, edge_len);
    return std::max(blended, std::max(corner, transverse));
}

// Shortest edge that leaves `fillet_edge` across either adjacent face.
// Half of that span is the largest radius that still fits when the same
// wall is filleted from both ends (slot depth 2.5 → limit 1.25). A floor
// that already carries a fillet still reports the original wall: the
// blend arc counts as its radius, not its arc length.
double min_departure_length(const TopoDS_Shape& body, const TopoDS_Edge& fillet_edge) {
    sx::occt::ShapeIndexedDataMapOfList ancestors;
    TopExp::MapShapesAndAncestors(body, TopAbs_EDGE, TopAbs_FACE, ancestors);
    const int idx = ancestors.FindIndex(fillet_edge);
    if (idx < 1) return std::numeric_limits<double>::infinity();
    sx::occt::ShapeIndexedMap fillet_verts;
    TopExp::MapShapes(fillet_edge, TopAbs_VERTEX, fillet_verts);
    double best = std::numeric_limits<double>::infinity();
    const sx::occt::ShapeList& faces = ancestors.FindFromIndex(idx);
    for (const TopoDS_Shape& face_shape : faces) {
        for (TopExp_Explorer ex(face_shape, TopAbs_EDGE); ex.More(); ex.Next()) {
            const TopoDS_Edge edge = TopoDS::Edge(ex.Current());
            if (edge.IsSame(fillet_edge)) continue;
            sx::occt::ShapeIndexedMap verts;
            TopExp::MapShapes(edge, TopAbs_VERTEX, verts);
            bool shares = false;
            for (int i = 1; i <= verts.Extent(); ++i) {
                if (fillet_verts.Contains(verts(i))) {
                    shares = true;
                    break;
                }
            }
            if (!shares) continue;
            const double len = linear_length(edge);
            if (len <= 1e-6) continue;
            double span = len;
            // A 0.5 mm remnant between an R1 floor fillet and an R1 top fillet
            // is still the original 2.5 mm wall. blend_radius_at ignores a
            // blend larger than that remnant; restored_blend_at reads it off
            // the fillet face. After a thickness rebuild that remnant is the
            // departure, so the slot floor's 150 mm line must not report
            // limit 0.250.
            span += restored_blend_at(body, TopoDS::Vertex(verts(1)), edge, len);
            if (verts.Extent() > 1)
                span += restored_blend_at(body, TopoDS::Vertex(verts(verts.Extent())), edge, len);
            double blend_r = 0.0;
            if (corner_blend_arc(edge, blend_r)) {
                TopoDS_Vertex ev1, ev2;
                TopExp::Vertices(edge, ev1, ev2);
                const bool v1_on = fillet_verts.Contains(ev1);
                const TopoDS_Vertex far_v = v1_on && !fillet_verts.Contains(ev2) ? ev2 : ev1;
                const gp_Vec wall = tangent_at_vertex(edge, far_v);
                const double walked = blend_r + continuation_past_blend(body, far_v, edge, wall);
                // The arc-length sum double-counts a blend that already ate
                // the wall (quarter-circle ~1.57 plus its own radius). The
                // walked span is the original wall. Keep the shorter one
                // only when the walk actually left the blend.
                if (walked > blend_r + 1e-6) span = std::min(span, walked);
            }
            best = std::min(best, span);
        }
    }
    return best;
}

std::string edge_phrase(const TopoDS_Edge& edge) {
    BRepAdaptor_Curve curve(edge);
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    const char* kind = "curve";
    if (curve.GetType() == GeomAbs_Line) {
        kind = std::abs(curve.Line().Direction().Z()) >= 0.95 ? "vertical" : "line";
    } else if (curve.GetType() == GeomAbs_Circle) {
        kind = "arc";
    } else if (curve.GetType() == GeomAbs_Ellipse) {
        kind = "ellipse";
    } else if (curve.GetType() == GeomAbs_BSplineCurve || curve.GetType() == GeomAbs_BezierCurve) {
        kind = "spline";
    }
    gp_Pnt mid;
    curve.D0(0.5 * (curve.FirstParameter() + curve.LastParameter()), mid);
    return format_fixed(props.Mass(), 3) + " mm " + kind + " at (" + format_fixed(mid.X(), 3) +
           ", " + format_fixed(mid.Y(), 3) + ", " + format_fixed(mid.Z(), 3) + ")";
}

void note_faulty_contour(BRepFilletAPI_MakeFillet& mk, std::string* fault) {
    if (!fault) return;
    fault->clear();
    if (mk.NbFaultyContours() < 1) return;
    const int ic = mk.FaultyContour(1);
    if (ic < 1 || ic > mk.NbContours() || mk.NbEdges(ic) < 1) return;
    const TopoDS_Edge fe = mk.Edge(ic, 1);
    if (!fe.IsNull()) *fault = edge_phrase(fe);
}

// Cue-only resolve (no stable id). Absolute then relative live in resolve().
bool match_edge_cue(const Body& body, const nlohmann::json& cue, TopoDS_Shape& out) {
    if (!cue.is_object()) return false;
    ShapeIndex index;
    index.shape = body.shape;
    index.kind = EntityKind::Edge;
    index.body = &body;
    const Resolution found = resolve(cue_from_json(cue), index);
    if (!found.found) return false;
    out = found.shape;
    return true;
}

bool same_smooth_curve(const TopoDS_Edge& a, const TopoDS_Edge& b) {
    if (a.IsSame(b)) return true;
    BRepAdaptor_Curve ca(a);
    BRepAdaptor_Curve cb(b);
    if (ca.GetType() != cb.GetType()) return false;
    if (ca.GetType() == GeomAbs_Line) {
        const gp_Lin la = ca.Line();
        const gp_Lin lb = cb.Line();
        if (!la.Direction().IsParallel(lb.Direction(), 1e-4)) return false;
        return la.Distance(lb.Location()) < 1e-4;
    }
    if (ca.GetType() == GeomAbs_Circle) {
        const gp_Circ cia = ca.Circle();
        const gp_Circ cib = cb.Circle();
        if (std::abs(cia.Radius() - cib.Radius()) > 1e-4) return false;
        if (cia.Location().Distance(cib.Location()) > 1e-4) return false;
        return cia.Axis().Direction().IsParallel(cib.Axis().Direction(), 1e-4);
    }
    return false;
}

// Forward/reverse of a seam, or two halves of one circle, are one curve.
std::vector<TopoDS_Edge> drop_seam_duplicates(const std::vector<TopoDS_Edge>& edges) {
    std::vector<TopoDS_Edge> out;
    for (const auto& edge : edges) {
        if (BRep_Tool::Degenerated(edge)) continue;
        bool dup = false;
        for (const auto& kept : out) {
            if (same_smooth_curve(edge, kept)) {
                dup = true;
                break;
            }
        }
        if (!dup) out.push_back(edge);
    }
    return out;
}

std::vector<TopoDS_Edge> map_edges_onto(const TopoDS_Shape& shape,
                                        const std::vector<TopoDS_Edge>& picked) {
    sx::occt::ShapeIndexedMap edges;
    TopExp::MapShapes(shape, TopAbs_EDGE, edges);
    std::vector<TopoDS_Edge> chosen;
    std::vector<int> seen;
    for (const auto& src : picked) {
        BRepAdaptor_Curve curve(src);
        gp_Pnt mid;
        curve.D0(0.5 * (curve.FirstParameter() + curve.LastParameter()), mid);
        for (int i = 1; i <= edges.Extent(); ++i) {
            if (std::find(seen.begin(), seen.end(), i) != seen.end()) continue;
            const TopoDS_Edge edge = TopoDS::Edge(edges(i));
            if (BRep_Tool::Degenerated(edge)) continue;
            BRepExtrema_DistShapeShape dist(BRepBuilderAPI_MakeVertex(mid), edge);
            dist.Perform();
            if (!dist.IsDone() || dist.Value() > 0.05) continue;
            seen.push_back(i);
            chosen.push_back(edge);
            break;
        }
    }
    return drop_seam_duplicates(chosen);
}

// Add() already grows a G1 contour. A second Add of a tangent (or seam-split)
// partner duplicates that contour and MakeFillet fails even when the radius
// fits. Skip edges already claimed; drop IsSame / same-curve duplicates first.
bool build_fillet(const TopoDS_Shape& shape, const std::vector<TopoDS_Edge>& picked, double v,
                  double r2, TopoDS_Shape& out, std::string* fault) {
    const std::vector<TopoDS_Edge> edges = drop_seam_duplicates(picked);
    if (edges.empty()) return false;
    try {
        BRepFilletAPI_MakeFillet mk(shape);
        for (const auto& edge : edges) {
            if (mk.Contour(edge) != 0) continue;
            if (std::abs(r2 - v) > 1e-12)
                mk.Add(v, r2, edge);
            else
                mk.Add(v, edge);
        }
        mk.Build();
        if (!mk.IsDone()) {
            note_faulty_contour(mk, fault);
            return false;
        }
        const TopoDS_Shape result = mk.Shape();
        if (result.IsNull() || !shape::is_valid(result)) return false;
        out = result;
        return true;
    } catch (const Standard_Failure&) {
        return false;
    }
}

// A circle seam splits one smooth boundary into two edges. MakeFillet then
// rejects the whole face even though each piece is under the radius limit.
// Merge those same-domain edges and fillet one Add per unique curve.
gp_Vec face_xy_normal(const TopoDS_Face& face, const gp_Pnt& at) {
    Handle(Geom_Surface) surf = BRep_Tool::Surface(face);
    if (surf.IsNull()) return {};
    GeomAPI_ProjectPointOnSurf proj(at, surf);
    if (!proj.IsDone() || proj.NbPoints() < 1) return {};
    double u = 0.0, vv = 0.0;
    proj.LowerDistanceParameters(u, vv);
    GeomLProp_SLProps props(surf, u, vv, 1, 1e-6);
    if (!props.IsNormalDefined()) return {};
    gp_Dir n = props.Normal();
    if (face.Orientation() == TopAbs_REVERSED) n.Reverse();
    gp_Vec xy(n.X(), n.Y(), 0.0);
    if (xy.SquareMagnitude() < 1e-12) return {};
    xy.Normalize();
    return xy;
}

// Intersection of two XY offset lines (X − q_i) · n_i = r.
bool offset_meet(const gp_Pnt& q1, const gp_Vec& n1, const gp_Pnt& q2, const gp_Vec& n2, double r,
                 double z, gp_Pnt& c) {
    const double det = n1.X() * n2.Y() - n1.Y() * n2.X();
    if (std::abs(det) < 1e-10) return false;
    const double b1 = r + q1.X() * n1.X() + q1.Y() * n1.Y();
    const double b2 = r + q2.X() * n2.X() + q2.Y() * n2.Y();
    c = gp_Pnt((b1 * n2.Y() - b2 * n1.Y()) / det, (n1.X() * b2 - n2.X() * b1) / det, z);
    return true;
}

TopoDS_Shape wedge_prism(const gp_Pnt& p, const gp_Pnt& t1, const gp_Pnt& mid, const gp_Pnt& t2,
                         double z0, double z1) {
    GC_MakeArcOfCircle mkarc(t1, mid, t2);
    if (!mkarc.IsDone()) return {};
    BRepBuilderAPI_MakeWire wire;
    wire.Add(BRepBuilderAPI_MakeEdge(p, t1).Edge());
    wire.Add(BRepBuilderAPI_MakeEdge(mkarc.Value()).Edge());
    wire.Add(BRepBuilderAPI_MakeEdge(t2, p).Edge());
    if (!wire.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(wire.Wire(), true);
    if (!face.IsDone()) return {};
    gp_Trsf down;
    down.SetTranslation(gp_Vec(0, 0, z0 - p.Z()));
    TopoDS_Shape profile = BRepBuilderAPI_Transform(face.Face(), down, true).Shape();
    return BRepPrimAPI_MakePrism(profile, gp_Vec(0, 0, z1 - z0)).Shape();
}

// UnifySameDomain / Common can hand back a self-intersecting shell. Keep the
// last valid body so a neck R20 is not reported as a bare "result invalid".
TopoDS_Shape keep_valid(const TopoDS_Shape& candidate, const TopoDS_Shape& fallback) {
    if (candidate.IsNull()) return fallback;
    if (shape::is_valid(candidate)) return candidate;
    std::string report;
    TopoDS_Shape healed = interop::heal_shape(candidate, &report);
    if (!healed.IsNull() && shape::is_valid(healed)) return healed;
    return fallback;
}

// Neck R30/R20 on a 6 mm handle: MakeFillet first (Convert needs circular
// arcs), then void-wedge fuse, always clipped to the start AABB.
struct NeckFillet {
    // Walk 7 A24: tessellated 6 mm crotch at (22.944, 10) can be 0.3–2.5 mm
    // off-vertical after the 17° ellipse trim. 0.2/1.0 refused is_neck,
    // mixed with the other crotch, and R30 died as limit 26 without a wedge
    // (confirm-r24: volume unchanged 41698, Timeline no fillet, R30 still
    // armed — [7-A26-neck] f001). confirm-r32: walk `_z_edge_near` dir.z≥0.9
    // picked a 6 mm-ish fragment with XY drift >3 mm; film `z_edges_near`
    // requires XY ≤0.6 and R30 landed. 5 mm still "nearly vertical" on 6 mm Z.
    // Handle-thick only: 2 mm C-above-handle stubs and 10 mm head generators
    // are not the 6 mm neck (confirm-r32 rematch seeds those stubs).
    static constexpr double XY_ALIGN_MM = 5.0;
    static constexpr double MIN_Z_LEN = 0.2;
    static constexpr double HANDLE_Z_LEN = 6.0;
    static constexpr double HANDLE_Z_TOL = 1.5;
    static constexpr double RADIUS_VS_THICK = 2.0;
    static constexpr double AABB_XZ_SLACK = 1.0;
    static constexpr double MIN_VOLUME = 0.5;
    static constexpr double VOID_ANGLE_MIN_RAD = 100.0 * M_PI / 180.0;
    static constexpr double UNIFY_LIN = 1e-6;
    static constexpr double UNIFY_ANG = 1e-4;
    // Walk 7 A26: R30 on the 17° ellipse crotch leaves a 4 µm T-junction.
    // Zero/silent fuzz IsDone with a mesh-open solid (2 edges). The first
    // warned relative step (1e-4 × size) covers 4 µm; it is a warning.
    static bool shells_closed(const TopoDS_Shape& s) {
        if (s.IsNull()) return false;
        int n = 0;
        for (TopExp_Explorer ex(s, TopAbs_SHELL); ex.More(); ex.Next()) {
            ++n;
            if (!BRep_Tool::IsClosed(TopoDS::Shell(ex.Current()))) return false;
        }
        return n >= 1;
    }

    static TopoDS_Shape aabb_of(const TopoDS_Shape& body, bool slack_y) {
        Bnd_Box box;
        BRepBndLib::Add(body, box);
        box.SetGap(0.0);
        double xmin = 0, ymin = 0, zmin = 0, xmax = 0, ymax = 0, zmax = 0;
        box.Get(xmin, ymin, zmin, xmax, ymax, zmax);
        if (xmax - xmin < 1e-6 || ymax - ymin < 1e-6 || zmax - zmin < 1e-6) return {};
        xmin -= AABB_XZ_SLACK;
        xmax += AABB_XZ_SLACK;
        zmin -= AABB_XZ_SLACK;
        zmax += AABB_XZ_SLACK;
        if (slack_y) {
            ymin -= AABB_XZ_SLACK;
            ymax += AABB_XZ_SLACK;
        }
        return BRepPrimAPI_MakeBox(gp_Pnt(xmin, ymin, zmin), gp_Pnt(xmax, ymax, zmax)).Shape();
    }

    static TopoDS_Shape common_with(const TopoDS_Shape& shape, const TopoDS_Shape& box) {
        if (shape.IsNull() || box.IsNull()) return {};
        BRepAlgoAPI_Common common(shape, box);
        common.Build();
        if (!common.IsDone()) return {};
        TopoDS_Shape clipped = common.Shape();
        if (clipped.IsNull() || shape::volume(clipped) < MIN_VOLUME) return {};
        return clipped;
    }

    static TopoDS_Shape clip_add(const TopoDS_Shape& body, const TopoDS_Shape& add) {
        // Empty (not the unclipped add) if Common fails — fusing the raw wedge
        // grows Y past the ellipse and blows the pass-bar box.
        return common_with(add, aabb_of(body, false));
    }

    static bool is_neck(const TopoDS_Edge& edge, double radius, gp_Pnt& a, gp_Pnt& b, double& z0,
                        double& z1) {
        if (radius <= 1e-6) return false;
        BRepAdaptor_Curve curve(edge);
        a = curve.Value(curve.FirstParameter());
        b = curve.Value(curve.LastParameter());
        if (std::abs(a.X() - b.X()) > XY_ALIGN_MM || std::abs(a.Y() - b.Y()) > XY_ALIGN_MM)
            return false;
        z0 = std::min(a.Z(), b.Z());
        z1 = std::max(a.Z(), b.Z());
        const double zlen = z1 - z0;
        if (zlen < MIN_Z_LEN) return false;
        if (std::abs(zlen - HANDLE_Z_LEN) > HANDLE_Z_TOL) return false;
        return radius > RADIUS_VS_THICK * zlen + 1e-6;
    }

    static bool any(const std::vector<TopoDS_Edge>& edges, double radius) {
        gp_Pnt a, b;
        double z0 = 0, z1 = 0;
        for (const auto& edge : edges) {
            if (is_neck(edge, radius, a, b, z0, z1)) return true;
        }
        return false;
    }

    // Planar-vertical walls are one wedge path. Neck edges (R30 on 6 mm)
    // may have an elliptical extrusion as the other wall and still fuse.
    static bool walls_planar_vertical(const TopoDS_Shape& shape, const TopoDS_Edge& edge) {
        BRepAdaptor_Curve curve(edge);
        gp_Pnt a = curve.Value(curve.FirstParameter());
        gp_Pnt b = curve.Value(curve.LastParameter());
        gp_Vec along(a, b);
        if (along.SquareMagnitude() < 1e-12) return false;
        along.Normalize();
        sx::occt::ShapeIndexedDataMapOfList ancestors;
        TopExp::MapShapesAndAncestors(shape, TopAbs_EDGE, TopAbs_FACE, ancestors);
        const int idx = ancestors.FindIndex(edge);
        if (idx < 1) return false;
        int planar = 0;
        for (const TopoDS_Shape& fs : ancestors.FindFromIndex(idx)) {
            if (fs.ShapeType() != TopAbs_FACE) continue;
            BRepAdaptor_Surface surf(TopoDS::Face(fs));
            if (surf.GetType() != GeomAbs_Plane) return false;
            gp_Dir n = surf.Plane().Axis().Direction();
            if (std::abs(n.Dot(gp_Dir(along))) > 0.05) return false;
            ++planar;
        }
        return planar >= 2;
    }

    static bool any_planar_vertical(const TopoDS_Shape& shape,
                                    const std::vector<TopoDS_Edge>& edges) {
        for (const auto& e : edges) {
            if (walls_planar_vertical(shape, e)) return true;
        }
        return false;
    }

    static bool fuse_wedge(const TopoDS_Shape& shape, const TopoDS_Edge& edge, double radius,
                           TopoDS_Shape& out, std::string* fuzz_warn = nullptr) {
        gp_Pnt a, b;
        double z0 = 0, z1 = 0;
        if (!is_neck(edge, radius, a, b, z0, z1)) return false;
        const gp_Pnt p((a.X() + b.X()) * 0.5, (a.Y() + b.Y()) * 0.5, (z0 + z1) * 0.5);

        sx::occt::ShapeIndexedDataMapOfList ancestors;
        TopExp::MapShapesAndAncestors(shape, TopAbs_EDGE, TopAbs_FACE, ancestors);
        const int idx = ancestors.FindIndex(edge);
        if (idx < 1) return false;
        const sx::occt::ShapeList& faces = ancestors.FindFromIndex(idx);
        std::vector<gp_Vec> normals;
        for (const TopoDS_Shape& fs : faces) {
            if (fs.ShapeType() != TopAbs_FACE) continue;
            gp_Vec n = face_xy_normal(TopoDS::Face(fs), p);
            if (n.SquareMagnitude() <= 0.5) continue;
            gp_Pnt probe(p.X() + n.X() * 0.3, p.Y() + n.Y() * 0.3, p.Z());
            BRepClass3d_SolidClassifier cl(shape, probe, 1e-4);
            if (cl.State() != TopAbs_OUT) n.Reverse();
            normals.push_back(n);
        }
        if (normals.size() < 2) return false;
        gp_Vec n1 = normals[0];
        gp_Vec n2 = normals[1];
        if (n1.Crossed(n2).SquareMagnitude() < 1e-8) return false;
        if (n1.X() * n2.Y() - n1.Y() * n2.X() < 0.0) std::swap(n1, n2);

        gp_Pnt c;
        if (!offset_meet(p, n1, p, n2, radius, p.Z(), c)) return false;
        gp_Vec bis = n1 + n2;
        if (bis.SquareMagnitude() < 1e-12) return false;
        bis.Normalize();
        const gp_Pnt t1(c.X() - n1.X() * radius, c.Y() - n1.Y() * radius, p.Z());
        const gp_Pnt t2(c.X() - n2.X() * radius, c.Y() - n2.Y() * radius, p.Z());
        const gp_Pnt mid(c.X() - bis.X() * radius, c.Y() - bis.Y() * radius, p.Z());
        BRepClass3d_SolidClassifier cl(shape, mid, 1e-4);
        if (cl.State() != TopAbs_OUT) return false;
        // Neck voids are 112° / 127°. A 90° box or slot corner must still refuse
        // (R50 applied, R1.5 slot floor).
        gp_Vec u1(t1.X() - p.X(), t1.Y() - p.Y(), 0.0);
        gp_Vec u2(t2.X() - p.X(), t2.Y() - p.Y(), 0.0);
        if (u1.SquareMagnitude() < 1e-12 || u2.SquareMagnitude() < 1e-12) return false;
        if (u1.Angle(u2) < VOID_ANGLE_MIN_RAD) return false;

        TopoDS_Shape add = wedge_prism(p, t1, mid, t2, z0, z1);
        if (add.IsNull()) return false;
        if (shape::volume(add) < 0.0) add.Reverse();
        add = clip_add(shape, add);
        if (add.IsNull() || shape::volume(add) < MIN_VOLUME) return false;
        const double size = std::max(shape_bbox_diag(shape), shape_bbox_diag(add));
        const double silent = bounded_fuzzy(size);
        const double v0 = std::abs(shape::volume(shape));
        TopoDS_Shape fused;
        double used = 0.0;
        bool done = false;
        // 4 µm T-junction: 0 / silent IsDone but 3MF mesh-open. Old fuse used
        // 0.01 mm; keep that as a warned floor, capped at 1e-4 × size.
        auto steps = fuzzy_ladder(size);
        const double tjunction = std::min(0.01, 1.0e-4 * size);
        if (tjunction > silent) steps.push_back(tjunction);
        std::sort(steps.begin(), steps.end());
        steps.erase(std::unique(steps.begin(), steps.end()), steps.end());
        for (double fz : steps) {
            if (tjunction > silent && fz + 1.0e-18 < tjunction) continue;
            BRepAlgoAPI_Fuse fuse(shape, add);
            if (fz > 0.0) fuse.SetFuzzyValue(fz);
            fuse.Build();
            if (!fuse.IsDone() || fuse.Shape().IsNull()) continue;
            TopoDS_Shape cand = fuse.Shape();
            if (!shape::is_valid(cand)) {
                std::string report;
                TopoDS_Shape healed = interop::heal_shape(cand, &report);
                if (!healed.IsNull() && (shape::is_valid(healed) ||
                                        (shape::count(healed).solids >= 1 &&
                                         shape::volume(healed) > v0 + MIN_VOLUME)))
                    cand = healed;
                else
                    continue;
            }
            if (std::abs(shape::volume(cand)) < v0 + MIN_VOLUME) continue;
            if (!shells_closed(cand)) continue;
            fused = cand;
            used = fz;
            done = true;
            break;
        }
        if (!done) return false;
        if (fuzz_warn && used > silent) {
            std::ostringstream os;
            os << kBooleanFuzzWarning << used;
            *fuzz_warn = os.str();
        }
        // Merge the wedge cap with the handle top so Convert sees R30/R20 arcs
        // as edges of that face (A28), not as a foreign coplanar cap.
        try {
            ShapeUpgrade_UnifySameDomain unif(fused, true, true, true);
            unif.SetLinearTolerance(std::max(UNIFY_LIN, used));
            unif.SetAngularTolerance(UNIFY_ANG);
            unif.Build();
            if (!unif.Shape().IsNull()) {
                const TopoDS_Shape u = unif.Shape();
                if (shape::is_valid(u) && shells_closed(u)) fused = u;
            }
        } catch (...) {
        }
        if (!shape::is_valid(fused)) return false;
        out = fused;
        return true;
    }

    static std::vector<gp_Pnt> edge_mids(const std::vector<TopoDS_Edge>& edges) {
        std::vector<gp_Pnt> mids;
        mids.reserve(edges.size());
        for (const auto& edge : edges) {
            BRepAdaptor_Curve curve(edge);
            gp_Pnt mid;
            curve.D0(0.5 * (curve.FirstParameter() + curve.LastParameter()), mid);
            mids.push_back(mid);
        }
        return mids;
    }

    // Rematch one neck Z-edge after a sibling wedge replaced its TopoDS_Edge.
    // Only 6 mm (handle-thick) vertical edges at the original crotch XY:
    // a 12 mm search was matching plate corners on unrelated fillets.
    static std::vector<TopoDS_Edge> map_neck_xy(const TopoDS_Shape& shape,
                                                const std::vector<gp_Pnt>& mids, double radius) {
        sx::occt::ShapeIndexedMap edges;
        TopExp::MapShapes(shape, TopAbs_EDGE, edges);
        std::vector<TopoDS_Edge> chosen;
        std::vector<int> seen;
        const double window = std::max(2.0, std::min(8.0, 0.25 * radius));
        for (const auto& mid : mids) {
            // Walk 7 A24 iso: closest 6 mm spline at the ellipse was not the
            // void crotch; wedges died and R30 was limit 9. Keep the nearest
            // few handle-thick Z-edges so fuse_wedge can skip a non-void.
            std::vector<std::pair<double, int>> hits;
            for (int i = 1; i <= edges.Extent(); ++i) {
                if (std::find(seen.begin(), seen.end(), i) != seen.end()) continue;
                const TopoDS_Edge edge = TopoDS::Edge(edges(i));
                gp_Pnt a, b;
                double z0 = 0, z1 = 0;
                if (!is_neck(edge, radius, a, b, z0, z1)) continue;
                GProp_GProps props;
                BRepGProp::LinearProperties(edge, props);
                if (std::abs(props.Mass() - std::abs(a.Z() - b.Z())) > 0.6 &&
                    std::abs(props.Mass() - 6.0) > 1.0)
                    continue;
                const gp_Pnt em((a.X() + b.X()) * 0.5, (a.Y() + b.Y()) * 0.5, 0.0);
                const double d = std::hypot(em.X() - mid.X(), em.Y() - mid.Y());
                if (d < window) hits.push_back({d, i});
            }
            std::sort(hits.begin(), hits.end());
            int taken = 0;
            for (const auto& hit : hits) {
                if (taken >= 3) break;
                if (std::find(seen.begin(), seen.end(), hit.second) != seen.end()) continue;
                seen.push_back(hit.second);
                chosen.push_back(TopoDS::Edge(edges(hit.second)));
                ++taken;
            }
        }
        return drop_seam_duplicates(chosen);
    }

    static std::vector<TopoDS_Edge> neck_only(const std::vector<TopoDS_Edge>& edges,
                                              double radius) {
        std::vector<TopoDS_Edge> out;
        gp_Pnt a, b;
        double z0 = 0, z1 = 0;
        for (const auto& edge : edges) {
            if (is_neck(edge, radius, a, b, z0, z1)) out.push_back(edge);
        }
        return drop_seam_duplicates(out);
    }

    static bool fuse_wedges(const TopoDS_Shape& shape, const std::vector<TopoDS_Edge>& edges,
                            double radius, TopoDS_Shape& out, std::string* fuzz_warn = nullptr) {
        TopoDS_Shape acc = shape;
        bool any = false;
        // Rematch after each fuse: the first R30 wedge replaces the other
        // crotch's TopoDS_Edge, so a raw second pass skipped it (film V_30
        // ~429 instead of 858). Match by XY of the original midpoints — a
        // 0.05 mm IsSame map missed the second 17° crotch.
        const std::vector<TopoDS_Edge> original = neck_only(edges, radius);
        if (original.empty()) return false;
        const std::vector<gp_Pnt> mids = edge_mids(original);
        for (size_t n = 0; n < original.size() + 1; ++n) {
            std::vector<TopoDS_Edge> mapped = map_neck_xy(acc, mids, radius);
            if (mapped.empty()) mapped = map_edges_onto(acc, original);
            bool step = false;
            for (const auto& edge : mapped) {
                TopoDS_Shape next;
                if (!fuse_wedge(acc, edge, radius, next, fuzz_warn)) continue;
                acc = next;
                any = true;
                step = true;
                break;
            }
            if (!step) break;
        }
        if (!any) return false;
        out = acc;
        return true;
    }

    static TopoDS_Shape clip_result(const TopoDS_Shape& start, const TopoDS_Shape& result) {
        TopoDS_Shape clipped = common_with(result, aabb_of(start, false));
        if (clipped.IsNull()) return result;
        if (!shape::is_valid(clipped)) {
            std::string report;
            TopoDS_Shape healed = interop::heal_shape(clipped, &report);
            if (!healed.IsNull() && shape::volume(healed) > 1.0) clipped = healed;
            else
                return result;
        }
        try {
            ShapeUpgrade_UnifySameDomain unif(clipped, true, true, true);
            unif.SetLinearTolerance(UNIFY_LIN);
            unif.SetAngularTolerance(UNIFY_ANG);
            unif.Build();
            if (!unif.Shape().IsNull()) clipped = keep_valid(unif.Shape(), clipped);
        } catch (...) {
        }
        return keep_valid(clipped, result);
    }
};

bool fillet_unified(const TopoDS_Shape& shape, const std::vector<TopoDS_Edge>& picked, double v,
                    double r2, TopoDS_Shape& out, std::string* fault) {
    ShapeUpgrade_UnifySameDomain unif(shape, true, true, true);
    unif.SetLinearTolerance(1e-6);
    unif.SetAngularTolerance(1e-4);
    unif.Build();
    const TopoDS_Shape unified = unif.Shape();
    if (unified.IsNull()) return false;
    const std::vector<TopoDS_Edge> chosen = map_edges_onto(unified, picked);
    if (chosen.empty()) return false;
    return build_fillet(unified, chosen, v, r2, out, fault);
}

// A face pick fillets every edge of that face. Edge ids and cues move when an
// upstream edit (a thicker base extrude) moves the face, so the feature also
// remembers the face itself: its plane normal and one point inside it.
std::vector<TopoDS_Edge> face_edges(const TopoDS_Face& face) {
    sx::occt::ShapeIndexedMap map;
    TopExp::MapShapes(face, TopAbs_EDGE, map);
    std::vector<TopoDS_Edge> out;
    for (int i = 1; i <= map.Extent(); ++i) {
        const TopoDS_Edge edge = TopoDS::Edge(map(i));
        if (!BRep_Tool::Degenerated(edge)) out.push_back(edge);
    }
    return out;
}

bool contains_edge(const std::vector<TopoDS_Edge>& edges, const TopoDS_Edge& edge) {
    for (const auto& e : edges)
        if (e.IsSame(edge)) return true;
    return false;
}

nlohmann::json face_cues_for(const TopoDS_Shape& shape, const std::vector<TopoDS_Edge>& edges) {
    nlohmann::json cues = nlohmann::json::array();
    sx::occt::ShapeIndexedMap faces;
    TopExp::MapShapes(shape, TopAbs_FACE, faces);
    for (int i = 1; i <= faces.Extent(); ++i) {
        const TopoDS_Face face = TopoDS::Face(faces(i));
        gp_Dir n;
        if (!planar_face_normal(face, n)) continue;
        const std::vector<TopoDS_Edge> fe = face_edges(face);
        if (fe.size() < 3) continue;
        bool covered = true;
        for (const auto& e : fe) {
            if (!contains_edge(edges, e)) {
                covered = false;
                break;
            }
        }
        if (!covered) continue;
        gp_Pnt p;
        if (!sx::measure::face_interior_point(face, p)) continue;
        cues.push_back({{"point", {p.X(), p.Y(), p.Z()}}, {"normal", {n.X(), n.Y(), n.Z()}}});
    }
    return cues;
}

// The planar face with the cue's normal that still contains the cue point once
// the point slides along the normal onto the face's plane. When several faces
// qualify (a pocket floor under the top face), the one whose plane moved
// least wins.
bool match_face_cue(const TopoDS_Shape& shape, const nlohmann::json& cue, TopoDS_Face& out) {
    if (!cue.is_object()) return false;
    ShapeIndex index;
    index.shape = shape;
    index.kind = EntityKind::Face;
    const Resolution found = resolve(cue_from_json(cue), index);
    if (!found.found || found.shape.IsNull() || found.shape.ShapeType() != TopAbs_FACE) return false;
    out = TopoDS::Face(found.shape);
    return true;
}

bool resolve_dressup_edge(ApplyCtx& ctx, const Body& body, const nlohmann::json& je,
                          TopoDS_Shape& es, std::string* why) {
    TopoCue cue;
    if (je.is_string() && ctx.params.contains("edge_cues") && ctx.params["edge_cues"].is_object()) {
        const auto& cues = ctx.params["edge_cues"];
        const std::string key = je.get<std::string>();
        if (cues.contains(key)) cue = cue_from_json(cues[key]);
    }
    ShapeIndex index;
    index.shape = body.shape;
    index.kind = EntityKind::Edge;
    index.ref = je;
    index.doc = &ctx.doc;
    index.body = &body;
    const Resolution found = resolve(cue, index);
    if (!found.found) {
        if (why) *why = found.lost;
        return false;
    }
    es = found.shape;
    if (why) why->clear();
    return true;
}

struct DressupEdges {
    std::vector<TopoDS_Edge> edges;
    int total = 0;
    int lost = 0;
};

// Every edge the feature names that still resolves. Edges that do not are
// re-found through the face the feature was built from (face_cues). What
// stays unresolved after that is counted in `lost`.
DressupEdges resolve_dressup_edges(ApplyCtx& ctx, const Body& body, const char* soft_skip_tag) {
    DressupEdges out;
    for (const auto& je : ctx.params.at("edges")) {
        ++out.total;
        TopoDS_Shape es;
        std::string why;
        if (!resolve_dressup_edge(ctx, body, je, es, &why)) {
            sx::log::debug(std::string(soft_skip_tag) + why);
            continue;
        }
        const TopoDS_Edge edge = TopoDS::Edge(es);
        if (!contains_edge(out.edges, edge)) out.edges.push_back(edge);
    }
    if (static_cast<int>(out.edges.size()) < out.total) {
        const auto& cues = ctx.feature.params.value("face_cues", nlohmann::json::array());
        if (cues.is_array()) {
            for (const auto& cue : cues) {
                TopoDS_Face face;
                if (!match_face_cue(body.shape, cue, face)) continue;
                for (const auto& e : face_edges(face))
                    if (!contains_edge(out.edges, e)) out.edges.push_back(e);
            }
        }
    }
    out.lost = std::max(0, out.total - static_cast<int>(out.edges.size()));
    if (out.lost > 0) {
        // A lost edge is a documented, non-fatal degrade (the user-facing
        // warning is report_lost_edges). Log it as a warning, named.
        const std::string who = ctx.feature.name.empty() ? std::string("feature") : ctx.feature.name;
        sx::log::warn(who + ": " + std::string(soft_skip_tag) + std::to_string(out.lost) +
                      " edges lost on rebuild");
    }
    return out;
}

// Lost edges never fail the rebuild: unrelated edits (a later sketch, a hole)
// must not be rolled back. They are reported as a warning the status line and
// the timeline row show.
bool report_lost_edges(ApplyCtx& ctx, const DressupEdges& found) {
    if (found.total == 0 || found.lost == 0) return true;
    const std::string what =
        found.edges.empty()
            ? "all " + std::to_string(found.total) + " edges lost on rebuild — it changes nothing now"
            : std::to_string(found.lost) + " of " + std::to_string(found.total)
                  + " edges lost on rebuild";
    ctx.graph.add_warning(ctx.feature.id, ctx.feature.name + ": " + what);
    return true;
}

void remember_face_cues(ApplyCtx& ctx, const Body& body, const std::vector<TopoDS_Edge>& edges) {
    nlohmann::json cues = face_cues_for(body.shape, edges);
    if (cues.empty())
        ctx.feature.params.erase("face_cues");
    else
        ctx.feature.params["face_cues"] = std::move(cues);
}

}  // namespace

bool apply_fillet_chamfer(ApplyCtx& ctx) {
    if (ctx.target_inactive("target")) return true;
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(target);
    if (!tb) return ctx.fail("missing target body");
    double v = num_param(ctx.params,
                         ctx.feature.type == FeatureType::Fillet ? "radius" : "distance", 1.0,
                         ctx.env);

    TopoDS_Shape result;
    if (ctx.feature.type == FeatureType::Fillet) {
        const double r2 = ctx.params.contains("radius2")
                              ? num_param(ctx.params, "radius2", v, ctx.env)
                              : v;
        double limit = std::numeric_limits<double>::infinity();
        TopoDS_Edge limit_edge;
        const DressupEdges found = resolve_dressup_edges(ctx, *tb, "fillet soft-skip: ");
        if (!report_lost_edges(ctx, found)) return false;
        std::vector<TopoDS_Edge> resolved = found.edges;
        for (const auto& edge : resolved) {
            const double this_limit = 0.5 * min_departure_length(tb->shape, edge);
            if (this_limit < limit) {
                limit = this_limit;
                limit_edge = edge;
            }
        }
        if (resolved.empty()) return true;
        const double asked = std::max(v, r2);
        auto limit_msg = [&]() {
            std::string extra;
            if (!limit_edge.IsNull()) extra = "; " + edge_phrase(limit_edge);
            return "fillet failed (limit " + format_fixed(limit, 3) + extra + ")";
        };
        // Fillet remaining: drop crumb edges whose departure is already eaten
        // (recess 172 mm line limit 0.5). A too-large radius on a sharp pick
        // (rung-3 r=30 on nine plate edges) must still refuse the whole set.
        constexpr double CRUMB_LIMIT_MM = 1.0;
        {
            std::vector<TopoDS_Edge> fitting;
            int skipped = 0;
            for (const auto& edge : resolved) {
                gp_Pnt a, b;
                double z0 = 0, z1 = 0;
                const bool this_neck = NeckFillet::is_neck(edge, asked, a, b, z0, z1);
                const double this_limit = 0.5 * min_departure_length(tb->shape, edge);
                if (!this_neck && this_limit + 1e-4 < asked && this_limit < CRUMB_LIMIT_MM) {
                    ++skipped;
                    continue;
                }
                fitting.push_back(edge);
            }
            if (skipped > 0 && !fitting.empty()) {
                ctx.graph.add_warning(ctx.feature.id,
                                      ctx.feature.name + ": fillet skipped " +
                                          std::to_string(skipped) + " edges over limit");
                resolved = fitting;
                limit = std::numeric_limits<double>::infinity();
                limit_edge.Nullify();
                for (const auto& edge : resolved) {
                    const double this_limit = 0.5 * min_departure_length(tb->shape, edge);
                    if (this_limit < limit) {
                        limit = this_limit;
                        limit_edge = edge;
                    }
                }
            }
        }
        std::vector<TopoDS_Edge> necks = NeckFillet::neck_only(resolved, asked);
        bool neck = !necks.empty();
        // Walk 7 A24 (confirm-r32): picked 6 mm fragments that missed
        // XY_ALIGN, so neck_only was empty and R30 died as limit 26 before
        // any wedge. The real 6 mm crotch is still on the body at that XY —
        // rematch from the pick mids (same window as map_neck_xy after a
        // sibling fuse) and fillet those.
        if (!neck) {
            necks = NeckFillet::map_neck_xy(tb->shape, NeckFillet::edge_mids(resolved),
                                            asked);
            neck = !necks.empty();
            if (neck) {
                ctx.graph.add_warning(ctx.feature.id,
                                      ctx.feature.name + ": fillet rematched " +
                                          std::to_string(necks.size()) +
                                          " neck edges");
                resolved = necks;
                limit = std::numeric_limits<double>::infinity();
                limit_edge.Nullify();
                for (const auto& edge : resolved) {
                    const double this_limit = 0.5 * min_departure_length(tb->shape, edge);
                    if (this_limit < limit) {
                        limit = this_limit;
                        limit_edge = edge;
                    }
                }
            }
        }
        // Keep the 0.5×departure refuse for slots / boxes. Neck R30 on a 6 mm
        // Z-edge is allowed to try MakeFillet and the void-angle fuse — only
        // those neck edges, not a mixed plate-face pick that happens to
        // include one vertical corner. Walk 7 A24 collected a second 6 mm
        // Z-edge that missed XY_ALIGN and refused the whole set (limit 26
        // at the real crotch) before any wedge ran. Drop the extras.
        if (limit < 1e290 && asked > limit + 1e-4 && !neck)
            return ctx.fail(limit_msg());
        if (limit < 1e290 && asked > limit + 1e-4 && neck &&
            necks.size() < resolved.size()) {
            ctx.graph.add_warning(ctx.feature.id,
                                  ctx.feature.name + ": fillet using " +
                                      std::to_string(necks.size()) +
                                      " neck edges (dropped " +
                                      std::to_string(resolved.size() - necks.size()) +
                                      " over-limit)");
            resolved = necks;
            limit = std::numeric_limits<double>::infinity();
            limit_edge.Nullify();
            for (const auto& edge : resolved) {
                const double this_limit = 0.5 * min_departure_length(tb->shape, edge);
                if (this_limit < limit) {
                    limit = this_limit;
                    limit_edge = edge;
                }
            }
            necks = NeckFillet::neck_only(resolved, asked);
            neck = !necks.empty();
        }
        std::string fault;
        // R30 on 6 mm: MakeFillet can "succeed" with a ~390 mm³ nick and skip
        // the 112° void wedges (film V_30 390 vs 858). Wedges first; they also
        // leave circular arcs on the handle top for A28 Convert.
        bool have = false;
        if (neck) {
            TopoDS_Shape recovered;
            std::string fuzz_warn;
            if (NeckFillet::fuse_wedges(tb->shape, necks, asked, recovered, &fuzz_warn)) {
                result = recovered;
                have = true;
                ctx.graph.add_warning(ctx.feature.id, ctx.feature.name + ": fillet wedge");
                if (!fuzz_warn.empty()) ctx.graph.add_warning(ctx.feature.id, fuzz_warn);
            }
        }
        if (!have) {
            std::vector<TopoDS_Edge> rematched = NeckFillet::map_neck_xy(
                tb->shape, NeckFillet::edge_mids(resolved), asked);
            if (!rematched.empty()) {
                TopoDS_Shape recovered;
                std::string fuzz_warn;
                if (NeckFillet::fuse_wedges(tb->shape, rematched, asked, recovered, &fuzz_warn)) {
                    result = recovered;
                    have = true;
                    necks = rematched;
                    neck = true;
                    ctx.graph.add_warning(ctx.feature.id,
                                          ctx.feature.name + ": fillet rematch wedge");
                    if (!fuzz_warn.empty()) ctx.graph.add_warning(ctx.feature.id, fuzz_warn);
                }
            }
        }
        if (!have && !build_fillet(tb->shape, resolved, v, r2, result, &fault)) {
            TopoDS_Shape recovered;
            std::string fault2;
            if (fillet_unified(tb->shape, resolved, v, r2, recovered, &fault2))
                result = recovered;
            else {
                if (!neck)
                    ctx.graph.add_warning(ctx.feature.id,
                                          ctx.feature.name +
                                              ": fillet wedge refused: walls not planar and vertical");
                if (limit < 1e290 && asked > limit + 1e-4)
                    return ctx.fail(limit_msg());
                if (fault.empty()) fault = fault2;
                if (!fault.empty()) return ctx.fail("fillet failed (" + fault + ")");
                return ctx.fail("fillet failed");
            }
        }
        remember_face_cues(ctx, *tb, resolved);
        if (neck) {
            result = NeckFillet::clip_result(tb->shape, result);
            std::string report;
            TopoDS_Shape healed = interop::heal_shape(result, &report);
            if (!healed.IsNull() && shape::is_valid(healed) &&
                shape::count(healed).solids >= 1 &&
                shape::volume(healed) > shape::volume(tb->shape) + NeckFillet::MIN_VOLUME)
                result = healed;
        }
    } else {
        BRepFilletAPI_MakeChamfer mk(tb->shape);
        const DressupEdges found = resolve_dressup_edges(ctx, *tb, "chamfer soft-skip: ");
        if (!report_lost_edges(ctx, found)) return false;
        if (found.edges.empty()) return true;
        for (const auto& edge : found.edges) mk.Add(v, edge);
        mk.Build();
        if (!mk.IsDone()) {
            // OCCT refuses without a limit phrase (fillets have one). Name the
            // distance and the edge count so a refused chamfer is not a bare
            // "chamfer failed" at the end of a green suite log.
            return ctx.fail("chamfer failed (" + format_fixed(v, 3) + " on " +
                            std::to_string(found.edges.size()) + " edge(s))");
        }
        result = mk.Shape();
        remember_face_cues(ctx, *tb, found.edges);
    }
    if (!shape::is_valid(result)) {
        std::string report;
        TopoDS_Shape healed = interop::heal_shape(result, &report);
        if (!healed.IsNull() && shape::is_valid(healed))
            result = healed;
        else
            return ctx.fail("result invalid");
    }
    ctx.doc.replace_body_shape(target, result);
    return true;
}

bool apply_shell(ApplyCtx& ctx) {
    if (ctx.target_inactive("target")) return true;
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(target);
    if (!tb) return ctx.fail("missing target body");
    sx::occt::ShapeList remove_faces;
    nlohmann::json stored_cues = ctx.feature.params.value("face_cues", nlohmann::json::object());
    if (!stored_cues.is_object()) stored_cues = nlohmann::json::object();
    bool cues_changed = false;
    for (const auto& jf : ctx.params.at("faces")) {
        TopoCue cue;
        if (jf.is_string() && stored_cues.contains(jf.get<std::string>()))
            cue = cue_from_json(stored_cues[jf.get<std::string>()]);
        ShapeIndex index;
        index.shape = tb->shape;
        index.kind = EntityKind::Face;
        index.ref = jf;
        index.doc = &ctx.doc;
        index.body = tb;
        const Resolution found = resolve(cue, index);
        if (!found.found) return ctx.fail(found.lost);
        remove_faces.Append(found.shape);
        if (!jf.is_string() || found.shape.ShapeType() != TopAbs_FACE) continue;
        const TopoCue fresh = cue_from_face(TopoDS::Face(found.shape), tb->shape);
        const std::string key = jf.get<std::string>();
        if (refresh_cue(stored_cues, key, fresh, EntityKind::Face)) cues_changed = true;
    }
    if (cues_changed) ctx.feature.params["face_cues"] = std::move(stored_cues);
    if (remove_faces.IsEmpty()) return ctx.fail("no faces to remove");
    double thickness = num_param(ctx.params, "thickness", 1.0, ctx.env);
    TopoDS_Shape result;
    std::string why;
    if (!shell_keeping_open_walls(tb->shape, remove_faces, thickness, result, &why))
        return ctx.fail(why.empty() ? "shell failed" : why);
    if (result.IsNull() || !shape::is_valid(result))
        return ctx.fail("shell result invalid");
    ctx.doc.replace_body_shape(target, result);
    return true;
}

namespace {

bool shape_aabb(const TopoDS_Shape& s, double b[6]) {
    Bnd_Box box;
    box.SetGap(0.0);
    BRepBndLib::Add(s, box);
    if (box.IsVoid()) return false;
    box.SetGap(0.0);
    box.Get(b[0], b[1], b[2], b[3], b[4], b[5]);
    return true;
}

TopoDS_Wire xy_min_wire(const TopoDS_Shape& s) {
    TopoDS_Face best;
    double best_area = -1.0;
    double best_z = 1e99;
    for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next()) {
        TopoDS_Face f = TopoDS::Face(ex.Current());
        BRepAdaptor_Surface surf(f);
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = surf.Plane().Axis().Direction();
        if (std::abs(n.Z()) < 0.95) continue;
        const double a = std::abs(shape::area(f));
        GProp_GProps pr;
        BRepGProp::SurfaceProperties(f, pr);
        const double z = pr.CentreOfMass().Z();
        if (a > best_area + 1e-9 || (std::abs(a - best_area) <= 1e-9 && z < best_z)) {
            best_area = a;
            best_z = z;
            best = f;
        }
    }
    if (!best.IsNull()) return first_wire(best);
    double b[6];
    if (!shape_aabb(s, b)) return {};
    BRepBuilderAPI_MakePolygon poly;
    poly.Add(gp_Pnt(b[0], b[1], b[2]));
    poly.Add(gp_Pnt(b[3], b[1], b[2]));
    poly.Add(gp_Pnt(b[3], b[4], b[2]));
    poly.Add(gp_Pnt(b[0], b[4], b[2]));
    poly.Close();
    return poly.IsDone() ? poly.Wire() : TopoDS_Wire();
}

TopoDS_Shape fuse_tolerant(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    HonestBoolean hb = HonestBoolean::fuse(a, b);
    if (HonestBoolean::usable(hb.shape)) return hb.shape;
    try {
        BRepAlgoAPI_Fuse op;
        TopTools_ListOfShape args, tools;
        args.Append(a);
        tools.Append(b);
        op.SetArguments(args);
        op.SetTools(tools);
        op.SetFuzzyValue(1.0e-4);
        op.Build();
        if (op.IsDone() && !op.Shape().IsNull() && shape::count(op.Shape()).solids >= 1)
            return op.Shape();
    } catch (...) {
    }
    return a;
}

gp_Dir face_outward_normal(const TopoDS_Face& f, const TopoDS_Shape& solid) {
    BRepAdaptor_Surface surf(f);
    gp_Dir n(0, 0, 1);
    if (surf.GetType() == GeomAbs_Plane) n = surf.Plane().Axis().Direction();
    if (f.Orientation() == TopAbs_REVERSED) n.Reverse();
    GProp_GProps pr;
    BRepGProp::SurfaceProperties(f, pr);
    gp_Pnt c = pr.CentreOfMass();
    gp_Pnt probe = c.Translated(gp_Vec(n) * 1.0e-3);
    try {
        BRepClass3d_SolidClassifier cls(solid, probe, 1.0e-7);
        if (cls.State() == TopAbs_IN) n.Reverse();
    } catch (...) {
    }
    return n;
}

TopoDS_Shape dilate_with_ball(const TopoDS_Shape& s, double r) {
    if (s.IsNull() || r <= 1e-12) return s;
    TopoDS_Shape acc = s;
    auto add_sphere = [&](const gp_Pnt& p) {
        try {
            TopoDS_Shape sph = BRepPrimAPI_MakeSphere(gp_Ax2(p, gp_Dir(0, 0, 1)), r).Shape();
            acc = fuse_tolerant(acc, sph);
        } catch (...) {
        }
    };
    auto add_cyl = [&](const gp_Pnt& p0, const gp_Pnt& p1) {
        const double len = p0.Distance(p1);
        if (len < 1e-9) return;
        try {
            gp_Dir d(gp_Vec(p0, p1));
            TopoDS_Shape cyl = BRepPrimAPI_MakeCylinder(gp_Ax2(p0, d), r, len).Shape();
            acc = fuse_tolerant(acc, cyl);
        } catch (...) {
        }
    };
    TopTools_IndexedMapOfShape verts;
    TopExp::MapShapes(s, TopAbs_VERTEX, verts);
    for (int i = 1; i <= verts.Extent(); ++i)
        add_sphere(BRep_Tool::Pnt(TopoDS::Vertex(verts(i))));
    TopTools_IndexedMapOfShape edges;
    TopExp::MapShapes(s, TopAbs_EDGE, edges);
    for (int i = 1; i <= edges.Extent(); ++i) {
        TopoDS_Edge e = TopoDS::Edge(edges(i));
        if (e.IsNull()) continue;
        try {
            BRepAdaptor_Curve c(e);
            if (c.GetType() == GeomAbs_Line) {
                add_cyl(c.Value(c.FirstParameter()), c.Value(c.LastParameter()));
                continue;
            }
            // Closed circular seams have coincident endpoints, so a single
            // chord cylinder would skip the whole edge. Sample the curve.
            const double u0 = c.FirstParameter();
            const double u1 = c.LastParameter();
            const int n = 24;
            std::vector<gp_Pnt> ps;
            ps.reserve(static_cast<size_t>(n) + 1);
            for (int k = 0; k <= n; ++k) {
                const double t = static_cast<double>(k) / static_cast<double>(n);
                ps.push_back(c.Value(u0 + (u1 - u0) * t));
            }
            for (const auto& p : ps) add_sphere(p);
            for (int k = 0; k < n; ++k) add_cyl(ps[static_cast<size_t>(k)],
                                                ps[static_cast<size_t>(k + 1)]);
        } catch (...) {
        }
    }
    for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next()) {
        TopoDS_Face f = TopoDS::Face(fx.Current());
        try {
            BRepAdaptor_Surface surf(f);
            if (surf.GetType() != GeomAbs_Plane) continue;
            gp_Dir n = face_outward_normal(f, s);
            TopoDS_Shape prism = BRepPrimAPI_MakePrism(f, gp_Vec(n) * r).Shape();
            acc = fuse_tolerant(acc, prism);
        } catch (...) {
        }
    }
    return acc;
}

TopoDS_Shape faceted_from_horizontal_circles(const TopoDS_Shape& s, int fn,
                                                double expand) {
    struct Rim {
        double z = 0;
        double r = 0;
        double x = 0;
        double y = 0;
    };
    std::vector<Rim> rims;
    for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next()) {
        try {
            BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
            if (c.GetType() != GeomAbs_Circle) continue;
            const gp_Circ circ = c.Circle();
            const gp_Dir ax = circ.Axis().Direction();
            if (std::abs(std::abs(ax.Z()) - 1.0) > 0.05) continue;
            Rim rim;
            rim.z = circ.Location().Z();
            rim.r = circ.Radius();
            rim.x = circ.Location().X();
            rim.y = circ.Location().Y();
            if (rim.r < 1e-9) continue;
            rims.push_back(rim);
        } catch (...) {
        }
    }
    if (rims.size() < 2) return {};
    std::sort(rims.begin(), rims.end(), [](const Rim& a, const Rim& b) {
        if (std::abs(a.z - b.z) > 1e-6) return a.z < b.z;
        return a.r > b.r;
    });
    std::vector<Rim> uniq;
    for (const auto& r : rims) {
        bool dup = false;
        for (const auto& u : uniq) {
            if (std::abs(u.z - r.z) < 1e-6 && std::abs(u.r - r.r) < 1e-6) {
                dup = true;
                break;
            }
        }
        if (!dup) uniq.push_back(r);
    }
    if (uniq.size() < 2) return {};
    const double cx = uniq.front().x;
    const double cy = uniq.front().y;
    Rim outer_bot = uniq.front();
    Rim outer_top = uniq.front();
    for (const auto& r : uniq) {
        if (r.r >= outer_bot.r - 1e-9 && r.z <= outer_bot.z + 1e-9) outer_bot = r;
        if (r.z >= outer_top.z - 1e-9 && r.r >= outer_top.r - 1e-6) outer_top = r;
    }
    for (const auto& r : uniq) {
        if (r.z > outer_top.z + 1e-6) outer_top = r;
    }
    const double e = std::max(0.0, expand);
    const double h = outer_top.z - outer_bot.z + 2.0 * e;
    if (h < 1e-9) return {};
    shape::Placement pl;
    pl.origin = {cx, cy, outer_bot.z - e};
    TopoDS_Shape outer = shape::make_faceted_frustum(outer_bot.r + e, outer_top.r + e, h,
                                                     std::max(8, fn), pl);
    if (outer.IsNull()) return {};
    Rim inner_bot{};
    Rim inner_top{};
    bool have_inner = false;
    for (const auto& r : uniq) {
        if (r.r >= outer_bot.r - 1e-4 && std::abs(r.z - outer_bot.z) < 1e-4) continue;
        if (r.r >= outer_top.r - 1e-4 && std::abs(r.z - outer_top.z) < 1e-4) continue;
        if (!have_inner || r.z < inner_bot.z) inner_bot = r;
        if (!have_inner || r.z > inner_top.z) inner_top = r;
        have_inner = true;
    }
    if (have_inner && inner_top.z - inner_bot.z > 1e-6 && inner_bot.r > e + 1e-6) {
        shape::Placement ip;
        ip.origin = {cx, cy, inner_bot.z + e};
        const double ih = std::max(inner_top.z - inner_bot.z, 1e-6) + e;
        TopoDS_Shape inner = shape::make_faceted_frustum(
            std::max(inner_bot.r - e, 1e-6), std::max(inner_top.r - e, 1e-6), ih,
            std::max(8, fn), ip);
        if (!inner.IsNull()) {
            HonestBoolean hb = HonestBoolean::cut(outer, inner);
            if (HonestBoolean::usable(hb.shape)) return hb.shape;
        }
    }
    return outer;
}

TopoDS_Shape polyhedral_approx(const TopoDS_Shape& s, int fn) {
    if (s.IsNull()) return {};
    const int nseg = std::max(8, std::min(fn, 24));
    const double ang = 2.0 * 3.14159265358979323846 / static_cast<double>(nseg);
    double b[6];
    double lin = 0.5;
    if (shape_aabb(s, b)) {
        const double diag = std::hypot(b[3] - b[0], std::hypot(b[4] - b[1], b[5] - b[2]));
        lin = std::max(diag / 64.0, 1.0e-3);
    }
    TopoDS_Shape work = s;
    try {
        BRepBuilderAPI_Copy copier(s);
        if (!copier.Shape().IsNull()) work = copier.Shape();
        BRepMesh_IncrementalMesh mesher(work, lin, false, ang, false);
        (void)mesher;
    } catch (...) {
        return {};
    }
    BRepBuilderAPI_Sewing sew(1.0e-4);
    int nfaces = 0;
    for (TopExp_Explorer fx(work, TopAbs_FACE); fx.More(); fx.Next()) {
        const TopoDS_Face f = TopoDS::Face(fx.Current());
        TopLoc_Location loc;
        Handle(Poly_Triangulation) tri = BRep_Tool::Triangulation(f, loc);
        if (tri.IsNull()) continue;
        const gp_Trsf tr = loc.Transformation();
        for (int i = 1; i <= tri->NbTriangles(); ++i) {
            int ia = 0, ib = 0, ic = 0;
            tri->Triangle(i).Get(ia, ib, ic);
            gp_Pnt pa = tri->Node(ia).Transformed(tr);
            gp_Pnt pb = tri->Node(ib).Transformed(tr);
            gp_Pnt pc = tri->Node(ic).Transformed(tr);
            if (f.Orientation() == TopAbs_REVERSED) std::swap(pb, pc);
            try {
                BRepBuilderAPI_MakePolygon poly;
                poly.Add(pa);
                poly.Add(pb);
                poly.Add(pc);
                poly.Close();
                if (!poly.IsDone()) continue;
                BRepBuilderAPI_MakeFace mk(poly.Wire(), true);
                if (!mk.IsDone() || mk.Face().IsNull()) continue;
                sew.Add(mk.Face());
                ++nfaces;
            } catch (...) {
            }
        }
    }
    if (nfaces < 4) return {};
    try {
        sew.Perform();
        TopoDS_Shape sewn = sew.SewedShape();
        if (sewn.IsNull()) return {};
        TopoDS_Shell shell;
        if (sewn.ShapeType() == TopAbs_SHELL)
            shell = TopoDS::Shell(sewn);
        else {
            for (TopExp_Explorer ex(sewn, TopAbs_SHELL); ex.More(); ex.Next()) {
                shell = TopoDS::Shell(ex.Current());
                break;
            }
        }
        if (shell.IsNull()) return {};
        BRepBuilderAPI_MakeSolid mk(shell);
        if (!mk.IsDone()) return {};
        TopoDS_Shape solid = mk.Solid();
        if (shape::volume(solid) < 0.0) solid.Reverse();
        if (shape::count(solid).solids < 1) return {};
        return solid;
    } catch (...) {
        return {};
    }
}

TopoDS_Shape clip_z(const TopoDS_Shape& s, double zmin, double zmax) {
    double b[6];
    if (!shape_aabb(s, b)) return s;
    const double pad = 1.0;
    try {
        BRepPrimAPI_MakeBox box(gp_Pnt(b[0] - pad, b[1] - pad, zmin),
                                (b[3] - b[0]) + 2 * pad, (b[4] - b[1]) + 2 * pad,
                                std::max(zmax - zmin, 1e-6));
        BRepAlgoAPI_Common common(s, box.Shape());
        if (common.IsDone() && !common.Shape().IsNull()) return common.Shape();
    } catch (...) {
    }
    return s;
}

}  // namespace

bool apply_offset(ApplyCtx& ctx) {
    std::vector<EntityId> produced;
    if (ctx.feature.params.contains("steps") && ctx.feature.params["steps"].is_array() &&
        !ctx.feature.params["steps"].empty()) {
        if (!apply_nested_steps(ctx, ctx.feature.params["steps"], ctx.env, 0, &produced))
            return false;
        if (produced.empty()) return ctx.fail("offset steps produced no geometry");
        std::vector<TopoDS_Shape> srcs;
        for (const auto& id : produced) {
            const Body* b = ctx.doc.body(id);
            if (b && !b->shape.IsNull()) srcs.push_back(b->shape);
        }
        if (srcs.empty()) return ctx.fail("offset missing body");
        TopoDS_Shape src = srcs[0];
        if (srcs.size() > 1) {
            if (shape_is_planar_region(srcs[0]))
                src = combine_planar_profiles(srcs);
            else {
                HonestBoolean hb = compound_fuse(srcs);
                src = HonestBoolean::usable(hb.shape) ? hb.shape : srcs[0];
            }
            if (src.IsNull()) src = srcs[0];
        }
        const Body* tb = ctx.doc.body(produced[0]);
        if (!tb || tb->shape.IsNull()) return ctx.fail("offset missing body");
        double offset = num_param(ctx.params, "offset",
                                  num_param(ctx.params, "r", 0.0, ctx.env), ctx.env);
        const std::string mode = ctx.params.value("mode", std::string("3d"));
        const std::string join = ctx.params.value("join_type", std::string("round"));
        TopoDS_Shape result;
        if (mode == "2d" || mode == "prism") {
            TopoDS_Shape face = offset_profile_2d(src, offset, join);
            if (face.IsNull()) return ctx.fail("2d offset failed");
            result = face;
            const double extra_h = num_param(ctx.params, "extra_h", 0.0, ctx.env);
            if (mode == "prism" && extra_h > 1e-9) {
                result = BRepPrimAPI_MakePrism(result, gp_Vec(0, 0, extra_h)).Shape();
            }
        } else if (mode == "radial") {
            double b[6];
            if (!shape_aabb(src, b)) return ctx.fail("radial offset bbox failed");
            TopoDS_Wire w = xy_min_wire(src);
            if (w.IsNull()) return ctx.fail("radial offset needs an XY profile");
            TopoDS_Shape face = offset_profile_2d(w, offset, "round");
            if (face.IsNull()) return ctx.fail("radial XY offset failed");
            const double extra_h = num_param(ctx.params, "extra_h", 0.0, ctx.env);
            const double height = (b[5] - b[2]) + extra_h;
            if (height <= 1e-12) return ctx.fail("radial offset height");
            result = BRepPrimAPI_MakePrism(face, gp_Vec(0, 0, height)).Shape();
            bool center = false;
            if (ctx.params.contains("center") && ctx.params["center"].is_boolean())
                center = ctx.params["center"].get<bool>();
            const double z0 = b[2] + (center ? -extra_h * 0.5 : 0.0);
            Bnd_Box fb;
            BRepBndLib::Add(result, fb);
            double x0, y0, zmin, x1, y1, zmax;
            if (!fb.IsVoid()) {
                fb.Get(x0, y0, zmin, x1, y1, zmax);
                if (std::abs(zmin - z0) > 1e-9) {
                    gp_Trsf t;
                    t.SetTranslation(gp_Vec(0, 0, z0 - zmin));
                    result = BRepBuilderAPI_Transform(result, t, true).Shape();
                }
            }
        } else if (mode == "expand") {
            double b[6];
            if (!shape_aabb(src, b)) return ctx.fail("expand bbox failed");
            const double dx = num_param(ctx.params, "dx", 0.0, ctx.env);
            const double dy = num_param(ctx.params, "dy", 0.0, ctx.env);
            const double dz = num_param(ctx.params, "dz", 0.0, ctx.env);
            double ox = b[0], oy = b[1], oz = b[2];
            bool kcenter = false;
            if (ctx.params.contains("kernel_center") && ctx.params["kernel_center"].is_boolean())
                kcenter = ctx.params["kernel_center"].get<bool>();
            if (kcenter) {
                ox -= dx * 0.5;
                oy -= dy * 0.5;
                oz -= dz * 0.5;
            }
            const double sx = (b[3] - b[0]) + dx;
            const double sy = (b[4] - b[1]) + dy;
            const double sz = (b[5] - b[2]) + dz;
            if (sx <= 1e-12 || sy <= 1e-12 || sz <= 1e-12) return ctx.fail("expand size");
            result = BRepPrimAPI_MakeBox(gp_Pnt(ox, oy, oz), sx, sy, sz).Shape();
        } else if (mode == "shell") {
            BRepOffsetAPI_MakeOffsetShape mk;
            mk.PerformByJoin(src, offset, 1e-3);
            if (!mk.IsDone()) return ctx.fail("shell offset failed");
            HonestBoolean hb = HonestBoolean::cut(mk.Shape(), src);
            if (!HonestBoolean::usable(hb.shape)) return ctx.fail("shell cut failed");
            result = hb.shape;
        } else if (mode == "chamfer") {
            double b[6];
            if (!shape_aabb(src, b)) return ctx.fail("chamfer bbox failed");
            TopoDS_Wire w = xy_min_wire(src);
            if (w.IsNull()) return ctx.fail("chamfer offset needs an XY profile");
            const double r1 = offset;
            const double r2 = num_param(ctx.params, "r2", r1, ctx.env);
            const double extra_h = num_param(ctx.params, "h", 0.0, ctx.env);
            TopoDS_Shape f1 = offset_profile_2d(w, r1, "round");
            TopoDS_Shape f2 = offset_profile_2d(w, r2, "round");
            if (f1.IsNull() || f2.IsNull()) return ctx.fail("chamfer profile offset failed");
            TopoDS_Wire w1 = first_wire(f1);
            TopoDS_Wire w2 = first_wire(f2);
            if (w1.IsNull() || w2.IsNull()) return ctx.fail("chamfer wires failed");
            const double z0 = b[2];
            const double z1 = b[5] + extra_h;
            Bnd_Box wb;
            BRepBndLib::Add(w1, wb);
            double wx0, wy0, wz0, wx1, wy1, wz1;
            if (!wb.IsVoid()) {
                wb.Get(wx0, wy0, wz0, wx1, wy1, wz1);
                if (std::abs(wz0 - z0) > 1e-9) {
                    gp_Trsf t;
                    t.SetTranslation(gp_Vec(0, 0, z0 - wz0));
                    w1 = TopoDS::Wire(BRepBuilderAPI_Transform(w1, t, true).Shape());
                }
            }
            gp_Trsf t2;
            t2.SetTranslation(gp_Vec(0, 0, z1 - z0));
            w2 = TopoDS::Wire(BRepBuilderAPI_Transform(w1, t2, true).Shape());
            // Rebuild top wire from f2 then move to z1 — radius r2, not a copy of w1.
            {
                TopoDS_Wire raw2 = first_wire(f2);
                Bnd_Box b2;
                BRepBndLib::Add(raw2, b2);
                double a0, a1, a2, a3, a4, a5;
                if (!b2.IsVoid()) {
                    b2.Get(a0, a1, a2, a3, a4, a5);
                    gp_Trsf tt;
                    tt.SetTranslation(gp_Vec(0, 0, z1 - a2));
                    w2 = TopoDS::Wire(BRepBuilderAPI_Transform(raw2, tt, true).Shape());
                }
            }
            try {
                BRepOffsetAPI_ThruSections loft(Standard_True, Standard_True, 1e-6);
                loft.AddWire(w1);
                loft.AddWire(w2);
                loft.Build();
                if (!loft.IsDone()) return ctx.fail("chamfer offset failed");
                result = loft.Shape();
            } catch (...) {
                return ctx.fail("chamfer offset failed");
            }
        } else if (mode == "hollow_frustum") {
            const double r1 = num_param(ctx.params, "r1", 0.0, ctx.env);
            const double r2 = num_param(ctx.params, "r2", r1, ctx.env);
            const double h = num_param(ctx.params, "h", 0.0, ctx.env);
            const double ir1 = num_param(ctx.params, "ir1", 0.0, ctx.env);
            const double ir2 = num_param(ctx.params, "ir2", ir1, ctx.env);
            const double ih = num_param(ctx.params, "ih", 0.0, ctx.env);
            const double iz = num_param(ctx.params, "iz", 0.0, ctx.env);
            const double e = std::abs(offset);
            shape::Placement pl;
            pl.origin = {0, 0, -e};
            const double oh = h + 2.0 * e;
            result = shape::make_faceted_frustum(r1 + e, r2 + e, oh, 24, pl);
            if (result.IsNull()) return ctx.fail("hollow frustum outer failed");
            if (ir1 > e + 1e-6 || ir2 > e + 1e-6) {
                shape::Placement ip;
                ip.origin = {0, 0, iz + e};
                const double inner_h = std::max(ih, 1e-6) + e;
                TopoDS_Shape inner = shape::make_faceted_frustum(
                    std::max(ir1 - e, 1e-6), std::max(ir2 - e, 1e-6), inner_h, 24, ip);
                if (!inner.IsNull()) {
                    HonestBoolean hb = HonestBoolean::cut(result, inner);
                    if (HonestBoolean::usable(hb.shape)) result = hb.shape;
                }
            }
        } else if (mode == "bottom_round" || mode == "top_round") {
            BRepOffsetAPI_MakeOffsetShape mk;
            mk.PerformByJoin(src, offset, 1e-3);
            if (!mk.IsDone()) return ctx.fail("half-sphere offset failed");
            result = mk.Shape();
            double b[6];
            if (shape_aabb(src, b)) {
                if (mode == "bottom_round")
                    result = clip_z(result, b[2] - std::abs(offset) - 1.0, b[5]);
                else
                    result = clip_z(result, b[2], b[5] + std::abs(offset) + 1.0);
            }
        } else {
            if (shape::count(src).solids < 1)
                return ctx.fail("offset needs a solid");
            auto try_join_on = [&](const TopoDS_Shape& in, Standard_Boolean intersection)
                -> TopoDS_Shape {
                try {
                    BRepOffsetAPI_MakeOffsetShape mk;
                    mk.PerformByJoin(in, offset, 1e-3, BRepOffset_Skin, intersection,
                                     Standard_False, GeomAbs_Arc, Standard_True);
                    if (mk.IsDone() && !mk.Shape().IsNull() &&
                        shape::count(mk.Shape()).solids >= 1 &&
                        std::abs(shape::volume(mk.Shape())) > 1e-9)
                        return mk.Shape();
                } catch (...) {
                }
                return {};
            };
            const TopoDS_Shape baseline = src;
            const double v0 = std::abs(shape::volume(baseline));
            auto grown_enough = [&](const TopoDS_Shape& cand) {
                if (cand.IsNull() || shape::count(cand).solids < 1) return false;
                double b0[6], b1[6];
                if (!shape_aabb(baseline, b0) || !shape_aabb(cand, b1)) return false;
                const double dx0 = b0[3] - b0[0], dy0 = b0[4] - b0[1], dz0 = b0[5] - b0[2];
                const double dx1 = b1[3] - b1[0], dy1 = b1[4] - b1[1], dz1 = b1[5] - b1[2];
                const double need = std::abs(offset) * 0.75;
                return (dx1 - dx0) >= need && (dy1 - dy0) >= need && (dz1 - dz0) >= need &&
                       std::abs(shape::volume(cand)) > v0 + 1.0;
            };
            auto not_overgrown = [&](const TopoDS_Shape& cand) {
                double b0[6], b1[6];
                if (!shape_aabb(baseline, b0) || !shape_aabb(cand, b1)) return false;
                const double cap = std::abs(offset) * 2.5 + 1.0e-6;
                return (b1[3] - b1[0]) - (b0[3] - b0[0]) <= cap &&
                       (b1[4] - b1[1]) - (b0[4] - b0[1]) <= cap &&
                       (b1[5] - b1[2]) - (b0[5] - b0[2]) <= cap;
            };
            result = try_join_on(src, Standard_False);
            if (result.IsNull()) result = try_join_on(src, Standard_True);
            if (!result.IsNull() && !not_overgrown(result)) result = {};
            if (result.IsNull()) {
                try {
                    BRepOffsetAPI_MakeOffsetShape mk;
                    mk.PerformBySimple(src, offset);
                    if (mk.IsDone() && !mk.Shape().IsNull() && not_overgrown(mk.Shape()))
                        result = mk.Shape();
                } catch (...) {
                }
            };
            if (!grown_enough(result)) {
                TopoDS_Shape grown =
                    faceted_from_horizontal_circles(baseline, 24, std::abs(offset));
                if (!grown.IsNull() && grown_enough(grown) && not_overgrown(grown) &&
                    shape::count(grown).solids == 1 && shape::is_valid(grown))
                    result = grown;
                if (!grown_enough(result)) {
                    TopoDS_Shape poly = polyhedral_approx(baseline, 24);
                    if (!poly.IsNull()) {
                        TopoDS_Shape j = try_join_on(poly, Standard_False);
                        if (j.IsNull()) j = try_join_on(poly, Standard_True);
                        if (!j.IsNull() && grown_enough(j) && not_overgrown(j) &&
                            shape::count(j).solids == 1 && shape::is_valid(j))
                            result = j;
                    }
                }
            }
            bool circular = false;
            for (TopExp_Explorer ex(baseline, TopAbs_EDGE); ex.More(); ex.Next()) {
                try {
                    BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
                    if (c.GetType() == GeomAbs_Circle) {
                        circular = true;
                        break;
                    }
                } catch (...) {
                }
            }
            if (!circular) {
                TopoDS_Shape dil = dilate_with_ball(baseline, std::abs(offset));
                const double v_join = result.IsNull() ? 0.0 : std::abs(shape::volume(result));
                const double v_dil = dil.IsNull() ? 0.0 : std::abs(shape::volume(dil));
                if (grown_enough(dil) && not_overgrown(dil) && shape::is_valid(dil) &&
                    (result.IsNull() || v_dil > v_join + 50.0))
                    result = dil;
                else if (result.IsNull() && !dil.IsNull())
                    result = dil;
            }
            if (result.IsNull() || shape::count(result).solids < 1) {
                return ctx.fail("offset failed");
            }
            // PerformByJoin on a faceted pyramid can mint an extra inner solid.
            // Polyhedron ⊕ ball (vertex spheres + edge cylinders + face prisms)
            // is the real Minkowski round and stays one solid.
            if (shape::count(result).solids > 1) {
                TopoDS_Shape dil = dilate_with_ball(src, std::abs(offset));
                if (!dil.IsNull() && shape::count(dil).solids == 1 &&
                    shape::is_valid(dil) && grown_enough(dil))
                    result = dil;
            }
        }
        if (result.IsNull()) return ctx.fail("offset result invalid");
        put_body(ctx.doc, ctx.feature.output_body, result, ctx.feature.name);
        for (const auto& id : produced) {
            if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
        }
        return true;
    }
    if (ctx.target_inactive("target")) return true;
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(target);
    if (!tb || tb->shape.IsNull()) return ctx.fail("missing target body");
    double offset = num_param(ctx.params, "offset", 0.0, ctx.env);
    BRepOffsetAPI_MakeOffsetShape mk;
    mk.PerformByJoin(tb->shape, offset, 1e-3);
    if (!mk.IsDone()) return ctx.fail("offset failed");
    TopoDS_Shape result = mk.Shape();
    if (result.IsNull() || !shape::is_valid(result))
        return ctx.fail("offset result invalid");
    ctx.doc.replace_body_shape(target, result);
    return true;
}

bool apply_push_pull(ApplyCtx& ctx) {
    if (ctx.target_inactive("target")) return true;
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(target);
    if (!tb) return ctx.fail("missing target body");
    if (!ctx.params.contains("face")) return ctx.fail("missing face");
    TopoDS_Shape face_shape;
    std::string why;
    if (!resolve_topo_shape(ctx.doc, *tb, EntityKind::Face, ctx.params.at("face"), face_shape,
                            &why)) {
        // UUID may not survive a move+regen; fall back to stored plane cue.
        if (!ctx.params.contains("face_point") || !ctx.params.contains("face_normal"))
            return ctx.fail(why);
        gp_Pnt want = pnt_from(ctx.params.at("face_point"));
        gp_Dir want_n = dir_from(ctx.params.at("face_normal"));
        double best = 1e300;
        TopoDS_Shape best_face;
        for (const auto& fid : tb->subshape_ids.at(EntityKind::Face)) {
            TopoDS_Shape fs = ctx.doc.resolve(fid);
            if (fs.IsNull() || fs.ShapeType() != TopAbs_FACE) continue;
            TopoDS_Face f = TopoDS::Face(fs);
            BRepAdaptor_Surface surf(f);
            if (surf.GetType() != GeomAbs_Plane) continue;
            gp_Dir n = surf.Plane().Axis().Direction();
            if (f.Orientation() == TopAbs_REVERSED) n.Reverse();
            if (n.Dot(want_n) < 0.95) continue;
            gp_Pnt c = surf.Plane().Location();
            // Prefer the face whose plane is closest to the stored pick point.
            double dist = std::abs(gp_Vec(c, want).Dot(n));
            // Also prefer proximity of the UV midpoint when available.
            auto mid = measure::face_midpoint(ctx.doc, fid);
            if (mid) {
                gp_Pnt m((*mid)[0], (*mid)[1], (*mid)[2]);
                dist += want.Distance(m) * 0.01;
            }
            if (dist < best) {
                best = dist;
                best_face = fs;
            }
        }
        if (best_face.IsNull()) return ctx.fail(why);
        face_shape = best_face;
    }
    TopoDS_Face face = TopoDS::Face(face_shape);
    BRepAdaptor_Surface surf(face);
    if (surf.GetType() != GeomAbs_Plane)
        return ctx.fail("only planar faces supported");
    gp_Dir normal = surf.Plane().Axis().Direction();
    if (face.Orientation() == TopAbs_REVERSED) normal.Reverse();
    double distance = num_param(ctx.params, "distance", 0.0, ctx.env);
    const double dist = std::abs(distance);
    TopoDS_Shape tool;
    TopoDS_Shape result;
    if (distance >= 0) {
        gp_Vec sweep(normal.XYZ() * dist);
        tool = BRepPrimAPI_MakePrism(face, sweep).Shape();
        result = BRepAlgoAPI_Fuse(tb->shape, tool).Shape();
    } else {
        gp_Vec inward(normal.Reversed().XYZ() * dist);
        tool = BRepPrimAPI_MakePrism(face, inward).Shape();
        result = BRepAlgoAPI_Cut(tb->shape, tool).Shape();
    }
    if (result.IsNull() || !shape::is_valid(result))
        return ctx.fail("push/pull boolean failed");
    ctx.doc.replace_body_shape(target, result);
    return true;
}

bool apply_draft(ApplyCtx& ctx) {
    if (ctx.target_inactive("target")) return true;
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(target);
    if (!tb) return ctx.fail("missing target body");
    if (!ctx.params.contains("faces") || !ctx.params["faces"].is_array() ||
        ctx.params["faces"].empty())
        return ctx.fail("no faces to draft");
    double angle_deg = num_param(ctx.params, "angle_deg", 0.0, ctx.env);
    double angle = angle_deg * M_PI / 180.0;
    gp_Dir pull = dir_from(ctx.params.at("pull_dir"));
    gp_Pln neutral(pnt_from(ctx.params.at("neutral_point")),
                   dir_from(ctx.params.at("neutral_normal")));
    BRepOffsetAPI_DraftAngle mk(tb->shape);
    for (const auto& jf : ctx.params.at("faces")) {
        TopoDS_Shape fs;
        std::string why;
        if (!resolve_topo_shape(ctx.doc, *tb, EntityKind::Face, jf, fs, &why))
            return ctx.fail(why);
        mk.Add(TopoDS::Face(fs), pull, angle, neutral);
        if (!mk.AddDone()) return ctx.fail("draft add failed");
    }
    mk.Build();
    if (!mk.IsDone()) return ctx.fail("draft failed");
    TopoDS_Shape result = mk.Shape();
    if (result.IsNull() || !shape::is_valid(result))
        return ctx.fail("draft result invalid");
    ctx.doc.replace_body_shape(target, result);
    return true;
}

}  // namespace sx::feature_ops
