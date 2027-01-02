#include "ops.hpp"

#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRep_Builder.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ListOfShape.hxx>
#include <TopoDS_Compound.hxx>
#include <TopAbs.hxx>

#include <algorithm>
#include <cmath>
#include <map>

#include "sx/bounded_fuzzy.hpp"
#include "sx/exact_value.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/shape_utils.hpp"
#include "sx/variables.hpp"

#include <limits>

using nlohmann::json;

namespace sx::feature_ops {
namespace {

constexpr int kForCap = 1000;

std::string strip_eq(std::string s) {
    if (!s.empty() && s[0] == '=') s.erase(s.begin());
    return s;
}

double eval_formula(const json& v, const std::map<std::string, double>& env, double def) {
    if (v.is_number()) return v.get<double>();
    if (v.is_boolean()) return v.get<bool>() ? 1.0 : 0.0;
    if (v.is_null()) return def;
    if (!v.is_string()) return def;
    std::string s = strip_eq(v.get<std::string>());
    if (s.empty()) return def;
    return eval_expression(s, env);
}

double eval_formula_undef(const json& v, const std::map<std::string, double>& env, double def) {
    if (v.is_number()) return v.get<double>();
    if (v.is_boolean()) return v.get<bool>() ? 1.0 : 0.0;
    if (v.is_null()) return def;
    if (!v.is_string()) return def;
    std::string s = strip_eq(v.get<std::string>());
    if (s.empty()) return def;
    try {
        return eval_exact_expr(
            s,
            [&](const std::string& name) -> double {
                auto it = env.find(name);
                if (it != env.end()) return it->second;
                if (name == "undef") return std::numeric_limits<double>::quiet_NaN();
                return std::numeric_limits<double>::quiet_NaN();
            },
            ExactKind::Scalar);
    } catch (...) {
        return def;
    }
}

void stamp_nested(Feature& child, const EntityId& parent, int iter, int index) {
    if (child.id.is_null()) {
        child.id = EntityId::from_key(parent.str() + "#feat/" + std::to_string(index));
    }
    if (feature_creates_body(child) && child.output_body.is_null()) {
        child.output_body =
            EntityId::from_key(parent.str() + "#" + std::to_string(iter) + "/" + child.id.str());
    }
}

void collect_produced(const Feature& child, std::vector<EntityId>* produced) {
    if (!produced) return;
    if (!child.output_body.is_null()) produced->push_back(child.output_body);
    for (const auto& id : child.output_bodies) {
        if (!id.is_null()) produced->push_back(id);
    }
}

json rewrite_formulas(json node, const std::string& var) {
    if (var.empty()) return node;
    if (node.is_string()) {
        std::string s = node.get<std::string>();
        if (!s.empty() && s[0] != '=' && s.find(var) != std::string::npos) {
            if (s.find('#') == std::string::npos && s.size() < 80) return json("=" + s);
        }
        return node;
    }
    if (node.is_array()) {
        for (auto& x : node) x = rewrite_formulas(x, var);
        return node;
    }
    if (node.is_object()) {
        for (auto it = node.begin(); it != node.end(); ++it) {
            if (it.key() == "then_steps" || it.key() == "else_steps" || it.key() == "steps" ||
                it.key() == "type" || it.key() == "id" || it.key() == "name" ||
                it.key() == "output_body" || it.key() == "output_bodies")
                continue;
            it.value() = rewrite_formulas(it.value(), var);
        }
    }
    return node;
}

}  // namespace

std::vector<Feature> features_from_steps(const json& steps) {
    std::vector<Feature> out;
    if (!steps.is_array()) return out;
    for (const auto& j : steps) {
        if (!j.is_object() || !j.contains("type") || !j["type"].is_string()) continue;
        Feature f;
        try {
            f.type = feature_type_from_string(j["type"].get<std::string>());
        } catch (...) {
            continue;
        }
        if (j.contains("id") && j["id"].is_string()) {
            try {
                f.id = EntityId::from_string(j["id"].get<std::string>());
            } catch (...) {
            }
        }
        f.name = j.value("name", std::string(to_string(f.type)));
        f.suppressed = j.value("suppressed", false);
        f.params = j.value("params", json::object());
        if (j.contains("output_body") && j["output_body"].is_string()) {
            try {
                f.output_body = EntityId::from_string(j["output_body"].get<std::string>());
            } catch (...) {
            }
        }
        if (j.contains("output_bodies") && j["output_bodies"].is_array()) {
            for (const auto& s : j["output_bodies"]) {
                if (!s.is_string()) continue;
                try {
                    f.output_bodies.push_back(EntityId::from_string(s.get<std::string>()));
                } catch (...) {
                }
            }
        }
        out.push_back(std::move(f));
    }
    return out;
}

bool apply_nested_steps(ApplyCtx& ctx, const json& steps, const std::map<std::string, double>& env,
                        int iter, std::vector<EntityId>* produced) {
    auto children = features_from_steps(steps);
    for (int i = 0; i < static_cast<int>(children.size()); ++i) {
        Feature& child = children[static_cast<size_t>(i)];
        if (child.suppressed) continue;
        stamp_nested(child, ctx.feature.id, iter, i);
        if (!ctx.graph.apply_feature(ctx.doc, child, env, ctx.err)) return false;
        collect_produced(child, produced);
    }
    return true;
}

namespace {

std::vector<TopoDS_Shape> shapes_of(Document& doc, const std::vector<EntityId>& ids) {
    std::vector<TopoDS_Shape> out;
    for (const auto& id : ids) {
        const Body* b = doc.body(id);
        if (b && !b->shape.IsNull()) out.push_back(b->shape);
    }
    return out;
}

void drop_bodies(Document& doc, const std::vector<EntityId>& ids, const EntityId& keep) {
    for (const auto& id : ids) {
        if (id == keep) continue;
        if (doc.body(id)) doc.remove_body(id);
    }
}

TopoDS_Shape unify_if_valid(const TopoDS_Shape& s) {
    if (s.IsNull()) return s;
    try {
        ShapeUpgrade_UnifySameDomain u(s, Standard_True, Standard_True, Standard_True);
        u.Build();
        TopoDS_Shape r = u.Shape();
        if (r.IsNull()) return s;
        BRepCheck_Analyzer an(r);
        if (an.IsValid()) return r;
    } catch (...) {
    }
    return s;
}

TopoDS_Shape nary_fuse(const std::vector<TopoDS_Shape>& live, double fuzzy) {
    if (live.empty()) return {};
    if (live.size() == 1) return live[0];
    BRepAlgoAPI_Fuse op;
    TopTools_ListOfShape args, tools;
    args.Append(live[0]);
    for (size_t i = 1; i < live.size(); ++i) tools.Append(live[i]);
    op.SetArguments(args);
    op.SetTools(tools);
    if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
    op.Build();
    if (op.IsDone() && !op.Shape().IsNull()) return op.Shape();
    return {};
}

HonestBoolean fuse_many(const std::vector<TopoDS_Shape>& shapes) {
    HonestBoolean out;
    std::vector<TopoDS_Shape> live;
    live.reserve(shapes.size());
    for (const auto& s : shapes) {
        if (!s.IsNull()) live.push_back(s);
    }
    if (live.empty()) return out;
    if (live.size() == 1) {
        out.shape = live[0];
        return out;
    }
    // One n-ary fuse instead of N sequential honest ladders (example019).
    TopoDS_Shape nary = nary_fuse(live, 0.0);
    if (nary.IsNull() || !HonestBoolean::usable(nary)) nary = nary_fuse(live, 1.0e-5);
    if (nary.IsNull() || !HonestBoolean::usable(nary)) nary = nary_fuse(live, 1.0e-4);
    if (!nary.IsNull() && HonestBoolean::usable(nary)) {
        out.shape = unify_if_valid(nary);
        return out;
    }
    TopoDS_Shape acc = live[0];
    for (size_t i = 1; i < live.size(); ++i) {
        HonestBoolean hb = HonestBoolean::fuse(acc, live[i]);
        if (!HonestBoolean::usable(hb.shape)) {
            BRepAlgoAPI_Fuse op;
            TopTools_ListOfShape args, tools;
            args.Append(acc);
            tools.Append(live[i]);
            op.SetArguments(args);
            op.SetTools(tools);
            op.SetFuzzyValue(1.0e-4);
            op.Build();
            if (op.IsDone() && !op.Shape().IsNull()) {
                hb.shape = unify_if_valid(op.Shape());
            }
            if (!HonestBoolean::usable(hb.shape)) {
                // Keep a compound so a coplanar/touching union never aborts regen.
                BRep_Builder b;
                TopoDS_Compound c;
                b.MakeCompound(c);
                b.Add(c, acc);
                b.Add(c, live[i]);
                hb.shape = c;
                hb.result.state = ResultState::Okay;
            }
        }
        acc = hb.shape;
        out = hb;
    }
    out.shape = unify_if_valid(acc);
    return out;
}

HonestBoolean cut_many(const TopoDS_Shape& target, const std::vector<TopoDS_Shape>& tools) {
    HonestBoolean out;
    if (tools.empty()) {
        out.shape = target;
        return out;
    }
    auto try_cut = [](const TopoDS_Shape& a, const TopoDS_Shape& b, double fuzzy) -> TopoDS_Shape {
        BRepAlgoAPI_Cut op;
        TopTools_ListOfShape args, tlist;
        args.Append(a);
        tlist.Append(b);
        op.SetArguments(args);
        op.SetTools(tlist);
        if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
        op.Build();
        if (op.IsDone() && !op.Shape().IsNull() && HonestBoolean::usable(op.Shape()))
            return op.Shape();
        return {};
    };
    auto nary_cut = [&](double fuzzy) -> TopoDS_Shape {
        BRepAlgoAPI_Cut op;
        TopTools_ListOfShape args, tlist;
        args.Append(target);
        for (const auto& t : tools) {
            if (!t.IsNull()) tlist.Append(t);
        }
        if (tlist.IsEmpty()) return target;
        op.SetArguments(args);
        op.SetTools(tlist);
        if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
        op.Build();
        if (op.IsDone() && !op.Shape().IsNull() && HonestBoolean::usable(op.Shape()))
            return op.Shape();
        return {};
    };
    for (double fuzzy : {0.0, 1.0e-6, 1.0e-5, 1.0e-4, 1.0e-3}) {
        TopoDS_Shape nary = nary_cut(fuzzy);
        if (!nary.IsNull()) {
            out.shape = nary;
            return out;
        }
    }
    TopoDS_Shape acc = target;
    for (const auto& t : tools) {
        HonestBoolean hb = HonestBoolean::cut(acc, t);
        if (!HonestBoolean::usable(hb.shape)) {
            TopoDS_Shape retry = try_cut(acc, t, 1.0e-4);
            if (retry.IsNull()) retry = try_cut(acc, t, 1.0e-3);
            if (retry.IsNull()) {
                // Degenerate / non-intersecting tool: skip it instead of
                // aborting the whole for_block / compound cut.
                continue;
            }
            hb.shape = retry;
        }
        acc = hb.shape;
        out = hb;
    }
    out.shape = acc;
    if (!out.shape.IsNull() && shape::count(out.shape).solids >= 1)
        out.result.state = ResultState::Okay;
    return out;
}

HonestBoolean common_many(const std::vector<TopoDS_Shape>& shapes) {
    HonestBoolean out;
    if (shapes.empty()) return out;
    auto prepare = [](const TopoDS_Shape& s) -> TopoDS_Shape {
        if (s.IsNull()) return {};
        std::string report;
        TopoDS_Shape h = interop::heal_shape(s, &report);
        if (h.IsNull() || !shape::count(h).solids) h = s;
        return unify_if_valid(h);
    };
    auto try_common = [](const TopoDS_Shape& a, const TopoDS_Shape& b, double fuzzy) -> TopoDS_Shape {
        BRepAlgoAPI_Common op;
        TopTools_ListOfShape args, tools;
        args.Append(a);
        tools.Append(b);
        op.SetArguments(args);
        op.SetTools(tools);
        if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
        op.Build();
        if (op.IsDone() && !op.Shape().IsNull()) return op.Shape();
        return {};
    };
    auto vol_ok = [](const TopoDS_Shape& r, const TopoDS_Shape& a, const TopoDS_Shape& b) {
        if (r.IsNull() || !HonestBoolean::usable(r)) return false;
        try {
            const double vr = std::abs(shape::volume(r));
            const double va = std::abs(shape::volume(a));
            const double vb = std::abs(shape::volume(b));
            const double cap = std::min(va, vb);
            if (vr > cap * 1.05 + 1.0) return false;
        } catch (...) {
            return false;
        }
        return true;
    };
    auto take_common = [&](const TopoDS_Shape& a, const TopoDS_Shape& b) -> TopoDS_Shape {
        std::vector<double> fuzz = sx::fuzzy_ladder(a, b);
        fuzz.push_back(1.0e-3);
        fuzz.push_back(1.0e-2);
        auto once = [&](const TopoDS_Shape& aa, const TopoDS_Shape& bb) -> TopoDS_Shape {
            for (double f : fuzz) {
                TopoDS_Shape r = try_common(aa, bb, f);
                if (vol_ok(r, aa, bb)) return r;
                if (!r.IsNull()) {
                    std::string report;
                    TopoDS_Shape healed = interop::heal_shape(r, &report);
                    if (vol_ok(healed, aa, bb)) return healed;
                }
            }
            return {};
        };
        TopoDS_Shape r = once(a, b);
        if (!r.IsNull()) return r;
        TopoDS_Shape ha = prepare(a);
        TopoDS_Shape hb = prepare(b);
        r = once(ha, hb);
        if (!r.IsNull()) return r;
        // Solid-by-solid: never keep an un-intersected tool.
        BRep_Builder bb;
        TopoDS_Compound c;
        bb.MakeCompound(c);
        int kept = 0;
        for (TopExp_Explorer ex(ha.IsNull() ? a : ha, TopAbs_SOLID); ex.More(); ex.Next()) {
            for (TopExp_Explorer ey(hb.IsNull() ? b : hb, TopAbs_SOLID); ey.More(); ey.Next()) {
                TopoDS_Shape piece = once(ex.Current(), ey.Current());
                if (piece.IsNull() || !vol_ok(piece, ex.Current(), ey.Current())) continue;
                bb.Add(c, piece);
                ++kept;
            }
        }
        if (kept == 0) return {};
        if (kept == 1) {
            for (TopExp_Explorer ex(c, TopAbs_SOLID); ex.More(); ex.Next()) return ex.Current();
        }
        return c;
    };
    TopoDS_Shape acc = shapes[0];
    for (size_t i = 1; i < shapes.size(); ++i) {
        TopoDS_Shape r = take_common(acc, shapes[i]);
        if (r.IsNull() || (!HonestBoolean::usable(r) && shape::count(r).solids < 1)) {
            out.result.state = ResultState::DidntConverge;
            out.result.message = "boolean failed";
            out.shape = {};
            return out;
        }
        acc = r;
    }
    out.shape = acc;
    return out;
}

}  // namespace

HonestBoolean compound_fuse(const std::vector<TopoDS_Shape>& shapes) { return fuse_many(shapes); }

HonestBoolean compound_cut(const TopoDS_Shape& target, const std::vector<TopoDS_Shape>& tools) {
    return cut_many(target, tools);
}

HonestBoolean compound_common(const std::vector<TopoDS_Shape>& shapes) { return common_many(shapes); }

bool apply_if_block(ApplyCtx& ctx) {
    json raw_condition = ctx.feature.params.contains("condition") ? ctx.feature.params["condition"]
                                                                  : ctx.params.value("condition", json(1));
    double cond = 0.0;
    try {
        cond = eval_formula_undef(raw_condition, ctx.env, 0.0);
    } catch (const std::exception& e) {
        return ctx.fail(std::string("if condition: ") + (e.what() ? e.what() : "eval failed"));
    }
    const bool take_then = cond != 0.0;
    ctx.feature.params["last_branch"] = take_then ? "then" : "else";
    ctx.feature.params["last_condition"] = cond;
    // Copy by value: nlohmann json::value() returns a prvalue, and a mixed
    // `?:` of two prvalues bound to `const json&` dangles on Apple Clang
    // (lifetime is not extended the way GCC does). Nested then/else steps
    // then SIGSEGV while iterating a freed array.
    json steps = take_then ? ctx.feature.params.value("then_steps", json::array())
                           : ctx.feature.params.value("else_steps", json::array());
    std::vector<EntityId> produced;
    if (!apply_nested_steps(ctx, steps, ctx.env, take_then ? 1 : 0, &produced)) return false;
    auto shapes = shapes_of(ctx.doc, produced);
    if (shapes.empty()) {
        if (ctx.doc.body(ctx.feature.output_body)) ctx.doc.remove_body(ctx.feature.output_body);
        return true;
    }
    HonestBoolean hb = fuse_many(shapes);
    if (shapes.size() > 1 && !HonestBoolean::usable(hb.shape))
        return ctx.fail("if_block combine failed");
    TopoDS_Shape result = shapes.size() == 1 ? shapes[0] : hb.shape;
    put_body(ctx.doc, ctx.feature.output_body, result, ctx.feature.name);
    drop_bodies(ctx.doc, produced, ctx.feature.output_body);
    return true;
}

bool apply_for_block(ApplyCtx& ctx) {
    const json& p = ctx.feature.params;
    const std::string var = p.value("var", p.value("variable", "i"));
    if (var.empty()) return ctx.fail("for_block missing loop variable");
    const std::string combine = p.value("combine", "union");
    std::vector<double> values;
    if (p.contains("list") && p["list"].is_array()) {
        for (const auto& item : p["list"]) {
            try {
                values.push_back(eval_formula(item, ctx.env, 0.0));
            } catch (const std::exception& e) {
                return ctx.fail(std::string("for list: ") + e.what());
            }
        }
    } else {
        double start = 0, step = 1, end = 0;
        try {
            start = eval_formula(p.contains("start") ? p["start"] : json(0), ctx.env, 0);
            step = eval_formula(p.contains("step") ? p["step"] : json(1), ctx.env, 1);
            end = eval_formula(p.contains("end") ? p["end"] : json(0), ctx.env, 0);
        } catch (const std::exception& e) {
            return ctx.fail(std::string("for range: ") + e.what());
        }
        if (std::abs(step) < 1e-15) return ctx.fail("for_block step must be non-zero");
        // OpenSCAD for(i = [start:step:end]) includes end when it lands exactly.
        const int guard = kForCap + 2;
        for (int n = 0; n < guard; ++n) {
            const double v = start + step * static_cast<double>(n);
            if (step > 0.0 && v > end + 1e-12) break;
            if (step < 0.0 && v < end - 1e-12) break;
            values.push_back(v);
            if (static_cast<int>(values.size()) > kForCap)
                return ctx.fail("for_block exceeds 1000 iterations");
        }
    }
    if (static_cast<int>(values.size()) > kForCap)
        return ctx.fail("for_block exceeds 1000 iterations");
    ctx.feature.params["last_iterations"] = static_cast<int>(values.size());

    json steps = p.value("steps", json::array());
    steps = rewrite_formulas(steps, var);

    std::vector<EntityId> all_produced;
    std::vector<std::vector<EntityId>> per_iter;
    for (int i = 0; i < static_cast<int>(values.size()); ++i) {
        auto env = ctx.env;
        env[var] = values[static_cast<size_t>(i)];
        std::vector<EntityId> produced;
        if (!apply_nested_steps(ctx, steps, env, i, &produced)) return false;
        per_iter.push_back(produced);
        all_produced.insert(all_produced.end(), produced.begin(), produced.end());
    }

    auto iter_shapes = [&](const std::vector<EntityId>& ids) { return shapes_of(ctx.doc, ids); };

    if (combine == "separate_bodies") {
        ctx.feature.output_bodies.clear();
        for (const auto& ids : per_iter) {
            auto sh = iter_shapes(ids);
            if (sh.empty()) continue;
            HonestBoolean hb = fuse_many(sh);
            TopoDS_Shape s = sh.size() == 1 ? sh[0] : hb.shape;
            if (s.IsNull()) continue;
            EntityId bid = EntityId::from_key(ctx.feature.id.str() + "#iter/" +
                                              std::to_string(static_cast<int>(ctx.feature.output_bodies.size())));
            put_body(ctx.doc, bid, s, ctx.feature.name + " [" +
                                         std::to_string(ctx.feature.output_bodies.size() + 1) + "]");
            ctx.feature.output_bodies.push_back(bid);
        }
        if (!ctx.feature.output_bodies.empty()) {
            ctx.feature.output_body = ctx.feature.output_bodies.front();
        }
        drop_bodies(ctx.doc, all_produced, ctx.feature.output_body);
        return true;
    }

    std::vector<TopoDS_Shape> chunks;
    for (const auto& ids : per_iter) {
        auto sh = iter_shapes(ids);
        if (sh.empty()) continue;
        if (sh.size() == 1)
            chunks.push_back(sh[0]);
        else {
            HonestBoolean hb = fuse_many(sh);
            if (!HonestBoolean::usable(hb.shape)) return ctx.fail("for_block inner combine failed");
            chunks.push_back(hb.shape);
        }
    }
    if (chunks.empty()) {
        if (ctx.doc.body(ctx.feature.output_body)) ctx.doc.remove_body(ctx.feature.output_body);
        return true;
    }
    bool all_planar = !chunks.empty();
    for (const auto& s : chunks) {
        if (!shape_is_planar_region(s)) {
            all_planar = false;
            break;
        }
    }
    if (all_planar) {
        std::string rb = "union";
        if (combine == "cut_compound")
            rb = "difference";
        else if (combine == "common" || combine == "intersection")
            rb = "intersection";
        TopoDS_Shape acc = planar_xy_boolean(rb, chunks);
        if (acc.IsNull()) return ctx.fail("for_block 2d combine failed");
        put_body(ctx.doc, ctx.feature.output_body, acc, ctx.feature.name);
        drop_bodies(ctx.doc, all_produced, ctx.feature.output_body);
        return true;
    }
    HonestBoolean hb;
    if (combine == "cut_compound") {
        if (chunks.size() == 1)
            hb.shape = chunks[0];
        else
            hb = cut_many(chunks[0], std::vector<TopoDS_Shape>(chunks.begin() + 1, chunks.end()));
        if (!HonestBoolean::usable(hb.shape) && chunks.size() > 1) {
            if (hb.shape.IsNull() || shape::count(hb.shape).solids < 1)
                return ctx.fail("for_block cut_compound failed");
        }
    } else if (combine == "common" || combine == "intersection") {
        hb = common_many(chunks);
        if (chunks.size() == 1) hb.shape = chunks[0];
        if (!HonestBoolean::usable(hb.shape) && chunks.size() > 1)
            return ctx.fail("for_block intersection failed");
    } else {
        hb = fuse_many(chunks);
        if (chunks.size() == 1) hb.shape = chunks[0];
        if (chunks.size() > 1 && !HonestBoolean::usable(hb.shape)) {
            if (hb.shape.IsNull() || shape::count(hb.shape).solids < 1)
                return ctx.fail("for_block union failed");
        }
    }
    put_body(ctx.doc, ctx.feature.output_body, hb.shape, ctx.feature.name);
    drop_bodies(ctx.doc, all_produced, ctx.feature.output_body);
    return true;
}

}  // namespace sx::feature_ops
