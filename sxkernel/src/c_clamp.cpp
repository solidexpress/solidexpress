#include "sx/c_clamp.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepGProp.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <TopExp.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include <algorithm>
#include <cmath>
#include <map>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/features.hpp"
#include "sx/materials.hpp"
#include "sx/mates.hpp"
#include "sx/occt_types.hpp"
#include "sx/printable_thread.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/thread_standards.hpp"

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

std::shared_ptr<Sketch> frame_sketch() {
    auto sk = std::make_shared<Sketch>("clamp_frame");
    // C-outline in XY; anvil top y=0, boss inner y=62, back x=0.
    sk->add_line(0, kFrameY0, kFrameX, kFrameY0);
    sk->add_line(kFrameX, kFrameY0, kFrameX, 0);
    sk->add_line(kFrameX, 0, kSpineW, 0);
    sk->add_line(kSpineW, 0, kSpineW, kBossY0);
    sk->add_line(kSpineW, kBossY0, kFrameX, kBossY0);
    sk->add_line(kFrameX, kBossY0, kFrameX, kFrameY1);
    sk->add_line(kFrameX, kFrameY1, 0, kFrameY1);
    sk->add_line(0, kFrameY1, 0, kFrameY0);
    return sk;
}

EntityId ensure_sketch(Document& doc) {
    FeatureGraph& g = doc.graph();
    for (const auto& f : g.timeline()) {
        if (f.type == FeatureType::Sketch && f.name == "clamp_frame") return f.id;
    }
    Feature sk;
    sk.type = FeatureType::Sketch;
    sk.name = "clamp_frame";
    sk.sketch = frame_sketch();
    return g.add(std::move(sk));
}

bool build_frame_solid(Document& doc, CClampResult* out, std::string* err) {
    EntityId existing = body_named(doc, "clamp");
    if (!existing.is_null()) {
        out->frame = existing;
        return true;
    }
    shape::Placement ax{{0, kFrameY0, 0}};
    TopoDS_Shape spine = shape::make_box(kSpineW, kFrameY1 - kFrameY0, kFrameZ, ax);
    TopoDS_Shape anvil = shape::make_box(kFrameX, kAnvilH, kFrameZ, {{0, kFrameY0, 0}});
    TopoDS_Shape boss = shape::make_box(kFrameX, kBossH, kFrameZ, {{0, kBossY0, 0}});
    TopoDS_Shape frame = fuse_ok(spine, anvil, err, "frame");
    if (frame.IsNull()) return false;
    frame = fuse_ok(frame, boss, err, "boss");
    if (frame.IsNull()) return false;
    out->frame = doc.add_body(frame, "clamp");
    paint(doc, out->frame, "Cast Iron Grey", {0.45f, 0.46f, 0.48f});
    return true;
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

bool cut_boss_and_thread(Document& doc, CClampResult* out, std::string* err) {
    if (out->frame.is_null()) out->frame = body_named(doc, "clamp");
    Body* b = doc.body_mut(out->frame);
    if (!b) {
        if (err) *err = "missing clamp body";
        return false;
    }
    if (already_marked(doc, "clamp_bore_done")) return true;
    shape::Placement cyl{{kAxisX, kBossY0, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    TopoDS_Shape bore = shape::make_cylinder(0.5 * kClampD4, kBossH, cyl);
    TopoDS_Shape cut = cut_ok(b->shape, bore, err, "bore");
    if (cut.IsNull()) return false;

    auto spec = find_thread("Tr12x3");
    if (!spec) {
        if (err) *err = "Tr12x3 missing";
        return false;
    }
    gp_Ax2 axis(gp_Pnt(kAxisX, kBossY0 + 1.0, kAxisZ), gp_Dir(0, 1, 0), gp_Dir(1, 0, 0));
    const double fit = doc.active_fit_profile().fit_mm(FitClass::Slide);
    PrintableThreadParams tp = params_from_spec(*spec, axis, static_cast<double>(kClampThreadTurns),
                                                /*internal=*/true, fit > 0 ? fit : kClampAc);
    tp.nut_major_mm = kClampD4;
    tp.nut_minor_mm = kClampD1;
    tp.chamfer_mm = kClampChamfer;
    if (!cut_printable_thread(cut, tp, err)) return false;
    doc.replace_body_shape(out->frame, cut);
    paint(doc, out->frame, "Cast Iron Grey", {0.45f, 0.46f, 0.48f});
    mark_stage(doc, "clamp_bore_done");
    return true;
}

bool build_screw(Document& doc, CClampResult* out, std::string* err) {
    EntityId existing = body_named(doc, "screw");
    if (!existing.is_null()) {
        out->screw = existing;
        return true;
    }
    const double opening = kClampOpeningDefault;
    // Pad occupies [opening, opening+kBushH]; pocket is on the screw side.
    const double pad_top = opening + kBushH;
    const double tip_y = pad_top - kTipH;
    const double shaft_y0 = pad_top + 0.2;
    const double head_y = clamp_head_y(opening);
    shape::Placement tip{{kAxisX, tip_y, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    shape::Placement shaft{{kAxisX, shaft_y0, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    shape::Placement neck{{kAxisX, tip_y, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    shape::Placement head{{kAxisX, head_y, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    TopoDS_Shape s = shape::make_cylinder(4.0, kTipH + 0.2, neck);
    s = fuse_ok(s, shape::make_cylinder(0.5 * kClampD, kShaftH, shaft), err, "shaft");
    if (s.IsNull()) return false;
    s = fuse_ok(s, shape::make_cylinder(10.0, kHeadH, head), err, "head");
    if (s.IsNull()) return false;
    shape::Placement hole{{kAxisX, clamp_bar_y(opening), kAxisZ - 16.0}, {0, 0, 1}, {1, 0, 0}};
    s = cut_ok(s, shape::make_cylinder(3.1, 32.0, hole), err, "bar hole");
    if (s.IsNull()) return false;

    auto spec = find_thread("Tr12x3");
    gp_Ax2 axis(gp_Pnt(kAxisX, shaft_y0 + 8.0, kAxisZ), gp_Dir(0, 1, 0), gp_Dir(1, 0, 0));
    PrintableThreadParams tp = params_from_spec(*spec, axis, static_cast<double>(kClampThreadTurns),
                                                /*internal=*/false, 0.0);
    tp.chamfer_mm = kClampChamfer;
    tp.bed_flats = true;
    if (!cut_printable_thread(s, tp, err)) return false;
    out->screw = doc.add_body(s, "screw");
    paint(doc, out->screw, "Steel", {0.62f, 0.64f, 0.68f});
    return true;
}

bool build_bar_caps(Document& doc, CClampResult* out, std::string* err) {
    if (!body_named(doc, "tommy_bar").is_null()) {
        out->bar = body_named(doc, "tommy_bar");
        out->cap1 = body_named(doc, "cap_1");
        out->cap2 = body_named(doc, "cap_2");
        return true;
    }
    const double cy = clamp_bar_y();
    shape::Placement bar{{kAxisX, cy, kAxisZ - 25.0}, {0, 0, 1}, {1, 0, 0}};
    TopoDS_Shape bar_s = shape::make_cylinder(3.0, 50.0, bar);
    out->bar = doc.add_body(bar_s, "tommy_bar");
    paint(doc, out->bar, "Steel", {0.62f, 0.64f, 0.68f});

    auto make_cap = [&](double z0, const char* name) -> EntityId {
        shape::Placement cap{{kAxisX, cy, z0}, {0, 0, 1}, {1, 0, 0}};
        TopoDS_Shape c = shape::make_cylinder(5.0, 4.0, cap);
        TopoDS_Shape h = shape::make_cylinder(3.1, 4.0, cap);  // 0.1 mm radial vs Ø6 bar
        c = cut_ok(c, h, err, name);
        if (c.IsNull()) return {};
        EntityId id = doc.add_body(c, name);
        paint(doc, id, "Steel", {0.55f, 0.56f, 0.60f});
        return id;
    };
    out->cap1 = make_cap(kAxisZ - 25.0 - 4.0, "cap_1");
    out->cap2 = make_cap(kAxisZ - 25.0 + 50.0, "cap_2");
    return !out->cap1.is_null() && !out->cap2.is_null();
}

bool build_bush(Document& doc, CClampResult* out, std::string* err) {
    EntityId existing = body_named(doc, "bush");
    if (!existing.is_null()) {
        out->bush = existing;
        return true;
    }
    const double y0 = kClampOpeningDefault;
    shape::Placement pad{{kAxisX, y0, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    TopoDS_Shape bush = shape::make_cylinder(10.0, kBushH, pad);
    // Pocket from the screw-facing top so the tip seats with ≥0.2 mm to the floor.
    const double pocket_y = y0 + kBushH - kPocketH;
    shape::Placement rec{{kAxisX, pocket_y, kAxisZ}, {0, 1, 0}, {1, 0, 0}};
    bush = cut_ok(bush, shape::make_cylinder(4.2, kPocketH, rec), err, "bush pocket");
    if (bush.IsNull()) return false;
    out->bush = doc.add_body(bush, "bush");
    paint(doc, out->bush, "Rubber Black", {0.12f, 0.12f, 0.13f});
    return true;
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

bool insert_instances(Document& doc, CClampResult* out, std::string* err) {
    (void)err;
    doc.set_kind(Document::Kind::Assembly);
    auto add = [&](const EntityId& src, const char* name) -> EntityId {
        EntityId ex = inst_named(doc, name);
        if (!ex.is_null()) return ex;
        return doc.add_instance(src, {0, 0, 0}, {0, 0, 0, 1}, name);
    };
    out->inst_clamp = add(out->frame, "clamp");
    out->inst_screw = add(out->screw, "screw");
    out->inst_bar = add(out->bar, "tommy_bar");
    out->inst_bush = add(out->bush, "bush");
    out->inst_cap1 = add(out->cap1, "cap_1");
    out->inst_cap2 = add(out->cap2, "cap_2");
    doc.set_instance_fixed(out->inst_clamp, true);
    return !out->inst_clamp.is_null() && !out->inst_screw.is_null() && !out->inst_bush.is_null();
}

bool add_mates(Document& doc, CClampResult* out, std::string* err) {
    if (!doc.couplers().empty()) {
        out->coupler = doc.couplers().front().id;
        for (const auto& m : doc.mates()) {
            if (m.type == MateType::Distance && m.has_limits) out->travel_mate = m.id;
        }
        for (const auto& j : doc.joints()) {
            if (j.type == JointType::Revolute) out->rot_joint = j.id;
            if (j.type == JointType::Slider) out->slide_joint = j.id;
        }
        return true;
    }
    const gp_Pnt axis_pt(kAxisX, kBossY0, kAxisZ);
    auto bore = cyl_near(doc, out->frame, axis_pt);
    auto shaft = cyl_near(doc, out->screw, gp_Pnt(kAxisX, kClampOpeningDefault + 20.0, kAxisZ));
    auto bush_cyl = cyl_near(doc, out->bush, gp_Pnt(kAxisX, kClampOpeningDefault, kAxisZ));
    auto bar_cyl = cyl_near(doc, out->bar, gp_Pnt(kAxisX, kClampOpeningDefault + 83.0, kAxisZ));
    auto head_hole = cyl_near(doc, out->screw, gp_Pnt(kAxisX, kClampOpeningDefault + 83.0, kAxisZ));

    auto concentric = [&](const EntityId& ia, const EntityId& fa, const EntityId& ib,
                          const EntityId& fb, const char* name) {
        if (fa.is_null() || fb.is_null()) return;
        Mate m;
        m.type = MateType::Concentric;
        m.instance_a = ia;
        m.face_a = fa;
        m.instance_b = ib;
        m.face_b = fb;
        m.name = name;
        doc.add_mate(std::move(m));
    };
    concentric(out->inst_clamp, bore, out->inst_screw, shaft, "screw-bore");
    concentric(out->inst_screw, shaft, out->inst_bush, bush_cyl, "bush-screw");
    concentric(out->inst_screw, head_hole, out->inst_bar, bar_cyl, "bar-head");

    auto anvil = face_near(doc, out->frame, gp_Dir(0, 1, 0), gp_Pnt(kAxisX, 0, kAxisZ));
    auto pad = face_near(doc, out->bush, gp_Dir(0, -1, 0), gp_Pnt(kAxisX, kClampOpeningDefault, kAxisZ));
    if (!anvil.is_null() && !pad.is_null()) {
        Mate dist;
        dist.type = MateType::Distance;
        dist.instance_a = out->inst_clamp;
        dist.face_a = anvil;
        dist.instance_b = out->inst_bush;
        dist.face_b = pad;
        dist.offset = kClampOpeningDefault;
        dist.has_limits = true;
        dist.limit_min = kClampTravelMin;
        dist.limit_max = kClampTravelMax;
        dist.name = "bush-anvil";
        out->travel_mate = doc.add_mate(std::move(dist));
    }

    Joint rot;
    rot.type = JointType::Revolute;
    rot.a.origin = {kAxisX, 0, kAxisZ};
    rot.a.z_dir = {0, 1, 0};
    rot.a.x_dir = {1, 0, 0};
    rot.b.instance = out->inst_screw;
    rot.b.origin = {kAxisX, 0, kAxisZ};
    rot.b.z_dir = {0, 1, 0};
    rot.b.x_dir = {1, 0, 0};
    rot.name = "screw-spin";
    out->rot_joint = doc.add_joint(std::move(rot));

    Joint slide;
    slide.type = JointType::Slider;
    slide.a.origin = {kAxisX, 0, kAxisZ};
    slide.a.z_dir = {0, 1, 0};
    slide.b.instance = out->inst_bush;
    slide.b.origin = {kAxisX, 0, kAxisZ};
    slide.b.z_dir = {0, 1, 0};
    slide.has_limits = true;
    slide.limit_min = kClampTravelMin;
    slide.limit_max = kClampTravelMax;
    slide.value = kClampOpeningDefault;
    slide.name = "bush-slide";
    out->slide_joint = doc.add_joint(std::move(slide));

    if (!out->rot_joint.is_null() && !out->slide_joint.is_null()) {
        Coupler c;
        c.driver = out->rot_joint;
        c.driven = out->slide_joint;
        c.ratio = kClampCouplerMmPerRev;
        c.mode = CouplerMode::RotToTrans;
        c.name = "screw";
        out->coupler = doc.add_coupler(std::move(c));
    }

    auto cap_hole = [&](const EntityId& cap, const EntityId& inst) {
        auto f = cyl_near(doc, cap, gp_Pnt(kAxisX, 0, 0));
        if (!f.is_null() && !bar_cyl.is_null()) {
            Mate m;
            m.type = MateType::Concentric;
            m.instance_a = out->inst_bar;
            m.face_a = bar_cyl;
            m.instance_b = inst;
            m.face_b = f;
            m.fit = "press";
            m.name = "cap-bar";
            doc.add_mate(std::move(m));
        }
    };
    cap_hole(out->cap1, out->inst_cap1);
    cap_hole(out->cap2, out->inst_cap2);

    if (!solve_aki(doc) && err) {
        // Mates may already be as-built; still OK if instances exist.
        (void)err;
    }
    if (out->coupler.is_null() && err) *err = "coupler missing";
    return !out->coupler.is_null();
}

}  // namespace

ClampStage clamp_stage_from_string(std::string_view s) {
    if (s == "frame_sketch" || s == "c11_frame_sketch") return ClampStage::FrameSketch;
    if (s == "frame_extrude" || s == "c11_frame_extrude") return ClampStage::FrameExtrude;
    if (s == "boss_hole" || s == "c11_boss_hole") return ClampStage::BossHole;
    if (s == "screw" || s == "c11_screw") return ClampStage::Screw;
    if (s == "bar_cap" || s == "c11_bar_cap") return ClampStage::BarCap;
    if (s == "bush" || s == "c11_bush") return ClampStage::Bush;
    if (s == "asm_insert" || s == "c11_asm_insert") return ClampStage::AsmInsert;
    if (s == "asm_mates" || s == "c11_asm_mates") return ClampStage::AsmMates;
    return ClampStage::Print;
}

const char* to_string(ClampStage s) {
    switch (s) {
        case ClampStage::FrameSketch: return "frame_sketch";
        case ClampStage::FrameExtrude: return "frame_extrude";
        case ClampStage::BossHole: return "boss_hole";
        case ClampStage::Screw: return "screw";
        case ClampStage::BarCap: return "bar_cap";
        case ClampStage::Bush: return "bush";
        case ClampStage::AsmInsert: return "asm_insert";
        case ClampStage::AsmMates: return "asm_mates";
        case ClampStage::Print: return "print";
    }
    return "print";
}

bool build_c_clamp(Document& doc, ClampStage stage, CClampResult* out, std::string* err) {
    CClampResult local;
    if (!out) out = &local;
    out->ok = false;
    out->stage = to_string(stage);

    const int n = static_cast<int>(stage);
    if (n >= static_cast<int>(ClampStage::FrameSketch)) {
        if (ensure_sketch(doc).is_null()) {
            if (err) *err = "frame sketch failed";
            out->error = err ? *err : "";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::FrameExtrude)) {
        if (!build_frame_solid(doc, out, err)) {
            out->error = err ? *err : "frame";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::BossHole)) {
        if (!cut_boss_and_thread(doc, out, err)) {
            out->error = err ? *err : "bore";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::Screw)) {
        if (!build_screw(doc, out, err)) {
            out->error = err ? *err : "screw";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::BarCap)) {
        if (!build_bar_caps(doc, out, err)) {
            out->error = err ? *err : "bar";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::Bush)) {
        if (!build_bush(doc, out, err)) {
            out->error = err ? *err : "bush";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::AsmInsert)) {
        if (!insert_instances(doc, out, err)) {
            out->error = err ? *err : "insert";
            return false;
        }
    }
    if (n >= static_cast<int>(ClampStage::AsmMates)) {
        if (!add_mates(doc, out, err)) {
            out->error = err ? *err : "mates";
            return false;
        }
    }
    out->ok = true;
    return true;
}

nlohmann::json c_clamp_json(const CClampResult& r) {
    auto id = [](const EntityId& e) { return e.is_null() ? "" : e.str(); };
    return {{"ok", r.ok},
            {"stage", r.stage},
            {"error", r.error},
            {"frame", id(r.frame)},
            {"screw", id(r.screw)},
            {"bar", id(r.bar)},
            {"bush", id(r.bush)},
            {"cap_1", id(r.cap1)},
            {"cap_2", id(r.cap2)},
            {"inst_clamp", id(r.inst_clamp)},
            {"inst_screw", id(r.inst_screw)},
            {"inst_bar", id(r.inst_bar)},
            {"inst_bush", id(r.inst_bush)},
            {"inst_cap1", id(r.inst_cap1)},
            {"inst_cap2", id(r.inst_cap2)},
            {"coupler", id(r.coupler)},
            {"travel_mate", id(r.travel_mate)}};
}

nlohmann::json c_clamp_dims_json() {
    return {{"d", kClampD},
            {"P", kClampPitch},
            {"D4", kClampD4},
            {"D1", kClampD1},
            {"ac", kClampAc},
            {"coupler_mm_per_rev", kClampCouplerMmPerRev},
            {"travel_min", kClampTravelMin},
            {"travel_max", kClampTravelMax},
            {"frame_x", kFrameX},
            {"frame_y", kFrameY1 - kFrameY0},
            {"frame_z", kFrameZ},
            {"opening_default", kClampOpeningDefault},
            {"min_wall", kClampMinWall},
            {"chamfer", kClampChamfer},
            {"instances", 6}};
}

}  // namespace sx
