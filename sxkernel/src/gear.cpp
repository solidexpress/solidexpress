#include "sx/gear.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRep_Tool.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <Geom_Curve.hxx>
#include <GeomAPI_PointsToBSpline.hxx>
#include <GeomAbs_Shape.hxx>
#include <Geom_BSplineCurve.hxx>
#include <NCollection_HArray1.hxx>
#include <Standard_Failure.hxx>
#include <ShapeFix_Shape.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Ax3.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <vector>

#include "sx/curves.hpp"
#include "sx/document.hpp"
#include "sx/occt_types.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

namespace sx {
namespace {

constexpr double kPi = M_PI;

gp_Pnt rot2(const gp_Pnt& p, double a) {
    const double c = std::cos(a), s = std::sin(a);
    return {p.X() * c - p.Y() * s, p.X() * s + p.Y() * c, p.Z()};
}

void involute_pts(double rb, double t0, double t1, int n, std::vector<gp_Pnt>* out) {
    if (n < 2) n = 2;
    for (int i = 0; i < n; ++i) {
        const double t = t0 + (t1 - t0) * static_cast<double>(i) / static_cast<double>(n - 1);
        const double ct = std::cos(t), st = std::sin(t);
        out->push_back({rb * (ct + t * st), rb * (st - t * ct), 0.0});
    }
}

double involute_angle(double rb, double t) {
    const gp_Pnt p(rb * (std::cos(t) + t * std::sin(t)), rb * (std::sin(t) - t * std::cos(t)), 0);
    return std::atan2(p.Y(), p.X());
}

double resolved_backlash(const GearParams& p) {
    if (p.backlash_mm >= 0.0) return p.backlash_mm;
    const auto prof = default_fit_profile();
    const auto fc = parse_fit_class(p.clearance_fit);
    return prof.fit_mm(fc.value_or(FitClass::Free));
}

struct Radii {
    double rp = 0, rb = 0, ra = 0, rf = 0, outer = 0, bore = 0, backlash = 0;
    double helix_deg = 0;
};

Radii radii_of(const GearParams& p) {
    Radii r;
    r.helix_deg = p.helix_angle_deg;
    r.rp = 0.5 * p.module_mm * static_cast<double>(p.teeth);
    r.rb = r.rp * std::cos(p.pressure_angle_deg * kPi / 180.0);
    r.backlash = resolved_backlash(p);
    if (p.internal) {
        r.ra = std::max(r.rp - p.module_mm, r.rb * 1.001);
        r.rf = r.rp + 1.25 * p.module_mm;
        // Rim must clear the hole roots (rf) with the same stock as the planetary ring.
        const double stock = r.rp + 3.5 * p.module_mm;
        r.outer = p.outer_radius_mm > r.rf + 0.5 ? p.outer_radius_mm : std::max(stock, r.rf + 2.0 * p.module_mm);
    } else {
        r.ra = r.rp + p.module_mm;
        r.rf = std::max(0.4 * r.rp, r.rp - 1.25 * p.module_mm);
    }
    r.bore = std::max(0.0, 0.5 * p.bore_diameter_mm);
    return r;
}

double t_at_radius(double rb, double r) {
    if (r <= rb) return 0.0;
    const double x = r / rb;
    return std::sqrt(std::max(0.0, x * x - 1.0));
}

TopoDS_Wire wire_from_pts(const std::vector<gp_Pnt>& pts) {
    BRepBuilderAPI_MakePolygon poly;
    gp_Pnt last(1e99, 1e99, 1e99);
    int n = 0;
    for (const auto& p : pts) {
        if (n > 0 && p.Distance(last) < 1.0e-7) continue;
        poly.Add(p);
        last = p;
        ++n;
    }
    if (n < 3) return {};
    poly.Close();
    return poly.IsDone() ? poly.Wire() : TopoDS_Wire();
}

std::vector<gp_Pnt> external_outline(const GearParams& p, const Radii& r) {
    const double pa = p.pressure_angle_deg * kPi / 180.0;
    const double t_p = std::tan(pa);
    const double t_a = t_at_radius(r.rb, r.ra);
    const double t_f = t_at_radius(r.rb, std::max(r.rb, r.rf));
    // Named PrinterFitProfile clearance is the operating backlash: each mate
    // takes half, so two flanks give `backlash` circumferential play (~radial
    // min-distance × cos(pressure angle)).
    const double s = (kPi * p.module_mm) * 0.5 - 0.5 * r.backlash;
    const double half = std::max(0.02, s / (2.0 * r.rp));
    const double inv_p = t_p - pa;
    const double pitch_ang = involute_angle(r.rb, t_p);
    const double shift = half + inv_p - pitch_ang;

    const int n_inv = 4;
    std::vector<gp_Pnt> tooth;
    if (r.rf + 1e-9 < r.rb) {
        const double a0 = involute_angle(r.rb, t_f) - shift;
        tooth.push_back(rot2({r.rf, 0, 0}, a0));
    }
    std::vector<gp_Pnt> inv;
    involute_pts(r.rb, t_f, t_a, n_inv, &inv);
    for (auto& q : inv) tooth.push_back(rot2(q, -shift));
    const gp_Pnt tip_r = tooth.back();
    const double a_tip_r = std::atan2(tip_r.Y(), tip_r.X());
    std::vector<gp_Pnt> left = tooth;
    for (auto& q : left) q = {q.X(), -q.Y(), 0.0};
    std::reverse(left.begin(), left.end());
    const double a_tip_l = std::atan2(left.front().Y(), left.front().X());
    std::vector<gp_Pnt> one;
    one.insert(one.end(), tooth.begin(), tooth.end());
    const int n_tip = 1;
    for (int i = 1; i < n_tip; ++i) {
        const double a = a_tip_r + (a_tip_l - a_tip_r) * static_cast<double>(i) / n_tip;
        one.push_back({r.ra * std::cos(a), r.ra * std::sin(a), 0.0});
    }
    one.insert(one.end(), left.begin(), left.end());

    std::vector<gp_Pnt> all;
    const double pitch = 2.0 * kPi / static_cast<double>(p.teeth);
    for (int k = 0; k < p.teeth; ++k) {
        const double a0 = static_cast<double>(k) * pitch;
        std::vector<gp_Pnt> tk;
        for (const auto& q : one) tk.push_back(rot2(q, a0));
        if (k > 0 && !all.empty() && r.rf > 0.2) {
            const gp_Pnt prev = all.back();
            const gp_Pnt nxt = tk.front();
            const double a1 = std::atan2(prev.Y(), prev.X());
            double a2 = std::atan2(nxt.Y(), nxt.X());
            if (a2 < a1) a2 += 2.0 * kPi;
            const int n_root = 1;
            for (int i = 1; i <= n_root; ++i) {
                const double a = a1 + (a2 - a1) * static_cast<double>(i) / (n_root + 1);
                all.push_back({r.rf * std::cos(a), r.rf * std::sin(a), 0.0});
            }
        }
        all.insert(all.end(), tk.begin(), tk.end());
    }
    return all;
}

Radii hole_cutter_radii(const Radii& r) {
    Radii er;
    er.rp = r.rp;
    er.rb = r.rb;
    er.ra = r.rf;
    er.rf = r.ra;
    er.helix_deg = r.helix_deg;
    er.outer = r.outer;
    er.bore = 0.0;
    // Polygon chords leave the cutter thin, so ring flanks stay fat. Extra
    // cutter thickness of 4× the named per-side fit opens a 2D flank gap of
    // that fit. Helical 3D min-distance is ~cos(β) times the section gap,
    // and loft chords shrink it further, so scale the cutter until the
    // measured 3D clearance still matches PrinterFitProfile.
    const double fit = std::abs(r.backlash);
    const double helix_rad = std::abs(r.helix_deg) * kPi / 180.0;
    const double shrink = helix_rad > 1.0e-6 ? (std::cos(helix_rad) * 0.85) : 1.0;
    const double extra = 4.0 * fit / std::max(0.55, shrink);
    er.backlash = -(fit + extra);
    return er;
}

std::vector<gp_Pnt> offset_radial(std::vector<gp_Pnt> pts, double delta) {
    if (std::abs(delta) < 1e-12) return pts;
    for (auto& q : pts) {
        const double rad = std::hypot(q.X(), q.Y());
        if (rad < 1e-9) continue;
        const double s = (rad + delta) / rad;
        q = {q.X() * s, q.Y() * s, 0.0};
    }
    return pts;
}

std::vector<gp_Pnt> internal_hole_outline(const GearParams& p, const Radii& r) {
    // Cut an external-gear-shaped hole, then offset every point radially by
    // the named per-side fit. Uniform scale is avoided: this is millimetres
    // per side, matching PrinterFitProfile.
    GearParams ext = p;
    ext.internal = false;
    ext.bore_diameter_mm = 0.0;
    const double fit = std::abs(r.backlash);
    return offset_radial(external_outline(ext, hole_cutter_radii(r)), 3.0 * fit);
}

Handle(Geom_BSplineCurve) fit_bspline(const std::vector<gp_Pnt>& pts) {
    if (pts.size() < 2) return {};
    Handle(NCollection_HArray1<gp_Pnt>) arr =
        new NCollection_HArray1<gp_Pnt>(1, static_cast<int>(pts.size()));
    for (int i = 0; i < static_cast<int>(pts.size()); ++i) arr->SetValue(i + 1, pts[static_cast<size_t>(i)]);
    try {
        GeomAPI_Interpolate interp(arr, false, 1.0e-7);
        interp.Perform();
        if (interp.IsDone() && !interp.Curve().IsNull()) return interp.Curve();
    } catch (const Standard_Failure&) {
    }
    try {
        sx::occt::Array1OfPnt poles(1, static_cast<int>(pts.size()));
        for (int i = 1; i <= static_cast<int>(pts.size()); ++i) poles.SetValue(i, arr->Value(i));
        const int deg = std::min(3, static_cast<int>(pts.size()) - 1);
        return GeomAPI_PointsToBSpline(poles, deg, deg, GeomAbs_C2, 1.0e-6).Curve();
    } catch (const Standard_Failure&) {
        return {};
    }
}

TopoDS_Edge edge_bspline(const std::vector<gp_Pnt>& pts) {
    Handle(Geom_BSplineCurve) c = fit_bspline(pts);
    if (c.IsNull()) return {};
    BRepBuilderAPI_MakeEdge mk(c);
    return mk.IsDone() ? mk.Edge() : TopoDS_Edge();
}

TopoDS_Edge edge_line(const gp_Pnt& a, const gp_Pnt& b) {
    if (a.Distance(b) < 1.0e-9) return {};
    BRepBuilderAPI_MakeEdge mk(a, b);
    return mk.IsDone() ? mk.Edge() : TopoDS_Edge();
}

TopoDS_Edge edge_arc_xy(const gp_Pnt& a, const gp_Pnt& b, double radius) {
    if (radius < 1.0e-9 || a.Distance(b) < 1.0e-9) return {};
    gp_Circ circ(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), radius);
    double a1 = std::atan2(a.Y(), a.X());
    double a2 = std::atan2(b.Y(), b.X());
    if (a2 < a1) a2 += 2.0 * kPi;
    if (a2 - a1 < 1.0e-9) return {};
    BRepBuilderAPI_MakeEdge mk(circ, a1, a2);
    return mk.IsDone() ? mk.Edge() : TopoDS_Edge();
}

// Involute flanks as interpolating B-splines, circular tip/root arcs. Far
// fewer edges than a dense polygon, so helical ThruSections stays tractable.
TopoDS_Wire profile_curve_wire(const GearParams& p, const Radii& r) {
    const double pa = p.pressure_angle_deg * kPi / 180.0;
    const double t_p = std::tan(pa);
    const double t_a = t_at_radius(r.rb, r.ra);
    const double t_f = t_at_radius(r.rb, std::max(r.rb, r.rf));
    const double s = (kPi * p.module_mm) * 0.5 - 0.5 * r.backlash;
    const double half = std::max(0.02, s / (2.0 * r.rp));
    const double inv_p = t_p - pa;
    const double pitch_ang = involute_angle(r.rb, t_p);
    const double shift = half + inv_p - pitch_ang;
    const bool undercut = r.rf + 1e-9 < r.rb;
    const int n_inv = 6;
    const double pitch = 2.0 * kPi / static_cast<double>(p.teeth);

    // One tooth at a0=0 (same layout as external_outline), then rotate copies.
    std::vector<gp_Pnt> right0;
    involute_pts(r.rb, t_f, t_a, n_inv, &right0);
    for (auto& q : right0) q = rot2(q, -shift);
    std::vector<gp_Pnt> left0 = right0;
    for (auto& q : left0) q = {q.X(), -q.Y(), 0.0};
    std::reverse(left0.begin(), left0.end());
    if (right0.size() < 2 || left0.size() < 2) return {};

    gp_Pnt rf_r0, rf_l0;
    if (undercut) {
        const double a_r = involute_angle(r.rb, t_f) - shift;
        rf_r0 = {r.rf * std::cos(a_r), r.rf * std::sin(a_r), 0.0};
        rf_l0 = {rf_r0.X(), -rf_r0.Y(), 0.0};
    }

    BRepBuilderAPI_MakeWire mk;
    gp_Pnt first_pt(0, 0, 0);
    bool have_first = false;
    gp_Pnt prev_end(0, 0, 0);
    bool have_prev = false;

    auto accept = [&](const TopoDS_Edge& e, const gp_Pnt& start, const gp_Pnt& end) {
        if (e.IsNull()) return false;
        if (have_prev && start.Distance(prev_end) > 1.0e-4) {
            TopoDS_Edge bridge = edge_line(prev_end, start);
            if (!bridge.IsNull()) mk.Add(bridge);
        }
        mk.Add(e);
        if (!have_first) {
            first_pt = start;
            have_first = true;
        }
        prev_end = end;
        have_prev = true;
        return true;
    };

    for (int k = 0; k < p.teeth; ++k) {
        const double a0 = static_cast<double>(k) * pitch;
        auto rotn = [&](const gp_Pnt& q) { return rot2(q, a0); };
        std::vector<gp_Pnt> right, left;
        for (const auto& q : right0) right.push_back(rotn(q));
        for (const auto& q : left0) left.push_back(rotn(q));
        if (undercut) {
            gp_Pnt rf_r = rotn(rf_r0);
            accept(edge_line(rf_r, right.front()), rf_r, right.front());
        }
        accept(edge_bspline(right), right.front(), right.back());
        accept(edge_arc_xy(right.back(), left.front(), r.ra), right.back(), left.front());
        accept(edge_bspline(left), left.front(), left.back());
        if (undercut) {
            gp_Pnt rf_l = rotn(rf_l0);
            accept(edge_line(left.back(), rf_l), left.back(), rf_l);
        }
        const gp_Pnt root_here = have_prev ? prev_end : left.back();
        const double a_next = static_cast<double>(k + 1) * pitch;
        gp_Pnt next_start = rot2(undercut ? rf_r0 : right0.front(), a_next);
        if (k + 1 < p.teeth) {
            accept(edge_arc_xy(root_here, next_start, r.rf), root_here, next_start);
        } else if (have_first) {
            accept(edge_arc_xy(root_here, first_pt, r.rf), root_here, first_pt);
        }
    }
    if (!mk.IsDone()) return {};
    return mk.Wire();
}

TopoDS_Face face_from_wire(const TopoDS_Wire& w) {
    if (w.IsNull()) return {};
    BRepBuilderAPI_MakeFace mk(gp_Pln(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1))), w);
    return mk.IsDone() ? mk.Face() : TopoDS_Face();
}

bool solid_ok(const TopoDS_Shape& s) {
    return !s.IsNull() && shape::is_valid(s) && shape::volume(s) > 1.0e-4;
}

TopoDS_Shape fix_shape(const TopoDS_Shape& s) {
    if (s.IsNull()) return s;
    ShapeFix_Shape fx(s);
    fx.Perform();
    return fx.Shape().IsNull() ? s : fx.Shape();
}

TopoDS_Shape fuse_s(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    op.SetFuzzyValue(0.02);
    op.Build();
    return op.IsDone() ? fix_shape(op.Shape()) : TopoDS_Shape();
}

TopoDS_Shape cut_s(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull() || b.IsNull()) return a;
    BRepAlgoAPI_Cut op(a, b);
    op.SetFuzzyValue(0.02);
    op.Build();
    return op.IsDone() ? fix_shape(op.Shape()) : TopoDS_Shape();
}

TopoDS_Wire moved_wire(const TopoDS_Wire& base, double z, double ang) {
    gp_Trsf rot, tr;
    rot.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), ang);
    tr.SetTranslation(gp_Vec(0, 0, z));
    TopoDS_Shape moved = BRepBuilderAPI_Transform(base, tr * rot, true).Shape();
    if (moved.IsNull() || moved.ShapeType() != TopAbs_WIRE) return {};
    return TopoDS::Wire(moved);
}

double angle_on_helix_wire(const TopoDS_Wire& helix, double t) {
    TopExp_Explorer ex(helix, TopAbs_EDGE);
    if (!ex.More()) return 0.0;
    double f = 0, l = 0;
    Handle(Geom_Curve) c = BRep_Tool::Curve(TopoDS::Edge(ex.Current()), f, l);
    if (c.IsNull()) return 0.0;
    const gp_Pnt p = c->Value(f + t * (l - f));
    return std::atan2(p.Y(), p.X());
}

// Planar involute sections, each a rigid rotation about Z. That is the
// gear helix (profile stays XY-parallel); a Frenet sweep of curves::helix
// would tilt the tooth. B-spline flanks yield one face per edge. When a
// Foundation-8 pitch-cylinder helix is provided, section angles come from
// it; otherwise ang0→ang1 is the same linear U(z) law.
TopoDS_Shape loft_helix(const TopoDS_Wire& base, double z0, double z1, double ang0, double ang1,
                        int nsec, const TopoDS_Wire& guide, double g0, double g1) {
    if (base.IsNull()) return {};
    if (nsec < 2) nsec = 2;
    BRepOffsetAPI_ThruSections thru(true, false, 1.0e-3);
    thru.CheckCompatibility(false);
    for (int i = 0; i <= nsec; ++i) {
        const double t = static_cast<double>(i) / static_cast<double>(nsec);
        const double ang = guide.IsNull() ? (ang0 + (ang1 - ang0) * t)
                                          : angle_on_helix_wire(guide, g0 + (g1 - g0) * t);
        TopoDS_Wire w = moved_wire(base, z0 + (z1 - z0) * t, ang);
        if (w.IsNull()) return {};
        thru.AddWire(w);
    }
    try {
        thru.Build();
    } catch (const Standard_Failure&) {
        return {};
    }
    if (!thru.IsDone()) return {};
    return fix_shape(thru.Shape());
}

TopoDS_Shape herringbone_solid(const TopoDS_Wire& base, double h, double twist, double rp) {
    // Lower half twists 0 → twist; upper half mirrors back to 0. Two lofts
    // keep a C0 chevron at mid-height (a single smooth ThruSections would
    // round the reversal). Section angles come from the F8 pitch-cylinder
    // helix (linear U vs V on Geom_CylindricalSurface).
    TopoDS_Wire guide;
    const double pitch = std::abs(twist) < 1.0e-12 ? 1.0 : (kPi * h / std::abs(twist));
    const double turns = std::max((0.5 * h) / pitch, 1.0e-6);
    try {
        guide = curves::helix(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), std::max(rp, 0.1), pitch,
                              turns, twist < 0.0);
    } catch (const std::runtime_error&) {
        guide = {};
    }
    const double a_mid = guide.IsNull() ? twist : angle_on_helix_wire(guide, 1.0);
    TopoDS_Shape lower = loft_helix(base, 0.0, 0.5 * h, 0.0, a_mid, 2, guide, 0.0, 1.0);
    TopoDS_Shape upper = loft_helix(base, 0.5 * h, h, a_mid, 0.0, 2, guide, 1.0, 0.0);
    if (!solid_ok(lower) || !solid_ok(upper)) return {};
    TopoDS_Shape fused = fuse_s(lower, upper);
    return solid_ok(fused) ? fused : TopoDS_Shape();
}

TopoDS_Shape prism_z(const TopoDS_Face& f, double h) {
    return BRepPrimAPI_MakePrism(f, gp_Vec(0, 0, h)).Shape();
}

TopoDS_Shape cut_bore(const TopoDS_Shape& solid, double bore_r, double h) {
    if (bore_r <= 0.05) return solid;
    gp_Ax2 ax(gp_Pnt(0, 0, -0.5), gp_Dir(0, 0, 1));
    TopoDS_Shape cyl = BRepPrimAPI_MakeCylinder(ax, bore_r, h + 1.0).Shape();
    return cut_s(solid, cyl);
}

}  // namespace

double gear_pitch_radius_mm(int teeth, double module_mm) {
    return 0.5 * module_mm * static_cast<double>(std::max(1, teeth));
}

double planetary_carrier_sun_ratio(int z_sun, int z_ring) {
    const double d = static_cast<double>(z_sun + z_ring);
    if (std::abs(d) < 1e-12) return 0.0;
    return static_cast<double>(z_sun) / d;
}

double planetary_planet_sun_ratio(int z_sun, int z_planet, int z_ring) {
    const double d = static_cast<double>(z_sun + z_ring) * static_cast<double>(std::max(1, z_planet));
    if (std::abs(d) < 1e-12) return 0.0;
    return -static_cast<double>(z_sun) * static_cast<double>(z_ring) / d;
}

bool validate_gear_params(const GearParams& p, std::string* code, std::string* err) {
    auto fail = [&](const char* c, const char* m) {
        if (code) *code = c;
        if (err) *err = m;
        return false;
    };
    if (p.teeth < 6) return fail("gear.invalid_params", "teeth must be >= 6");
    if (p.module_mm <= 0.05) return fail("gear.invalid_params", "module_mm must be positive");
    if (p.height_mm <= 0.05) return fail("gear.invalid_params", "height_mm must be positive");
    if (p.pressure_angle_deg <= 5.0 || p.pressure_angle_deg >= 40.0)
        return fail("gear.invalid_params", "pressure_angle_deg out of range");
    if (p.helix_angle_deg < 0.0 || p.helix_angle_deg >= 45.0)
        return fail("gear.invalid_params", "helix_angle_deg out of range");
    if (p.helix_hand == 0) return fail("gear.invalid_params", "helix_hand must be ±1");
    if (p.internal && p.outer_radius_mm < 0.0)
        return fail("gear.invalid_params", "outer_radius_mm invalid");
    return true;
}

bool validate_planetary_ratio(int z_sun, int z_planet, int z_ring, int num_planets,
                              std::string* code, std::string* err) {
    auto fail = [&](const char* c, const char* m) {
        if (code) *code = c;
        if (err) *err = m;
        return false;
    };
    if (z_sun < 6 || z_planet < 6 || z_ring < 12 || num_planets < 2)
        return fail("gear.invalid_params", "tooth counts or planet count invalid");
    if (z_ring != z_sun + 2 * z_planet)
        return fail("gear.invalid_ratio", "Z_ring must equal Z_sun + 2 * Z_planet");
    if ((z_sun + z_ring) % num_planets != 0)
        return fail("gear.invalid_ratio", "(Z_sun + Z_ring) must be divisible by num_planets");
    return true;
}

GearParams gear_params_from_json(const nlohmann::json& j) {
    GearParams p;
    if (!j.is_object()) return p;
    auto num = [&](const char* k, double* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<double>();
    };
    auto i32 = [&](const char* k, int* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<int>();
    };
    i32("teeth", &p.teeth);
    num("module_mm", &p.module_mm);
    num("module", &p.module_mm);
    num("pressure_angle_deg", &p.pressure_angle_deg);
    num("height_mm", &p.height_mm);
    num("height", &p.height_mm);
    num("bore_diameter_mm", &p.bore_diameter_mm);
    num("helix_angle_deg", &p.helix_angle_deg);
    i32("helix_hand", &p.helix_hand);
    if (j.contains("left_handed") && j["left_handed"].is_boolean() && j["left_handed"].get<bool>())
        p.helix_hand = -1;
    if (p.helix_hand < 0) p.helix_hand = -1;
    else p.helix_hand = 1;
    num("backlash_mm", &p.backlash_mm);
    num("outer_radius_mm", &p.outer_radius_mm);
    if (j.contains("internal")) p.internal = j["internal"].is_boolean() ? j["internal"].get<bool>()
                                                                        : j["internal"].get<int>() != 0;
    if (j.contains("clearance_fit") && j["clearance_fit"].is_string())
        p.clearance_fit = j["clearance_fit"].get<std::string>();
    if (j.contains("fit") && j["fit"].is_string()) p.clearance_fit = j["fit"].get<std::string>();
    if (j.contains("name") && j["name"].is_string()) p.name = j["name"].get<std::string>();
    if (j.contains("kind") && j["kind"].is_string()) {
        const std::string k = j["kind"].get<std::string>();
        if (k == "herringbone" || k == "double_helical") {
            if (p.helix_angle_deg <= 0.0) p.helix_angle_deg = kGearHelixDeg;
        } else if (k == "internal") {
            p.internal = true;
        }
    }
    return p;
}

GearboxParams gearbox_params_from_json(const nlohmann::json& j) {
    GearboxParams p;
    if (!j.is_object()) return p;
    auto num = [&](const char* k, double* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<double>();
    };
    auto i32 = [&](const char* k, int* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<int>();
    };
    i32("z_sun", &p.z_sun);
    i32("z_planet", &p.z_planet);
    i32("z_ring", &p.z_ring);
    i32("num_planets", &p.num_planets);
    i32("planets", &p.num_planets);
    num("module_mm", &p.module_mm);
    num("pressure_angle_deg", &p.pressure_angle_deg);
    num("helix_angle_deg", &p.helix_angle_deg);
    num("height_mm", &p.height_mm);
    num("backlash_mm", &p.backlash_mm);
    num("sun_bore_mm", &p.sun_bore_mm);
    num("planet_bore_mm", &p.planet_bore_mm);
    if (j.contains("carrier")) p.carrier = j["carrier"].is_boolean() ? j["carrier"].get<bool>()
                                                                     : j["carrier"].get<int>() != 0;
    if (j.contains("clearance_fit") && j["clearance_fit"].is_string())
        p.clearance_fit = j["clearance_fit"].get<std::string>();
    return p;
}

nlohmann::json gear_json(const GearResult& r) {
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.error},
            {"body", r.body.is_null() ? "" : r.body.str()},
            {"pitch_radius_mm", r.pitch_radius_mm},
            {"tip_radius_mm", r.tip_radius_mm},
            {"root_radius_mm", r.root_radius_mm},
            {"backlash_mm", r.backlash_mm},
            {"volume", r.volume},
            {"herringbone", r.herringbone},
            {"helix_hand", r.helix_hand},
            {"internal", r.internal},
            {"ids", nlohmann::json::array({r.body.is_null() ? "" : r.body.str()})}};
}

nlohmann::json gearbox_dims_json() {
    return {{"z_sun", kGearSunTeeth},
            {"z_planet", kGearPlanetTeeth},
            {"z_ring", kGearRingTeeth},
            {"num_planets", kGearPlanetCount},
            {"module_mm", kGearModuleMm},
            {"pressure_angle_deg", kGearPressureDeg},
            {"helix_angle_deg", kGearHelixDeg},
            {"height_mm", kGearHeightMm},
            {"carrier_sun_ratio", planetary_carrier_sun_ratio(kGearSunTeeth, kGearRingTeeth)},
            {"planet_sun_ratio",
             planetary_planet_sun_ratio(kGearSunTeeth, kGearPlanetTeeth, kGearRingTeeth)},
            {"clearance_fit", "free"},
            {"backlash_mm", kFitFreeMm}};
}

nlohmann::json gearbox_json(const GearboxResult& r) {
    nlohmann::json planets = nlohmann::json::array();
    for (const auto& id : r.planets) planets.push_back(id.str());
    nlohmann::json inst_p = nlohmann::json::array();
    for (const auto& id : r.inst_planets) inst_p.push_back(id.str());
    nlohmann::json jp = nlohmann::json::array();
    for (const auto& id : r.joint_planets) jp.push_back(id.str());
    nlohmann::json cp = nlohmann::json::array();
    for (const auto& id : r.coupler_planets) cp.push_back(id.str());
    nlohmann::json sweep = nlohmann::json::array();
    for (const auto& row : r.sweep) {
        sweep.push_back({{"parameter", row.parameter},
                         {"carrier_rad", row.carrier_rad},
                         {"sun_rad", row.sun_rad},
                         {"min_clearance_mm", row.min_clearance_mm},
                         {"clash", row.clash}});
    }
    nlohmann::json ids = nlohmann::json::array();
    if (!r.sun.is_null()) ids.push_back(r.sun.str());
    for (const auto& id : r.planets) ids.push_back(id.str());
    if (!r.ring.is_null()) ids.push_back(r.ring.str());
    if (!r.carrier.is_null()) ids.push_back(r.carrier.str());
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.error},
            {"sun", r.sun.is_null() ? "" : r.sun.str()},
            {"ring", r.ring.is_null() ? "" : r.ring.str()},
            {"carrier", r.carrier.is_null() ? "" : r.carrier.str()},
            {"planets", planets},
            {"inst_sun", r.inst_sun.is_null() ? "" : r.inst_sun.str()},
            {"inst_ring", r.inst_ring.is_null() ? "" : r.inst_ring.str()},
            {"inst_carrier", r.inst_carrier.is_null() ? "" : r.inst_carrier.str()},
            {"inst_planets", inst_p},
            {"joint_sun", r.joint_sun.is_null() ? "" : r.joint_sun.str()},
            {"joint_carrier", r.joint_carrier.is_null() ? "" : r.joint_carrier.str()},
            {"joint_planets", jp},
            {"coupler_carrier", r.coupler_carrier.is_null() ? "" : r.coupler_carrier.str()},
            {"coupler_planets", cp},
            {"z_sun", r.z_sun},
            {"z_planet", r.z_planet},
            {"z_ring", r.z_ring},
            {"num_planets", r.num_planets},
            {"module_mm", r.module_mm},
            {"carrier_sun_ratio", r.carrier_sun_ratio},
            {"planet_sun_ratio", r.planet_sun_ratio},
            {"measured_ratio", r.measured_ratio},
            {"backlash_mm", r.backlash_mm},
            {"min_clearance_mm", r.min_clearance_mm},
            {"max_overhang_slope_deg", r.max_overhang_slope_deg},
            {"overhang_ok", r.overhang_ok},
            {"interference_ok", r.interference_ok},
            {"sweep", sweep},
            {"ids", ids}};
}

namespace {
thread_local TopoDS_Shape g_last_gear_solid;
}

bool make_gear_solid(const GearParams& p, GearResult* out, std::string* err) {
    if (out) *out = {};
    g_last_gear_solid = {};
    std::string code, msg;
    if (!validate_gear_params(p, &code, &msg)) {
        if (out) {
            out->code = code;
            out->error = msg;
        }
        if (err) *err = msg;
        return false;
    }
    const int hand = p.helix_hand < 0 ? -1 : 1;
    const Radii r = radii_of(p);
    if (out) {
        out->pitch_radius_mm = r.rp;
        out->tip_radius_mm = r.ra;
        out->root_radius_mm = r.rf;
        out->backlash_mm = r.backlash;
        out->herringbone = false;
        out->helix_hand = hand;
        out->internal = p.internal;
    }
    std::vector<gp_Pnt> outline =
        p.internal ? internal_hole_outline(p, r) : external_outline(p, r);
    if (outline.size() < 8) {
        if (err) *err = "gear outline failed";
        if (out) {
            out->code = "gear.invalid_params";
            out->error = "gear outline failed";
        }
        return false;
    }
    GearParams outline_p = p;
    outline_p.internal = false;
    const Radii outline_r = p.internal ? hole_cutter_radii(r) : r;
    const double h = p.height_mm;
    const double helix = p.helix_angle_deg * kPi / 180.0;
    const bool want_herringbone = helix > 1.0e-6;
    // Axial pitch of the pitch-cylinder helix (same argument as curves::helix).
    // Twist over dh is 2π · dh / pitch = dh · tan(β) / rp.
    const double helix_pitch =
        std::abs(helix) < 1.0e-12 ? 0.0 : (2.0 * kPi * r.rp / std::tan(helix));
    const double twist = helix_pitch > 1.0e-9
                             ? static_cast<double>(hand) * 2.0 * kPi * (0.5 * h) / helix_pitch
                             : 0.0;

    auto solid_from_wire = [&](const TopoDS_Wire& w, bool helical) -> TopoDS_Shape {
        if (w.IsNull()) return {};
        TopoDS_Shape s;
        if (helical) {
            TopoDS_Shape body = herringbone_solid(w, h, twist, r.rp);
            if (!solid_ok(body)) return {};
            if (p.internal) {
                gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
                s = cut_s(BRepPrimAPI_MakeCylinder(ax, r.outer, h).Shape(), body);
            } else {
                s = body;
            }
            return solid_ok(s) ? s : TopoDS_Shape();
        }
        TopoDS_Face f = face_from_wire(w);
        if (f.IsNull()) return {};
        if (p.internal) {
            gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
            s = cut_s(BRepPrimAPI_MakeCylinder(ax, r.outer, h).Shape(), prism_z(f, h));
        } else {
            s = prism_z(f, h);
        }
        return solid_ok(s) ? s : TopoDS_Shape();
    };

    TopoDS_Shape solid;
    TopoDS_Wire poly = wire_from_pts(outline);
    // A 36-tooth B-spline wire is fine as a ThruSections loft, but MakeFace
    // on that wire (spur internal hole) is too expensive. Keep exact flanks
    // on external gears; loft/prism the polygon hole for internal rings.
    TopoDS_Wire curved = p.internal ? TopoDS_Wire() : profile_curve_wire(outline_p, outline_r);
    if (want_herringbone) {
        if (!curved.IsNull()) solid = solid_from_wire(curved, true);
        if (!solid_ok(solid)) solid = solid_from_wire(poly, true);
        if (solid_ok(solid) && out) out->herringbone = true;
    }
    if (!solid_ok(solid)) {
        if (!curved.IsNull()) solid = solid_from_wire(curved, false);
        if (!solid_ok(solid)) solid = solid_from_wire(poly, false);
        if (out) out->herringbone = false;
    }
    solid = cut_bore(solid, r.bore, h);
    if (!solid_ok(solid)) {
        if (err) *err = "gear solid failed";
        if (out) {
            out->code = "gear.invalid_params";
            out->error = "gear solid failed";
        }
        return false;
    }
    g_last_gear_solid = solid;
    if (out) {
        out->volume = shape::volume(solid);
        out->ok = true;
    }
    return true;
}

TopoDS_Shape take_last_gear_solid() {
    TopoDS_Shape s = g_last_gear_solid;
    g_last_gear_solid = {};
    return s;
}

bool add_gear(Document& doc, const GearParams& p, GearResult* out, std::string* err) {
    GearResult local;
    GearResult* r = out ? out : &local;
    if (!make_gear_solid(p, r, err)) return false;
    TopoDS_Shape solid = take_last_gear_solid();
    if (solid.IsNull()) {
        if (err) *err = "gear solid missing";
        r->ok = false;
        r->code = "gear.invalid_params";
        r->error = "gear solid missing";
        return false;
    }
    r->body = doc.add_body(solid, p.name.empty() ? "gear" : p.name);
    r->ok = !r->body.is_null();
    if (!r->ok) {
        r->code = "gear.invalid_params";
        r->error = "add_body failed";
        if (err) *err = r->error;
    }
    return r->ok;
}

}  // namespace sx
