#include "sx/sketch3d.hpp"

#include <algorithm>
#include <cmath>
#include <unordered_map>
#include <vector>

#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <BRep_Tool.hxx>
#include <GeomAPI_IntCS.hxx>
#include <GeomAPI_ProjectPointOnSurf.hxx>
#include <GeomConvert.hxx>
#include <GeomAbs_CurveType.hxx>
#include <Geom_BezierCurve.hxx>
#include <Geom_BSplineCurve.hxx>
#include <Geom_Circle.hxx>
#include <Geom_Curve.hxx>
#include <Geom_Ellipse.hxx>
#include <Geom_Plane.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <gp_Dir.hxx>
#include <gp_Elips.hxx>
#include <gp_Lin.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/sketch.hpp"

namespace sx {

void to_json(nlohmann::json& j, const Sketch3D& s) {
    j = nlohmann::json{{"id", s.id.str()},
                       {"name", s.name},
                       {"points", s.points},
                       {"segments", nlohmann::json::array()}};
    for (const auto& seg : s.segments) j["segments"].push_back({seg.first, seg.second});
}

void from_json(const nlohmann::json& j, Sketch3D& s) {
    if (j.contains("id")) s.id = EntityId::from_string(j.at("id").get<std::string>());
    s.name = j.value("name", "3D Sketch");
    if (j.contains("points")) s.points = j.at("points").get<std::vector<std::array<double, 3>>>();
    s.segments.clear();
    if (j.contains("segments")) {
        for (const auto& seg : j.at("segments")) {
            if (seg.is_array() && seg.size() >= 2)
                s.segments.emplace_back(seg[0].get<int>(), seg[1].get<int>());
        }
    }
}

std::vector<std::array<double, 3>> sketch3d_path(const Sketch3D& s) {
    if (!s.segments.empty()) {
        std::vector<std::array<double, 3>> out;
        for (const auto& seg : s.segments) {
            if (seg.first >= 0 && static_cast<size_t>(seg.first) < s.points.size())
                out.push_back(s.points[static_cast<size_t>(seg.first)]);
            if (seg.second >= 0 && static_cast<size_t>(seg.second) < s.points.size())
                out.push_back(s.points[static_cast<size_t>(seg.second)]);
        }
        return out;
    }
    return s.points;
}

namespace {

double plane_gap(const SketchPlane& plane, const gp_Pnt& p);
std::array<double, 2> curve_uv(const SketchPlane& plane, const gp_Pnt& p);

Handle(Geom_Plane) geom_plane(const SketchPlane& plane) {
    const auto nrm = plane.normal();
    return new Geom_Plane(gp_Pnt(plane.origin[0], plane.origin[1], plane.origin[2]),
                          gp_Dir(nrm[0], nrm[1], nrm[2]));
}

bool point_on_edge(const gp_Pnt& p, const TopoDS_Edge& edge) {
    BRepExtrema_DistShapeShape dist(BRepBuilderAPI_MakeVertex(p).Vertex(), edge);
    return dist.IsDone() && dist.NbSolution() >= 1 && dist.Value() <= 1e-6;
}

bool pierce_edge(const Document& doc, const EntityId& edge_id, const SketchPlane& plane,
                 double* u, double* v) {
    TopoDS_Shape sh = doc.resolve(edge_id);
    if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) return false;
    try {
        const TopoDS_Edge edge = TopoDS::Edge(sh);
        BRepAdaptor_Curve c(edge);
        Handle(Geom_Plane) pl = geom_plane(plane);
        double f = 0, l = 0;
        Handle(Geom_Curve) gc = BRep_Tool::Curve(edge, f, l);
        gp_Pnt pick;
        bool found = false;
        if (!gc.IsNull()) {
            GeomAPI_IntCS inter(gc, pl);
            if (inter.IsDone()) {
                for (int i = 1; i <= inter.NbPoints(); ++i) {
                    const gp_Pnt p = inter.Point(i);
                    if (!point_on_edge(p, edge)) continue;
                    pick = p;
                    found = true;
                    break;
                }
            }
        }
        if (!found) {
            const gp_Pnt a = c.Value(c.FirstParameter());
            const gp_Pnt b = c.Value(c.LastParameter());
            double best = 1e9;
            for (const gp_Pnt& p : {a, b}) {
                const double g = plane_gap(plane, p);
                if (g < best && g <= 1e-6) {
                    best = g;
                    pick = p;
                    found = true;
                }
            }
        }
        if (!found) return false;
        const auto uv = curve_uv(plane, pick);
        *u = uv[0];
        *v = uv[1];
        return true;
    } catch (...) {
        return false;
    }
}

}  // namespace

namespace {

constexpr double kTwoPi = 6.283185307179586;

// A full circle projects when the curve itself lies in the sketch plane.
// The circle axis is not that test: a rim whose 3D points sit on the face
// can still report an axis that is not the plane normal.
double plane_gap(const SketchPlane& plane, const gp_Pnt& p) {
    const auto n = plane.normal();
    const double nlen = std::sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
    if (nlen < 1e-12) return 1e9;
    const double dx = p.X() - plane.origin[0];
    const double dy = p.Y() - plane.origin[1];
    const double dz = p.Z() - plane.origin[2];
    return std::abs((dx * n[0] + dy * n[1] + dz * n[2]) / nlen);
}

bool circle_lies_in_plane(const BRepAdaptor_Curve& curve, const SketchPlane& plane) {
    if (plane_gap(plane, curve.Circle().Location()) > 0.05) return false;
    const double t0 = curve.FirstParameter();
    const double t1 = curve.LastParameter();
    for (int i = 0; i < 3; ++i) {
        const double t = t0 + (t1 - t0) * ((i + 0.5) / 3.0);
        if (plane_gap(plane, curve.Value(t)) > 0.05) return false;
    }
    return true;
}

EntityId project_tilted_circle(Sketch* sketch, const BRepAdaptor_Curve& curve,
                               const SketchPlane& plane, const std::string& edge);

EntityId project_line(Sketch* sketch, const BRepAdaptor_Curve& curve, const std::string& edge) {
    const gp_Pnt a = curve.Value(curve.FirstParameter());
    const gp_Pnt b = curve.Value(curve.LastParameter());
    if (a.Distance(b) < 1e-9) return {};
    const EntityId added =
        sketch->project_line_edge({a.X(), a.Y(), a.Z()}, {b.X(), b.Y(), b.Z()}, edge);
    if (added.is_null()) return {};
    sketch->set_construction(added, true);
    return added;
}

EntityId project_circle(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                        const std::string& edge) {
    if (curve.GetType() != GeomAbs_Circle) return {};
    const double span = std::abs(curve.LastParameter() - curve.FirstParameter());
    const bool full = span >= kTwoPi - 0.05;
    const gp_Circ circ = curve.Circle();
    if (circle_lies_in_plane(curve, plane)) {
        const gp_Pnt c = circ.Location();
        EntityId added;
        if (full) {
            added = sketch->project_circle_edge({c.X(), c.Y(), c.Z()}, circ.Radius(), edge);
        } else {
            const gp_Pnt a = curve.Value(curve.FirstParameter());
            const gp_Pnt b = curve.Value(curve.LastParameter());
            added = sketch->project_arc_edge({c.X(), c.Y(), c.Z()}, circ.Radius(),
                                            {a.X(), a.Y(), a.Z()}, {b.X(), b.Y(), b.Z()}, span,
                                            edge);
        }
        if (added.is_null()) return {};
        sketch->set_construction(added, true);
        return added;
    }
    // Orthogonal projection of a tilted circle is an ellipse (or a diameter
    // line when the circle plane is perpendicular to the sketch).
    return project_tilted_circle(sketch, curve, plane, edge);
}

EntityId project_tilted_circle(Sketch* sketch, const BRepAdaptor_Curve& curve,
                               const SketchPlane& plane, const std::string& edge) {
    if (curve.GetType() != GeomAbs_Circle) return {};
    const gp_Circ circ = curve.Circle();
    const gp_Pnt C = circ.Location();
    const double R = circ.Radius();
    const auto nrm = plane.normal();
    gp_Dir np(nrm[0], nrm[1], nrm[2]);
    gp_Dir nc = circ.Axis().Direction();
    const double cosang = std::abs(nc.Dot(np));
    const auto uc = curve_uv(plane, C);
    gp_Vec major = gp_Vec(nc).Crossed(gp_Vec(np));
    if (major.Magnitude() < 1e-12) {
        major = gp_Vec(circ.XAxis().Direction());
        major -= gp_Vec(np) * major.Dot(np);
    }
    if (major.Magnitude() < 1e-12) return {};
    major.Normalize();
    if (cosang < 1e-9) {
        const gp_Pnt a = C.Translated(major * R);
        const gp_Pnt b = C.Translated(major * (-R));
        const EntityId added =
            sketch->project_line_edge({a.X(), a.Y(), a.Z()}, {b.X(), b.Y(), b.Z()}, edge);
        if (added.is_null()) return {};
        sketch->set_construction(added, true);
        return added;
    }
    const gp_Pnt tip = C.Translated(major * R);
    const auto ut = curve_uv(plane, tip);
    const double angle = std::atan2(ut[1] - uc[1], ut[0] - uc[0]);
    const double ry = R * cosang;
    if (std::abs(R - ry) < 1e-9) {
        const EntityId added =
            sketch->project_circle_edge({C.X(), C.Y(), C.Z()}, R, edge);
        if (added.is_null()) return {};
        sketch->set_construction(added, true);
        return added;
    }
    const double span = std::abs(curve.LastParameter() - curve.FirstParameter());
    const bool full = span >= kTwoPi - 0.05;
    EntityId added;
    if (full) {
        added = sketch->project_ellipse_edge(uc[0], uc[1], R, ry, angle, edge);
    } else {
        const auto ua = curve_uv(plane, curve.Value(curve.FirstParameter()));
        const auto ub = curve_uv(plane, curve.Value(curve.LastParameter()));
        const double sa = std::atan2(ua[1] - uc[1], ua[0] - uc[0]) - angle;
        const double ea = std::atan2(ub[1] - uc[1], ub[0] - uc[0]) - angle;
        added = sketch->project_elliptical_arc_edge(uc[0], uc[1], R, ry, angle, sa, ea, edge);
    }
    if (added.is_null()) return {};
    sketch->set_construction(added, true);
    return added;
}

EntityId project_ellipse(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                         const std::string& edge) {
    if (curve.GetType() != GeomAbs_Ellipse) return {};
    const gp_Elips el = curve.Ellipse();
    const gp_Pnt c = el.Location();
    const double rx = el.MajorRadius();
    const double ry = el.MinorRadius();
    const double t0 = curve.FirstParameter();
    const double t1 = curve.LastParameter();
    for (int i = 0; i < 5; ++i) {
        const double t = t0 + (t1 - t0) * (static_cast<double>(i) / 4.0);
        if (plane_gap(plane, curve.Value(t)) > 0.05) return {};
    }
    const auto uc = curve_uv(plane, c);
    const gp_Pnt tip = c.Translated(gp_Vec(el.XAxis().Direction()) * rx);
    const auto ut = curve_uv(plane, tip);
    const double angle = std::atan2(ut[1] - uc[1], ut[0] - uc[0]);
    const double span = std::abs(t1 - t0);
    const bool full = span >= kTwoPi - 0.05;
    EntityId added;
    if (full) {
        added = sketch->project_ellipse_edge(uc[0], uc[1], rx, ry, angle, edge);
    } else {
        added = sketch->project_elliptical_arc_edge(uc[0], uc[1], rx, ry, angle, t0, t1, edge);
    }
    if (added.is_null()) return {};
    sketch->set_construction(added, true);
    return added;
}

using ExternalProjector = EntityId (*)(Sketch*, const BRepAdaptor_Curve&, const SketchPlane&,
                                       const std::string&);

EntityId dispatch_line(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                       const std::string& edge) {
    return project_line(sketch, curve, edge);
}

EntityId dispatch_circle(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                         const std::string& edge) {
    return project_circle(sketch, curve, plane, edge);
}

std::array<double, 2> curve_uv(const SketchPlane& plane, const gp_Pnt& p) {
    const auto nrm = plane.normal();
    const auto x = plane.x_dir;
    const std::array<double, 3> y{nrm[1] * x[2] - nrm[2] * x[1], nrm[2] * x[0] - nrm[0] * x[2],
                                  nrm[0] * x[1] - nrm[1] * x[0]};
    const double dx = p.X() - plane.origin[0];
    const double dy = p.Y() - plane.origin[1];
    const double dz = p.Z() - plane.origin[2];
    return {dx * x[0] + dy * x[1] + dz * x[2], dx * y[0] + dy * y[1] + dz * y[2]};
}

bool circumcircle_uv(double x1, double y1, double x2, double y2, double x3, double y3, double* cx,
                     double* cy, double* radius) {
    const double d = 2.0 * (x1 * (y2 - y3) + x2 * (y3 - y1) + x3 * (y1 - y2));
    if (std::abs(d) < 1e-12) return false;
    *cx = ((x1 * x1 + y1 * y1) * (y2 - y3) + (x2 * x2 + y2 * y2) * (y3 - y1) +
           (x3 * x3 + y3 * y3) * (y1 - y2)) /
          d;
    *cy = ((x1 * x1 + y1 * y1) * (x3 - x2) + (x2 * x2 + y2 * y2) * (x1 - x3) +
           (x3 * x3 + y3 * y3) * (x2 - x1)) /
          d;
    *radius = std::hypot(*cx - x1, *cy - y1);
    return *radius > 1e-6;
}

// OCCT fillets of a Z-edge are often BSpline, not GeomAbs_Circle. Samples
// that lie on a line or circle in the sketch plane Convert as Line/Arc.
constexpr double kAnalyticFitTol = 0.05;
constexpr int kFitSamples = 16;

struct FittedCircle {
    gp_Pnt center;
    gp_Pnt start;
    gp_Pnt end;
    double radius = 0;
    double span = 0;
};

bool samples_in_plane(const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                      std::vector<gp_Pnt>* pts) {
    const double t0 = curve.FirstParameter();
    const double t1 = curve.LastParameter();
    if (std::abs(t1 - t0) < 1e-9) return false;
    pts->clear();
    pts->reserve(static_cast<size_t>(kFitSamples + 1));
    for (int i = 0; i <= kFitSamples; ++i) {
        const gp_Pnt p = curve.Value(t0 + (t1 - t0) * (static_cast<double>(i) / kFitSamples));
        if (plane_gap(plane, p) > kAnalyticFitTol) return false;
        pts->push_back(p);
    }
    return pts->size() >= 2;
}

bool fit_line_in_plane(const BRepAdaptor_Curve& curve, const SketchPlane& plane) {
    std::vector<gp_Pnt> pts;
    if (!samples_in_plane(curve, plane, &pts)) return false;
    const gp_Pnt& a = pts.front();
    const gp_Pnt& b = pts.back();
    if (a.Distance(b) < 1e-6) return false;
    gp_Lin lin(a, gp_Dir(gp_Vec(a, b)));
    for (const gp_Pnt& p : pts) {
        if (lin.Distance(p) > kAnalyticFitTol) return false;
    }
    return true;
}

bool fit_circle_in_plane(const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                         FittedCircle* out) {
    std::vector<gp_Pnt> pts;
    if (!samples_in_plane(curve, plane, &pts) || !out) return false;
    const auto ua = curve_uv(plane, pts.front());
    const auto um = curve_uv(plane, pts[pts.size() / 2]);
    const auto ub = curve_uv(plane, pts.back());
    double cx = 0, cy = 0, radius = 0;
    if (!circumcircle_uv(ua[0], ua[1], um[0], um[1], ub[0], ub[1], &cx, &cy, &radius))
        return false;
    for (const gp_Pnt& p : pts) {
        const auto uv = curve_uv(plane, p);
        if (std::abs(std::hypot(uv[0] - cx, uv[1] - cy) - radius) > kAnalyticFitTol)
            return false;
    }
    const auto nrm = plane.normal();
    const auto x = plane.x_dir;
    const std::array<double, 3> ydir{nrm[1] * x[2] - nrm[2] * x[1], nrm[2] * x[0] - nrm[0] * x[2],
                                     nrm[0] * x[1] - nrm[1] * x[0]};
    out->center = gp_Pnt(plane.origin[0] + cx * x[0] + cy * ydir[0],
                         plane.origin[1] + cx * x[1] + cy * ydir[1],
                         plane.origin[2] + cx * x[2] + cy * ydir[2]);
    out->start = pts.front();
    out->end = pts.back();
    out->radius = radius;
    auto wrap = [](double ang) {
        while (ang < 0.0) ang += kTwoPi;
        while (ang >= kTwoPi) ang -= kTwoPi;
        return ang;
    };
    const double sa = std::atan2(ua[1] - cy, ua[0] - cx);
    const double ea = std::atan2(ub[1] - cy, ub[0] - cx);
    const double ma = std::atan2(um[1] - cy, um[0] - cx);
    const double sweep_ccw = wrap(ea - sa);
    const double mid_ccw = wrap(ma - sa);
    out->span = mid_ccw <= sweep_ccw + 0.05 ? sweep_ccw : (kTwoPi - sweep_ccw);
    return out->radius > 1e-6 && out->span > 1e-6;
}

EntityId project_fitted_line(Sketch* sketch, const BRepAdaptor_Curve& curve,
                             const SketchPlane& plane, const std::string& edge) {
    if (!fit_line_in_plane(curve, plane)) return {};
    return project_line(sketch, curve, edge);
}

EntityId project_fitted_arc(Sketch* sketch, const BRepAdaptor_Curve& curve,
                            const SketchPlane& plane, const std::string& edge) {
    FittedCircle fit;
    if (!fit_circle_in_plane(curve, plane, &fit)) return {};
    EntityId added =
        sketch->project_arc_edge({fit.center.X(), fit.center.Y(), fit.center.Z()}, fit.radius,
                                 {fit.start.X(), fit.start.Y(), fit.start.Z()},
                                 {fit.end.X(), fit.end.Y(), fit.end.Z()}, fit.span, edge);
    if (added.is_null()) return {};
    sketch->set_construction(added, true);
    return added;
}

EntityId dispatch_fitted(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                         const std::string& edge) {
    EntityId id = project_fitted_line(sketch, curve, plane, edge);
    if (!id.is_null()) return id;
    return project_fitted_arc(sketch, curve, plane, edge);
}

Handle(Geom_BSplineCurve) as_bspline(const BRepAdaptor_Curve& curve) {
    if (curve.GetType() == GeomAbs_BSplineCurve) {
        Handle(Geom_BSplineCurve) bs = curve.BSpline();
        if (bs.IsNull()) return {};
        Handle(Geom_BSplineCurve) copy = Handle(Geom_BSplineCurve)::DownCast(bs->Copy());
        const double t0 = curve.FirstParameter();
        const double t1 = curve.LastParameter();
        if (copy.IsNull()) return {};
        if (t0 > copy->FirstParameter() + 1e-12 || t1 < copy->LastParameter() - 1e-12) {
            try {
                copy->Segment(t0, t1);
            } catch (const Standard_Failure&) {
                return bs;
            }
        }
        return copy;
    }
    if (curve.GetType() == GeomAbs_BezierCurve) {
        Handle(Geom_BezierCurve) bz = curve.Bezier();
        if (bz.IsNull()) return {};
        return GeomConvert::CurveToBSplineCurve(bz);
    }
    return {};
}

void push_unique_uv(std::vector<std::array<double, 2>>& fits, const std::array<double, 2>& uv) {
    if (!fits.empty()) {
        const double du = uv[0] - fits.back()[0];
        const double dv = uv[1] - fits.back()[1];
        if (du * du + dv * dv < 1e-18) return;
    }
    fits.push_back(uv);
}

std::vector<std::array<double, 2>> sample_curve_uv(const BRepAdaptor_Curve& curve,
                                                   const SketchPlane& plane, int n) {
    const double t0 = curve.FirstParameter();
    const double t1 = curve.LastParameter();
    std::vector<std::array<double, 2>> fits;
    if (n < 2) return fits;
    fits.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const double t = t0 + (t1 - t0) * (static_cast<double>(i) / (n - 1));
        push_unique_uv(fits, curve_uv(plane, curve.Value(t)));
    }
    return fits;
}

SketchSplineNative native_uv(const Handle(Geom_BSplineCurve)& bs, const SketchPlane& plane) {
    SketchSplineNative n;
    if (bs.IsNull() || bs->NbPoles() < 2 || bs->NbKnots() < 2) return n;
    n.degree = bs->Degree();
    n.periodic = bs->IsPeriodic();
    n.ok = true;
    for (int i = 1; i <= bs->NbPoles(); ++i) {
        const gp_Pnt p = bs->Pole(i);
        n.poles.push_back(curve_uv(plane, p));
        n.weights.push_back(bs->Weight(i));
    }
    for (int i = 1; i <= bs->NbKnots(); ++i) {
        n.knots.push_back(bs->Knot(i));
        n.multiplicities.push_back(bs->Multiplicity(i));
    }
    return n;
}

std::vector<std::array<double, 2>> knot_uv(const Handle(Geom_BSplineCurve)& bs,
                                           const SketchPlane& plane) {
    std::vector<std::array<double, 2>> fits;
    if (bs.IsNull()) return fits;
    const double t0 = bs->FirstParameter();
    const double t1 = bs->LastParameter();
    for (int i = 1; i <= bs->NbKnots(); ++i) {
        const double t = std::clamp(bs->Knot(i), t0, t1);
        push_unique_uv(fits, curve_uv(plane, bs->Value(t)));
    }
    return fits;
}

// True freeform: in-plane BSpline/Bezier that is not a line or circle.
// Copy poles/knots (WP-S1) so spline_edge matches the model edge within 1e-6.
EntityId project_spline(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                        const std::string& edge) {
    const double t0 = curve.FirstParameter();
    const double t1 = curve.LastParameter();
    if (std::abs(t1 - t0) < 1e-12) return {};
    Handle(Geom_BSplineCurve) bs = as_bspline(curve);
    if (bs.IsNull()) return {};
    SketchSplineNative native = native_uv(bs, plane);
    if (!native.ok) return {};
    std::vector<std::array<double, 2>> fits = knot_uv(bs, plane);
    if (fits.size() < 2)
        fits = sample_curve_uv(curve, plane, std::max(4, bs->NbPoles()));
    const EntityId added = sketch->project_spline_edge(fits, edge);
    if (added.is_null()) return {};
    sketch->set_native_spline(added, std::move(native));
    sketch->set_construction(added, true);
    return added;
}

EntityId dispatch_spline(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                         const std::string& edge) {
    EntityId id = dispatch_fitted(sketch, curve, plane, edge);
    if (!id.is_null()) return id;
    return project_spline(sketch, curve, plane, edge);
}

EntityId dispatch_ellipse(Sketch* sketch, const BRepAdaptor_Curve& curve, const SketchPlane& plane,
                          const std::string& edge) {
    return project_ellipse(sketch, curve, plane, edge);
}

const std::unordered_map<GeomAbs_CurveType, ExternalProjector> kProjectors = {
    {GeomAbs_Line, dispatch_line},
    {GeomAbs_Circle, dispatch_circle},
    {GeomAbs_BSplineCurve, dispatch_spline},
    {GeomAbs_BezierCurve, dispatch_spline},
    {GeomAbs_Ellipse, dispatch_ellipse},
};

std::vector<std::array<double, 2>> spline_fit_uv(const BRepAdaptor_Curve& curve,
                                                 const SketchPlane& plane) {
    const double t0 = curve.FirstParameter();
    const double t1 = curve.LastParameter();
    if (std::abs(t1 - t0) < 1e-12) return {};
    int n = 8;
    if (curve.GetType() == GeomAbs_BSplineCurve) {
        Handle(Geom_BSplineCurve) bs = curve.BSpline();
        if (!bs.IsNull()) n = std::max(8, bs->NbPoles());
    } else if (curve.GetType() == GeomAbs_BezierCurve) {
        Handle(Geom_BezierCurve) bz = curve.Bezier();
        if (!bz.IsNull()) n = std::max(8, bz->NbPoles());
    } else {
        return {};
    }
    n = std::min(n, 64);
    std::vector<std::array<double, 2>> fits;
    for (int i = 0; i < n; ++i) {
        const double t = t0 + (t1 - t0) * (static_cast<double>(i) / (n - 1));
        const auto uv = curve_uv(plane, curve.Value(t));
        if (!fits.empty()) {
            const double du = uv[0] - fits.back()[0];
            const double dv = uv[1] - fits.back()[1];
            if (du * du + dv * dv < 1e-18) continue;
        }
        fits.push_back(uv);
    }
    return fits;
}

bool update_from_curve(Sketch& sketch, const EntityId& id, const BRepAdaptor_Curve& curve) {
    const SketchEntity* e = sketch.entity(id);
    if (e == nullptr || !e->external) return false;
    const SketchPlane& plane = sketch.plane();
    if (e->type == SketchEntityType::Line) {
        if (curve.GetType() == GeomAbs_Line || fit_line_in_plane(curve, plane)) {
            const gp_Pnt a = curve.Value(curve.FirstParameter());
            const gp_Pnt b = curve.Value(curve.LastParameter());
            return sketch.update_projected_line(id, {a.X(), a.Y(), a.Z()}, {b.X(), b.Y(), b.Z()});
        }
        return false;
    }
    if (e->type == SketchEntityType::Circle && curve.GetType() == GeomAbs_Circle &&
        circle_lies_in_plane(curve, plane)) {
        const gp_Circ circ = curve.Circle();
        const gp_Pnt c = circ.Location();
        return sketch.update_projected_circle(id, {c.X(), c.Y(), c.Z()}, circ.Radius());
    }
    if (e->type == SketchEntityType::Arc) {
        if (curve.GetType() == GeomAbs_Circle && circle_lies_in_plane(curve, plane)) {
            const gp_Circ circ = curve.Circle();
            const gp_Pnt c = circ.Location();
            const gp_Pnt a = curve.Value(curve.FirstParameter());
            const gp_Pnt b = curve.Value(curve.LastParameter());
            const double span = std::abs(curve.LastParameter() - curve.FirstParameter());
            return sketch.update_projected_arc(id, {c.X(), c.Y(), c.Z()}, circ.Radius(),
                                               {a.X(), a.Y(), a.Z()}, {b.X(), b.Y(), b.Z()}, span);
        }
        FittedCircle fit;
        if (fit_circle_in_plane(curve, plane, &fit)) {
            return sketch.update_projected_arc(
                id, {fit.center.X(), fit.center.Y(), fit.center.Z()}, fit.radius,
                {fit.start.X(), fit.start.Y(), fit.start.Z()},
                {fit.end.X(), fit.end.Y(), fit.end.Z()}, fit.span);
        }
        return false;
    }
    if ((e->type == SketchEntityType::Ellipse || e->type == SketchEntityType::EllipticalArc) &&
        curve.GetType() == GeomAbs_Ellipse) {
        const gp_Elips el = curve.Ellipse();
        const gp_Pnt c = el.Location();
        const double rx = el.MajorRadius();
        const double ry = el.MinorRadius();
        const auto uc = curve_uv(plane, c);
        const gp_Pnt tip = c.Translated(gp_Vec(el.XAxis().Direction()) * rx);
        const auto ut = curve_uv(plane, tip);
        const double angle = std::atan2(ut[1] - uc[1], ut[0] - uc[0]);
        if (e->type == SketchEntityType::Ellipse)
            return sketch.update_projected_ellipse(id, uc[0], uc[1], rx, ry, angle);
        return sketch.update_projected_elliptical_arc(id, uc[0], uc[1], rx, ry, angle,
                                                      curve.FirstParameter(),
                                                      curve.LastParameter());
    }
    if ((e->type == SketchEntityType::Ellipse || e->type == SketchEntityType::EllipticalArc) &&
        curve.GetType() == GeomAbs_Circle) {
        // Tilted circle stored as an ellipse.
        const gp_Circ circ = curve.Circle();
        const gp_Pnt C = circ.Location();
        const double R = circ.Radius();
        const auto nrm = plane.normal();
        gp_Dir np(nrm[0], nrm[1], nrm[2]);
        gp_Dir nc = circ.Axis().Direction();
        const double cosang = std::abs(nc.Dot(np));
        gp_Vec major = gp_Vec(nc).Crossed(gp_Vec(np));
        if (major.Magnitude() < 1e-12) {
            major = gp_Vec(circ.XAxis().Direction());
            major -= gp_Vec(np) * major.Dot(np);
        }
        if (major.Magnitude() < 1e-12) return false;
        major.Normalize();
        const auto uc = curve_uv(plane, C);
        const gp_Pnt tip = C.Translated(major * R);
        const auto ut = curve_uv(plane, tip);
        const double angle = std::atan2(ut[1] - uc[1], ut[0] - uc[0]);
        return sketch.update_projected_ellipse(id, uc[0], uc[1], R, R * cosang, angle);
    }
    if (e->type == SketchEntityType::Spline) {
        Handle(Geom_BSplineCurve) bs = as_bspline(curve);
        std::vector<std::array<double, 2>> fits =
            bs.IsNull() ? spline_fit_uv(curve, plane) : knot_uv(bs, plane);
        if (fits.size() < 2) fits = spline_fit_uv(curve, plane);
        if (!sketch.update_projected_spline(id, fits)) return false;
        if (!bs.IsNull()) sketch.set_native_spline(id, native_uv(bs, plane));
        return true;
    }
    return false;
}

}  // namespace

EntityId add_external_edge(Document& doc, const EntityId& sketch_fid, const EntityId& edge_id) {
    Feature* f = doc.graph().feature(sketch_fid);
    if (f == nullptr || !f->sketch) return {};
    const std::string edge = edge_id.str();
    for (const auto& e : f->sketch->entities()) {
        if (e.external && e.projected_from == edge) return e.id;
    }
    const TopoDS_Shape sh = doc.resolve(edge_id);
    if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) return {};
    const BRepAdaptor_Curve curve(TopoDS::Edge(sh));
    const auto it = kProjectors.find(curve.GetType());
    if (it != kProjectors.end())
        return it->second(f->sketch.get(), curve, f->sketch->plane(), edge);
    return dispatch_fitted(f->sketch.get(), curve, f->sketch->plane(), edge);
}

int convert_edges_to_sketch(Document& doc, const EntityId& sketch_fid,
                            const std::vector<EntityId>& edge_ids, std::string* err) {
    Feature* f = doc.graph().feature(sketch_fid);
    if (!f || !f->sketch) {
        if (err) *err = "convert needs a sketch feature";
        return 0;
    }
    nlohmann::json ids = nlohmann::json::array();
    int n = 0;
    for (const auto& e : edge_ids) {
        double u = 0, v = 0;
        if (!pierce_edge(doc, e, f->sketch->plane(), &u, &v)) continue;
        f->sketch->add_point(u, v);
        ids.push_back(e.str());
        ++n;
    }
    f->params["converted_edges"] = ids;
    doc.bump_revision();
    return n;
}

int rebuild_converted_points(Document& doc, const EntityId& sketch_fid) {
    Feature* f = doc.graph().feature(sketch_fid);
    if (!f || !f->sketch || !f->params.contains("converted_edges")) return 0;
    int n = 0;
    for (const auto& s : f->params["converted_edges"]) {
        EntityId e;
        try {
            e = EntityId::from_string(s.get<std::string>());
        } catch (...) {
            continue;
        }
        double u = 0, v = 0;
        if (!pierce_edge(doc, e, f->sketch->plane(), &u, &v)) continue;
        f->sketch->add_point(u, v);
        ++n;
    }
    return n;
}

int rebuild_projected_externals(Document& doc, const EntityId& sketch_fid) {
    Feature* f = doc.graph().feature(sketch_fid);
    if (!f || !f->sketch) return 0;
    Sketch& sketch = *f->sketch;
    std::vector<std::string> live;
    for (const auto& bid : doc.body_ids()) {
        const Body* b = doc.body(bid);
        if (!b) continue;
        auto it = b->subshape_ids.find(EntityKind::Edge);
        if (it == b->subshape_ids.end()) continue;
        for (const auto& eid : it->second) live.push_back(eid.str());
    }
    for (const auto& e : sketch.entities()) {
        if (!e.external || e.projected_from.empty()) continue;
        bool uuid = false;
        try {
            EntityId::from_string(e.projected_from);
            uuid = true;
        } catch (...) {
            uuid = false;
        }
        if (!uuid) live.push_back(e.projected_from);
    }
    int n = 0;
    std::vector<EntityId> ids;
    for (const auto& e : sketch.entities()) {
        if (e.external && !e.projected_from.empty()) ids.push_back(e.id);
    }
    for (const auto& id : ids) {
        const SketchEntity* e = sketch.entity(id);
        if (!e) continue;
        EntityId edge;
        try {
            edge = EntityId::from_string(e->projected_from);
        } catch (...) {
            continue;
        }
        const TopoDS_Shape sh = doc.resolve(edge);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) continue;
        if (update_from_curve(sketch, id, BRepAdaptor_Curve(TopoDS::Edge(sh)))) ++n;
    }
    sketch.mark_dangling_external(live);
    return n;
}

std::vector<PlaneCircle> circles_on_plane(const Document& doc, const SketchPlane& plane) {
    std::vector<PlaneCircle> out;
    for (const auto& bid : doc.body_ids()) {
        const Body* b = doc.body(bid);
        if (!b) continue;
        auto it = b->subshape_ids.find(EntityKind::Edge);
        if (it == b->subshape_ids.end()) continue;
        for (const auto& eid : it->second) {
            const TopoDS_Shape sh = doc.resolve(eid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) continue;
            const BRepAdaptor_Curve curve(TopoDS::Edge(sh));
            if (curve.GetType() != GeomAbs_Circle) continue;
            if (!circle_lies_in_plane(curve, plane)) continue;
            const gp_Circ circ = curve.Circle();
            const gp_Pnt c = circ.Location();
            out.push_back(PlaneCircle{eid, {c.X(), c.Y(), c.Z()}, circ.Radius()});
        }
    }
    return out;
}

std::vector<std::array<double, 2>> pierce_uvs(const Document& doc, const SketchPlane& plane) {
    std::vector<std::array<double, 2>> out;
    auto push_unique = [&](double u, double v) {
        for (const auto& p : out) {
            const double du = p[0] - u, dv = p[1] - v;
            if (du * du + dv * dv < 1e-12) return;
        }
        out.push_back({u, v});
    };
    Handle(Geom_Plane) pl = geom_plane(plane);
    for (const auto& bid : doc.body_ids()) {
        const Body* b = doc.body(bid);
        if (!b) continue;
        auto it = b->subshape_ids.find(EntityKind::Edge);
        if (it == b->subshape_ids.end()) continue;
        for (const auto& eid : it->second) {
            const TopoDS_Shape sh = doc.resolve(eid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) continue;
            const TopoDS_Edge edge = TopoDS::Edge(sh);
            double f = 0, l = 0;
            Handle(Geom_Curve) gc = BRep_Tool::Curve(edge, f, l);
            if (!gc.IsNull()) {
                GeomAPI_IntCS inter(gc, pl);
                if (inter.IsDone()) {
                    for (int i = 1; i <= inter.NbPoints(); ++i) {
                        const gp_Pnt p = inter.Point(i);
                        if (!point_on_edge(p, edge)) continue;
                        const auto uv = curve_uv(plane, p);
                        push_unique(uv[0], uv[1]);
                    }
                }
            }
            BRepAdaptor_Curve c(edge);
            const gp_Pnt a = c.Value(c.FirstParameter());
            const gp_Pnt b = c.Value(c.LastParameter());
            if (a.Distance(b) > 1e-9) {
                for (const gp_Pnt& p : {a, b}) {
                    if (plane_gap(plane, p) > 1e-6) continue;
                    const auto uv = curve_uv(plane, p);
                    push_unique(uv[0], uv[1]);
                }
            }
        }
    }
    return out;
}

}  // namespace sx
