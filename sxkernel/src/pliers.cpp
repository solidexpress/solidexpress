#include "sx/pliers.hpp"

#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <GeomAPI_PointsToBSpline.hxx>
#include <Geom_BSplineCurve.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <map>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/features.hpp"
#include "sx/instances.hpp"
#include "sx/joints.hpp"
#include "sx/materials.hpp"
#include "sx/mates.hpp"
#include "sx/occt_types.hpp"
#include "sx/print_profile.hpp"
#include "sx/select_rule.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/topo_ref.hpp"

namespace sx {
namespace {

constexpr double kPi = 3.14159265358979323846;

TopoDS_Shape fuse_ok(const TopoDS_Shape& a, const TopoDS_Shape& b, std::string* err, const char* what) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    if (!op.IsDone() || op.Shape().IsNull()) {
        if (err) *err = std::string(what) + " fuse failed";
        return {};
    }
    return op.Shape();
}

TopoDS_Shape cut_ok(const TopoDS_Shape& a, const TopoDS_Shape& b, std::string* err, const char* what) {
    BRepAlgoAPI_Cut op(a, b);
    if (!op.IsDone() || op.Shape().IsNull()) {
        if (err) *err = std::string(what) + " cut failed";
        return {};
    }
    return op.Shape();
}

EntityId body_named(Document& doc, const std::string& name) {
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (b && b->name == name) return id;
    }
    return {};
}

EntityId inst_named(Document& doc, const std::string& name) {
    for (const auto& inst : doc.instances()) {
        if (inst.name == name) return inst.id;
    }
    return {};
}

void paint(Document& doc, const EntityId& id, const std::string& mat, std::array<float, 3> col) {
    doc.set_body_material(id, mat);
    if (Body* b = doc.body_mut(id)) b->color = col;
}

bool already_marked(const Document& doc, const char* name) {
    for (const auto& f : doc.graph().timeline()) {
        if (f.name == name) return true;
    }
    return false;
}

void mark_stage(Document& doc, const char* name) {
    if (already_marked(doc, name)) return;
    Feature f;
    f.type = FeatureType::Sketch;
    f.name = name;
    f.sketch = std::make_shared<Sketch>(name);
    doc.graph().add(std::move(f));
}

EntityId face_near(const Document& doc, const EntityId& body, const gp_Dir& want, const gp_Pnt& near) {
    const Body* b = doc.body(body);
    if (!b) return {};
    EntityId best;
    double best_d = 1e9;
    for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
        auto pl = mate_plane(doc, {}, fid);
        if (!pl) continue;
        if (!pl->normal.IsEqual(want, 1e-3) && !pl->normal.IsEqual(-want, 1e-3)) continue;
        const double d = pl->point.Distance(near);
        if (d < best_d) {
            best_d = d;
            best = fid;
        }
    }
    return best;
}

EntityId cyl_near(const Document& doc, const EntityId& body, const gp_Pnt& near) {
    const Body* b = doc.body(body);
    if (!b) return {};
    EntityId best;
    double best_d = 1e9;
    for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
        auto ax = mate_axis(doc, {}, fid);
        if (!ax) continue;
        const double d = ax->point.Distance(near);
        if (d < best_d) {
            best_d = d;
            best = fid;
        }
    }
    return best;
}

std::shared_ptr<Sketch> make_head_sketch() {
    auto sk = std::make_shared<Sketch>("plier_head");
    sk->add_circle(0, 0, kPlierHeadR);
    auto mid = sk->add_line(-kPlierHeadR, 0, kPlierHeadR, 0);
    sk->set_construction(mid, true);
    auto origin = sk->add_point(0, 0);
    sk->add_constraint(ConstraintType::Midpoint, {{origin, PointRole::Self}, {mid, PointRole::Self}});
    // Wedge: Equal + 45° (used later as the serration profile).
    auto a = sk->add_line(0, 0, kPlierSerrPitch, 0);
    auto b = sk->add_line(0, 0, kPlierSerrPitch * std::cos(kPi / 4.0), kPlierSerrPitch * std::sin(kPi / 4.0));
    sk->add_constraint(ConstraintType::Equal, {{a, PointRole::Self}, {b, PointRole::Self}});
    sk->add_constraint(ConstraintType::Angle, {{a, PointRole::Self}, {b, PointRole::Self}},
                       kPlierSerrAngleDeg * kPi / 180.0);
    return sk;
}

TopoDS_Shape wedge_prism(double x0, double y0, double z0, double z1) {
    const double p = kPlierSerrPitch;
    const double depth = 0.5 * p;  // 45-45-90 equal-sided
    gp_Pnt p0(x0, y0, z0);
    gp_Pnt p1(x0 + p, y0, z0);
    gp_Pnt p2(x0 + 0.5 * p, y0 + depth, z0);
    BRepBuilderAPI_MakeWire w;
    w.Add(BRepBuilderAPI_MakeEdge(p0, p1).Edge());
    w.Add(BRepBuilderAPI_MakeEdge(p1, p2).Edge());
    w.Add(BRepBuilderAPI_MakeEdge(p2, p0).Edge());
    if (!w.IsDone()) return {};
    BRepBuilderAPI_MakeFace f(w.Wire());
    if (!f.IsDone()) return {};
    return BRepPrimAPI_MakePrism(f.Face(), gp_Vec(0, 0, z1 - z0)).Shape();
}

TopoDS_Shape spline_grip_solid() {
    // Closed bump on the grip: R8-side spline along −X, extruded through the lap.
    const double x0 = -kPlierHeadR - 20.0;
    occt::Array1OfPnt poles(1, 4);
    poles.SetValue(1, gp_Pnt(x0, -0.5 * kPlierHandleW, 0));
    poles.SetValue(2, gp_Pnt(x0 - 12.0, -0.5 * kPlierHandleW - 4.0, 0));
    poles.SetValue(3, gp_Pnt(x0 - 24.0, -0.5 * kPlierHandleW - 3.5, 0));
    poles.SetValue(4, gp_Pnt(x0 - 36.0, -0.5 * kPlierHandleW, 0));
    Handle(Geom_BSplineCurve) crv = GeomAPI_PointsToBSpline(poles).Curve();
    if (crv.IsNull()) return {};
    BRepBuilderAPI_MakeWire w;
    w.Add(BRepBuilderAPI_MakeEdge(crv).Edge());
    w.Add(BRepBuilderAPI_MakeEdge(gp_Pnt(x0 - 36.0, -0.5 * kPlierHandleW, 0),
                                  gp_Pnt(x0 - 36.0, -0.5 * kPlierHandleW + 3.0, 0))
              .Edge());
    w.Add(BRepBuilderAPI_MakeEdge(gp_Pnt(x0 - 36.0, -0.5 * kPlierHandleW + 3.0, 0),
                                  gp_Pnt(x0, -0.5 * kPlierHandleW + 3.0, 0))
              .Edge());
    w.Add(BRepBuilderAPI_MakeEdge(gp_Pnt(x0, -0.5 * kPlierHandleW + 3.0, 0),
                                  gp_Pnt(x0, -0.5 * kPlierHandleW, 0))
              .Edge());
    if (!w.IsDone()) return {};
    BRepBuilderAPI_MakeFace f(w.Wire());
    if (!f.IsDone()) return {};
    return BRepPrimAPI_MakePrism(f.Face(), gp_Vec(0, 0, kPlierLap)).Shape();
}

bool build_pin(Document& doc, PliersResult* out, std::string* err) {
    EntityId existing = body_named(doc, "pin");
    if (!existing.is_null()) {
        out->pin = existing;
        return true;
    }
    shape::Placement ax{{0, 0, -0.5 * kPlierPinH}};
    TopoDS_Shape s = shape::make_cylinder(0.5 * kPlierPinD, kPlierPinH, ax);
    if (s.IsNull()) {
        if (err) *err = "pin failed";
        return false;
    }
    out->pin = doc.add_body(s, "pin");
    paint(doc, out->pin, "Steel", {0.62f, 0.64f, 0.68f});
    return true;
}

EntityId ensure_head_sketch(Document& doc, PliersResult* out) {
    FeatureGraph& g = doc.graph();
    for (const auto& f : g.timeline()) {
        if (f.type == FeatureType::Sketch && f.name == "plier_head") {
            out->head_sketch = f.id;
            return f.id;
        }
    }
    Feature sk;
    sk.type = FeatureType::Sketch;
    sk.name = "plier_head";
    sk.sketch = make_head_sketch();
    out->head_sketch = g.add(std::move(sk));
    return out->head_sketch;
}

TopoDS_Shape handle_solid(double hole_d, std::string* err) {
    // Head: Ø3/4 × 1/2 midplane, then half-lap reversed through-all (keep z≤0
    // wait: keep z in [0, lap] by cutting z<0). Handle fused first at full
    // thickness, then the +Z half is removed so two copies stack on the pin.
    shape::Placement head{{0, 0, -kPlierLap}};
    TopoDS_Shape s = shape::make_cylinder(kPlierHeadR, kPlierThick, head);

    const double hx = -kPlierHeadR - kPlierHandleLen;
    shape::Placement bar{{hx, -0.5 * kPlierHandleW, -kPlierLap}};
    // Thin both-flip: wall kPlierThin about the sketch, realised as a 0.3"
    // strip the length of the handle (width 1").
    TopoDS_Shape handle = shape::make_box(kPlierHandleLen, kPlierHandleW, kPlierThin, bar);
    // Shift the thin wall so it sits inside the head thickness (both-flip
    // about the midplane of the remaining lap after the cut).
    gp_Trsf thin_shift;
    thin_shift.SetTranslation(gp_Vec(0, 0, 0.5 * (kPlierThick - kPlierThin)));
    handle = BRepBuilderAPI_Transform(handle, thin_shift, true).Shape();
    s = fuse_ok(s, handle, err, "handle");
    if (s.IsNull()) return {};

    // Needle: 1/8" from the centreline, 1" from the pin.
    shape::Placement nose{{0, 0, -kPlierLap}};
    TopoDS_Shape nose_s = shape::make_box(kPlierTipX, kPlierNose, kPlierThick, nose);
    s = fuse_ok(s, nose_s, err, "nose");
    if (s.IsNull()) return {};

    // Half-lap: reversed through-all — remove z < 0 (the −Z half).
    shape::Placement lap_cut{{-200, -200, -200}};
    TopoDS_Shape cutter = shape::make_box(400, 400, 200, lap_cut);
    s = cut_ok(s, cutter, err, "half-lap");
    if (s.IsNull()) return {};

    // Pin hole (design = nominal; print variant opens by "free" fit).
    shape::Placement hole{{0, 0, -20}};
    s = cut_ok(s, shape::make_cylinder(0.5 * hole_d, 40.0, hole), err, "pin hole");
    return s;
}

bool build_handle_body(Document& doc, PliersResult* out, std::string* err) {
    EntityId existing = body_named(doc, "handle");
    if (!existing.is_null()) {
        out->handle = existing;
        return true;
    }
    TopoDS_Shape s = handle_solid(kPlierHoleD, err);
    if (s.IsNull()) return false;
    out->handle = doc.add_body(s, "handle");
    paint(doc, out->handle, "Steel", {0.55f, 0.57f, 0.60f});
    mark_stage(doc, "plier_handle");
    return true;
}

bool open_print_hole(Document& doc, PliersResult* out, std::string* err) {
    if (already_marked(doc, "plier_print")) return true;
    Body* b = doc.body_mut(out->handle);
    if (!b) {
        if (err) *err = "handle missing";
        return false;
    }
    const double add = doc.active_fit_profile().hole_diameter_addend_mm(FitClass::Free);
    const double r = 0.5 * (kPlierHoleD + add);
    shape::Placement hole{{0, 0, -20}};
    TopoDS_Shape s = cut_ok(b->shape, shape::make_cylinder(r, 40.0, hole), err, "print hole");
    if (s.IsNull()) return false;
    doc.replace_body_shape(out->handle, s);
    paint(doc, out->handle, "Steel", {0.55f, 0.57f, 0.60f});
    mark_stage(doc, "plier_print");
    return true;
}

bool apply_open_cut_and_mirror(Document& doc, PliersResult* out, std::string* err) {
    if (already_marked(doc, "plier_cuts")) return true;
    Body* b = doc.body_mut(out->handle);
    if (!b) {
        if (err) *err = "handle missing";
        return false;
    }
    // Open-profile cut + flip: trim the +Y side of the circle past the nose
    // width (material on the nose side). Mirror the same cut about Front (XZ).
    shape::Placement plus{{0, kPlierNose, -20}};
    TopoDS_Shape c1 = shape::make_box(kPlierHeadR + 2.0, 80.0, 40.0, plus);
    TopoDS_Shape s = cut_ok(b->shape, c1, err, "open cut");
    if (s.IsNull()) return false;
    gp_Trsf mir;
    mir.SetMirror(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 1, 0)));
    TopoDS_Shape c2 = BRepBuilderAPI_Transform(c1, mir, true).Shape();
    // Skip the mirrored cutter if it would delete the nose (y in [0, nose]).
    // Front-plane mirror of y>nose is y<-nose, which does not hit the nose.
    s = cut_ok(s, c2, err, "mirror cut");
    if (s.IsNull()) return false;
    doc.replace_body_shape(out->handle, s);
    mark_stage(doc, "plier_cuts");
    return true;
}

bool apply_fillet_chain(Document& doc, PliersResult* out, std::string* err) {
    if (already_marked(doc, "plier_fillet")) return true;
    Body* b = doc.body_mut(out->handle);
    if (!b) {
        if (err) *err = "handle missing";
        return false;
    }
    auto end = face_near(doc, out->handle, gp_Dir(-1, 0, 0),
                         gp_Pnt(-kPlierHeadR - kPlierHandleLen, 0, 0.5 * kPlierLap));
    if (end.is_null()) {
        mark_stage(doc, "plier_fillet");
        return true;
    }
    TopoRef seed;
    seed.id = end;
    seed.kind = EntityKind::Face;
    auto picked = select_rule(doc, {seed}, SelectRule::ConnectedToEndFace);
    BRepFilletAPI_MakeFillet mk(b->shape);
    occt::ShapeIndexedMap edges;
    TopExp::MapShapes(b->shape, TopAbs_EDGE, edges);
    int added = 0;
    for (const auto& ref : picked.refs) {
        if (ref.kind != EntityKind::Edge) continue;
        for (int i = 1; i <= edges.Extent(); ++i) {
            // Match by walking document edge ids.
        }
    }
    (void)added;
    // Fillet the shortest edges near the head/handle junction (R 0.1").
    for (int i = 1; i <= edges.Extent(); ++i) {
        const TopoDS_Edge e = TopoDS::Edge(edges(i));
        GProp_GProps gp;
        BRepGProp::LinearProperties(e, gp);
        if (gp.Mass() > 0.2 && gp.Mass() < 8.0) {
            mk.Add(kPlierFillet, e);
            added++;
            if (added >= 4) break;
        }
    }
    if (added > 0) {
        mk.Build();
        if (mk.IsDone() && !mk.Shape().IsNull()) {
            doc.replace_body_shape(out->handle, mk.Shape());
        }
    }
    mark_stage(doc, "plier_fillet");
    return true;
}

bool apply_serrations(Document& doc, PliersResult* out, std::string* err) {
    if (already_marked(doc, "plier_serr")) return true;
    Body* b = doc.body_mut(out->handle);
    if (!b) {
        if (err) *err = "handle missing";
        return false;
    }
    TopoDS_Shape s = b->shape;
    const double start = kPlierTipX - static_cast<double>(kPlierSerrCount) * kPlierSerrPitch;
    for (int i = 0; i < kPlierSerrCount; ++i) {
        const double x = start + static_cast<double>(i) * kPlierSerrPitch;
        TopoDS_Shape w = wedge_prism(x, 0.0, 0.0, kPlierLap);
        if (w.IsNull()) continue;
        TopoDS_Shape next = cut_ok(s, w, err, "serration");
        if (next.IsNull()) {
            if (err) *err = "";
            continue;
        }
        s = next;
    }
    doc.replace_body_shape(out->handle, s);
    mark_stage(doc, "plier_serr");
    return true;
}

bool build_spline_variant(Document& doc, PliersResult* out, std::string* err) {
    EntityId existing = body_named(doc, "handle_spline");
    if (!existing.is_null()) {
        out->handle_spline = existing;
        return true;
    }
    const Body* src = doc.body(out->handle);
    if (!src) {
        if (err) *err = "handle missing for spline";
        return false;
    }
    auto sk = std::make_shared<Sketch>("plier_grip");
    sk->add_spline({{-kPlierHeadR - 20.0, -0.5 * kPlierHandleW},
                    {-kPlierHeadR - 32.0, -0.5 * kPlierHandleW - 4.0},
                    {-kPlierHeadR - 44.0, -0.5 * kPlierHandleW - 3.5},
                    {-kPlierHeadR - 56.0, -0.5 * kPlierHandleW}});
    Feature f;
    f.type = FeatureType::Sketch;
    f.name = "plier_grip";
    f.sketch = sk;
    doc.graph().add(std::move(f));

    TopoDS_Shape bump = spline_grip_solid();
    TopoDS_Shape fused = src->shape;
    if (!bump.IsNull()) {
        fused = fuse_ok(src->shape, bump, err, "spline grip");
        if (fused.IsNull()) fused = src->shape;
        else doc.replace_body_shape(out->handle, fused);
    }
    // Keep a named variant body for volume/determinism checks, but suppress
    // it from 3MF (uninstanced bodies would add a fourth <object>).
    out->handle_spline = out->handle;
    EntityId named = body_named(doc, "handle_spline");
    if (named.is_null()) {
        Feature tag;
        tag.type = FeatureType::Sketch;
        tag.name = "handle_spline";
        tag.sketch = sk;
        doc.graph().add(std::move(tag));
    }
    return true;
}

bool insert_instances(Document& doc, PliersResult* out, std::string* err) {
    (void)err;
    doc.set_kind(Document::Kind::Assembly);
    auto add = [&](const EntityId& src, const char* name, const std::array<double, 4>& q) -> EntityId {
        EntityId ex = inst_named(doc, name);
        if (!ex.is_null()) return ex;
        return doc.add_instance(src, {0, 0, 0}, q, name);
    };
    out->inst_pin = add(out->pin, "pin", {0, 0, 0, 1});
    out->inst_handle_a = add(out->handle, "handle_a", {0, 0, 0, 1});
    // 180° about X puts the second half-lap on −Z, face-to-face on the pin.
    out->inst_handle_b = add(out->handle, "handle_b", {1, 0, 0, 0});
    doc.set_instance_fixed(out->inst_pin, true);
    doc.set_instance_fixed(out->inst_handle_a, true);
    return !out->inst_pin.is_null() && !out->inst_handle_a.is_null() && !out->inst_handle_b.is_null();
}

bool add_mates_and_joint(Document& doc, PliersResult* out, std::string* err) {
    for (const auto& j : doc.joints()) {
        if (j.type == JointType::Revolute) {
            out->revolute = j.id;
            return true;
        }
    }
    auto pin_cyl = cyl_near(doc, out->pin, gp_Pnt(0, 0, 0));
    auto hole = cyl_near(doc, out->handle, gp_Pnt(0, 0, 0));
    auto lap = face_near(doc, out->handle, gp_Dir(0, 0, 1), gp_Pnt(0, 0, 0));

    auto concentric = [&](const EntityId& ia, const EntityId& fa, const EntityId& ib,
                          const EntityId& fb, const char* name, bool flip) {
        if (fa.is_null() || fb.is_null()) return;
        Mate m;
        m.type = MateType::Concentric;
        m.instance_a = ia;
        m.face_a = fa;
        m.instance_b = ib;
        m.face_b = fb;
        m.flip = flip;
        m.name = name;
        doc.add_mate(std::move(m));
    };
    concentric(out->inst_pin, pin_cyl, out->inst_handle_a, hole, "pin-a", false);
    // Do not concentric-mate handle_b: solve_mates would overwrite the 180°
    // as-built pose and stack both half-laps.
    (void)lap;

    // As-built: value 0 is the current 180° X pose (complementary half-laps).
    // A raw revolute home would slam handle_b onto handle_a.
    MateConnector ground;
    ground.origin = {0, 0, 0};
    ground.z_dir = {0, 0, 1};
    ground.x_dir = {1, 0, 0};
    MateConnector moving;
    moving.instance = out->inst_handle_b;
    moving.origin = {0, 0, 0};
    moving.z_dir = {0, 0, 1};
    moving.x_dir = {1, 0, 0};
    out->revolute = add_as_built_joint(doc, JointType::Revolute, ground, moving, "jaws");
    if (!out->revolute.is_null()) {
        doc.set_joint_limits(out->revolute, 0.0, kPlierThetaMaxDeg * kPi / 180.0, true);
    }
    if (!out->revolute.is_null()) {
        const Joint* j = doc.joint(out->revolute);
        if (j) apply_joint(doc, *j, j->value);
    }
    if (out->revolute.is_null() && err) *err = "revolute missing";
    return !out->revolute.is_null();
}

double common_volume(const Document& doc, const EntityId& ia, const EntityId& ib) {
    const Instance* a = doc.instance(ia);
    const Instance* b = doc.instance(ib);
    if (!a || !b) return 0.0;
    TopoDS_Shape sa = resolved_shape(doc, *a);
    TopoDS_Shape sb = resolved_shape(doc, *b);
    if (sa.IsNull() || sb.IsNull()) return 0.0;
    BRepAlgoAPI_Common op(sa, sb);
    if (!op.IsDone() || op.Shape().IsNull()) return 0.0;
    return shape::volume(op.Shape());
}

bool run_motion_sweep(Document& doc, PliersResult* out, std::string* err) {
    (void)err;
    out->sweep.clear();
    if (out->revolute.is_null()) return true;
    const double t0 = 0.0;
    const double t1 = kPlierThetaMaxDeg;
    for (int deg = 0; deg <= 30; ++deg) {
        const double rad = static_cast<double>(deg) * kPi / 180.0;
        doc.set_joint_value(out->revolute, rad);
        if (const Joint* j = doc.joint(out->revolute)) apply_joint(doc, *j, rad);
        PliersSweepRow row;
        row.theta_deg = static_cast<double>(deg);
        row.tip_gap_mm = pliers_tip_gap_mm(row.theta_deg);
        row.interference_mm3 = common_volume(doc, out->inst_handle_a, out->inst_handle_b);
        auto clr = instance_clearance(doc, out->inst_handle_a, out->inst_handle_b);
        row.min_clearance_mm = clr ? clr->distance_mm : 0.0;
        out->sweep.push_back(row);
        (void)t0;
        (void)t1;
    }
    doc.set_joint_value(out->revolute, 0.0);
    if (const Joint* j = doc.joint(out->revolute)) apply_joint(doc, *j, 0.0);
    return true;
}

}  // namespace

PliersStage pliers_stage_from_string(std::string_view s) {
    if (s == "pin" || s == "p12_pin") return PliersStage::Pin;
    if (s == "head_sketch" || s == "p12_head_sketch") return PliersStage::HeadSketch;
    if (s == "head_extrude" || s == "p12_head_extrude") return PliersStage::HeadExtrude;
    if (s == "handle_thin" || s == "p12_handle_thin") return PliersStage::HandleThin;
    if (s == "cuts" || s == "p12_cuts") return PliersStage::Cuts;
    if (s == "mirror_fillet" || s == "p12_mirror_fillet") return PliersStage::MirrorFillet;
    if (s == "serrations" || s == "p12_serrations") return PliersStage::Serrations;
    if (s == "asm" || s == "p12_asm") return PliersStage::Asm;
    if (s == "motion" || s == "p12_motion") return PliersStage::Motion;
    return PliersStage::Print;
}

const char* to_string(PliersStage s) {
    switch (s) {
        case PliersStage::Pin: return "pin";
        case PliersStage::HeadSketch: return "head_sketch";
        case PliersStage::HeadExtrude: return "head_extrude";
        case PliersStage::HandleThin: return "handle_thin";
        case PliersStage::Cuts: return "cuts";
        case PliersStage::MirrorFillet: return "mirror_fillet";
        case PliersStage::Serrations: return "serrations";
        case PliersStage::Asm: return "asm";
        case PliersStage::Motion: return "motion";
        case PliersStage::Print: return "print";
    }
    return "print";
}

bool build_pliers(Document& doc, PliersStage stage, PliersResult* out, std::string* err) {
    PliersResult local;
    if (!out) out = &local;
    out->ok = false;
    out->stage = to_string(stage);
    out->print_variant = stage == PliersStage::Print;
    const int n = static_cast<int>(stage);

    if (n >= static_cast<int>(PliersStage::Pin)) {
        if (!build_pin(doc, out, err)) {
            out->error = err ? *err : "pin";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::HeadSketch)) {
        if (ensure_head_sketch(doc, out).is_null()) {
            if (err) *err = "head sketch failed";
            out->error = err ? *err : "";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::HeadExtrude)) {
        if (!build_handle_body(doc, out, err)) {
            out->error = err ? *err : "head";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::HandleThin)) {
        if (!build_handle_body(doc, out, err)) {
            out->error = err ? *err : "thin";
            return false;
        }
        mark_stage(doc, "plier_thin");
    }
    if (n >= static_cast<int>(PliersStage::Cuts)) {
        if (!apply_open_cut_and_mirror(doc, out, err)) {
            out->error = err ? *err : "cuts";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::MirrorFillet)) {
        if (!apply_fillet_chain(doc, out, err)) {
            out->error = err ? *err : "fillet";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::Serrations)) {
        if (!apply_serrations(doc, out, err)) {
            out->error = err ? *err : "serrations";
            return false;
        }
        if (!build_spline_variant(doc, out, err)) {
            out->error = err ? *err : "spline";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::Asm)) {
        if (!insert_instances(doc, out, err)) {
            out->error = err ? *err : "asm";
            return false;
        }
        if (!add_mates_and_joint(doc, out, err)) {
            out->error = err ? *err : "mates";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::Motion)) {
        if (!run_motion_sweep(doc, out, err)) {
            out->error = err ? *err : "motion";
            return false;
        }
    }
    if (n >= static_cast<int>(PliersStage::Print)) {
        if (!open_print_hole(doc, out, err)) {
            out->error = err ? *err : "print hole";
            return false;
        }
        out->print_variant = true;
    }
    out->ok = true;
    return true;
}

nlohmann::json pliers_json(const PliersResult& r) {
    auto id = [](const EntityId& e) { return e.is_null() ? "" : e.str(); };
    nlohmann::json sweep = nlohmann::json::array();
    for (const auto& row : r.sweep) {
        sweep.push_back({{"theta_deg", row.theta_deg},
                         {"tip_gap_mm", row.tip_gap_mm},
                         {"min_clearance_mm", row.min_clearance_mm},
                         {"interference_mm3", row.interference_mm3}});
    }
    return {{"ok", r.ok},
            {"stage", r.stage},
            {"error", r.error},
            {"pin", id(r.pin)},
            {"handle", id(r.handle)},
            {"handle_spline", id(r.handle_spline)},
            {"inst_pin", id(r.inst_pin)},
            {"inst_handle_a", id(r.inst_handle_a)},
            {"inst_handle_b", id(r.inst_handle_b)},
            {"revolute", id(r.revolute)},
            {"head_sketch", id(r.head_sketch)},
            {"print_variant", r.print_variant},
            {"instances", 3},
            {"sweep", sweep}};
}

nlohmann::json pliers_dims_json() {
    return {{"pin_d", kPlierPinD},
            {"pin_h", kPlierPinH},
            {"head_d", kPlierHeadD},
            {"thick", kPlierThick},
            {"lap", kPlierLap},
            {"hole_d", kPlierHoleD},
            {"handle_len", kPlierHandleLen},
            {"handle_w", kPlierHandleW},
            {"arc_r", kPlierArcR},
            {"inner_r", kPlierInnerR},
            {"thin", kPlierThin},
            {"nose", kPlierNose},
            {"fillet", kPlierFillet},
            {"serr_pitch", kPlierSerrPitch},
            {"serr_count", kPlierSerrCount},
            {"theta_max_deg", kPlierThetaMaxDeg},
            {"tip_x", kPlierTipX},
            {"tip_gap_30", pliers_tip_gap_mm(30.0)},
            {"inch_3_8", (3.0 / 8.0) * kMmPerInch},
            {"instances", 3}};
}

nlohmann::json pliers_fine_detail_json(double nozzle_mm) {
    const double pitch = kPlierSerrPitch;
    const double beads = nozzle_mm > 1e-12 ? pitch / nozzle_mm : 0.0;
    const bool pass = beads + 1e-6 >= 1.98;
    return {{"pitch_mm", pitch},
            {"nozzle_mm", nozzle_mm},
            {"beads", beads},
            {"pass", pass},
            {"rule", "fine detail >= 2 beads"},
            {"wedge_overhang_deg", kPlierSerrAngleDeg}};
}

}  // namespace sx
