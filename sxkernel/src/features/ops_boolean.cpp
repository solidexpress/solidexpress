#include "ops.hpp"

#include <BOPAlgo_GlueEnum.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>
#include <TopTools_ListOfShape.hxx>

#include <cmath>
#include <sstream>
#include <vector>

#include "sx/bounded_fuzzy.hpp"
#include "sx/interop.hpp"
#include "sx/shape_utils.hpp"

namespace sx::feature_ops {
namespace {

// Large absolute fuzz (0.05 / 0.1) is wrong for inch or metre models.
// Retry values come from fuzzy_ladder (1e-6 × size silent, then relative).
// GlueShift/Full is the named fuse path for pads that only share a face
// (6 mm handle onto 10 mm heads). Glue on Cut can pass BRepCheck and still
// mesh-open (jaw Up-To-Surface). Cuts stay GlueOff.
constexpr BOPAlgo_GlueEnum kFuseGlue[] = {BOPAlgo_GlueOff, BOPAlgo_GlueShift,
                                          BOPAlgo_GlueFull};
constexpr BOPAlgo_GlueEnum kCutGlue[] = {BOPAlgo_GlueOff};

double bbox_diag_of(const TopoDS_Shape& s) {
    if (s.IsNull()) return 0.0;
    Bnd_Box box;
    BRepBndLib::Add(s, box);
    if (box.IsVoid()) return 0.0;
    double x0, y0, z0, x1, y1, z1;
    box.Get(x0, y0, z0, x1, y1, z1);
    return std::hypot(x1 - x0, std::hypot(y1 - y0, z1 - z0));
}

bool has_solid(const TopoDS_Shape& s) {
    return !s.IsNull() && shape::count(s).solids >= 1 && std::abs(shape::volume(s)) > 1.0e-9;
}

bool bbox_covers(const TopoDS_Shape& outer, const TopoDS_Shape& inner, double slop) {
    if (outer.IsNull() || inner.IsNull()) return false;
    Bnd_Box a, b;
    BRepBndLib::Add(outer, a);
    BRepBndLib::Add(inner, b);
    if (a.IsVoid() || b.IsVoid()) return false;
    double ax0, ay0, az0, ax1, ay1, az1;
    double bx0, by0, bz0, bx1, by1, bz1;
    a.Get(ax0, ay0, az0, ax1, ay1, az1);
    b.Get(bx0, by0, bz0, bx1, by1, bz1);
    return ax0 <= bx0 + slop && ay0 <= by0 + slop && az0 <= bz0 + slop &&
           ax1 + slop >= bx1 && ay1 + slop >= by1 && az1 + slop >= bz1;
}

bool bboxes_overlap(const TopoDS_Shape& a, const TopoDS_Shape& b, double slop) {
    if (a.IsNull() || b.IsNull()) return false;
    Bnd_Box aa, bb;
    BRepBndLib::Add(a, aa);
    BRepBndLib::Add(b, bb);
    if (aa.IsVoid() || bb.IsVoid()) return false;
    aa.Enlarge(slop);
    bb.Enlarge(slop);
    return !aa.IsOut(bb);
}

TopoDS_Shape run_op(bool cutting, const TopoDS_Shape& a, const TopoDS_Shape& b, double fuzzy,
                    BOPAlgo_GlueEnum glue) {
    if (cutting) {
        BRepAlgoAPI_Cut op;
        TopTools_ListOfShape args, tools;
        args.Append(a);
        tools.Append(b);
        op.SetArguments(args);
        op.SetTools(tools);
        if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
        if (glue != BOPAlgo_GlueOff) op.SetGlue(glue);
        op.Build();
        if (op.IsDone() && has_solid(op.Shape())) return op.Shape();
        return {};
    }
    BRepAlgoAPI_Fuse op;
    TopTools_ListOfShape args, tools;
    args.Append(a);
    tools.Append(b);
    op.SetArguments(args);
    op.SetTools(tools);
    if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
    if (glue != BOPAlgo_GlueOff) op.SetGlue(glue);
    op.Build();
    if (!op.IsDone() || !has_solid(op.Shape())) return {};
    // Adjacent pads that share a face must become one solid (handle onto
    // heads). Disjoint operands may stay a multibody — UI Join of two
    // separate boxes is that path, not a failed glue.
    if (shape::count(a).solids >= 1 && shape::count(b).solids >= 1 &&
        shape::count(op.Shape()).solids > 1 && bboxes_overlap(a, b, 0.2))
        return {};
    return op.Shape();
}

HonestBoolean finish(HonestBoolean out, const TopoDS_Shape& raw) {
    out.shape = {};
    if (raw.IsNull()) return out;
    TopoDS_Shape s = raw;
    if (!shape::is_valid(s)) {
        std::string report;
        TopoDS_Shape healed = interop::heal_shape(s, &report);
        if (!has_solid(healed) || !shape::is_valid(healed)) return out;
        s = healed;
        out.healed = true;
        if (out.warning.empty()) out.warning = "boolean heal";
    }
    if (!has_solid(s) || !shape::is_valid(s)) return out;
    out.shape = s;
    return out;
}

bool take(HonestBoolean& out, bool cutting, const TopoDS_Shape& a, const TopoDS_Shape& b,
          double fuzzy, BOPAlgo_GlueEnum glue, const char* extra_warn = nullptr) {
    TopoDS_Shape s = run_op(cutting, a, b, fuzzy, glue);
    if (!has_solid(s)) return false;
    HonestBoolean done = finish(out, s);
    if (!HonestBoolean::usable(done.shape)) return false;
    if (!cutting && !HonestBoolean::fuse_keeps(a, b, done.shape)) return false;
    out = done;
    out.fuzz_used = fuzzy;
    if (extra_warn && out.warning.empty()) out.warning = extra_warn;
    return true;
}

HonestBoolean run_ladder(bool cutting, const TopoDS_Shape& a, const TopoDS_Shape& b) {
    HonestBoolean out;
    const double silent = HonestBoolean::silent_limit(a, b);
    const BOPAlgo_GlueEnum* glues = cutting ? kCutGlue : kFuseGlue;
    const int nglue = cutting ? 1 : 3;
    auto try_glues = [&](double fuzzy, const char* extra) {
        for (int i = 0; i < nglue; ++i) {
            if (take(out, cutting, a, b, fuzzy, glues[i], extra)) return true;
        }
        return false;
    };
    for (double fuzzy : fuzzy_ladder(a, b)) {
        if (fuzzy <= silent) {
            if (try_glues(fuzzy, nullptr)) return out;
            continue;
        }
        std::ostringstream os;
        os << kBooleanFuzzWarning << fuzzy;
        if (try_glues(fuzzy, os.str().c_str())) return out;
    }
    out.result.state = ResultState::DidntConverge;
    out.result.message = "boolean failed";
    return out;
}

}  // namespace

double HonestBoolean::bbox_diag(const TopoDS_Shape& s) { return bbox_diag_of(s); }

double HonestBoolean::silent_limit(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    return bounded_fuzzy(a, b);
}

bool HonestBoolean::usable(const TopoDS_Shape& s) {
    return has_solid(s) && shape::is_valid(s);
}

bool HonestBoolean::fuse_keeps(const TopoDS_Shape& body, const TopoDS_Shape& tool,
                              const TopoDS_Shape& fused) {
    if (!usable(fused)) return false;
    const double bv = std::abs(shape::volume(body));
    const double tv = std::abs(shape::volume(tool));
    const double fv = std::abs(shape::volume(fused));
    if (bv <= 1.0) return true;
    if (fv < bv * kHonestKeepRatio) return false;
    // Adjacent pads share a face: the union must grow. Heads-only after a
    // "successful" Fuse is how the handle used to vanish.
    if (tv > 1.0e-3 && fv < bv + 1.0e-3) return false;
    // A fuse that grows volume by eating the C while adding the handle still
    // "grows". The union bbox must keep both operands.
    if (!bbox_covers(fused, body, 0.2) || !bbox_covers(fused, tool, 0.2)) return false;
    return true;
}

HonestBoolean HonestBoolean::fuse(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    return run_ladder(false, a, b);
}

HonestBoolean HonestBoolean::cut(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    return run_ladder(true, a, b);
}

bool apply_boolean(ApplyCtx& ctx) {
    if (ctx.feature.params.contains("steps") && ctx.feature.params["steps"].is_array() &&
        !ctx.feature.params["steps"].empty()) {
        std::vector<EntityId> produced;
        if (!apply_nested_steps(ctx, ctx.feature.params["steps"], ctx.env, 0, &produced))
            return false;
        std::vector<TopoDS_Shape> shapes;
        for (const auto& id : produced) {
            const Body* b = ctx.doc.body(id);
            if (b && !b->shape.IsNull()) shapes.push_back(b->shape);
        }
        auto drop_produced = [&]() {
            for (const auto& id : produced) {
                if (ctx.doc.body(id)) ctx.doc.remove_body(id);
            }
        };
        if (shapes.empty()) {
            drop_produced();
            if (ctx.doc.body(ctx.feature.output_body)) ctx.doc.remove_body(ctx.feature.output_body);
            return true;
        }
        std::string op = ctx.params.value("op", "fuse");
        bool all_planar = !shapes.empty();
        for (const auto& s : shapes) {
            if (!shape_is_planar_region(s)) {
                all_planar = false;
                break;
            }
        }
        if (all_planar) {
            std::string rb = op == "cut" ? "difference" : (op == "common" ? "intersection" : "union");
            TopoDS_Shape acc = planar_xy_boolean(rb, shapes);
            if (acc.IsNull()) {
                drop_produced();
                return ctx.fail("boolean failed");
            }
            put_body(ctx.doc, ctx.feature.output_body, acc, ctx.feature.name);
            for (const auto& id : produced) {
                if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
            }
            return true;
        }
        HonestBoolean hb;
        if (op == "cut") {
            hb = shapes.size() == 1 ? HonestBoolean{} : compound_cut(shapes[0], std::vector<TopoDS_Shape>(
                                                            shapes.begin() + 1, shapes.end()));
            if (shapes.size() == 1) hb.shape = shapes[0];
        } else if (op == "common") {
            hb = compound_common(shapes);
        } else {
            hb = compound_fuse(shapes);
            if (shapes.size() == 1) hb.shape = shapes[0];
        }
        if (shapes.size() > 1 && !HonestBoolean::usable(hb.shape)) {
            drop_produced();
            return ctx.fail("boolean failed");
        }
        if (shapes.size() == 1) hb.shape = shapes[0];
        put_body(ctx.doc, ctx.feature.output_body, hb.shape, ctx.feature.name);
        for (const auto& id : produced) {
            if (id != ctx.feature.output_body && ctx.doc.body(id)) ctx.doc.remove_body(id);
        }
        return true;
    }
    if (ctx.target_inactive("target")) return true;
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(target);
    if (!tb) return ctx.fail("missing boolean operand body");
    std::vector<EntityId> tool_ids;
    std::vector<TopoDS_Shape> tools;
    auto add_tool = [&](const EntityId& id) {
        const Body* ob = ctx.doc.body(id);
        if (!ob) return false;
        tool_ids.push_back(id);
        tools.push_back(ob->shape);
        return true;
    };
    if (ctx.params.contains("tools") && ctx.params["tools"].is_array() &&
        !ctx.params["tools"].empty()) {
        for (const auto& t : ctx.params["tools"]) {
            if (!t.is_string()) continue;
            EntityId raw = EntityId::from_string(t.get<std::string>());
            const Feature* f = ctx.graph.feature(raw);
            EntityId bid = f ? f->output_body : raw;
            if (ctx.target_inactive("tool") && f && f->suppressed) continue;
            if (!add_tool(bid)) return ctx.fail("missing boolean operand body");
        }
    } else {
        if (ctx.target_inactive("tool")) return true;
        EntityId tool = ctx.find_feature_body("tool");
        if (!add_tool(tool)) return ctx.fail("missing boolean operand body");
    }
    if (tools.empty()) return true;
    std::string op = ctx.params.value("op", "fuse");
    HonestBoolean hb;
    if (op == "cut")
        hb = tools.size() == 1 ? HonestBoolean::cut(tb->shape, tools[0])
                               : compound_cut(tb->shape, tools);
    else if (op == "common") {
        std::vector<TopoDS_Shape> all;
        all.push_back(tb->shape);
        all.insert(all.end(), tools.begin(), tools.end());
        hb = compound_common(all);
        if (!HonestBoolean::usable(hb.shape)) return ctx.fail("boolean failed");
        ctx.doc.replace_body_shape(target, hb.shape);
        for (const auto& id : tool_ids) ctx.doc.remove_body(id);
        return true;
    } else {
        std::vector<TopoDS_Shape> all;
        all.push_back(tb->shape);
        all.insert(all.end(), tools.begin(), tools.end());
        hb = tools.size() == 1 ? HonestBoolean::fuse(tb->shape, tools[0]) : compound_fuse(all);
    }
    if (!HonestBoolean::usable(hb.shape)) {
        std::vector<EntityId> ids = hb.result.ids;
        if (ids.empty()) {
            if (!target.is_null()) ids.push_back(target);
            ids.insert(ids.end(), tool_ids.begin(), tool_ids.end());
        }
        const ResultState st = hb.result.state == ResultState::Okay
                                   ? ResultState::DidntConverge
                                   : hb.result.state;
        const std::string msg = hb.result.message.empty() ? "boolean failed" : hb.result.message;
        return ctx.fail(msg, st, std::move(ids));
    }
    if (!hb.warning.empty()) {
        ctx.graph.add_warning(ctx.feature.id, hb.warning);
        OpResult note;
        note.state = ResultState::Okay;
        note.message = hb.warning;
        ctx.graph.set_last_result(std::move(note));
    }
    ctx.doc.replace_body_shape(target, hb.shape);
    for (const auto& id : tool_ids) ctx.doc.remove_body(id);
    return true;
}

}  // namespace sx::feature_ops
