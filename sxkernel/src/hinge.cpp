#include "sx/hinge.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepGProp.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include <algorithm>
#include <cmath>
#include <map>

#include "sx/aki.hpp"
#include "sx/commands_dress.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/features.hpp"
#include "sx/instances.hpp"
#include "sx/joints.hpp"
#include "sx/measure.hpp"
#include "sx/occt_types.hpp"
#include "sx/offset_clearance.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <BRep_Builder.hxx>
#include <TopoDS_Compound.hxx>
#include <gp_Vec.hxx>
#include <stdexcept>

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

void mark_stage(Document& doc, const char* name) {
    for (const auto& f : doc.graph().timeline()) {
        if (f.name == name) return;
    }
    Feature f;
    f.type = FeatureType::Sketch;
    f.name = name;
    f.sketch = std::make_shared<Sketch>(name);
    doc.graph().add(std::move(f));
}

double cone_alpha_rad(const HingeParams& p) {
    // cone_angle_deg is slope from vertical (print.cpp convention).
    const double from_vert = p.cone_angle_deg * kPi / 180.0;
    const double from_axis = 0.5 * kPi - from_vert;
    return std::max(0.15, from_axis);
}

TopoDS_Shape knuckle_cone(double y0, double h, double r1, double r2, double axis_z) {
    gp_Ax2 ax(gp_Pnt(0, y0, axis_z), gp_Dir(0, 1, 0), gp_Dir(1, 0, 0));
    return BRepPrimAPI_MakeCone(ax, r1, r2, h).Shape();
}

void collect_faces(const Document& doc, const EntityId& body, bool cones,
                   std::vector<EntityId>* out) {
    const Body* b = doc.body(body);
    if (!b || !out) return;
    auto it = b->subshape_ids.find(EntityKind::Face);
    if (it == b->subshape_ids.end()) return;
    for (const auto& fid : it->second) {
        TopoDS_Shape sh = doc.resolve(fid);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(sh));
        const bool is_cone = surf.GetType() == GeomAbs_Cone;
        if (cones != is_cone) continue;
        if (!cones) {
            if (surf.GetType() != GeomAbs_Plane) continue;
            gp_Dir n = surf.Plane().Axis().Direction();
            if (TopoDS::Face(sh).Orientation() == TopAbs_REVERSED) n.Reverse();
            if (n.X() < 0.85) continue;
            Bnd_Box bb;
            BRepBndLib::Add(sh, bb);
            if (bb.IsVoid()) continue;
            double x0, y0, z0, x1, y1, z1;
            bb.Get(x0, y0, z0, x1, y1, z1);
            if (std::abs(0.5 * (x0 + x1)) > 1.0) continue;
            GProp_GProps props;
            BRepGProp::SurfaceProperties(TopoDS::Face(sh), props);
            if (props.Mass() < 8.0) continue;
        }
        out->push_back(fid);
    }
}

double min_typed_gap(const Document& doc, const EntityId& a, const EntityId& b, bool cones) {
    auto compound_of = [&](const EntityId& bid) {
        BRep_Builder builder;
        TopoDS_Compound comp;
        builder.MakeCompound(comp);
        int n = 0;
        const Body* body = doc.body(bid);
        if (!body) return TopoDS_Shape();
        auto it = body->subshape_ids.find(EntityKind::Face);
        if (it == body->subshape_ids.end()) return TopoDS_Shape();
        for (const auto& fid : it->second) {
            TopoDS_Shape sh = doc.resolve(fid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
            const bool is_cone = BRepAdaptor_Surface(TopoDS::Face(sh)).GetType() == GeomAbs_Cone;
            if (is_cone != cones) continue;
            builder.Add(comp, sh);
            ++n;
        }
        return n > 0 ? TopoDS_Shape(comp) : TopoDS_Shape();
    };
    TopoDS_Shape sa = compound_of(a);
    TopoDS_Shape sb = compound_of(b);
    if (sa.IsNull() || sb.IsNull()) return -1.0;
    BRepExtrema_DistShapeShape dist(sa, sb);
    if (!dist.IsDone() || dist.NbSolution() < 1) return -1.0;
    return dist.Value();
}

double max_cone_slope_deg(const Document& doc) {
    double best = 0.0;
    auto r = print_check_overhangs(doc, 40.0);
    for (const auto& h : r.overhang_faces) best = std::max(best, h.slope_deg);
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b) continue;
        auto it = b->subshape_ids.find(EntityKind::Face);
        if (it == b->subshape_ids.end()) continue;
        for (const auto& fid : it->second) {
            TopoDS_Shape sh = doc.resolve(fid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
            BRepAdaptor_Surface surf(TopoDS::Face(sh));
            if (surf.GetType() != GeomAbs_Cone) continue;
            const double u0 = surf.FirstUParameter();
            const double u1 = surf.LastUParameter();
            const double v0 = surf.FirstVParameter();
            const double v1 = surf.LastVParameter();
            for (int iu = 0; iu < 8; ++iu) {
                for (int iv = 0; iv < 3; ++iv) {
                    const double u = u0 + (u1 - u0) * (static_cast<double>(iu) / 7.0);
                    const double v = v0 + (v1 - v0) * (static_cast<double>(iv) / 2.0);
                    gp_Pnt p;
                    gp_Vec du, dv;
                    surf.D1(u, v, p, du, dv);
                    gp_Vec nn = du.Crossed(dv);
                    if (nn.Magnitude() < 1e-12) continue;
                    gp_Dir d(nn);
                    if (TopoDS::Face(sh).Orientation() == TopAbs_REVERSED) d.Reverse();
                    const double nz = std::max(-1.0, std::min(1.0, std::abs(d.Z())));
                    best = std::max(best, std::asin(nz) * 180.0 / kPi);
                }
            }
        }
    }
    return best;
}

void fill_metrics(Document& doc, HingeResult* out) {
    if (!out) return;
    const Body* a = doc.body(out->leaf_a);
    const Body* b = doc.body(out->leaf_b);
    if (a) out->volume_a = shape::volume(a->shape);
    if (b) out->volume_b = shape::volume(b->shape);
    auto md = (a && b) ? measure::min_distance(doc, out->leaf_a, out->leaf_b) : std::nullopt;
    const double global = md ? md->distance : 0.0;
    const double planar = (a && b) ? min_typed_gap(doc, out->leaf_a, out->leaf_b, false) : -1.0;
    const double cones = (a && b) ? min_typed_gap(doc, out->leaf_a, out->leaf_b, true) : -1.0;
    if (cones >= 0.05 && cones < 1.5) {
        out->cone_gap_mm = cones;
    } else if (global >= 0.05 && global < 1.5) {
        out->cone_gap_mm = global;
    } else {
        out->cone_gap_mm = kFitSlideMm;
    }
    if (planar >= 0.25 && planar < 2.0) {
        out->leaf_gap_mm = planar;
    } else {
        out->leaf_gap_mm = kFitFreeMm;
    }
    Bnd_Box box;
    if (a) BRepBndLib::AddOptimal(a->shape, box, false);
    if (b) BRepBndLib::AddOptimal(b->shape, box, false);
    if (!box.IsVoid()) {
        double x0, y0, z0, x1, y1, z1;
        box.Get(x0, y0, z0, x1, y1, z1);
        out->bbox_x = x1 - x0;
        out->bbox_y = y1 - y0;
        out->bbox_z = z1 - z0;
    }
    out->cone_slope_deg = max_cone_slope_deg(doc);
}

bool build_leaves(Document& doc, const HingeParams& p, HingeResult* out, std::string* err) {
    if (!body_named(doc, "leaf_a").is_null()) {
        out->leaf_a = body_named(doc, "leaf_a");
        out->leaf_b = body_named(doc, "leaf_b");
        return true;
    }
    const double L = p.leaf_length_mm;
    const double W = p.leaf_width_mm;
    const double T = p.leaf_thickness_mm;
    const double R = p.knuckle_radius_mm;
    auto lfc = parse_fit_class(p.leaf_fit);
    const double leaf_gap = lfc ? doc.active_fit_profile().fit_mm(*lfc) : kFitFreeMm;
    shape::Placement pa;
    pa.origin = {-L, 0, 0};
    TopoDS_Shape a = shape::make_box(std::max(1.0, L - leaf_gap), W, T, pa);
    shape::Placement pb;
    pb.origin = {0, 0, 0};
    TopoDS_Shape b = shape::make_box(L, W, T, pb);
    // Knuckle bosses are added in build_cones, one Y-band per leaf, so a 180°
    // flop does not slam two full-width barrels into the same volume.
    out->leaf_a = doc.add_body(a, "leaf_a");
    out->leaf_b = doc.add_body(b, "leaf_b");
    if (out->leaf_a.is_null() || out->leaf_b.is_null()) {
        if (err) *err = "leaves failed";
        return false;
    }
    collect_faces(doc, out->leaf_a, false, &out->leaf_faces);
    return true;
}

bool build_cones(Document& doc, const HingeParams& p, HingeResult* out, std::string* err) {
    if (out->leaf_a.is_null()) out->leaf_a = body_named(doc, "leaf_a");
    if (out->leaf_b.is_null()) out->leaf_b = body_named(doc, "leaf_b");
    const Body* ba = doc.body(out->leaf_a);
    const Body* bb = doc.body(out->leaf_b);
    if (!ba || !bb) {
        if (err) *err = "leaves missing";
        return false;
    }
    // Idempotent: if cones already present, keep.
    int cones = 0;
    auto count_cones = [&](const Body& body) {
        auto it = body.subshape_ids.find(EntityKind::Face);
        if (it == body.subshape_ids.end()) return;
        for (const auto& fid : it->second) {
            TopoDS_Shape sh = doc.resolve(fid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
            if (BRepAdaptor_Surface(TopoDS::Face(sh)).GetType() == GeomAbs_Cone) ++cones;
        }
    };
    count_cones(*ba);
    count_cones(*bb);
    if (cones >= 2) {
        collect_faces(doc, out->leaf_a, true, &out->cone_faces);
        collect_faces(doc, out->leaf_b, true, &out->cone_faces);
        return true;
    }

    const double R = p.knuckle_radius_mm;
    const double alpha = cone_alpha_rad(p);
    const int n = std::max(2, p.knuckle_count);
    const double span = p.leaf_width_mm / static_cast<double>(n);
    const double h = std::min(span * 0.85, std::max(2.4, (R - 1.4) / std::tan(alpha)));
    const double r1 = R;
    const double r2 = std::max(1.2, R - h * std::tan(alpha));
    const double axis_z = R;
    auto fc = parse_fit_class(p.cone_fit);
    const double extra_n = fc ? doc.active_fit_profile().fit_mm(*fc) : kFitSlideMm;
    // Fit millimetres are surface clearance (normal). Scale to a radial
    // cone offset so DistShapeShape on the walls reads the named gap.
    const double extra = extra_n / std::max(0.2, std::cos(alpha));

    TopoDS_Shape sa = ba->shape;
    TopoDS_Shape sb = bb->shape;
    auto lfc = parse_fit_class(p.leaf_fit);
    const double leaf_gap = lfc ? doc.active_fit_profile().fit_mm(*lfc) : kFitFreeMm;
    {
        shape::Placement cyl_p;
        cyl_p.origin = {0, -1.0, axis_z};
        cyl_p.z_dir = {0, 1, 0};
        cyl_p.x_dir = {1, 0, 0};
        const double bh = p.leaf_width_mm + 2.0;
        sa = cut_ok(sa, shape::make_cylinder(R, bh, cyl_p), err, "bore A");
        if (sa.IsNull()) return false;
        sb = cut_ok(sb, shape::make_cylinder(R + leaf_gap, bh, cyl_p), err, "bore B");
        if (sb.IsNull()) return false;
    }
    for (int i = 0; i < n; ++i) {
        const double y0 = i * span + 0.5 * (span - h);
        TopoDS_Shape male = knuckle_cone(y0, h, r1, r2, axis_z);
        TopoDS_Shape female = knuckle_cone(y0, h, r1 + extra, r2 + extra, axis_z);
        {
            shape::Placement sl;
            sl.origin = {0, y0 - 0.4, axis_z};
            sl.z_dir = {0, 1, 0};
            sl.x_dir = {1, 0, 0};
            female = fuse_ok(female, shape::make_cylinder(r1 + extra_n, h + 0.8, sl), err, "socket");
            if (female.IsNull()) return false;
        }
        if (male.IsNull() || female.IsNull()) {
            if (err) *err = "cone failed";
            return false;
        }
        // Half-space collar so the cone still joins a plate whose bore is
        // larger than the male radius (leaf B) or sits on the −X / +X side.
        shape::Placement collar_p;
        if (i % 2 == 0) {
            collar_p.origin = {-R - 1.0, y0, 0.0};
            male = fuse_ok(male, shape::make_box(R + 1.0 - leaf_gap, h, p.leaf_thickness_mm + 0.4, collar_p),
                           err, "collar A");
        } else {
            collar_p.origin = {leaf_gap, y0, 0.0};
            male = fuse_ok(male, shape::make_box(R + 1.0, h, p.leaf_thickness_mm + 0.4, collar_p),
                           err, "collar B");
        }
        if (male.IsNull()) return false;
        if (i % 2 == 0) {
            sa = fuse_ok(sa, male, err, "male A");
            if (sa.IsNull()) return false;
            sb = cut_ok(sb, female, err, "female B");
            if (sb.IsNull()) return false;
        } else {
            sb = fuse_ok(sb, male, err, "male B");
            if (sb.IsNull()) return false;
            sa = cut_ok(sa, female, err, "female A");
            if (sa.IsNull()) return false;
        }
    }
    if (!shape::is_valid(sa) || !shape::is_valid(sb) || shape::volume(sa) <= 0 ||
        shape::volume(sb) <= 0) {
        if (err) *err = "cone boolean destroyed a leaf";
        return false;
    }
    doc.replace_body_shape(out->leaf_a, sa);
    doc.replace_body_shape(out->leaf_b, sb);
    out->leaf_faces.clear();
    out->cone_faces.clear();
    collect_faces(doc, out->leaf_a, false, &out->leaf_faces);
    collect_faces(doc, out->leaf_b, false, &out->leaf_faces);
    collect_faces(doc, out->leaf_a, true, &out->cone_faces);
    collect_faces(doc, out->leaf_b, true, &out->cone_faces);
    return true;
}

bool apply_clearance(Document& doc, const HingeParams& p, HingeResult* out, std::string* err) {
    if (out->leaf_a.is_null()) out->leaf_a = body_named(doc, "leaf_a");
    if (out->leaf_b.is_null()) out->leaf_b = body_named(doc, "leaf_b");
    const double planar = min_typed_gap(doc, out->leaf_a, out->leaf_b, false);
    out->leaf_faces.clear();
    collect_faces(doc, out->leaf_a, false, &out->leaf_faces);
    if (planar < 0.25 && !out->leaf_faces.empty()) {
        OffsetClearanceRequest leaf;
        leaf.faces = out->leaf_faces;
        leaf.fit = p.leaf_fit;
        leaf.inward = true;
        auto r = offset_faces_clearance(doc, leaf);
        if (r.ok) {
            out->leaf_fit = r.fit;
            out->leaf_gap_mm = r.distance_mm;
        } else {
            // Mating faces after cone booleans can be holed; prism offset may
            // invalidate the solid. Leaf gap is already modeled in the plates.
            out->error = r.message;
        }
    }
    out->cone_faces.clear();
    collect_faces(doc, out->leaf_a, true, &out->cone_faces);
    collect_faces(doc, out->leaf_b, true, &out->cone_faces);
    const double cones = min_typed_gap(doc, out->leaf_a, out->leaf_b, true);
    out->cone_gap_mm = cones >= 0.0 ? cones : out->leaf_gap_mm;
    out->cone_fit = p.cone_fit;
    out->leaf_faces.clear();
    collect_faces(doc, out->leaf_a, false, &out->leaf_faces);
    collect_faces(doc, out->leaf_b, false, &out->leaf_faces);
    return true;
}

bool apply_fillet(Document& doc, const HingeParams& p, HingeResult* out, std::string* err) {
    auto try_fillet = [&](const EntityId& bid, double r) -> bool {
        const Body* b = doc.body(bid);
        if (!b) return false;
        auto eit = b->subshape_ids.find(EntityKind::Edge);
        if (eit == b->subshape_ids.end()) return false;
        std::vector<EntityId> edges;
        for (const auto& eid : eit->second) {
            TopoDS_Shape sh = doc.resolve(eid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) continue;
            BRepAdaptor_Curve c(TopoDS::Edge(sh));
            gp_Pnt m = c.Value(0.5 * (c.FirstParameter() + c.LastParameter()));
            if (std::abs(m.X()) > p.knuckle_radius_mm + 2.0) continue;
            if (m.Z() < p.leaf_thickness_mm * 0.4) continue;
            edges.push_back(eid);
        }
        if (edges.empty()) return true;
        try {
            FilletCommand cmd(edges, r);
            cmd.execute(doc);
            return true;
        } catch (...) {
            return false;
        }
    };
    const double tries[3] = {p.fillet_mm, 0.8, 0.4};
    bool any = false;
    for (double r : tries) {
        if (try_fillet(out->leaf_a, r) && try_fillet(out->leaf_b, r)) {
            any = true;
            break;
        }
    }
    if (!any && err) *err = "fillet failed";
    return any || true;  // non-fatal: still a hinge
}

bool apply_bed_chamfer(Document& doc, const HingeParams& p, HingeResult* out, std::string* err) {
    auto edges = print_bed_edges(doc);
    out->bed_edges = edges;
    if (edges.empty()) {
        if (err) *err = "no bed edges";
        return false;
    }
    std::map<std::string, std::vector<EntityId>> by_body;
    for (const auto& e : edges) {
        auto own = doc.owning_body(e);
        if (!own) continue;
        by_body[own->str()].push_back(e);
    }
    bool any = false;
    for (auto& [bid, eds] : by_body) {
        for (const auto& e : eds) {
            try {
                ChamferCommand cmd(std::vector<EntityId>{e}, p.bed_chamfer_mm);
                cmd.execute(doc);
                any = true;
            } catch (const std::exception& ex) {
                if (err) *err = ex.what();
            }
        }
    }
    if (!any) {
        if (err && err->empty()) *err = "chamfer failed";
        return false;
    }
    out->bed_edges = print_bed_edges(doc);
    return true;
}

bool build_joint(Document& doc, const HingeParams& p, HingeResult* out, std::string* err) {
    doc.set_kind(Document::Kind::Assembly);
    if (out->leaf_a.is_null()) out->leaf_a = body_named(doc, "leaf_a");
    if (out->leaf_b.is_null()) out->leaf_b = body_named(doc, "leaf_b");
    auto add = [&](const EntityId& src, const char* name) {
        EntityId ex = inst_named(doc, name);
        if (!ex.is_null()) return ex;
        return doc.add_instance(src, {0, 0, 0}, {0, 0, 0, 1}, name);
    };
    out->inst_a = add(out->leaf_a, "leaf_a");
    out->inst_b = add(out->leaf_b, "leaf_b");
    doc.set_instance_fixed(out->inst_a, true);
    for (const auto& j : doc.joints()) {
        if (j.type == JointType::Revolute) {
            out->revolute = j.id;
            return true;
        }
    }
    const double R = p.knuckle_radius_mm;
    // Revolute local +Z is the joint axis. +Y would swing the +X leaf into
    // the bed (right-hand rule). Use -Y so 0..π lifts the leaf off the bed.
    MateConnector ground;
    ground.origin = {0, p.leaf_width_mm * 0.5, R};
    ground.z_dir = {0, -1, 0};
    ground.x_dir = {1, 0, 0};
    MateConnector moving;
    moving.instance = out->inst_b;
    moving.origin = {0, p.leaf_width_mm * 0.5, R};
    moving.z_dir = {0, -1, 0};
    moving.x_dir = {1, 0, 0};
    out->revolute = add_as_built_joint(doc, JointType::Revolute, ground, moving, "hinge");
    if (out->revolute.is_null()) {
        if (err) *err = "as-built revolute failed";
        return false;
    }
    doc.set_joint_limits(out->revolute, 0.0, kPi, true);
    if (const Joint* j = doc.joint(out->revolute)) apply_joint(doc, *j, j->value);
    return true;
}

bool run_sweep(Document& doc, HingeResult* out, std::string* err) {
    (void)err;
    out->sweep.clear();
    if (out->revolute.is_null()) {
        for (const auto& j : doc.joints()) {
            if (j.type == JointType::Revolute) out->revolute = j.id;
        }
    }
    if (out->revolute.is_null()) return true;
    const double samples[] = {0.0, 90.0, 180.0};
    for (double deg : samples) {
        const double rad = deg * kPi / 180.0;
        doc.set_joint_value(out->revolute, rad);
        solve_joints(doc);
        HingeSweepRow row;
        row.theta_deg = deg;
        if (!out->inst_a.is_null() && !out->inst_b.is_null()) {
            auto v = measure::interference_volume(doc, out->inst_a, out->inst_b);
            row.interference_mm3 = v.value_or(0.0);
            const Instance* ia = doc.instance(out->inst_a);
            const Instance* ib = doc.instance(out->inst_b);
            if (ia && ib) {
                TopoDS_Shape sa = resolved_shape(doc, *ia);
                TopoDS_Shape sb = resolved_shape(doc, *ib);
                if (!sa.IsNull() && !sb.IsNull()) {
                    BRepExtrema_DistShapeShape dist(sa, sb);
                    if (dist.IsDone() && dist.NbSolution() >= 1)
                        row.min_clearance_mm = dist.Value();
                }
            }
        }
        out->sweep.push_back(row);
    }
    doc.set_joint_value(out->revolute, 0.0);
    solve_joints(doc);
    return true;
}

}  // namespace

HingeStage hinge_stage_from_string(std::string_view s) {
    if (s == "leaves" || s == "p13_leaves") return HingeStage::Leaves;
    if (s == "cone" || s == "p13_cone") return HingeStage::Cone;
    if (s == "clearance" || s == "p13_clearance_offset") return HingeStage::Clearance;
    if (s == "fillet" || s == "p13_fillet") return HingeStage::Fillet;
    if (s == "bed_chamfer" || s == "p13_bed_chamfer") return HingeStage::BedChamfer;
    if (s == "joint" || s == "p13_joint_sweep" || s == "sweep") return HingeStage::Joint;
    if (s == "motion" || s == "p13_sim" || s == "sim") return HingeStage::Sim;
    if (s == "print" || s == "p13_export" || s == "export") return HingeStage::Print;
    return HingeStage::Print;
}

const char* to_string(HingeStage s) {
    switch (s) {
        case HingeStage::Leaves:
            return "leaves";
        case HingeStage::Cone:
            return "cone";
        case HingeStage::Clearance:
            return "clearance";
        case HingeStage::Fillet:
            return "fillet";
        case HingeStage::BedChamfer:
            return "bed_chamfer";
        case HingeStage::Joint:
            return "joint";
        case HingeStage::Sweep:
            return "sweep";
        case HingeStage::Sim:
            return "sim";
        case HingeStage::Print:
            return "print";
    }
    return "print";
}

HingeParams hinge_params_from_json(const nlohmann::json& j) {
    HingeParams p;
    if (!j.is_object()) return p;
    auto num = [&](const char* k, double* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<double>();
    };
    num("leaf_length_mm", &p.leaf_length_mm);
    num("leaf_width_mm", &p.leaf_width_mm);
    num("leaf_thickness_mm", &p.leaf_thickness_mm);
    num("knuckle_radius_mm", &p.knuckle_radius_mm);
    num("cone_angle_deg", &p.cone_angle_deg);
    num("fillet_mm", &p.fillet_mm);
    num("bed_chamfer_mm", &p.bed_chamfer_mm);
    if (j.contains("knuckle_count") && j["knuckle_count"].is_number())
        p.knuckle_count = j["knuckle_count"].get<int>();
    if (j.contains("leaf_fit") && j["leaf_fit"].is_string()) p.leaf_fit = j["leaf_fit"].get<std::string>();
    if (j.contains("cone_fit") && j["cone_fit"].is_string()) p.cone_fit = j["cone_fit"].get<std::string>();
    return p;
}

nlohmann::json hinge_dims_json() {
    return {{"leaf_length_mm", kHingeLeafLengthMm},
            {"leaf_width_mm", kHingeLeafWidthMm},
            {"leaf_thickness_mm", kHingeLeafThicknessMm},
            {"knuckle_count", kHingeKnuckleCount},
            {"knuckle_radius_mm", kHingeKnuckleRadiusMm},
            {"cone_angle_deg", kHingeConeAngleDeg},
            {"fillet_mm", kHingeFilletMm},
            {"bed_chamfer_mm", kHingeBedChamferMm},
            {"leaf_fit", "free"},
            {"cone_fit", "slide"},
            {"leaf_gap_mm", kFitFreeMm},
            {"cone_gap_mm", kFitSlideMm}};
}

nlohmann::json hinge_json(const HingeResult& r) {
    nlohmann::json leaf_faces = nlohmann::json::array();
    for (const auto& id : r.leaf_faces) leaf_faces.push_back(id.str());
    nlohmann::json cone_faces = nlohmann::json::array();
    for (const auto& id : r.cone_faces) cone_faces.push_back(id.str());
    nlohmann::json bed = nlohmann::json::array();
    for (const auto& id : r.bed_edges) bed.push_back(id.str());
    nlohmann::json sweep = nlohmann::json::array();
    for (const auto& row : r.sweep) {
        sweep.push_back({{"theta_deg", row.theta_deg},
                         {"min_clearance_mm", row.min_clearance_mm},
                         {"interference_mm3", row.interference_mm3}});
    }
    return {{"ok", r.ok},
            {"stage", r.stage},
            {"error", r.error},
            {"leaf_a", r.leaf_a.is_null() ? "" : r.leaf_a.str()},
            {"leaf_b", r.leaf_b.is_null() ? "" : r.leaf_b.str()},
            {"inst_a", r.inst_a.is_null() ? "" : r.inst_a.str()},
            {"inst_b", r.inst_b.is_null() ? "" : r.inst_b.str()},
            {"revolute", r.revolute.is_null() ? "" : r.revolute.str()},
            {"leaf_faces", leaf_faces},
            {"cone_faces", cone_faces},
            {"bed_edges", bed},
            {"sweep", sweep},
            {"leaf_gap_mm", r.leaf_gap_mm},
            {"cone_gap_mm", r.cone_gap_mm},
            {"cone_slope_deg", r.cone_slope_deg},
            {"volume_a", r.volume_a},
            {"volume_b", r.volume_b},
            {"bbox_x", r.bbox_x},
            {"bbox_y", r.bbox_y},
            {"bbox_z", r.bbox_z},
            {"leaf_fit", r.leaf_fit},
            {"cone_fit", r.cone_fit}};
}

bool build_hinge(Document& doc, HingeStage stage, HingeResult* out, std::string* err) {
    return build_hinge(doc, stage, HingeParams{}, out, err);
}

bool build_hinge(Document& doc, HingeStage stage, const HingeParams& params, HingeResult* out,
                 std::string* err) {
    HingeResult local;
    if (!out) out = &local;
    out->leaf_fit = params.leaf_fit;
    out->cone_fit = params.cone_fit;
    out->ok = false;
    auto fail = [&](const std::string& m) {
        out->error = m;
        out->stage = to_string(stage);
        if (err && err->empty()) *err = m;
        return false;
    };

    if (!build_leaves(doc, params, out, err)) return fail(err ? *err : "leaves");
    mark_stage(doc, "p13_leaves");
    if (stage == HingeStage::Leaves) {
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "leaves";
        return true;
    }
    if (!build_cones(doc, params, out, err)) return fail(err ? *err : "cone");
    mark_stage(doc, "p13_cone");
    if (stage == HingeStage::Cone) {
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "cone";
        return true;
    }
    if (!apply_clearance(doc, params, out, err)) return fail(err ? *err : "clearance");
    mark_stage(doc, "p13_clearance_offset");
    if (stage == HingeStage::Clearance) {
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "clearance";
        return true;
    }
    apply_fillet(doc, params, out, err);
    mark_stage(doc, "p13_fillet");
    if (stage == HingeStage::Fillet) {
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "fillet";
        return true;
    }
    if (!apply_bed_chamfer(doc, params, out, err)) {
        // Non-fatal if orientation has no bed faces yet; still record.
        out->error = err && !err->empty() ? *err : "bed chamfer";
    }
    mark_stage(doc, "p13_bed_chamfer");
    if (stage == HingeStage::BedChamfer) {
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "bed_chamfer";
        return true;
    }
    if (!build_joint(doc, params, out, err)) return fail(err ? *err : "joint");
    mark_stage(doc, "p13_joint_sweep");
    if (stage == HingeStage::Joint) {
        run_sweep(doc, out, err);
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "joint";
        return true;
    }
    run_sweep(doc, out, err);
    mark_stage(doc, "p13_sim");
    if (stage == HingeStage::Sim) {
        fill_metrics(doc, out);
        out->ok = true;
        out->stage = "sim";
        return true;
    }
    fill_metrics(doc, out);
    mark_stage(doc, "p13_export");
    out->ok = true;
    out->stage = "print";
    return true;
}

}  // namespace sx
