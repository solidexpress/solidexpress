#include "ops.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <Geom_Circle.hxx>
#include <gp_Circ.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepAlgoAPI_Section.hxx>
#include <BRepAlgoAPI_Splitter.hxx>
#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <ShapeAnalysis_FreeBounds.hxx>
#include <TopTools_HSequenceOfShape.hxx>
#include <TopTools_ListOfShape.hxx>
#include <gp_Mat.hxx>
#include <gp_Sphere.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepBuilderAPI_GTransform.hxx>
#include <BRepBuilderAPI_NurbsConvert.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepTools.hxx>
#include <BRepTools_WireExplorer.hxx>
#include <BRepGProp.hxx>
#include <BRepFilletAPI_MakeFillet2d.hxx>
#include <BRepOffsetAPI_MakeOffset.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include "sx/curves.hpp"
#include <ShapeFix_Shape.hxx>
#include <GeomAbs_JoinType.hxx>
#include <TopTools_IndexedDataMapOfShapeListOfShape.hxx>
#include <TopoDS_Vertex.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <Poly_Triangle.hxx>
#include <Poly_Triangulation.hxx>
#include <TopLoc_Location.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <Geom_Curve.hxx>
#include <Geom_Plane.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Iterator.hxx>
#include <TopoDS_Shell.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_GTrsf.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <functional>
#include <map>
#include <set>
#include <utility>
#include <vector>

#include "sx/interop.hpp"
#include "sx/shape_utils.hpp"
#include "sx/variables.hpp"

using nlohmann::json;

namespace sx::feature_ops {
namespace {

gp_Trsf rigid_from_matrix(const double m[16], bool* uniform_ok) {
    gp_Trsf t;
    // Row-major 4x4. Linear 3x3 + translation.
    t.SetValues(m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11]);
    if (uniform_ok) {
        const double sx = std::hypot(m[0], m[4], m[8]);
        const double sy = std::hypot(m[1], m[5], m[9]);
        const double sz = std::hypot(m[2], m[6], m[10]);
        *uniform_ok = std::abs(sx - sy) < 1e-9 && std::abs(sy - sz) < 1e-9;
    }
    return t;
}

gp_GTrsf gtrsf_from_matrix(const double m[16]) {
    gp_GTrsf t;
    t.SetValue(1, 1, m[0]);
    t.SetValue(1, 2, m[1]);
    t.SetValue(1, 3, m[2]);
    t.SetValue(1, 4, m[3]);
    t.SetValue(2, 1, m[4]);
    t.SetValue(2, 2, m[5]);
    t.SetValue(2, 3, m[6]);
    t.SetValue(2, 4, m[7]);
    t.SetValue(3, 1, m[8]);
    t.SetValue(3, 2, m[9]);
    t.SetValue(3, 3, m[10]);
    t.SetValue(3, 4, m[11]);
    return t;
}

bool read_matrix(const json& p, double m[16], const std::map<std::string, double>& env) {
    if (!p.contains("matrix") || !p["matrix"].is_array() || p["matrix"].size() < 16) return false;
    for (int i = 0; i < 16; ++i) {
        m[i] = json_number(p["matrix"][i], env, 0.0);
    }
    return true;
}

gp_Pnt xform_pt(const double m[16], const gp_Pnt& p) {
    return gp_Pnt(m[0] * p.X() + m[1] * p.Y() + m[2] * p.Z() + m[3],
                  m[4] * p.X() + m[5] * p.Y() + m[6] * p.Z() + m[7],
                  m[8] * p.X() + m[9] * p.Y() + m[10] * p.Z() + m[11]);
}

std::vector<gp_Pnt> wire_vertices(const TopoDS_Wire& w, const TopoDS_Face& f) {
    std::vector<gp_Pnt> pts;
    if (w.IsNull()) return pts;
    try {
        for (BRepTools_WireExplorer ex(w, f); ex.More(); ex.Next())
            pts.push_back(BRep_Tool::Pnt(ex.CurrentVertex()));
    } catch (...) {
        for (BRepTools_WireExplorer ex(w); ex.More(); ex.Next())
            pts.push_back(BRep_Tool::Pnt(ex.CurrentVertex()));
    }
    if (pts.size() >= 2 && pts.front().Distance(pts.back()) < 1e-9) pts.pop_back();
    return pts;
}

TopoDS_Shape rebuild_affine_polyhedral(const TopoDS_Shape& s, const double m[16]) {
    if (s.IsNull()) return {};
    BRepBuilderAPI_Sewing sew(1.0e-6);
    int nfaces = 0;
    for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next()) {
        const TopoDS_Face face = TopoDS::Face(fx.Current());
        try {
            BRepAdaptor_Surface surf(face);
            if (surf.GetType() != GeomAbs_Plane) return {};
        } catch (...) {
            return {};
        }
        TopoDS_Wire outer = BRepTools::OuterWire(face);
        auto opts = wire_vertices(outer, face);
        if (opts.size() < 3) return {};
        BRepBuilderAPI_MakePolygon poly;
        for (const auto& p : opts) poly.Add(xform_pt(m, p));
        poly.Close();
        if (!poly.IsDone()) return {};
        BRepBuilderAPI_MakeFace mk(poly.Wire(), true);
        if (!mk.IsDone()) return {};
        for (TopExp_Explorer wx(face, TopAbs_WIRE); wx.More(); wx.Next()) {
            const TopoDS_Wire w = TopoDS::Wire(wx.Current());
            if (w.IsSame(outer)) continue;
            auto hpts = wire_vertices(w, face);
            if (hpts.size() < 3) continue;
            BRepBuilderAPI_MakePolygon hp;
            for (const auto& p : hpts) hp.Add(xform_pt(m, p));
            hp.Close();
            if (hp.IsDone()) mk.Add(hp.Wire());
        }
        if (!mk.IsDone() || mk.Face().IsNull()) return {};
        sew.Add(mk.Face());
        ++nfaces;
    }
    if (nfaces == 0) {
        // Planar region (2D face already handled) or empty.
        return {};
    }
    sew.Perform();
    TopoDS_Shape sewn = sew.SewedShape();
    if (sewn.IsNull()) return {};
    if (sewn.ShapeType() == TopAbs_FACE) return sewn;
    TopoDS_Shell shell;
    if (sewn.ShapeType() == TopAbs_SHELL)
        shell = TopoDS::Shell(sewn);
    else {
        for (TopExp_Explorer ex(sewn, TopAbs_SHELL); ex.More(); ex.Next()) {
            shell = TopoDS::Shell(ex.Current());
            break;
        }
    }
    if (shell.IsNull()) return sewn;
    try {
        BRepBuilderAPI_MakeSolid mk(shell);
        if (!mk.IsDone()) return sewn;
        TopoDS_Shape solid = mk.Solid();
        if (shape::volume(solid) < 0.0) solid.Reverse();
        return solid;
    } catch (...) {
        return sewn;
    }
}

TopoDS_Shape transform_shape(const TopoDS_Shape& s, const double m[16]) {
    if (s.IsNull()) return {};
    {
        std::vector<TopoDS_Shape> sols;
        for (TopExp_Explorer ex(s, TopAbs_SOLID); ex.More(); ex.Next())
            sols.push_back(ex.Current());
        if (sols.size() > 1) {
            BRep_Builder bb;
            TopoDS_Compound c;
            bb.MakeCompound(c);
            int n = 0;
            for (const auto& sol : sols) {
                TopoDS_Shape t = transform_shape(sol, m);
                if (t.IsNull()) continue;
                bb.Add(c, t);
                ++n;
            }
            if (n == 0) return {};
            if (n == 1) {
                for (TopExp_Explorer ex(c, TopAbs_SOLID); ex.More(); ex.Next())
                    return ex.Current();
            }
            return c;
        }
    }
    const double sx = std::hypot(m[0], m[4], m[8]);
    const double sy = std::hypot(m[1], m[5], m[9]);
    const double sz = std::hypot(m[2], m[6], m[10]);
    const bool non_uniform = std::abs(sx - sy) > 1e-9 || std::abs(sy - sz) > 1e-9;
    auto gtr_apply = [&](const TopoDS_Shape& src) -> TopoDS_Shape {
        try {
            BRepBuilderAPI_GTransform gtr(src, gtrsf_from_matrix(m), true);
            return gtr.IsDone() ? gtr.Shape() : TopoDS_Shape{};
        } catch (...) {
            return {};
        }
    };
    auto has_round = [](const TopoDS_Shape& src) {
        for (TopExp_Explorer fx(src, TopAbs_FACE); fx.More(); fx.Next()) {
            try {
                BRepAdaptor_Surface surf(TopoDS::Face(fx.Current()));
                const GeomAbs_SurfaceType ty = surf.GetType();
                if (ty == GeomAbs_Cylinder || ty == GeomAbs_Cone || ty == GeomAbs_Sphere ||
                    ty == GeomAbs_Torus)
                    return true;
            } catch (...) {
            }
        }
        for (TopExp_Explorer ex(src, TopAbs_EDGE); ex.More(); ex.Next()) {
            try {
                BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
                if (c.GetType() == GeomAbs_Circle) return true;
            } catch (...) {
            }
        }
        return false;
    };
    const double det = m[0] * (m[5] * m[10] - m[6] * m[9]) - m[1] * (m[4] * m[10] - m[6] * m[8]) +
                       m[2] * (m[4] * m[9] - m[5] * m[8]);
    try {
        // gp_Trsf is a direct isometry (det > 0). Reflections such as
        // scale([1,1,-1]) must go through GTransform.
        if (!non_uniform && det > 0.5) {
            bool uniform = false;
            gp_Trsf rigid = rigid_from_matrix(m, &uniform);
            BRepBuilderAPI_Transform tr(s, rigid, true);
            return tr.IsDone() ? tr.Shape() : TopoDS_Shape{};
        }
        // Faceted pyramids / boxes: rebuild from transformed vertices so
        // GTransform cannot inflate the bbox (scale of a $fn=4 cone).
        if (!has_round(s)) {
            TopoDS_Shape rebuilt = rebuild_affine_polyhedral(s, m);
            if (!rebuilt.IsNull()) return rebuilt;
            TopoDS_Shape out = gtr_apply(s);
            if (!out.IsNull()) {
                try {
                    if (shape::volume(out) < 0.0) out.Reverse();
                } catch (...) {
                }
                return out;
            }
        }
        auto fix_vol = [](TopoDS_Shape o) {
            try {
                if (!o.IsNull() && shape::volume(o) < 0.0) o.Reverse();
            } catch (...) {
            }
            return o;
        };
        TopoDS_Shape nurbs = BRepBuilderAPI_NurbsConvert(s).Shape();
        TopoDS_Shape out = gtr_apply(nurbs.IsNull() ? s : nurbs);
        if (!out.IsNull()) return fix_vol(out);
        out = gtr_apply(s);
        if (!out.IsNull()) return fix_vol(out);
        TopoDS_Shape copied = BRepBuilderAPI_Copy(s).Shape();
        return fix_vol(gtr_apply(copied.IsNull() ? s : copied));
    } catch (...) {
        try {
            TopoDS_Shape out = gtr_apply(s);
            if (!out.IsNull()) return out;
            TopoDS_Shape nurbs = BRepBuilderAPI_NurbsConvert(s).Shape();
            return gtr_apply(nurbs.IsNull() ? s : nurbs);
        } catch (...) {
            return {};
        }
    }
}

std::vector<EntityId> gather_targets(ApplyCtx& ctx) {
    std::vector<EntityId> ids;
    if (ctx.params.contains("target") && ctx.params["target"].is_string()) {
        EntityId id = ctx.find_feature_body("target");
        if (!id.is_null()) ids.push_back(id);
    }
    if (ctx.params.contains("targets") && ctx.params["targets"].is_array()) {
        for (const auto& t : ctx.params["targets"]) {
            if (!t.is_string()) continue;
            EntityId raw = EntityId::from_string(t.get<std::string>());
            const Feature* f = ctx.graph.feature(raw);
            EntityId bid = f ? f->output_body : (ctx.doc.body(raw) ? raw : EntityId{});
            if (!bid.is_null()) ids.push_back(bid);
        }
    }
    return ids;
}

bool apply_optional_steps(ApplyCtx& ctx, std::vector<EntityId>* produced) {
    if (!ctx.feature.params.contains("steps")) return true;
    return apply_nested_steps(ctx, ctx.feature.params["steps"], ctx.env, 0, produced);
}

TopoDS_Shape sew_solid(const std::vector<TopoDS_Face>& faces, double tol = 1e-6) {
    if (faces.empty()) return {};
    BRepBuilderAPI_Sewing sew(tol);
    for (const auto& f : faces) sew.Add(f);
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
    if (shell.IsNull()) return sewn;
    BRepBuilderAPI_MakeSolid mk(shell);
    if (!mk.IsDone()) return sewn;
    return mk.Solid();
}

struct V2 {
    double x = 0, y = 0;
};
struct V3 {
    double x = 0, y = 0, z = 0;
};

double cross2(const V2& o, const V2& a, const V2& b) {
    return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
}

std::vector<V2> hull2(std::vector<V2> pts) {
    if (pts.size() < 2) return pts;
    std::sort(pts.begin(), pts.end(), [](const V2& a, const V2& b) {
        return a.x < b.x || (a.x == b.x && a.y < b.y);
    });
    pts.erase(std::unique(pts.begin(), pts.end(),
                          [](const V2& a, const V2& b) {
                              return std::abs(a.x - b.x) < 1e-12 && std::abs(a.y - b.y) < 1e-12;
                          }),
              pts.end());
    std::vector<V2> lo, hi;
    for (const auto& p : pts) {
        while (lo.size() >= 2 && cross2(lo[lo.size() - 2], lo.back(), p) <= 0) lo.pop_back();
        lo.push_back(p);
    }
    for (int i = static_cast<int>(pts.size()) - 1; i >= 0; --i) {
        const auto& p = pts[static_cast<size_t>(i)];
        while (hi.size() >= 2 && cross2(hi[hi.size() - 2], hi.back(), p) <= 0) hi.pop_back();
        hi.push_back(p);
    }
    lo.pop_back();
    hi.pop_back();
    lo.insert(lo.end(), hi.begin(), hi.end());
    return lo;
}

V3 cross3(const V3& a, const V3& b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
double dot3(const V3& a, const V3& b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
V3 sub3(const V3& a, const V3& b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }

struct Face3 {
    int a, b, c;
};

std::vector<Face3> hull3(const std::vector<V3>& pts) {
    std::vector<Face3> faces;
    const int n = static_cast<int>(pts.size());
    if (n < 4) return faces;
    int i0 = 0, i1 = 1, i2 = 2, i3 = 3;
    double best_vol = -1.0;
    const int cap = std::min(n, 28);
    for (int a = 0; a < cap; ++a) {
        for (int b = a + 1; b < cap; ++b) {
            for (int c = b + 1; c < cap; ++c) {
                V3 nrm0 = cross3(sub3(pts[b], pts[a]), sub3(pts[c], pts[a]));
                for (int d = c + 1; d < n; ++d) {
                    const double v = std::abs(dot3(nrm0, sub3(pts[d], pts[a])));
                    if (v > best_vol) {
                        best_vol = v;
                        i0 = a;
                        i1 = b;
                        i2 = c;
                        i3 = d;
                    }
                }
            }
        }
    }
    V3 nrm = cross3(sub3(pts[i1], pts[i0]), sub3(pts[i2], pts[i0]));
    if (dot3(nrm, sub3(pts[i3], pts[i0])) > 0) std::swap(i2, i3);
    faces.push_back({i0, i1, i2});
    faces.push_back({i0, i3, i1});
    faces.push_back({i0, i2, i3});
    faces.push_back({i1, i3, i2});
    auto visible = [&](const Face3& f, int pi) {
        V3 nrmf = cross3(sub3(pts[f.b], pts[f.a]), sub3(pts[f.c], pts[f.a]));
        return dot3(nrmf, sub3(pts[pi], pts[f.a])) > 1e-8;
    };
    for (int pi = 0; pi < n; ++pi) {
        if (pi == i0 || pi == i1 || pi == i2 || pi == i3) continue;
        std::vector<int> vis;
        for (int fi = 0; fi < static_cast<int>(faces.size()); ++fi) {
            if (visible(faces[static_cast<size_t>(fi)], pi)) vis.push_back(fi);
        }
        if (vis.empty()) continue;
        std::map<std::pair<int, int>, int> edge;
        auto add_e = [&](int a, int b) {
            auto key = std::make_pair(a, b);
            auto rev = std::make_pair(b, a);
            if (edge[rev]) {
                edge[rev] = 0;
                return;
            }
            edge[key] = 1;
        };
        for (int fi : vis) {
            const Face3& f = faces[static_cast<size_t>(fi)];
            add_e(f.a, f.b);
            add_e(f.b, f.c);
            add_e(f.c, f.a);
        }
        std::sort(vis.begin(), vis.end(), std::greater<int>());
        for (int fi : vis) faces.erase(faces.begin() + fi);
        for (const auto& e : edge) {
            if (e.second) faces.push_back({e.first.first, e.first.second, pi});
        }
    }
    return faces;
}

TopoDS_Face make_tri(const gp_Pnt& a, const gp_Pnt& b, const gp_Pnt& c) {
    BRepBuilderAPI_MakePolygon poly;
    poly.Add(a);
    poly.Add(b);
    poly.Add(c);
    poly.Close();
    if (!poly.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(poly.Wire(), true);
    if (!face.IsDone()) return {};
    return face.Face();
}

}  // namespace

TopoDS_Wire first_wire(const TopoDS_Shape& s) {
    if (s.IsNull()) return {};
    if (s.ShapeType() == TopAbs_WIRE) return TopoDS::Wire(s);
    for (TopExp_Explorer ex(s, TopAbs_WIRE); ex.More(); ex.Next())
        return TopoDS::Wire(ex.Current());
    return {};
}

bool xy_circle_of(const TopoDS_Shape& s, double* cx, double* cy, double* r) {
    TopoDS_Edge only;
    int n = 0;
    for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next()) {
        only = TopoDS::Edge(ex.Current());
        ++n;
        if (n > 1) return false;
    }
    if (n != 1 || only.IsNull()) return false;
    try {
        BRepAdaptor_Curve c(only);
        if (c.GetType() != GeomAbs_Circle) return false;
        gp_Circ circ = c.Circle();
        if (std::abs(std::abs(circ.Axis().Direction().Z()) - 1.0) > 1e-6) return false;
        const double rad = circ.Radius();
        if (cx) *cx = circ.Location().X();
        if (cy) *cy = circ.Location().Y();
        if (r) *r = rad;
        return rad > 1e-12;
    } catch (...) {
        return false;
    }
}

TopoDS_Shape xy_disk(double cx, double cy, double r) {
    if (r <= 1e-12) return {};
    gp_Circ circ(gp_Ax2(gp_Pnt(cx, cy, 0), gp_Dir(0, 0, 1)), r);
    BRepBuilderAPI_MakeEdge edge(circ);
    BRepBuilderAPI_MakeWire wire(edge.Edge());
    if (!wire.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(wire.Wire(), true);
    return face.IsDone() ? TopoDS_Shape(face.Face()) : TopoDS_Shape{};
}

TopoDS_Shape xy_annulus(double cx, double cy, double r_out, double r_in) {
    if (r_out <= 1e-12) return {};
    if (r_in <= 1e-12) return xy_disk(cx, cy, r_out);
    if (r_in >= r_out - 1e-12) return {};
    gp_Pln pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
    gp_Circ co(gp_Ax2(gp_Pnt(cx, cy, 0), gp_Dir(0, 0, 1)), r_out);
    gp_Circ ci(gp_Ax2(gp_Pnt(cx, cy, 0), gp_Dir(0, 0, 1)), r_in);
    BRepBuilderAPI_MakeWire wo(BRepBuilderAPI_MakeEdge(co).Edge());
    BRepBuilderAPI_MakeWire wi(BRepBuilderAPI_MakeEdge(ci).Edge());
    if (!wo.IsDone() || !wi.IsDone()) return {};
    BRepBuilderAPI_MakeFace mk(pln, wo.Wire());
    if (!mk.IsDone()) return {};
    mk.Add(wi.Wire());
    return mk.IsDone() ? TopoDS_Shape(mk.Face()) : TopoDS_Shape{};
}

std::vector<gp_Pnt> sample_wire_points(const TopoDS_Wire& wire, int per_edge) {
    std::vector<gp_Pnt> pts;
    if (wire.IsNull()) return pts;
    const int n = std::max(2, per_edge);
    auto push = [&](const gp_Pnt& p) {
        if (!pts.empty() && pts.back().Distance(p) < 1e-9) return;
        pts.push_back(p);
    };
    for (TopExp_Explorer ex(wire, TopAbs_EDGE); ex.More(); ex.Next()) {
        try {
            BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
            for (int s = 0; s <= n; ++s) {
                const double t = static_cast<double>(s) / n;
                const double u = c.FirstParameter() + t * (c.LastParameter() - c.FirstParameter());
                push(c.Value(u));
            }
        } catch (...) {
        }
    }
    if (pts.size() > 2 && pts.front().Distance(pts.back()) < 1e-9) pts.pop_back();
    return pts;
}

TopoDS_Shape offset_profile_2d(const TopoDS_Shape& profile, double r, const std::string& join_type) {
    if (profile.IsNull()) return {};
    auto face_of = [](const TopoDS_Wire& w) -> TopoDS_Shape {
        if (w.IsNull()) return {};
        BRepBuilderAPI_MakeFace face(w, true);
        return face.IsDone() ? TopoDS_Shape(face.Face()) : TopoDS_Shape{};
    };
    GeomAbs_JoinType jt = GeomAbs_Arc;
    if (join_type == "miter" || join_type == "chamfer" || join_type == "intersection")
        jt = GeomAbs_Intersection;

    std::vector<TopoDS_Shape> src_faces;
    for (TopExp_Explorer fx(profile, TopAbs_FACE); fx.More(); fx.Next()) {
        src_faces.push_back(fx.Current());
    }
    if (src_faces.empty()) {
        TopoDS_Wire wire = first_wire(profile);
        if (wire.IsNull()) {
            for (TopExp_Explorer ex(profile, TopAbs_EDGE); ex.More(); ex.Next()) {
                BRepBuilderAPI_MakeWire mk;
                mk.Add(TopoDS::Edge(ex.Current()));
                if (mk.IsDone()) wire = mk.Wire();
                break;
            }
        }
        if (wire.IsNull()) return {};
        TopoDS_Shape f = face_of(wire);
        if (!f.IsNull()) src_faces.push_back(f);
    }
    if (src_faces.empty()) return {};
    if (std::abs(r) <= 1e-15) {
        if (src_faces.size() == 1) return src_faces[0];
        return planar_xy_boolean("union", src_faces);
    }

    auto offset_polyline = [&](const TopoDS_Shape& face) -> TopoDS_Shape {
        std::vector<std::vector<gp_Pnt>> loops;
        auto add_wire = [&](const TopoDS_Wire& w) {
            auto lp = sample_wire_points(w, 1);
            if (lp.size() > 64) {
                std::vector<gp_Pnt> thin;
                const size_t step = lp.size() / 48;
                for (size_t i = 0; i < lp.size(); i += std::max<size_t>(1, step))
                    thin.push_back(lp[i]);
                lp.swap(thin);
            }
            if (lp.size() >= 3) loops.push_back(std::move(lp));
        };
        int nw = 0;
        for (TopExp_Explorer ex(face, TopAbs_WIRE); ex.More(); ex.Next()) {
            add_wire(TopoDS::Wire(ex.Current()));
            ++nw;
        }
        if (nw == 0) {
            TopoDS_Wire w = first_wire(face);
            if (!w.IsNull()) add_wire(w);
        }
        if (loops.empty()) return {};
        auto off_loop = [&](const std::vector<gp_Pnt>& pts) -> std::vector<gp_Pnt> {
            const size_t n = pts.size();
            if (n < 3) return {};
            std::vector<gp_Pnt> out;
            out.reserve(n);
            auto perp = [](double dx, double dy) {
                const double L = std::hypot(dx, dy);
                if (L < 1e-15) return std::pair<double, double>{0.0, 0.0};
                return std::pair<double, double>{dy / L, -dx / L};
            };
            for (size_t i = 0; i < n; ++i) {
                const gp_Pnt& p0 = pts[(i + n - 1) % n];
                const gp_Pnt& p1 = pts[i];
                const gp_Pnt& p2 = pts[(i + 1) % n];
                auto n1 = perp(p1.X() - p0.X(), p1.Y() - p0.Y());
                auto n2 = perp(p2.X() - p1.X(), p2.Y() - p1.Y());
                const double det = n1.first * n2.second - n1.second * n2.first;
                double dx = 0, dy = 0;
                if (std::abs(det) < 1e-12) {
                    dx = r * n1.first;
                    dy = r * n1.second;
                } else {
                    dx = r * (n2.second - n1.second) / det;
                    dy = r * (n1.first - n2.first) / det;
                }
                const double lim = std::abs(r) * 12.0 + 1e-6;
                if (dx * dx + dy * dy > lim * lim) {
                    dx = r * n1.first;
                    dy = r * n1.second;
                }
                out.emplace_back(p1.X() + dx, p1.Y() + dy, 0);
            }
            return out;
        };
        std::vector<std::vector<gp_Pnt>> ol;
        for (const auto& lp : loops) {
            auto o = off_loop(lp);
            if (o.size() >= 3) ol.push_back(std::move(o));
        }
        if (ol.empty()) return {};
        if (join_type == "chamfer" && std::abs(r) > 1e-12) {
            auto chamfer_loop = [&](const std::vector<gp_Pnt>& pts) {
                const size_t n = pts.size();
                if (n < 3) return pts;
                const double d = std::abs(r);
                std::vector<gp_Pnt> out;
                out.reserve(n * 2);
                for (size_t i = 0; i < n; ++i) {
                    const gp_Pnt& p0 = pts[(i + n - 1) % n];
                    const gp_Pnt& p1 = pts[i];
                    const gp_Pnt& p2 = pts[(i + 1) % n];
                    const double l1 = p0.Distance(p1);
                    const double l2 = p1.Distance(p2);
                    if (l1 < 1e-12 || l2 < 1e-12) continue;
                    const double t1 = std::min(d, 0.49 * l1);
                    const double t2 = std::min(d, 0.49 * l2);
                    gp_Pnt a(p1.X() - (p1.X() - p0.X()) / l1 * t1,
                             p1.Y() - (p1.Y() - p0.Y()) / l1 * t1, 0);
                    gp_Pnt b(p1.X() + (p2.X() - p1.X()) / l2 * t2,
                             p1.Y() + (p2.Y() - p1.Y()) / l2 * t2, 0);
                    if (out.empty() || out.back().Distance(a) > 1e-9) out.push_back(a);
                    if (a.Distance(b) > 1e-9) out.push_back(b);
                }
                return out;
            };
            for (auto& lp : ol) lp = chamfer_loop(lp);
        }
        try {
            return planar_face_from_loops(ol);
        } catch (...) {
            return {};
        }
    };
    auto offset_one = [&](const TopoDS_Shape& face) -> TopoDS_Shape {
        double cx = 0, cy = 0, cr = 0;
        if (xy_circle_of(face, &cx, &cy, &cr)) {
            const double nr = cr + r;
            if (nr > 1e-9) return xy_disk(cx, cy, nr);
            return {};
        }
        if (join_type == "chamfer") {
            try {
                TopoDS_Shape poly = offset_polyline(face);
                if (!poly.IsNull()) return poly;
            } catch (...) {
            }
        }
        TopoDS_Face f;
        for (TopExp_Explorer fx(face, TopAbs_FACE); fx.More(); fx.Next()) {
            f = TopoDS::Face(fx.Current());
            break;
        }
        auto from_offset_shape = [&](const TopoDS_Shape& s) -> TopoDS_Shape {
            if (s.IsNull()) return {};
            std::vector<TopoDS_Shape> faces;
            for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next())
                faces.push_back(fx.Current());
            if (!faces.empty()) {
                if (faces.size() == 1) return faces[0];
                return planar_xy_boolean("union", faces);
            }
            std::vector<std::vector<gp_Pnt>> loops;
            for (TopExp_Explorer ex(s, TopAbs_WIRE); ex.More(); ex.Next()) {
                auto lp = sample_wire_points(TopoDS::Wire(ex.Current()), 12);
                if (lp.size() >= 3) loops.push_back(std::move(lp));
            }
            if (loops.empty()) return {};
            return planar_face_from_loops(loops);
        };
        int nedge = 0;
        for (TopExp_Explorer ex(face, TopAbs_EDGE); ex.More(); ex.Next()) ++nedge;
        if (nedge > 8) {
            try {
                TopoDS_Shape poly = offset_polyline(face);
                if (!poly.IsNull()) return poly;
            } catch (...) {
            }
            return {};
        }
        auto face_of_offset_wire = [](const TopoDS_Shape& s) -> TopoDS_Shape {
            TopoDS_Wire ow = first_wire(s);
            if (ow.IsNull()) return {};
            BRepBuilderAPI_MakeFace mk(ow, true);
            return mk.IsDone() ? TopoDS_Shape(mk.Face()) : TopoDS_Shape{};
        };
        if (!f.IsNull()) {
            try {
                BRepOffsetAPI_MakeOffset mk(f, jt);
                mk.Perform(r);
                if (mk.IsDone()) {
                    TopoDS_Shape o = face_of_offset_wire(mk.Shape());
                    if (o.IsNull()) o = from_offset_shape(mk.Shape());
                    if (!o.IsNull()) return o;
                }
            } catch (...) {
            }
        }
        TopoDS_Wire w = first_wire(face);
        if (w.IsNull()) return {};
        try {
            BRepOffsetAPI_MakeOffset mk(w, jt);
            mk.Perform(r);
            if (mk.IsDone()) {
                TopoDS_Shape o = face_of_offset_wire(mk.Shape());
                if (o.IsNull()) o = from_offset_shape(mk.Shape());
                if (!o.IsNull()) return o;
            }
        } catch (...) {
        }
        return offset_polyline(face);
    };

    std::vector<TopoDS_Shape> out;
    for (const auto& f : src_faces) {
        TopoDS_Shape o = offset_one(f);
        if (!o.IsNull()) out.push_back(o);
    }
    if (out.empty()) return {};
    TopoDS_Shape acc = out.size() == 1 ? out[0] : planar_xy_boolean("union", out);
    if (acc.IsNull()) return {};
    int nedge = 0;
    for (TopExp_Explorer ex(acc, TopAbs_EDGE); ex.More(); ex.Next()) {
        ++nedge;
        if (nedge > 16) break;
    }
    if (nedge > 16) {
        try {
            ShapeFix_Shape fx(acc);
            fx.Perform();
            if (!fx.Shape().IsNull()) acc = fx.Shape();
        } catch (...) {
        }
    }
    return acc;
}

std::vector<gp_Pnt> shape_vertices(const TopoDS_Shape& s) {
    std::vector<gp_Pnt> out;
    if (s.IsNull()) return out;
    for (TopExp_Explorer ex(s, TopAbs_VERTEX); ex.More(); ex.Next()) {
        out.push_back(BRep_Tool::Pnt(TopoDS::Vertex(ex.Current())));
    }
    return out;
}

std::vector<gp_Pnt> sample_shape_points(const TopoDS_Shape& s, int per_edge = 24) {
    std::vector<gp_Pnt> out = shape_vertices(s);
    if (s.IsNull()) return out;
    for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next()) {
        TopoDS_Edge e = TopoDS::Edge(ex.Current());
        if (e.IsNull()) continue;
        try {
            BRepAdaptor_Curve c(e);
            if (c.GetType() == GeomAbs_Line) continue;
            const double u0 = c.FirstParameter();
            const double u1 = c.LastParameter();
            const int n = std::max(2, per_edge);
            for (int i = 0; i <= n; ++i) {
                const double t = static_cast<double>(i) / static_cast<double>(n);
                out.push_back(c.Value(u0 + (u1 - u0) * t));
            }
        } catch (...) {
        }
    }
    return out;
}

namespace {

void add_sphere_samples(std::vector<gp_Pnt>& out, const gp_Pnt& c, double r, int ring) {
    if (r <= 1e-12) {
        out.push_back(c);
        return;
    }
    const double pi = 3.14159265358979323846;
    const int nlat = std::max(4, ring / 3);
    const int nlon = std::max(8, ring);
    for (int iz = 0; iz <= nlat; ++iz) {
        const double a = (-0.5 + static_cast<double>(iz) / static_cast<double>(nlat)) * pi;
        const double cz = std::sin(a);
        const double cr = std::cos(a);
        const int n = (iz == 0 || iz == nlat) ? 1 : nlon;
        for (int k = 0; k < n; ++k) {
            const double t = static_cast<double>(k) / static_cast<double>(n) * 2.0 * pi;
            out.push_back(gp_Pnt(c.X() + r * cr * std::cos(t), c.Y() + r * cr * std::sin(t),
                                 c.Z() + r * cz));
        }
    }
}

void add_analytic_face_samples(std::vector<gp_Pnt>& out, const TopoDS_Face& face, int ring) {
    try {
        BRepAdaptor_Surface surf(face);
        const GeomAbs_SurfaceType ty = surf.GetType();
        if (ty == GeomAbs_Sphere) {
            gp_Sphere sp = surf.Sphere();
            add_sphere_samples(out, sp.Location(), sp.Radius(), ring);
            return;
        }
        // Cylinder / cone keep circular-edge samples from sample_shape_points;
        // OCCT v-parameter radius is easy to get wrong and inflates minkowski.
    } catch (...) {
    }
}

std::vector<gp_Pnt> unique_hull_vertices(const std::vector<gp_Pnt>& pts) {
    std::vector<V3> p;
    p.reserve(pts.size());
    for (const auto& q : pts) p.push_back({q.X(), q.Y(), q.Z()});
    std::vector<V3> uniq;
    for (const auto& v : p) {
        bool dup = false;
        for (const auto& u : uniq) {
            if (std::hypot(v.x - u.x, v.y - u.y, v.z - u.z) < 1e-6) {
                dup = true;
                break;
            }
        }
        if (!dup) uniq.push_back(v);
    }
    if (uniq.size() < 4) {
        std::vector<gp_Pnt> out;
        for (const auto& v : uniq) out.push_back(gp_Pnt(v.x, v.y, v.z));
        return out;
    }
    auto faces = hull3(uniq);
    std::vector<char> used(uniq.size(), 0);
    for (const auto& f : faces) {
        if (f.a >= 0 && f.a < static_cast<int>(uniq.size())) used[static_cast<size_t>(f.a)] = 1;
        if (f.b >= 0 && f.b < static_cast<int>(uniq.size())) used[static_cast<size_t>(f.b)] = 1;
        if (f.c >= 0 && f.c < static_cast<int>(uniq.size())) used[static_cast<size_t>(f.c)] = 1;
    }
    std::vector<gp_Pnt> out;
    for (size_t i = 0; i < uniq.size(); ++i) {
        if (used[i]) out.push_back(gp_Pnt(uniq[i].x, uniq[i].y, uniq[i].z));
    }
    if (out.size() < 4) {
        for (const auto& v : uniq) out.push_back(gp_Pnt(v.x, v.y, v.z));
    }
    return out;
}

TopoDS_Shape fuse_planar(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op;
    TopTools_ListOfShape args, tools;
    args.Append(a);
    tools.Append(b);
    op.SetArguments(args);
    op.SetTools(tools);
    op.SetFuzzyValue(1.0e-4);
    op.Build();
    if (op.IsDone() && !op.Shape().IsNull()) return op.Shape();
    BRep_Builder bb;
    TopoDS_Compound c;
    bb.MakeCompound(c);
    bb.Add(c, a);
    bb.Add(c, b);
    return c;
}

TopoDS_Shape boolean_planar(const std::string& opname, const TopoDS_Shape& a,
                            const TopoDS_Shape& b) {
    if (a.IsNull()) return {};
    if (b.IsNull()) return a;
    double ax = 0, ay = 0, ar = 0, bx = 0, by = 0, br = 0;
    if (xy_circle_of(a, &ax, &ay, &ar) && xy_circle_of(b, &bx, &by, &br) &&
        std::hypot(ax - bx, ay - by) < 1e-6) {
        if (opname == "difference" || opname == "cut" || opname == "cut_compound")
            return xy_annulus(ax, ay, ar, br);
        if (opname == "intersection" || opname == "common")
            return xy_disk(ax, ay, std::min(ar, br));
        return xy_disk(ax, ay, std::max(ar, br));
    }
    auto face_with_hole = [](const TopoDS_Shape& outer, const TopoDS_Shape& hole) -> TopoDS_Shape {
        TopoDS_Wire ow = first_wire(outer);
        TopoDS_Wire iw = first_wire(hole);
        if (ow.IsNull() || iw.IsNull()) return {};
        try {
            gp_Pln pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
            BRepBuilderAPI_MakeFace mk(pln, ow);
            if (!mk.IsDone()) return {};
            mk.Add(iw);
            if (mk.IsDone() && !mk.Face().IsNull()) return mk.Face();
        } catch (...) {
        }
        return {};
    };
    TopTools_ListOfShape args, tools;
    args.Append(a);
    tools.Append(b);
    auto run = [&](auto&& op) -> TopoDS_Shape {
        op.SetArguments(args);
        op.SetTools(tools);
        op.SetFuzzyValue(1.0e-4);
        op.Build();
        if (op.IsDone() && !op.Shape().IsNull()) return op.Shape();
        return {};
    };
    if (opname == "difference" || opname == "cut" || opname == "cut_compound") {
        BRepAlgoAPI_Cut op;
        TopoDS_Shape cut = run(op);
        if (!cut.IsNull()) return cut;
        return face_with_hole(a, b);
    }
    if (opname == "intersection" || opname == "common") {
        BRepAlgoAPI_Common op;
        return run(op);
    }
    BRepAlgoAPI_Fuse op;
    return run(op);
}

TopoDS_Shape flatten_to_xy(const TopoDS_Shape& s) {
    if (s.IsNull()) return {};
    TopoDS_Shape acc;
    int nfaces = 0;
    for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next()) {
        TopoDS_Face f = TopoDS::Face(fx.Current());
        if (f.IsNull()) continue;
        ++nfaces;
        try {
            BRepAdaptor_Surface surf(f);
            if (surf.GetType() == GeomAbs_Plane) {
                gp_Pln pl = surf.Plane();
                gp_Dir n = pl.Axis().Direction();
                if (n.Z() < -1e-9) f.Reverse();
                const double z = pl.Location().Z();
                if (std::abs(std::abs(n.Z()) - 1.0) < 1e-6 && std::abs(z) > 1e-9) {
                    gp_Trsf tr;
                    tr.SetTranslation(gp_Vec(0, 0, -z));
                    TopoDS_Shape t = BRepBuilderAPI_Transform(f, tr, true).Shape();
                    if (!t.IsNull()) f = TopoDS::Face(t);
                }
            }
        } catch (...) {
        }
        double area = 0.0;
        try {
            area = std::abs(shape::area(f));
        } catch (...) {
            area = 0.0;
        }
        if (area < 1e-10) continue;
        acc = acc.IsNull() ? TopoDS_Shape(f) : fuse_planar(acc, f);
    }
    if (!acc.IsNull()) return acc;
    if (nfaces == 0) {
        Handle(TopTools_HSequenceOfShape) seq = new TopTools_HSequenceOfShape();
        for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next()) seq->Append(ex.Current());
        if (!seq->IsEmpty()) {
            Handle(TopTools_HSequenceOfShape) closed = new TopTools_HSequenceOfShape();
            ShapeAnalysis_FreeBounds::ConnectEdgesToWires(seq, 1e-6, Standard_False, closed);
            for (int i = 1; !closed.IsNull() && i <= closed->Length(); ++i) {
                BRepBuilderAPI_MakeFace mk(TopoDS::Wire(closed->Value(i)), true);
                if (mk.IsDone()) acc = acc.IsNull() ? TopoDS_Shape(mk.Face()) : fuse_planar(acc, mk.Face());
            }
        }
    }
    return acc;
}

}  // namespace

std::vector<gp_Pnt> extreme_hull_points(const TopoDS_Shape& s, int ring) {
    if (s.IsNull()) return {};
    const int analytic_ring = std::max(8, std::min(ring, 24));
    std::vector<gp_Pnt> analytic;
    for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next())
        add_analytic_face_samples(analytic, TopoDS::Face(fx.Current()), analytic_ring);
    if (!analytic.empty()) {
        auto verts = shape_vertices(s);
        analytic.insert(analytic.end(), verts.begin(), verts.end());
        return unique_hull_vertices(analytic);
    }
    // Non-analytic tessellation stays coarse so hull-of-many-children stays fast.
    return unique_hull_vertices(sample_shape_points(s, 8));
}

bool shape_is_planar_region(const TopoDS_Shape& s) {
    if (s.IsNull()) return false;
    if (shape::count(s).solids >= 1) {
        try {
            if (std::abs(shape::volume(s)) > 1.0e-9) return false;
        } catch (...) {
        }
    }
    try {
        return std::abs(shape::area(s)) > 1.0e-8;
    } catch (...) {
        return false;
    }
}

TopoDS_Shape planar_xy_boolean(const std::string& op, const std::vector<TopoDS_Shape>& faces) {
    std::vector<TopoDS_Shape> flat;
    for (const auto& f : faces) {
        TopoDS_Shape p = flatten_to_xy(f);
        if (!p.IsNull()) flat.push_back(p);
    }
    if (flat.empty()) return {};
    TopoDS_Shape acc = flat[0];
    for (size_t i = 1; i < flat.size(); ++i) {
        acc = boolean_planar(op, acc, flat[i]);
        if (acc.IsNull()) return {};
    }
    return acc;
}

TopoDS_Shape combine_planar_profiles(const std::vector<TopoDS_Shape>& faces) {
    return planar_xy_boolean("union", faces);
}

namespace {

double loop_signed_area(const std::vector<gp_Pnt>& p) {
    double a = 0;
    const size_t n = p.size();
    for (size_t i = 0; i < n; ++i) {
        const gp_Pnt& b = p[(i + 1) % n];
        a += p[i].X() * b.Y() - b.X() * p[i].Y();
    }
    return 0.5 * a;
}

bool loop_contains(const std::vector<gp_Pnt>& poly, double x, double y) {
    bool in = false;
    const size_t n = poly.size();
    for (size_t i = 0, j = n - 1; i < n; j = i++) {
        const double yi = poly[i].Y(), yj = poly[j].Y();
        const double xi = poly[i].X(), xj = poly[j].X();
        if (((yi > y) != (yj > y)) &&
            (x < (xj - xi) * (y - yi) / (yj - yi + 1e-30) + xi))
            in = !in;
    }
    return in;
}

TopoDS_Wire loop_wire(const std::vector<gp_Pnt>& pts, bool reverse) {
    BRepBuilderAPI_MakePolygon poly;
    if (reverse) {
        for (int i = static_cast<int>(pts.size()) - 1; i >= 0; --i)
            poly.Add(pts[static_cast<size_t>(i)]);
    } else {
        for (const auto& p : pts) poly.Add(p);
    }
    poly.Close();
    if (!poly.IsDone()) return {};
    return poly.Wire();
}

}  // namespace

TopoDS_Shape planar_face_from_loops(const std::vector<std::vector<gp_Pnt>>& loops) {
    struct L {
        std::vector<gp_Pnt> pts;
        double area = 0;
        int parent = -1;
    };
    std::vector<L> ls;
    for (const auto& lp : loops) {
        if (lp.size() < 3) continue;
        L x;
        x.pts = lp;
        x.area = loop_signed_area(lp);
        ls.push_back(std::move(x));
    }
    if (ls.empty()) return {};
    for (size_t i = 0; i < ls.size(); ++i) {
        double cx = 0, cy = 0;
        for (const auto& p : ls[i].pts) {
            cx += p.X();
            cy += p.Y();
        }
        cx /= static_cast<double>(ls[i].pts.size());
        cy /= static_cast<double>(ls[i].pts.size());
        int parent = -1;
        double best = 1e300;
        for (size_t j = 0; j < ls.size(); ++j) {
            if (i == j) continue;
            if (std::abs(ls[j].area) <= std::abs(ls[i].area) + 1e-12) continue;
            if (!loop_contains(ls[j].pts, cx, cy)) continue;
            const double a = std::abs(ls[j].area);
            if (a < best) {
                best = a;
                parent = static_cast<int>(j);
            }
        }
        ls[i].parent = parent;
    }
    std::vector<TopoDS_Shape> faces;
    for (size_t i = 0; i < ls.size(); ++i) {
        if (ls[i].parent >= 0) continue;
        const double oa = ls[i].area;
        TopoDS_Wire ow = loop_wire(ls[i].pts, oa < 0);
        if (ow.IsNull()) continue;
        const gp_Pln pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
        BRepBuilderAPI_MakeFace mk(pln, ow);
        if (!mk.IsDone()) {
            BRepBuilderAPI_MakeFace mk2(ow, true);
            if (!mk2.IsDone()) continue;
            for (size_t j = 0; j < ls.size(); ++j) {
                if (ls[j].parent != static_cast<int>(i)) continue;
                const double ha = ls[j].area;
                TopoDS_Wire hw = loop_wire(ls[j].pts, ha > 0);
                if (!hw.IsNull()) mk2.Add(hw);
            }
            if (mk2.IsDone() && !mk2.Face().IsNull()) faces.push_back(mk2.Face());
            continue;
        }
        for (size_t j = 0; j < ls.size(); ++j) {
            if (ls[j].parent != static_cast<int>(i)) continue;
            const double ha = ls[j].area;
            // Outer is forced CCW; holes must be CW (opposite), independent
            // of the source winding (TTF vs OpenSCAD polygon).
            TopoDS_Wire hw = loop_wire(ls[j].pts, ha > 0);
            if (!hw.IsNull()) mk.Add(hw);
        }
        if (mk.IsDone() && !mk.Face().IsNull()) faces.push_back(mk.Face());
    }
    if (faces.empty()) return {};
    if (faces.size() == 1) return faces[0];
    return planar_xy_boolean("union", faces);
}

TopoDS_Shape convex_hull_2d(const std::vector<gp_Pnt>& pts) {
    std::vector<V2> p;
    p.reserve(pts.size());
    double z = 0;
    for (const auto& q : pts) {
        p.push_back({q.X(), q.Y()});
        z += q.Z();
    }
    if (!pts.empty()) z /= static_cast<double>(pts.size());
    auto h = hull2(p);
    if (h.size() < 3) return {};
    BRepBuilderAPI_MakePolygon poly;
    for (const auto& v : h) poly.Add(gp_Pnt(v.x, v.y, z));
    poly.Close();
    if (!poly.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(poly.Wire(), true);
    if (!face.IsDone()) return {};
    return face.Face();
}

TopoDS_Shape convex_hull_3d(const std::vector<gp_Pnt>& pts) {
    std::vector<V3> p;
    p.reserve(pts.size());
    for (const auto& q : pts) p.push_back({q.X(), q.Y(), q.Z()});
    // Dedup
    std::vector<V3> uniq;
    for (const auto& v : p) {
        bool dup = false;
        for (const auto& u : uniq) {
            if (std::hypot(v.x - u.x, v.y - u.y, v.z - u.z) < 1e-6) {
                dup = true;
                break;
            }
        }
        if (!dup) uniq.push_back(v);
    }
    if (uniq.size() < 4) {
        if (uniq.size() == 3) {
            auto f = make_tri(gp_Pnt(uniq[0].x, uniq[0].y, uniq[0].z),
                              gp_Pnt(uniq[1].x, uniq[1].y, uniq[1].z),
                              gp_Pnt(uniq[2].x, uniq[2].y, uniq[2].z));
            return f;
        }
        return {};
    }
    auto faces = hull3(uniq);
    std::vector<TopoDS_Face> ofaces;
    for (const auto& f : faces) {
        TopoDS_Face tf =
            make_tri(gp_Pnt(uniq[f.a].x, uniq[f.a].y, uniq[f.a].z),
                     gp_Pnt(uniq[f.b].x, uniq[f.b].y, uniq[f.b].z),
                     gp_Pnt(uniq[f.c].x, uniq[f.c].y, uniq[f.c].z));
        if (!tf.IsNull()) ofaces.push_back(tf);
    }
    TopoDS_Shape solid = sew_solid(ofaces, 1e-6);
    if (solid.IsNull() || shape::count(solid).solids < 1) solid = sew_solid(ofaces, 1e-4);
    if (solid.IsNull() || shape::count(solid).solids < 1) solid = sew_solid(ofaces, 1e-3);
    return solid;
}

TopoDS_Shape twisted_tapered_prism(const TopoDS_Shape& profile, const gp_Vec& travel,
                                   double twist_deg, double scale_x, double scale_y, int slices) {
    if (profile.IsNull()) return {};
    if (std::abs(twist_deg) < 1e-12 && std::abs(scale_x - 1.0) < 1e-12 &&
        std::abs(scale_y - 1.0) < 1e-12)
        return {};
    const double len = travel.Magnitude();
    if (len < 1e-12) return {};
    gp_Dir dir(travel);
    // OpenSCAD twists about the 2D origin (typically +Z through 0,0), not the
    // profile centroid. Off-origin circles become a helix, not a cylinder.
    gp_Ax1 axis(gp_Pnt(0, 0, 0), dir);
    const gp_Pnt origin(0, 0, 0);

    auto section_at = [&](double t) -> TopoDS_Shape {
        gp_Trsf tr;
        tr.SetTranslation(travel * t);
        gp_Trsf rot;
        // OpenSCAD: twist > 0 is clockwise looking down +Z = −radians about +Z.
        rot.SetRotation(axis, (-twist_deg * t) * 3.14159265358979323846 / 180.0);
        const double sx = 1.0 + (scale_x - 1.0) * t;
        const double sy = 1.0 + (scale_y - 1.0) * t;
        gp_Trsf both = tr;
        both.Multiply(rot);
        const bool apex = std::abs(sx) < 1e-9 && std::abs(sy) < 1e-9;
        if (apex) {
            gp_Pnt tip = origin.Transformed(both);
            return BRepBuilderAPI_MakeVertex(tip).Vertex();
        }
        TopoDS_Shape sec = profile;
        if (std::abs(sx - 1.0) > 1e-12 || std::abs(sy - 1.0) > 1e-12) {
            double sm[16] = {sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1};
            try {
                sec = BRepBuilderAPI_GTransform(sec, gtrsf_from_matrix(sm), true).Shape();
            } catch (...) {
            }
        }
        return BRepBuilderAPI_Transform(sec, both, true).Shape();
    };

    auto wires_of = [](const TopoDS_Shape& s) {
        std::vector<TopoDS_Wire> ws;
        if (s.IsNull()) return ws;
        for (TopExp_Explorer ex(s, TopAbs_WIRE); ex.More(); ex.Next())
            ws.push_back(TopoDS::Wire(ex.Current()));
        return ws;
    };

    auto loft_pair = [](const TopoDS_Wire& a, const TopoDS_Wire& b) -> TopoDS_Shape {
        if (a.IsNull() || b.IsNull()) return {};
        try {
            BRepOffsetAPI_ThruSections loft(Standard_True, Standard_True, 1e-6);
            loft.CheckCompatibility(Standard_False);
            loft.AddWire(a);
            loft.AddWire(b);
            loft.Build();
            if (!loft.IsDone()) return {};
            return loft.Shape();
        } catch (...) {
            return {};
        }
    };

    auto fuse_acc = [](TopoDS_Shape acc, const TopoDS_Shape& piece) -> TopoDS_Shape {
        if (piece.IsNull() || shape::count(piece).solids < 1) return acc;
        if (acc.IsNull()) return piece;
        HonestBoolean hb = HonestBoolean::fuse(acc, piece);
        if (HonestBoolean::usable(hb.shape) && shape::count(hb.shape).solids >= 1)
            return hb.shape;
        try {
            BRepAlgoAPI_Fuse op(acc, piece);
            if (op.IsDone() && !op.Shape().IsNull() && shape::count(op.Shape()).solids >= 1)
                return op.Shape();
        } catch (...) {
        }
        BRep_Builder bb;
        TopoDS_Compound c;
        if (acc.ShapeType() == TopAbs_COMPOUND) {
            c = TopoDS::Compound(acc);
            bb.Add(c, piece);
            return c;
        }
        bb.MakeCompound(c);
        bb.Add(c, acc);
        bb.Add(c, piece);
        return c;
    };

    // Non-twisted taper: two ruled sections, every wire (outer + holes).
    if (std::abs(twist_deg) < 1e-12) {
        TopoDS_Shape bot = section_at(0.0);
        TopoDS_Shape top = section_at(1.0);
        auto wb = wires_of(bot);
        auto wt = wires_of(top);
        const size_t n = std::min(wb.size(), wt.size());
        if (n == 0) return {};
        TopoDS_Shape acc;
        for (size_t i = 0; i < n; ++i) {
            TopoDS_Shape solid = loft_pair(wb[i], wt[i]);
            if (solid.IsNull() || shape::count(solid).solids < 1) continue;
            if (acc.IsNull()) {
                acc = solid;
                continue;
            }
            if (i == 0)
                acc = solid;
            else {
                BRepAlgoAPI_Cut cut(acc, solid);
                if (cut.IsDone() && !cut.Shape().IsNull()) acc = cut.Shape();
            }
        }
        return acc;
    }

    // OpenSCAD linear_extrude(height=H, twist=T, slices=N) keeps every 2D
    // cross-section horizontal in XY at z_k = H * k / N, rotated by
    // −T * k / N about Z. A Frenet pipe would tilt the section and overshoot
    // z=H. ThruSections of those wires in ≤90° chunks stays watertight.
    const double abs_twist = std::abs(twist_deg);
    int n = slices >= 2 ? slices
                        : std::max(12, std::min(48, static_cast<int>(abs_twist / 15.0) + 4));
    const int min_n = std::max(2, static_cast<int>(std::ceil(abs_twist / 90.0)));
    if (n < min_n) n = min_n;
    const double deg_per = abs_twist / static_cast<double>(n);
    const int step = std::max(1, static_cast<int>(std::floor(90.0 / std::max(deg_per, 1e-9))));

    std::vector<TopoDS_Shape> secs;
    secs.reserve(static_cast<size_t>(n) + 1);
    for (int i = 0; i <= n; ++i)
        secs.push_back(section_at(static_cast<double>(i) / static_cast<double>(n)));

    auto loft_wires = [](const std::vector<TopoDS_Wire>& ws) -> TopoDS_Shape {
        if (ws.size() < 2) return {};
        try {
            BRepOffsetAPI_ThruSections loft(Standard_True, Standard_True, 1e-6);
            loft.CheckCompatibility(Standard_False);
            for (const auto& w : ws) {
                if (w.IsNull()) return {};
                loft.AddWire(w);
            }
            loft.Build();
            if (!loft.IsDone()) return {};
            TopoDS_Shape s = loft.Shape();
            if (s.IsNull() || shape::count(s).solids < 1) return {};
            return s;
        } catch (...) {
            return {};
        }
    };

    auto loft_range = [&](int i0, int i1, size_t contour) -> TopoDS_Shape {
        if (i1 <= i0) return {};
        std::vector<TopoDS_Wire> ws;
        ws.reserve(static_cast<size_t>(i1 - i0 + 1));
        TopoDS_Vertex tip;
        bool have_tip = false;
        for (int i = i0; i <= i1; ++i) {
            const TopoDS_Shape& sec = secs[static_cast<size_t>(i)];
            if (sec.IsNull()) return {};
            if (sec.ShapeType() == TopAbs_VERTEX) {
                if (i != i1 || contour != 0) return {};
                tip = TopoDS::Vertex(sec);
                have_tip = true;
                break;
            }
            auto w = wires_of(sec);
            if (contour >= w.size() || w[contour].IsNull()) return {};
            ws.push_back(w[contour]);
        }
        if (have_tip) {
            if (ws.empty()) return {};
            try {
                BRepOffsetAPI_ThruSections loft(Standard_True, Standard_True, 1e-6);
                loft.CheckCompatibility(Standard_False);
                for (const auto& w : ws) loft.AddWire(w);
                loft.AddVertex(tip);
                loft.Build();
                if (loft.IsDone() && !loft.Shape().IsNull() &&
                    shape::count(loft.Shape()).solids >= 1)
                    return loft.Shape();
            } catch (...) {
            }
            return {};
        }
        TopoDS_Shape s = loft_wires(ws);
        if (!s.IsNull()) return s;
        TopoDS_Shape acc;
        for (size_t k = 1; k < ws.size(); ++k) {
            TopoDS_Shape slab = loft_pair(ws[k - 1], ws[k]);
            if (slab.IsNull() || shape::count(slab).solids < 1) continue;
            acc = acc.IsNull() ? slab : fuse_acc(acc, slab);
        }
        return acc;
    };

    auto join_segments = [&](TopoDS_Shape a, const TopoDS_Shape& b) -> TopoDS_Shape {
        if (b.IsNull() || shape::count(b).solids < 1) return a;
        if (a.IsNull()) return b;
        const double va = std::abs(shape::volume(a));
        const double vb = std::abs(shape::volume(b));
        TopoDS_Shape f = fuse_acc(a, b);
        const double vf = f.IsNull() ? 0.0 : std::abs(shape::volume(f));
        if (!f.IsNull() && shape::count(f).solids >= 1 && vf + 1.0 >= 0.85 * (va + vb))
            return f;
        BRep_Builder bb;
        TopoDS_Compound c;
        if (a.ShapeType() == TopAbs_COMPOUND) {
            c = TopoDS::Compound(a);
            bb.Add(c, b);
            return c;
        }
        bb.MakeCompound(c);
        bb.Add(c, a);
        bb.Add(c, b);
        return c;
    };

    TopoDS_Shape acc;
    for (int i0 = 0; i0 < n;) {
        const int i1 = std::min(n, i0 + step);
        auto w0 = wires_of(secs[static_cast<size_t>(i0)]);
        const TopoDS_Shape& last = secs[static_cast<size_t>(i1)];
        size_t nw = w0.size();
        if (!last.IsNull() && last.ShapeType() != TopAbs_VERTEX)
            nw = std::min(nw, wires_of(last).size());
        if (nw == 0) {
            i0 = i1;
            continue;
        }
        TopoDS_Shape slab = loft_range(i0, i1, 0);
        for (size_t k = 1; k < nw; ++k) {
            TopoDS_Shape hole = loft_range(i0, i1, k);
            if (hole.IsNull() || slab.IsNull()) continue;
            try {
                BRepAlgoAPI_Cut cut(slab, hole);
                if (cut.IsDone() && !cut.Shape().IsNull() &&
                    shape::count(cut.Shape()).solids >= 1)
                    slab = cut.Shape();
            } catch (...) {
            }
        }
        acc = join_segments(acc, slab);
        i0 = i1;
    }
    return acc;
}

bool apply_transform(ApplyCtx& ctx) {
    double m[16];
    if (!read_matrix(ctx.params, m, ctx.env) && !read_matrix(ctx.feature.params, m, ctx.env))
        return ctx.fail("transform needs a 4x4 matrix");
    std::vector<EntityId> produced;
    if (!apply_optional_steps(ctx, &produced)) return false;
    auto targets = gather_targets(ctx);
    targets.insert(targets.end(), produced.begin(), produced.end());
    if (targets.empty()) {
        if (ctx.doc.body(ctx.feature.output_body)) ctx.doc.remove_body(ctx.feature.output_body);
        return true;
    }
    json newsize = ctx.params.contains("newsize") ? ctx.params["newsize"] : json();
    json auto_p = ctx.params.contains("auto") ? ctx.params["auto"] : json(false);
    std::vector<TopoDS_Shape> raw;
    for (const auto& id : targets) {
        const Body* b = ctx.doc.body(id);
        if (b && !b->shape.IsNull()) raw.push_back(b->shape);
    }
    if (!newsize.is_null() && newsize.is_array() && !raw.empty()) {
        Bnd_Box box;
        box.SetGap(0.0);
        for (const auto& s : raw) BRepBndLib::Add(s, box);
        if (!box.IsVoid()) {
            double x0, y0, z0, x1, y1, z1;
            box.Get(x0, y0, z0, x1, y1, z1);
            double sz[3] = {std::max(x1 - x0, 1e-15), std::max(y1 - y0, 1e-15),
                            std::max(z1 - z0, 1e-15)};
            double want[3] = {0, 0, 0};
            bool auto_ax[3] = {false, false, false};
            if (auto_p.is_boolean() && auto_p.get<bool>())
                auto_ax[0] = auto_ax[1] = auto_ax[2] = true;
            else if (auto_p.is_array()) {
                for (size_t i = 0; i < 3 && i < auto_p.size(); ++i) {
                    if (auto_p[i].is_boolean())
                        auto_ax[i] = auto_p[i].get<bool>();
                    else if (auto_p[i].is_number())
                        auto_ax[i] = auto_p[i].get<double>() != 0.0;
                }
            }
            int specified = 0;
            double last_scale = 1.0;
            double sc[3] = {1, 1, 1};
            for (int i = 0; i < 3; ++i) {
                if (static_cast<int>(newsize.size()) > i)
                    want[i] = json_number(newsize[static_cast<size_t>(i)], ctx.env, 0.0);
                if (std::abs(want[i]) > 1e-15) {
                    sc[i] = want[i] / sz[i];
                    last_scale = sc[i];
                    specified++;
                }
            }
            for (int i = 0; i < 3; ++i) {
                if (std::abs(want[i]) <= 1e-15 && auto_ax[i] && specified > 0) sc[i] = last_scale;
            }
            m[0] = sc[0];
            m[5] = sc[1];
            m[10] = sc[2];
        }
    }
    std::vector<TopoDS_Shape> shapes;
    for (const auto& s : raw) {
        TopoDS_Shape t = transform_shape(s, m);
        if (t.IsNull()) return ctx.fail("transform failed");
        shapes.push_back(t);
    }
    if (shapes.empty()) {
        if (ctx.doc.body(ctx.feature.output_body)) ctx.doc.remove_body(ctx.feature.output_body);
        return true;
    }
    const std::string combine = ctx.params.value("combine", std::string("union"));
    const bool consume = ctx.params.value("consume", true);
    if (combine == "separate_bodies" && shapes.size() > 1) {
        ctx.feature.output_bodies.clear();
        for (size_t i = 0; i < shapes.size(); ++i) {
            EntityId bid = EntityId::from_key(ctx.feature.id.str() + "#xf/" + std::to_string(i));
            put_body(ctx.doc, bid, shapes[i], ctx.feature.name + " [" + std::to_string(i + 1) + "]");
            ctx.feature.output_bodies.push_back(bid);
        }
        ctx.feature.output_body = ctx.feature.output_bodies.front();
        if (consume) {
            for (const auto& id : produced) {
                if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
            }
        }
        return true;
    }
    TopoDS_Shape result = shapes[0];
    if (shapes.size() > 1) {
        HonestBoolean hb = compound_fuse(shapes);
        if (!HonestBoolean::usable(hb.shape)) return ctx.fail("transform combine failed");
        result = hb.shape;
    }
    put_body(ctx.doc, ctx.feature.output_body, result, ctx.feature.name);
    if (consume) {
        for (const auto& id : produced) {
            if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
        }
    }
    if (ctx.params.contains("color") && ctx.params["color"].is_array() &&
        ctx.params["color"].size() >= 3) {
        if (Body* b = ctx.doc.body_mut(ctx.feature.output_body)) {
            b->color = {static_cast<float>(ctx.params["color"][0].get<double>()),
                        static_cast<float>(ctx.params["color"][1].get<double>()),
                        static_cast<float>(ctx.params["color"][2].get<double>())};
        }
    }
    return true;
}

bool apply_hull(ApplyCtx& ctx) {
    std::vector<EntityId> produced;
    if (!apply_optional_steps(ctx, &produced)) return false;
    auto targets = gather_targets(ctx);
    targets.insert(targets.end(), produced.begin(), produced.end());
    std::vector<gp_Pnt> pts;
    if (ctx.params.contains("points") && ctx.params["points"].is_array()) {
        for (const auto& p : ctx.params["points"]) {
            if (!p.is_array() || p.size() < 2) continue;
            pts.push_back(gp_Pnt(p[0].get<double>(), p[1].get<double>(),
                                 p.size() > 2 ? p[2].get<double>() : 0.0));
        }
    }
    if (ctx.params.value("minkowski_sum", false) && produced.size() >= 2) {
        auto bake_points = [](const TopoDS_Shape& s) {
            // World-space samples: Location is already in BRep_Tool::Pnt.
            // Faceted pyramids use vertices; analytic cones need circular
            // edge samples or {a+b} collapses to a prism.
            auto pts = extreme_hull_points(s, 12);
            if (pts.size() < 4) pts = sample_shape_points(s, 8);
            if (pts.size() < 4) pts = shape_vertices(s);
            return unique_hull_vertices(pts);
        };
        const Body* ba = ctx.doc.body(produced[0]);
        const Body* bb = ctx.doc.body(produced[1]);
        if (!ba || !bb) return ctx.fail("minkowski hull missing operands");
        auto va = bake_points(ba->shape);
        auto vb = bake_points(bb->shape);
        pts.clear();
        pts.reserve(va.size() * vb.size());
        for (const auto& a : va) {
            for (const auto& b : vb) {
                pts.push_back(gp_Pnt(a.X() + b.X(), a.Y() + b.Y(), a.Z() + b.Z()));
            }
        }
    } else {
        for (const auto& id : targets) {
            const Body* b = ctx.doc.body(id);
            if (!b) continue;
            auto v = extreme_hull_points(b->shape, 24);
            pts.insert(pts.end(), v.begin(), v.end());
        }
    }
    if (pts.size() < 3) return ctx.fail("hull needs at least 3 points");
    const std::string dim = ctx.params.value("dim", pts.size() > 3 ? "3d" : "2d");
    TopoDS_Shape result;
    if (dim == "2d")
        result = convex_hull_2d(pts);
    else
        result = convex_hull_3d(pts);
    if (result.IsNull()) return ctx.fail("hull failed");
    if (dim != "2d") {
        if (shape::volume(result) < 0.0) result.Reverse();
        if (shape::count(result).solids < 1 || !shape::is_valid(result)) {
            std::string report;
            TopoDS_Shape healed = interop::heal_shape(result, &report);
            if (!healed.IsNull()) result = healed;
        }
        if (shape::volume(result) < 0.0) result.Reverse();
        if (shape::count(result).solids < 1) return ctx.fail("hull failed");
    }
    put_body(ctx.doc, ctx.feature.output_body, result, ctx.feature.name);
    for (const auto& id : produced) {
        if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
    }
    return true;
}

bool apply_polyhedron(ApplyCtx& ctx) {
    // By-value copies: mixed lvalue/`json::value()` ternary bound to
    // `const json&` is a dangling reference on Clang (macOS SIGSEGV).
    json verts = ctx.params.contains("vertices") ? ctx.params["vertices"]
                                                 : ctx.feature.params.value("vertices", json::array());
    json faces = ctx.params.contains("faces") ? ctx.params["faces"]
                                              : ctx.feature.params.value("faces", json::array());
    if (!verts.is_array() || verts.size() < 4 || !faces.is_array() || faces.empty())
        return ctx.fail("polyhedron needs vertices and faces");
    std::vector<gp_Pnt> pts;
    for (const auto& v : verts) {
        if (!v.is_array() || v.size() < 3) return ctx.fail("polyhedron vertex must be xyz");
        pts.push_back(gp_Pnt(json_number(v[0], ctx.env, 0.0), json_number(v[1], ctx.env, 0.0),
                             json_number(v[2], ctx.env, 0.0)));
    }
    std::vector<TopoDS_Face> ofaces;
    for (const auto& f : faces) {
        if (!f.is_array() || f.size() < 3) continue;
        std::vector<int> idx;
        for (const auto& i : f) {
            int k = static_cast<int>(std::lround(json_number(i, ctx.env, -1.0)));
            if (k < 0 || k >= static_cast<int>(pts.size())) return ctx.fail("polyhedron face index");
            idx.push_back(k);
        }
        for (size_t t = 1; t + 1 < idx.size(); ++t) {
            TopoDS_Face tf = make_tri(pts[static_cast<size_t>(idx[0])],
                                      pts[static_cast<size_t>(idx[t])],
                                      pts[static_cast<size_t>(idx[t + 1])]);
            if (!tf.IsNull()) ofaces.push_back(tf);
        }
    }
    TopoDS_Shape solid = sew_solid(ofaces);
    if (solid.IsNull()) return ctx.fail("polyhedron sewing failed");
    if (shape::volume(solid) < 0.0) solid.Reverse();
    if (!shape::is_valid(solid)) return ctx.fail("polyhedron sewing failed");
    put_body(ctx.doc, ctx.feature.output_body, solid, ctx.feature.name);
    return true;
}

bool apply_region_boolean(ApplyCtx& ctx) {
    std::vector<EntityId> produced;
    if (!apply_optional_steps(ctx, &produced)) return false;
    auto targets = gather_targets(ctx);
    targets.insert(targets.end(), produced.begin(), produced.end());
    const std::string op = ctx.params.value("op", "union");
    auto wires_to_face = [](const TopoDS_Shape& edges) -> TopoDS_Shape {
        if (edges.IsNull()) return {};
        Handle(TopTools_HSequenceOfShape) seq = new TopTools_HSequenceOfShape();
        for (TopExp_Explorer ex(edges, TopAbs_EDGE); ex.More(); ex.Next()) seq->Append(ex.Current());
        if (seq->IsEmpty()) {
            for (TopExp_Explorer ex(edges, TopAbs_WIRE); ex.More(); ex.Next()) {
                BRepBuilderAPI_MakeFace face(TopoDS::Wire(ex.Current()), true);
                if (face.IsDone()) return face.Face();
            }
            for (TopExp_Explorer ex(edges, TopAbs_FACE); ex.More(); ex.Next())
                return ex.Current();
            return {};
        }
        Handle(TopTools_HSequenceOfShape) closed = new TopTools_HSequenceOfShape();
        ShapeAnalysis_FreeBounds::ConnectEdgesToWires(seq, 1e-6, Standard_False, closed);
        auto face_of_wire = [](const TopoDS_Wire& w) -> TopoDS_Shape {
            if (w.IsNull()) return {};
            BRepBuilderAPI_MakeFace face(w, true);
            return face.IsDone() ? TopoDS_Shape(face.Face()) : TopoDS_Shape{};
        };
        if (!closed.IsNull() && !closed->IsEmpty()) {
            TopoDS_Shape acc;
            for (int i = 1; i <= closed->Length(); ++i) {
                TopoDS_Shape f = face_of_wire(TopoDS::Wire(closed->Value(i)));
                if (f.IsNull()) continue;
                if (acc.IsNull())
                    acc = f;
                else {
                    BRepAlgoAPI_Fuse fuse(acc, f);
                    if (fuse.IsDone()) acc = fuse.Shape();
                }
            }
            if (!acc.IsNull()) return acc;
        }
        BRepBuilderAPI_MakeWire mk;
        int n = 0;
        for (TopExp_Explorer ex(edges, TopAbs_EDGE); ex.More(); ex.Next()) {
            mk.Add(TopoDS::Edge(ex.Current()));
            ++n;
        }
        if (n == 0 || !mk.IsDone()) return {};
        return face_of_wire(mk.Wire());
    };
    auto xy_bbox_face = [](const TopoDS_Shape& s) -> TopoDS_Shape {
        Bnd_Box box;
        box.SetGap(0.0);
        BRepBndLib::Add(s, box);
        if (box.IsVoid()) return {};
        double x0, y0, z0, x1, y1, z1;
        box.Get(x0, y0, z0, x1, y1, z1);
        if (x1 - x0 < 1e-12 || y1 - y0 < 1e-12) return {};
        BRepBuilderAPI_MakePolygon poly;
        poly.Add(gp_Pnt(x0, y0, 0));
        poly.Add(gp_Pnt(x1, y0, 0));
        poly.Add(gp_Pnt(x1, y1, 0));
        poly.Add(gp_Pnt(x0, y1, 0));
        poly.Close();
        BRepBuilderAPI_MakeFace mk(poly.Wire(), true);
        return mk.IsDone() ? TopoDS_Shape(mk.Face()) : TopoDS_Shape{};
    };
    auto usable_face = [&](const TopoDS_Shape& face) -> TopoDS_Shape {
        if (face.IsNull()) return {};
        // Flattened solids still expose degenerate 3D faces; only keep a
        // planar region with real XY area.
        double a = 0.0;
        try {
            a = std::abs(shape::area(face));
        } catch (...) {
            a = 0.0;
        }
        if (a > 1e-8) return face;
        return {};
    };
    auto sample_loop = [](const TopoDS_Wire& w, int nseg) -> std::vector<gp_Pnt> {
        std::vector<gp_Pnt> pts;
        if (w.IsNull()) return pts;
        for (BRepTools_WireExplorer ex(w); ex.More(); ex.Next()) {
            TopoDS_Edge e = ex.Current();
            double f1 = 0, f2 = 0;
            Handle(Geom_Curve) c = BRep_Tool::Curve(e, f1, f2);
            if (c.IsNull()) continue;
            if (e.Orientation() == TopAbs_REVERSED) std::swap(f1, f2);
            const int n = std::max(4, nseg);
            for (int k = 0; k < n; ++k) {
                const double t = f1 + (f2 - f1) * static_cast<double>(k) / static_cast<double>(n);
                gp_Pnt p = c->Value(t);
                p.SetZ(0);
                if (pts.empty() || pts.back().Distance(p) > 1e-7) pts.push_back(p);
            }
        }
        return pts;
    };
    auto loops_to_face = [&](const std::vector<std::vector<gp_Pnt>>& loops) -> TopoDS_Shape {
        TopoDS_Shape f = planar_face_from_loops(loops);
        return usable_face(f);
    };
    auto section_face_at_z = [&](const TopoDS_Shape& s, double z) -> TopoDS_Shape {
        BRepAlgoAPI_Section sec(s, gp_Pln(gp_Pnt(0, 0, z), gp_Dir(0, 0, 1)), false);
        sec.ComputePCurveOn1(true);
        sec.Approximation(true);
        sec.Build();
        if (!sec.IsDone() || sec.Shape().IsNull()) return {};
        Handle(TopTools_HSequenceOfShape) seq = new TopTools_HSequenceOfShape();
        for (TopExp_Explorer ex(sec.Shape(), TopAbs_EDGE); ex.More(); ex.Next())
            seq->Append(ex.Current());
        Handle(TopTools_HSequenceOfShape) closed = new TopTools_HSequenceOfShape();
        if (!seq->IsEmpty())
            ShapeAnalysis_FreeBounds::ConnectEdgesToWires(seq, 1e-3, Standard_False, closed);
        std::vector<std::vector<gp_Pnt>> loops;
        for (int i = 1; !closed.IsNull() && i <= closed->Length(); ++i) {
            auto lp = sample_loop(TopoDS::Wire(closed->Value(i)), 32);
            if (lp.size() >= 3) loops.push_back(std::move(lp));
        }
        TopoDS_Shape face = loops_to_face(loops);
        if (!face.IsNull()) return face;
        return usable_face(wires_to_face(sec.Shape()));
    };
    auto wires_from_edges = [&](const Handle(TopTools_HSequenceOfShape)& seq, double tol)
        -> std::vector<std::vector<gp_Pnt>> {
        std::vector<std::vector<gp_Pnt>> loops;
        if (seq.IsNull() || seq->IsEmpty()) return loops;
        Handle(TopTools_HSequenceOfShape) closed = new TopTools_HSequenceOfShape();
        ShapeAnalysis_FreeBounds::ConnectEdgesToWires(seq, tol, Standard_False, closed);
        for (int i = 1; !closed.IsNull() && i <= closed->Length(); ++i) {
            auto lp = sample_loop(TopoDS::Wire(closed->Value(i)), 12);
            if (lp.size() >= 3) loops.push_back(std::move(lp));
        }
        return loops;
    };
    auto mesh_loops_at_z = [&](const TopoDS_Shape& s, double z) -> std::vector<std::vector<gp_Pnt>> {
        try {
            BRepMesh_IncrementalMesh mesher(s, 0.4, false, 0.6, false);
            (void)mesher;
        } catch (...) {
            return {};
        }
        Handle(TopTools_HSequenceOfShape) seq = new TopTools_HSequenceOfShape();
        for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next()) {
            TopoDS_Face f = TopoDS::Face(fx.Current());
            TopLoc_Location loc;
            Handle(Poly_Triangulation) tri = BRep_Tool::Triangulation(f, loc);
            if (tri.IsNull()) continue;
            const gp_Trsf tr = loc.Transformation();
            for (int i = 1; i <= tri->NbTriangles(); ++i) {
                int i1 = 0, i2 = 0, i3 = 0;
                tri->Triangle(i).Get(i1, i2, i3);
                const gp_Pnt p[3] = {tri->Node(i1).Transformed(tr), tri->Node(i2).Transformed(tr),
                                     tri->Node(i3).Transformed(tr)};
                gp_Pnt hits[2];
                int nh = 0;
                for (int e = 0; e < 3 && nh < 2; ++e) {
                    const gp_Pnt& a = p[e];
                    const gp_Pnt& b = p[(e + 1) % 3];
                    const double za = a.Z() - z;
                    const double zb = b.Z() - z;
                    if (za * zb > 0.0) continue;
                    if (std::abs(b.Z() - a.Z()) < 1e-12) continue;
                    const double t = za / (a.Z() - b.Z());
                    if (t < -1e-6 || t > 1.0 + 1e-6) continue;
                    const double tt = std::min(1.0, std::max(0.0, t));
                    hits[nh++] =
                        gp_Pnt(a.X() + tt * (b.X() - a.X()), a.Y() + tt * (b.Y() - a.Y()), 0);
                }
                if (nh == 2 && hits[0].Distance(hits[1]) > 1e-7) {
                    BRepBuilderAPI_MakeEdge mk(hits[0], hits[1]);
                    if (mk.IsDone()) seq->Append(mk.Edge());
                }
            }
        }
        return wires_from_edges(seq, 1e-3);
    };
    auto silhouette_loops = [&](const TopoDS_Shape& s) -> std::vector<std::vector<gp_Pnt>> {
        Handle(TopTools_HSequenceOfShape) seq = new TopTools_HSequenceOfShape();
        for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next()) {
            const TopoDS_Edge e = TopoDS::Edge(ex.Current());
            double f1 = 0, f2 = 0;
            Handle(Geom_Curve) c = BRep_Tool::Curve(e, f1, f2);
            if (c.IsNull()) continue;
            gp_Pnt a = c->Value(f1);
            gp_Pnt b = c->Value(f2);
            a.SetZ(0);
            b.SetZ(0);
            if (a.Distance(b) < 1e-6) continue;
            const int nseg = 20;
            gp_Pnt prev = a;
            for (int k = 1; k <= nseg; ++k) {
                const double t = f1 + (f2 - f1) * static_cast<double>(k) / static_cast<double>(nseg);
                gp_Pnt p = c->Value(t);
                p.SetZ(0);
                if (prev.Distance(p) < 1e-9) continue;
                BRepBuilderAPI_MakeEdge mk(prev, p);
                if (mk.IsDone()) seq->Append(mk.Edge());
                prev = p;
            }
        }
        return wires_from_edges(seq, 1e-4);
    };
    auto project_xy = [&](const TopoDS_Shape& s, bool cut) -> TopoDS_Shape {
        if (s.IsNull()) return {};
        try {
            int nfaces = 0;
            for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next()) {
                ++nfaces;
                if (nfaces > 80) break;
            }
            if (cut) {
                if (nfaces < 40) {
                    TopoDS_Shape face = section_face_at_z(s, 0.0);
                    if (!face.IsNull()) return face;
                    return loops_to_face(mesh_loops_at_z(s, 0.0));
                }
                return {};
            }
            // Silhouette: largest XY-facing planar face (keeps that face's
            // holes). Never a convex hull. Do not mesh or BOP-union every
            // cap of a dense TTF 3-way solid (GEB hang).
            TopoDS_Shape best_cap;
            double best_a = 0.0;
            int scanned = 0;
            for (TopExp_Explorer fx(s, TopAbs_FACE); fx.More(); fx.Next()) {
                ++scanned;
                if (nfaces >= 40 && scanned > 64) break;
                TopoDS_Face f = TopoDS::Face(fx.Current());
                try {
                    BRepAdaptor_Surface surf(f);
                    if (surf.GetType() != GeomAbs_Plane) continue;
                    if (std::abs(surf.Plane().Axis().Direction().Z()) < 0.25) continue;
                } catch (...) {
                    continue;
                }
                double a = 0.0;
                try {
                    a = std::abs(shape::area(f));
                } catch (...) {
                    continue;
                }
                if (a > best_a) {
                    best_a = a;
                    best_cap = f;
                }
            }
            if (best_a > 0.5) {
                TopoDS_Shape flat = flatten_to_xy(best_cap);
                TopoDS_Shape ok = usable_face(flat);
                if (!ok.IsNull()) return ok;
            }
            if (nfaces >= 40) return {};
            TopoDS_Shape face = loops_to_face(silhouette_loops(s));
            if (!face.IsNull()) return face;
            Bnd_Box box;
            box.SetGap(0.0);
            BRepBndLib::Add(s, box);
            if (box.IsVoid()) return {};
            double x0, y0, z0, x1, y1, z1;
            box.Get(x0, y0, z0, x1, y1, z1);
            const double zmid = (z0 <= 0.0 && z1 >= 0.0) ? 0.0 : 0.5 * (z0 + z1);
            face = loops_to_face(mesh_loops_at_z(s, zmid));
            if (!face.IsNull()) return face;
            return usable_face(xy_bbox_face(s));
        } catch (...) {
            return {};
        }
    };
    if (op == "project" || op == "section") {
        if (targets.empty()) return ctx.fail("projection needs a child");
        const Body* b = ctx.doc.body(targets[0]);
        if (!b || b->shape.IsNull()) return ctx.fail("projection missing body");
        TopoDS_Shape face = project_xy(b->shape, op == "section");
        if (face.IsNull()) return ctx.fail("projection failed");
        put_body(ctx.doc, ctx.feature.output_body, face, ctx.feature.name);
        for (const auto& id : produced) {
            if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
        }
        return true;
    }
    if (op == "offset") {
        if (targets.empty()) return ctx.fail("offset needs a profile");
        std::vector<TopoDS_Shape> src;
        for (const auto& id : targets) {
            const Body* b = ctx.doc.body(id);
            if (b && !b->shape.IsNull()) src.push_back(b->shape);
        }
        if (src.empty()) return ctx.fail("offset missing body");
        TopoDS_Shape profile = src.size() == 1 ? src[0] : combine_planar_profiles(src);
        if (profile.IsNull()) profile = src[0];
        double r = num_param(ctx.params, "r", num_param(ctx.params, "delta", 0.0, ctx.env), ctx.env);
        const std::string join = ctx.params.value("join_type", std::string("round"));
        TopoDS_Shape face = offset_profile_2d(profile, r, join);
        if (face.IsNull()) return ctx.fail("2d offset failed");
        put_body(ctx.doc, ctx.feature.output_body, face, ctx.feature.name);
        for (const auto& id : produced) {
            if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
        }
        return true;
    }
    std::vector<TopoDS_Shape> faces;
    for (const auto& id : targets) {
        const Body* b = ctx.doc.body(id);
        if (b && !b->shape.IsNull()) faces.push_back(b->shape);
    }
    if (faces.empty()) return ctx.fail("region_boolean has no profiles");
    TopoDS_Shape acc = planar_xy_boolean(op, faces);
    if (acc.IsNull()) return ctx.fail("2d boolean failed");
    put_body(ctx.doc, ctx.feature.output_body, acc, ctx.feature.name);
    for (const auto& id : produced) {
        if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
    }
    return true;
}

}  // namespace sx::feature_ops
