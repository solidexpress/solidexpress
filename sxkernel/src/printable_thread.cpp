#include "sx/printable_thread.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <Bnd_Box.hxx>
#include <Standard_Failure.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax1.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <stdexcept>

#include "sx/curves.hpp"
#include "sx/shape_utils.hpp"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

namespace sx {
namespace {

constexpr double kEps = 1e-9;

TopoDS_Shape fuse2(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    if (!op.IsDone()) throw std::runtime_error("thread fuse failed");
    return op.Shape();
}

TopoDS_Shape cut2(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    BRepAlgoAPI_Cut op(a, b);
    if (!op.IsDone()) throw std::runtime_error("thread cut failed");
    return op.Shape();
}

void trapezoid_radii(const PrintableThreadParams& p, double& r_inner, double& r_outer,
                     double& half_inner, double& half_outer) {
    const double included = (p.form == ThreadForm::Trapezoidal) ? 30.0 : 60.0;
    const double half_apex = included * M_PI / 360.0;
    const double tan_flank = std::tan(half_apex);
    double d = p.major_diameter_mm;
    double D4 = p.nut_major_mm > kEps ? p.nut_major_mm : d + 2.0 * p.fit_mm;
    double D1 = p.nut_minor_mm > kEps ? p.nut_minor_mm : d - p.pitch_mm;
    if (D1 <= kEps) D1 = d - p.pitch_mm;
    const double r_major_bolt = 0.5 * d;
    const double r_major_nut = 0.5 * D4;
    const double r_minor_nut = 0.5 * D1;
    const double ac = std::max(0.0, p.fit_mm);
    const double r_root_bolt = r_minor_nut - ac;
    if (p.internal) {
        r_inner = std::max(0.2, r_minor_nut - 0.15);
        r_outer = r_major_nut + 0.15;
    } else {
        r_inner = std::max(0.2, r_root_bolt);
        r_outer = r_major_bolt + 0.15;
    }
    const double height = r_outer - r_inner;
    half_inner = 0.18 * p.pitch_mm;
    half_outer = half_inner + height * tan_flank;
}

BRepBuilderAPI_MakeWire trapezoid_wire(const PrintableThreadParams& p, const gp_Pnt& o) {
    const gp_Vec radial(p.axis.XDirection());
    const gp_Vec axial(p.axis.Direction());
    double r_inner = 0, r_outer = 0, half_inner = 0, half_outer = 0;
    trapezoid_radii(p, r_inner, r_outer, half_inner, half_outer);
    const gp_Pnt inner_lo = o.Translated(radial * r_inner).Translated(axial * (-half_inner));
    const gp_Pnt inner_hi = o.Translated(radial * r_inner).Translated(axial * half_inner);
    const gp_Pnt outer_hi = o.Translated(radial * r_outer).Translated(axial * half_outer);
    const gp_Pnt outer_lo = o.Translated(radial * r_outer).Translated(axial * (-half_outer));
    BRepBuilderAPI_MakeWire mk;
    auto add = [&](const gp_Pnt& a, const gp_Pnt& b) {
        BRepBuilderAPI_MakeEdge e(a, b);
        if (!e.IsDone()) throw std::runtime_error("thread profile edge failed");
        mk.Add(e.Edge());
    };
    add(inner_lo, inner_hi);
    add(inner_hi, outer_hi);
    add(outer_hi, outer_lo);
    add(outer_lo, inner_lo);
    if (!mk.IsDone()) throw std::runtime_error("thread profile wire failed");
    return mk;
}

// Closed trapezoid (or truncated V) in the radial–axial plane, swept on a helix.
TopoDS_Shape profile_segment(const PrintableThreadParams& p, double z0, double nturns) {
    const gp_Vec axial(p.axis.Direction());
    const gp_Pnt o = p.axis.Location().Translated(axial * z0);
    gp_Ax2 ax(o, p.axis.Direction(), p.axis.XDirection());
    double r_inner = 0, r_outer = 0, half_inner = 0, half_outer = 0;
    trapezoid_radii(p, r_inner, r_outer, half_inner, half_outer);
    (void)half_inner;
    (void)half_outer;
    const double helix_r = p.internal ? r_inner : r_outer;
    BRepBuilderAPI_MakeWire mk = trapezoid_wire(p, o);
    TopoDS_Wire spine = curves::helix(ax, helix_r, p.pitch_mm, nturns, p.left_handed);
    BRepOffsetAPI_MakePipeShell shell(spine);
    shell.SetMode(ax.Direction());
    shell.Add(mk.Wire(), false, true);
    shell.Build();
    if (!shell.IsDone()) throw std::runtime_error("thread MakePipeShell failed");
    if (!shell.MakeSolid()) throw std::runtime_error("thread MakePipeShell could not make solid");
    return shell.Shape();
}

// Revolution of the same trapezoid — printable 30°/60° flanks, no helix.
TopoDS_Shape lathe_ring(const PrintableThreadParams& p, double z0) {
    const gp_Vec axial(p.axis.Direction());
    const gp_Pnt o = p.axis.Location().Translated(axial * z0);
    BRepBuilderAPI_MakeWire mk = trapezoid_wire(p, o);
    BRepBuilderAPI_MakeFace face(mk.Wire());
    if (!face.IsDone()) throw std::runtime_error("thread lathe face failed");
    gp_Ax1 ax1(p.axis.Location(), p.axis.Direction());
    BRepPrimAPI_MakeRevol rev(face.Face(), ax1);
    if (!rev.IsDone()) throw std::runtime_error("thread lathe revol failed");
    return rev.Shape();
}

TopoDS_Shape chamfer_ring(const PrintableThreadParams& p, double z_along, bool start) {
    const double major = p.internal
                             ? (p.nut_major_mm > kEps ? p.nut_major_mm : p.major_diameter_mm + 2.0 * p.fit_mm)
                             : p.major_diameter_mm;
    const double r = 0.5 * major;
    const double h = std::max(0.05, p.chamfer_mm);
    gp_Vec axial(p.axis.Direction());
    if (!start) axial.Reverse();
    const gp_Pnt loc = p.axis.Location().Translated(gp_Vec(p.axis.Direction()) * z_along);
    gp_Ax2 ax(loc, gp_Dir(axial), p.axis.XDirection());
    // 45° chamfer: cone from r to r±h over height h.
    const double r_out = p.internal ? r + h : r;
    const double r_in = p.internal ? r : std::max(0.2, r - h);
    return BRepPrimAPI_MakeCone(ax, r_out, r_in, h).Shape();
}

TopoDS_Shape bed_flat_box(const TopoDS_Shape& solid, double thick) {
    Bnd_Box bb;
    BRepBndLib::Add(solid, bb);
    double x0, y0, z0, x1, y1, z1;
    bb.Get(x0, y0, z0, x1, y1, z1);
    const double pad = 1.0;
    gp_Pnt p(x0 - pad, y0 - pad, z0 - 0.05);
    return BRepPrimAPI_MakeBox(p, (x1 - x0) + 2 * pad, (y1 - y0) + 2 * pad, thick + 0.05).Shape();
}

}  // namespace

PrintableThreadParams params_from_spec(const ThreadSpec& spec, const gp_Ax2& axis, double turns,
                                       bool internal, double fit_mm) {
    PrintableThreadParams p;
    p.axis = axis;
    p.major_diameter_mm = spec.major_diameter_mm;
    p.pitch_mm = spec.pitch_mm;
    p.turns = turns;
    p.form = spec.form;
    p.internal = internal;
    p.fit_mm = fit_mm;
    p.nut_major_mm = spec.nut_major_mm;
    p.nut_minor_mm = spec.nut_minor_mm;
    if (p.nut_major_mm <= kEps && fit_mm > kEps)
        p.nut_major_mm = spec.major_diameter_mm + 2.0 * fit_mm;
    return p;
}

TopoDS_Shape printable_thread_cutter(const PrintableThreadParams& p) {
    if (p.major_diameter_mm <= 0.0) throw std::runtime_error("major_diameter must be positive");
    if (p.pitch_mm <= 0.0) throw std::runtime_error("pitch must be positive");
    if (p.turns <= 0.0) throw std::runtime_error("turns must be positive");

    const int nfull = static_cast<int>(std::floor(p.turns + 1e-12));
    const double frac = p.turns - static_cast<double>(nfull);
    TopoDS_Shape acc;
    auto add_turn = [&](double z0, double nturns) {
        if (p.helical) {
            try {
                acc = fuse2(acc, profile_segment(p, z0, nturns));
                return;
            } catch (const Standard_Failure&) {
            } catch (const std::exception&) {
            }
        }
        acc = fuse2(acc, lathe_ring(p, z0 + 0.5 * p.pitch_mm * nturns));
    };
    for (int i = 0; i < nfull; ++i) add_turn(p.pitch_mm * static_cast<double>(i), 1.0);
    if (frac > 1e-9) add_turn(p.pitch_mm * static_cast<double>(nfull), frac);
    if (acc.IsNull()) throw std::runtime_error("thread cutter empty");
    return acc;
}

bool cut_printable_thread(TopoDS_Shape& target, const PrintableThreadParams& p, std::string* err) {
    try {
        TopoDS_Shape cutter = printable_thread_cutter(p);
        target = cut2(target, cutter);
        if (p.chamfer_mm > kEps) {
            const double z0 = 0.0;
            const double z1 = p.pitch_mm * p.turns;
            target = cut2(target, chamfer_ring(p, z0, true));
            target = cut2(target, chamfer_ring(p, z1, false));
        }
        if (p.bed_flats && p.bed_flat_mm > kEps) {
            const gp_Dir ax = p.axis.Direction();
            if (std::abs(ax.Z()) < 0.5)
                target = cut2(target, bed_flat_box(target, p.bed_flat_mm));
        }
        if (target.IsNull() || !shape::is_valid(target) || shape::count(target).solids < 1 ||
            shape::volume(target) <= 0.0) {
            if (err) *err = "thread destroyed the solid";
            return false;
        }
        return true;
    } catch (const Standard_Failure& e) {
        if (err) *err = std::string("thread failed: ") + e.GetMessageString();
        return false;
    } catch (const std::exception& e) {
        if (err) *err = e.what();
        return false;
    }
}

}  // namespace sx
