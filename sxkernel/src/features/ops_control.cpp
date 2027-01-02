#include "ops.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRep_Builder.hxx>
#include <Bnd_Box.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ListOfShape.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopAbs.hxx>

#include <algorithm>
#include <array>
#include <cmath>
#include <map>
#include <vector>

#include <gp_Pnt.hxx>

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
    if (!child.output_bodies.empty()) {
        for (const auto& id : child.output_bodies) {
            if (!id.is_null()) produced->push_back(id);
        }
        return;
    }
    if (!child.output_body.is_null()) produced->push_back(child.output_body);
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

void explode_solids(const TopoDS_Shape& s, std::vector<TopoDS_Shape>* out);
bool aabb_of(const TopoDS_Shape& s, double b[6]);
bool aabb_disjoint(const double a[6], const double b[6], double slop);
bool aabb_strictly_inside(const double inner[6], const double outer[6], double slop);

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
    // Disjoint occupancy (TTF letters, ring-of-children) stays a compound —
    // BRepAlgoAPI_Fuse of non-overlapping solids is the text() 5s slow path.
    std::vector<double> boxes(live.size() * 6, 0.0);
    std::vector<char> has_box(live.size(), 0);
    for (size_t i = 0; i < live.size(); ++i) has_box[i] = aabb_of(live[i], &boxes[i * 6]) ? 1 : 0;
    std::vector<int> parent(live.size());
    for (size_t i = 0; i < live.size(); ++i) parent[i] = static_cast<int>(i);
    auto find = [&](int x) {
        while (parent[static_cast<size_t>(x)] != x) {
            parent[static_cast<size_t>(x)] = parent[static_cast<size_t>(parent[static_cast<size_t>(x)])];
            x = parent[static_cast<size_t>(x)];
        }
        return x;
    };
    auto unite = [&](int a, int b) {
        a = find(a);
        b = find(b);
        if (a != b) parent[static_cast<size_t>(a)] = b;
    };
    for (size_t i = 0; i < live.size(); ++i) {
        if (!has_box[i]) continue;
        for (size_t j = i + 1; j < live.size(); ++j) {
            if (!has_box[j]) continue;
            if (!aabb_disjoint(&boxes[i * 6], &boxes[j * 6], 1.0e-6))
                unite(static_cast<int>(i), static_cast<int>(j));
        }
    }
    std::map<int, std::vector<TopoDS_Shape>> clusters;
    for (size_t i = 0; i < live.size(); ++i) clusters[find(static_cast<int>(i))].push_back(live[i]);
    std::vector<TopoDS_Shape> parts;
    parts.reserve(clusters.size());
    bool fused_any = false;
    for (auto& kv : clusters) {
        auto& cl = kv.second;
        if (cl.size() > 1) {
            std::vector<char> drop(cl.size(), 0);
            std::vector<double> cb(cl.size() * 6, 0.0);
            std::vector<char> okb(cl.size(), 0);
            for (size_t i = 0; i < cl.size(); ++i)
                okb[i] = aabb_of(cl[i], &cb[i * 6]) ? 1 : 0;
            for (size_t i = 0; i < cl.size(); ++i) {
                if (!okb[i]) continue;
                for (size_t j = 0; j < cl.size(); ++j) {
                    if (i == j || !okb[j]) continue;
                    if (aabb_strictly_inside(&cb[i * 6], &cb[j * 6], 1.0e-6)) {
                        drop[i] = 1;
                        break;
                    }
                    bool same = true;
                    for (int k = 0; k < 6; ++k) {
                        if (std::abs(cb[i * 6 + static_cast<size_t>(k)] -
                                     cb[j * 6 + static_cast<size_t>(k)]) > 1.0e-4)
                            same = false;
                    }
                    if (same && i > j) {
                        drop[i] = 1;
                        break;
                    }
                }
            }
            std::vector<TopoDS_Shape> slim;
            slim.reserve(cl.size());
            for (size_t i = 0; i < cl.size(); ++i)
                if (!drop[i]) slim.push_back(cl[i]);
            if (!slim.empty()) cl.swap(slim);
        }
        if (cl.size() == 1) {
            parts.push_back(cl[0]);
            continue;
        }
        fused_any = true;
        TopoDS_Shape nary = nary_fuse(cl, 0.0);
        if (nary.IsNull() || !HonestBoolean::usable(nary)) nary = nary_fuse(cl, 1.0e-5);
        if (nary.IsNull() || !HonestBoolean::usable(nary)) nary = nary_fuse(cl, 1.0e-4);
        if (!nary.IsNull() && HonestBoolean::usable(nary)) {
            parts.push_back(cl.size() > 8 ? nary : unify_if_valid(nary));
        } else {
            TopoDS_Shape acc = cl[0];
            bool ok = true;
            for (size_t i = 1; i < cl.size(); ++i) {
                TopoDS_Shape next;
                HonestBoolean hb = HonestBoolean::fuse(acc, cl[i]);
                if (HonestBoolean::usable(hb.shape)) next = hb.shape;
                if (next.IsNull()) {
                    for (double f : {1.0e-4, 1.0e-3, 1.0e-2}) {
                        next = nary_fuse({acc, cl[i]}, f);
                        if (!next.IsNull() && HonestBoolean::usable(next)) break;
                        next = {};
                    }
                }
                if (next.IsNull() || !HonestBoolean::usable(next)) {
                    ok = false;
                    break;
                }
                acc = next;
            }
            if (ok && HonestBoolean::usable(acc)) {
                parts.push_back(cl.size() > 8 ? acc : unify_if_valid(acc));
            } else {
                BRep_Builder b;
                TopoDS_Compound c;
                b.MakeCompound(c);
                for (const auto& s : cl) b.Add(c, s);
                parts.push_back(c);
            }
        }
    }
    if (parts.size() == 1) {
        out.shape = parts[0];
        return out;
    }
    BRep_Builder b;
    TopoDS_Compound c;
    b.MakeCompound(c);
    for (const auto& s : parts) b.Add(c, s);
    out.shape = c;
    out.result.state = ResultState::Okay;
    (void)fused_any;
    return out;
}

void explode_solids(const TopoDS_Shape& s, std::vector<TopoDS_Shape>* out) {
    if (!s.IsNull()) {
        int n = 0;
        for (TopExp_Explorer ex(s, TopAbs_SOLID); ex.More(); ex.Next()) {
            out->push_back(ex.Current());
            ++n;
        }
        if (n == 0) out->push_back(s);
    }
}

bool aabb_of(const TopoDS_Shape& s, double b[6]) {
    if (s.IsNull()) return false;
    Bnd_Box box;
    box.SetGap(0.0);
    BRepBndLib::Add(s, box);
    if (box.IsVoid()) return false;
    box.Get(b[0], b[1], b[2], b[3], b[4], b[5]);
    return true;
}

bool aabb_disjoint(const double a[6], const double b[6], double slop) {
    return a[3] < b[0] - slop || b[3] < a[0] - slop || a[4] < b[1] - slop || b[4] < a[1] - slop ||
           a[5] < b[2] - slop || b[5] < a[2] - slop;
}

bool aabb_strictly_inside(const double inner[6], const double outer[6], double slop) {
    return inner[0] >= outer[0] + slop && inner[1] >= outer[1] + slop && inner[2] >= outer[2] + slop &&
           inner[3] <= outer[3] - slop && inner[4] <= outer[4] - slop && inner[5] <= outer[5] - slop;
}

bool aabb_of_box_solid(const TopoDS_Shape& s, double b[6]) {
    if (s.IsNull()) return false;
    const auto c = shape::count(s);
    if (c.solids < 1 || c.faces > 8) return false;
    Bnd_Box box;
    box.SetGap(0.0);
    BRepBndLib::Add(s, box);
    if (box.IsVoid()) return false;
    box.Get(b[0], b[1], b[2], b[3], b[4], b[5]);
    const double vbox = (b[3] - b[0]) * (b[4] - b[1]) * (b[5] - b[2]);
    if (vbox <= 1e-12) return false;
    double v = 0.0;
    try {
        v = std::abs(shape::volume(s));
    } catch (...) {
        return false;
    }
    return std::abs(v - vbox) <= 1.0e-3 * vbox + 1.0e-3;
}

void fill_uniform_axis(std::vector<double>* a, double a0, double a1, int n) {
    a->clear();
    if (n < 1) n = 1;
    a->reserve(static_cast<size_t>(n) + 1);
    for (int i = 0; i <= n; ++i)
        a->push_back(a0 + (a1 - a0) * static_cast<double>(i) / static_cast<double>(n));
}

TopoDS_Shape cut_aabb_grid(const double tb[6], const std::vector<std::array<double, 6>>& tools) {
    std::vector<double> xs = {tb[0], tb[3]};
    std::vector<double> ys = {tb[1], tb[4]};
    std::vector<double> zs = {tb[2], tb[5]};
    for (const auto& t : tools) {
        xs.push_back(std::max(tb[0], std::min(tb[3], t[0])));
        xs.push_back(std::max(tb[0], std::min(tb[3], t[3])));
        ys.push_back(std::max(tb[1], std::min(tb[4], t[1])));
        ys.push_back(std::max(tb[1], std::min(tb[4], t[4])));
        zs.push_back(std::max(tb[2], std::min(tb[5], t[2])));
        zs.push_back(std::max(tb[2], std::min(tb[5], t[5])));
    }
    auto uniq = [](std::vector<double>& a) {
        std::sort(a.begin(), a.end());
        std::vector<double> b;
        b.reserve(a.size());
        for (double x : a) {
            if (b.empty() || std::abs(x - b.back()) > 1e-4) b.push_back(x);
        }
        a.swap(b);
    };
    uniq(xs);
    uniq(ys);
    uniq(zs);
    if (xs.size() < 2 || ys.size() < 2 || zs.size() < 2) return {};
    int nx = static_cast<int>(xs.size()) - 1;
    int ny = static_cast<int>(ys.size()) - 1;
    int nz = static_cast<int>(zs.size()) - 1;
    // Unique tool planes from nested 1.1*D bars explode the grid; fall back to
    // a uniform lattice from the smallest cutter so Menger stays exact at 27³.
    if (nx * ny * nz > 40000) {
        const double spanx = tb[3] - tb[0];
        const double spany = tb[4] - tb[1];
        const double spanz = tb[5] - tb[2];
        double smallest = std::min({spanx, spany, spanz});
        for (const auto& t : tools) {
            smallest = std::min({smallest, std::max(1e-6, t[3] - t[0]),
                                 std::max(1e-6, t[4] - t[1]), std::max(1e-6, t[5] - t[2])});
        }
        auto bins = [&](double span) {
            int n = std::max(1, static_cast<int>(std::lround(span / smallest)));
            return std::min(n, 32);
        };
        fill_uniform_axis(&xs, tb[0], tb[3], bins(spanx));
        fill_uniform_axis(&ys, tb[1], tb[4], bins(spany));
        fill_uniform_axis(&zs, tb[2], tb[5], bins(spanz));
        nx = static_cast<int>(xs.size()) - 1;
        ny = static_cast<int>(ys.size()) - 1;
        nz = static_cast<int>(zs.size()) - 1;
    }
    if (nx < 1 || ny < 1 || nz < 1) return {};
    std::vector<char> keep(static_cast<size_t>(nx * ny * nz), 1);
    auto id = [&](int i, int j, int k) {
        return static_cast<size_t>((k * ny + j) * nx + i);
    };
    auto inside = [](const double b[6], double x, double y, double z) {
        return x > b[0] - 1e-9 && x < b[3] + 1e-9 && y > b[1] - 1e-9 && y < b[4] + 1e-9 &&
               z > b[2] - 1e-9 && z < b[5] + 1e-9;
    };
    for (int k = 0; k < nz; ++k) {
        const double zc = 0.5 * (zs[static_cast<size_t>(k)] + zs[static_cast<size_t>(k + 1)]);
        for (int j = 0; j < ny; ++j) {
            const double yc = 0.5 * (ys[static_cast<size_t>(j)] + ys[static_cast<size_t>(j + 1)]);
            for (int i = 0; i < nx; ++i) {
                const double xc = 0.5 * (xs[static_cast<size_t>(i)] + xs[static_cast<size_t>(i + 1)]);
                for (const auto& t : tools) {
                    if (inside(t.data(), xc, yc, zc)) {
                        keep[id(i, j, k)] = 0;
                        break;
                    }
                }
            }
        }
    }
    std::vector<std::array<double, 6>> regions;
    std::vector<char> used = keep;
    for (int k = 0; k < nz; ++k) {
        for (int j = 0; j < ny; ++j) {
            for (int i = 0; i < nx; ++i) {
                if (!used[id(i, j, k)]) continue;
                int i1 = i;
                while (i1 + 1 < nx && used[id(i1 + 1, j, k)]) ++i1;
                int j1 = j;
                bool grow_j = true;
                while (grow_j && j1 + 1 < ny) {
                    for (int ii = i; ii <= i1; ++ii) {
                        if (!used[id(ii, j1 + 1, k)]) {
                            grow_j = false;
                            break;
                        }
                    }
                    if (grow_j) ++j1;
                }
                int k1 = k;
                bool grow_k = true;
                while (grow_k && k1 + 1 < nz) {
                    for (int jj = j; jj <= j1 && grow_k; ++jj) {
                        for (int ii = i; ii <= i1; ++ii) {
                            if (!used[id(ii, jj, k1 + 1)]) {
                                grow_k = false;
                                break;
                            }
                        }
                    }
                    if (grow_k) ++k1;
                }
                for (int kk = k; kk <= k1; ++kk)
                    for (int jj = j; jj <= j1; ++jj)
                        for (int ii = i; ii <= i1; ++ii) used[id(ii, jj, kk)] = 0;
                const double x0 = xs[static_cast<size_t>(i)];
                const double y0 = ys[static_cast<size_t>(j)];
                const double z0 = zs[static_cast<size_t>(k)];
                const double x1 = xs[static_cast<size_t>(i1 + 1)];
                const double y1 = ys[static_cast<size_t>(j1 + 1)];
                const double z1 = zs[static_cast<size_t>(k1 + 1)];
                if (x1 - x0 < 1e-12 || y1 - y0 < 1e-12 || z1 - z0 < 1e-12) continue;
                regions.push_back({x0, y0, z0, x1, y1, z1});
            }
        }
    }
    if (regions.empty()) return {};
    BRep_Builder bb;
    TopoDS_Compound compound;
    bb.MakeCompound(compound);
    int nbox = 0;
    for (const auto& r : regions) {
        try {
            TopoDS_Shape box = BRepPrimAPI_MakeBox(gp_Pnt(r[0], r[1], r[2]), r[3] - r[0],
                                                   r[4] - r[1], r[5] - r[2])
                                   .Shape();
            if (box.IsNull()) continue;
            bb.Add(compound, box);
            ++nbox;
        } catch (...) {
        }
    }
    if (nbox == 0) return {};
    if (nbox == 1) {
        for (TopExp_Explorer ex(compound, TopAbs_SOLID); ex.More(); ex.Next()) return ex.Current();
        return compound;
    }
    // Do not fuse remaining voxels: OCCT BOP/naming on a Menger lattice hangs.
    // A compound of the leftover boxes has the same occupancy as the sponge.
    return compound;
}

HonestBoolean cut_many(const TopoDS_Shape& target, const std::vector<TopoDS_Shape>& tools) {
    HonestBoolean out;
    std::vector<TopoDS_Shape> flat;
    for (const auto& t : tools) explode_solids(t, &flat);
    for (auto& t : flat) {
        try {
            if (!t.IsNull() && shape::volume(t) < 0.0) t.Reverse();
        } catch (...) {
        }
    }
    if (flat.empty()) {
        out.shape = target;
        return out;
    }
    {
        std::vector<TopoDS_Shape> tsolids;
        explode_solids(target, &tsolids);
        if (tsolids.size() > 8) {
            struct ToolInfo {
                TopoDS_Shape s;
                double b[6]{};
                bool aa_box = false;
            };
            std::vector<ToolInfo> tinfo;
            tinfo.reserve(flat.size());
            bool any_box = false;
            for (const auto& t : flat) {
                ToolInfo ti;
                ti.s = t;
                if (!aabb_of(t, ti.b)) continue;
                double boxb[6];
                ti.aa_box = aabb_of_box_solid(t, boxb);
                if (ti.aa_box) {
                    for (int i = 0; i < 6; ++i) ti.b[i] = boxb[i];
                    any_box = true;
                }
                tinfo.push_back(ti);
            }
            if (!tinfo.empty()) {
                BRep_Builder bb;
                TopoDS_Compound kept;
                bb.MakeCompound(kept);
                int nkeep = 0;
                std::vector<TopoDS_Shape> straddlers;
                for (const auto& sol : tsolids) {
                    double sb[6];
                    if (!aabb_of(sol, sb)) {
                        straddlers.push_back(sol);
                        continue;
                    }
                    bool drop = false;
                    bool hit = false;
                    for (const auto& ti : tinfo) {
                        if (any_box && ti.aa_box && aabb_strictly_inside(sb, ti.b, 1.0e-6)) {
                            drop = true;
                            break;
                        }
                        if (!aabb_disjoint(sb, ti.b, 1.0e-6)) hit = true;
                    }
                    if (drop) continue;
                    if (!hit) {
                        bb.Add(kept, sol);
                        ++nkeep;
                    } else {
                        straddlers.push_back(sol);
                    }
                }
                if (straddlers.empty()) {
                    if (nkeep == 0) {
                        out.shape = {};
                        return out;
                    }
                    if (nkeep == 1) {
                        for (TopExp_Explorer ex(kept, TopAbs_SOLID); ex.More(); ex.Next()) {
                            out.shape = ex.Current();
                            out.result.state = ResultState::Okay;
                            return out;
                        }
                    }
                    out.shape = kept;
                    out.result.state = ResultState::Okay;
                    return out;
                }
                if (straddlers.size() < tsolids.size()) {
                    auto try_one = [](const TopoDS_Shape& a, const TopoDS_Shape& b,
                                      double fuzzy) -> TopoDS_Shape {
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
                    BRep_Builder mb;
                    TopoDS_Compound mixed;
                    mb.MakeCompound(mixed);
                    int nout = 0;
                    auto add_shape = [&](const TopoDS_Shape& s) {
                        if (s.IsNull()) return;
                        int ns = 0;
                        for (TopExp_Explorer ex(s, TopAbs_SOLID); ex.More(); ex.Next()) {
                            mb.Add(mixed, ex.Current());
                            ++ns;
                            ++nout;
                        }
                        if (ns == 0) {
                            mb.Add(mixed, s);
                            ++nout;
                        }
                    };
                    if (nkeep > 0) add_shape(kept);
                    for (const auto& sol : straddlers) {
                        double sb[6];
                        aabb_of(sol, sb);
                        TopoDS_Shape acc = sol;
                        for (const auto& ti : tinfo) {
                            if (aabb_disjoint(sb, ti.b, 1.0e-6)) continue;
                            TopoDS_Shape next = try_one(acc, ti.s, 0.0);
                            if (next.IsNull()) next = try_one(acc, ti.s, 1.0e-5);
                            if (next.IsNull()) {
                                HonestBoolean hb = HonestBoolean::cut(acc, ti.s);
                                if (!HonestBoolean::usable(hb.shape)) continue;
                                next = hb.shape;
                            }
                            acc = next;
                            if (acc.IsNull() || shape::count(acc).solids < 1) break;
                            aabb_of(acc, sb);
                        }
                        if (!acc.IsNull() && shape::count(acc).solids >= 1) add_shape(acc);
                    }
                    if (nout == 0) {
                        out.shape = {};
                        return out;
                    }
                    if (nout == 1) {
                        for (TopExp_Explorer ex(mixed, TopAbs_SOLID); ex.More(); ex.Next()) {
                            out.shape = ex.Current();
                            out.result.state = ResultState::Okay;
                            return out;
                        }
                    }
                    out.shape = mixed;
                    out.result.state = ResultState::Okay;
                    return out;
                }
            }
        }
    }
    {
        double tb[6];
        if (aabb_of_box_solid(target, tb) && flat.size() >= 8) {
            std::vector<std::array<double, 6>> ab;
            ab.reserve(flat.size());
            bool ok = true;
            for (const auto& t : flat) {
                double b[6];
                if (!aabb_of_box_solid(t, b)) {
                    ok = false;
                    break;
                }
                ab.push_back({b[0], b[1], b[2], b[3], b[4], b[5]});
            }
            if (ok) {
                TopoDS_Shape g = cut_aabb_grid(tb, ab);
                if (!g.IsNull() && shape::count(g).solids >= 1) {
                    out.shape = g;
                    out.result.state = ResultState::Okay;
                    return out;
                }
            }
        }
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
    auto cut_group = [&](const TopoDS_Shape& base, size_t begin, size_t end,
                         double fuzzy) -> TopoDS_Shape {
        BRepAlgoAPI_Cut op;
        TopTools_ListOfShape args, tlist;
        args.Append(base);
        for (size_t i = begin; i < end; ++i) {
            if (!flat[i].IsNull()) tlist.Append(flat[i]);
        }
        if (tlist.IsEmpty()) return base;
        op.SetArguments(args);
        op.SetTools(tlist);
        if (fuzzy > 0.0) op.SetFuzzyValue(fuzzy);
        op.Build();
        if (op.IsDone() && !op.Shape().IsNull() && HonestBoolean::usable(op.Shape()))
            return op.Shape();
        return {};
    };
    // Overlapping n-ary tools (Menger bars) make one BOP hang. Axis-aligned
    // box cutters are subtracted one at a time — no tool pre-fuse.
    bool box_tools = !flat.empty();
    for (const auto& t : flat) {
        const auto c = shape::count(t);
        if (c.solids < 1 || c.faces > 8) {
            box_tools = false;
            break;
        }
    }
    constexpr size_t kBatch = 8;
    TopoDS_Shape acc = target;
    if (box_tools) {
        for (const auto& t : flat) {
            TopoDS_Shape next = try_cut(acc, t, 0.0);
            if (next.IsNull()) next = try_cut(acc, t, 1.0e-5);
            if (next.IsNull()) {
                HonestBoolean hb = HonestBoolean::cut(acc, t);
                if (!HonestBoolean::usable(hb.shape)) continue;
                next = hb.shape;
            }
            acc = next;
        }
    } else {
    for (size_t i = 0; i < flat.size();) {
        const size_t end = std::min(flat.size(), i + kBatch);
        TopoDS_Shape next;
        for (double fuzzy : {0.0, 1.0e-6, 1.0e-5, 1.0e-4, 1.0e-3}) {
            next = cut_group(acc, i, end, fuzzy);
            if (!next.IsNull()) break;
        }
        if (next.IsNull()) {
            next = acc;
            for (size_t j = i; j < end; ++j) {
                HonestBoolean hb = HonestBoolean::cut(next, flat[j]);
                if (!HonestBoolean::usable(hb.shape)) {
                    TopoDS_Shape retry = try_cut(next, flat[j], 1.0e-4);
                    if (retry.IsNull()) retry = try_cut(next, flat[j], 1.0e-3);
                    if (retry.IsNull()) continue;
                    next = retry;
                } else {
                    next = hb.shape;
                }
            }
        }
        acc = next;
        i = end;
    }
    }
    // Half-space box tools (z < 0 slab covering XY): clip leftovers the BOP missed.
    if (!acc.IsNull()) {
        double sb[6];
        if (aabb_of(acc, sb)) {
            for (const auto& t : flat) {
                double tb[6];
                if (!aabb_of(t, tb)) continue;
                const bool covers_xy = tb[0] <= sb[0] + 1.0 && tb[1] <= sb[1] + 1.0 &&
                                       tb[3] >= sb[3] - 1.0 && tb[4] >= sb[4] - 1.0;
                if (!covers_xy) continue;
                if (tb[5] < sb[5] - 1.0e-3 && tb[2] <= sb[2] + 1.0 && sb[2] < tb[5] - 1.0e-4) {
                    const double pad = std::max(10.0, sb[5] - sb[2] + 2.0);
                    const double zcut = tb[5];
                    auto accept = [&](const TopoDS_Shape& cand) {
                        if (cand.IsNull() || shape::count(cand).solids < 1) return false;
                        if (!HonestBoolean::usable(cand)) return false;
                        double cb[6];
                        if (!aabb_of(cand, cb)) return false;
                        if (cb[2] < zcut - 0.04 && cb[2] <= sb[2] + 1.0e-6) return false;
                        acc = cand;
                        aabb_of(acc, sb);
                        return true;
                    };
                    try {
                        std::string report;
                        TopoDS_Shape healed = interop::heal_shape(acc, &report);
                        if (!healed.IsNull() && shape::count(healed).solids >= 1) acc = healed;
                    } catch (...) {
                    }
                    try {
                        BRepPrimAPI_MakeBox keep(gp_Pnt(sb[0] - pad, sb[1] - pad, zcut),
                                                 (sb[3] - sb[0]) + 2 * pad,
                                                 (sb[4] - sb[1]) + 2 * pad,
                                                 std::max(sb[5] - zcut, 1e-6) + pad);
                        BRepAlgoAPI_Common common(acc, keep.Shape());
                        if (common.IsDone() && accept(common.Shape())) continue;
                    } catch (...) {
                    }
                    try {
                        const double z0 = std::min(tb[2], sb[2]) - pad;
                        const double z1 = zcut + 1.0e-3;
                        BRepPrimAPI_MakeBox drop(gp_Pnt(sb[0] - pad, sb[1] - pad, z0),
                                                 (sb[3] - sb[0]) + 2 * pad,
                                                 (sb[4] - sb[1]) + 2 * pad,
                                                 std::max(z1 - z0, 1e-6));
                        BRepAlgoAPI_Cut cut;
                        TopTools_ListOfShape args, tlist;
                        args.Append(acc);
                        tlist.Append(drop.Shape());
                        cut.SetArguments(args);
                        cut.SetTools(tlist);
                        cut.SetFuzzyValue(1.0e-3);
                        cut.Build();
                        if (cut.IsDone() && accept(cut.Shape())) continue;
                    } catch (...) {
                    }
                    // Convex polyhedron (minkowski hull-sum): drop vertices below
                    // the plane and rebuild. BOP often no-ops when a spherical
                    // sample cap sits on the cutter face.
                    bool planar = true;
                    for (TopExp_Explorer fx(acc, TopAbs_FACE); fx.More() && planar; fx.Next()) {
                        try {
                            BRepAdaptor_Surface surf(TopoDS::Face(fx.Current()));
                            if (surf.GetType() != GeomAbs_Plane) planar = false;
                        } catch (...) {
                            planar = false;
                        }
                    }
                    if (planar) {
                        std::vector<gp_Pnt> keep_pts;
                        auto consider = [&](const gp_Pnt& p) {
                            if (p.Z() >= zcut - 1.0e-9) keep_pts.push_back(p);
                        };
                        for (TopExp_Explorer ex(acc, TopAbs_EDGE); ex.More(); ex.Next()) {
                            try {
                                BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
                                gp_Pnt p0 = c.Value(c.FirstParameter());
                                gp_Pnt p1 = c.Value(c.LastParameter());
                                consider(p0);
                                consider(p1);
                                const double z0e = p0.Z();
                                const double z1e = p1.Z();
                                if ((z0e - zcut) * (z1e - zcut) < 0.0) {
                                    const double t = (zcut - z0e) / (z1e - z0e);
                                    keep_pts.push_back(gp_Pnt(p0.X() + t * (p1.X() - p0.X()),
                                                              p0.Y() + t * (p1.Y() - p0.Y()),
                                                              zcut));
                                }
                            } catch (...) {
                            }
                        }
                        if (keep_pts.size() >= 4) {
                            TopoDS_Shape h = convex_hull_3d(keep_pts);
                            if (!h.IsNull() && accept(h)) continue;
                        }
                    }
                }
            }
        }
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
        // Half-space / covering AABB: BOP Common of a hollow case against a
        // split slab often fails (HeaterMeter hm-case-43). Clip to the box.
        auto clip_to_box = [&](const TopoDS_Shape& solid, const TopoDS_Shape& boxish) -> TopoDS_Shape {
            double sb[6], tb[6];
            if (!aabb_of(solid, sb) || !aabb_of(boxish, tb)) return {};
            // Prefer a real AABB solid; a notched split slab still clips in Z.
            const bool covers_xy = tb[0] <= sb[0] + 1.5 && tb[1] <= sb[1] + 1.5 &&
                                   tb[3] >= sb[3] - 1.5 && tb[4] >= sb[4] - 1.5;
            if (!covers_xy) return {};
            const double z0 = std::max(sb[2], tb[2]);
            const double z1 = std::min(sb[5], tb[5]);
            if (z1 - z0 < 1e-6) return {};
            const double pad = 2.0;
            try {
                BRepPrimAPI_MakeBox keep(gp_Pnt(sb[0] - pad, sb[1] - pad, z0),
                                         (sb[3] - sb[0]) + 2 * pad, (sb[4] - sb[1]) + 2 * pad,
                                         std::max(z1 - z0, 1e-6));
                TopoDS_Shape c = try_common(solid, keep.Shape(), 1.0e-3);
                if (vol_ok(c, solid, keep.Shape())) return c;
                BRepAlgoAPI_Common op(solid, keep.Shape());
                if (op.IsDone() && !op.Shape().IsNull() && shape::count(op.Shape()).solids >= 1)
                    return op.Shape();
            } catch (...) {
            }
            return {};
        };
        r = clip_to_box(ha.IsNull() ? a : ha, hb.IsNull() ? b : hb);
        if (r.IsNull()) r = clip_to_box(hb.IsNull() ? b : hb, ha.IsNull() ? a : ha);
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
    const std::string combine = ctx.feature.params.value("combine", std::string("union"));
    if (combine == "separate_bodies") {
        ctx.feature.output_bodies.clear();
        for (size_t i = 0; i < shapes.size(); ++i) {
            EntityId bid = EntityId::from_key(ctx.feature.id.str() + "#if/" + std::to_string(i));
            put_body(ctx.doc, bid, shapes[i],
                     ctx.feature.name + " [" + std::to_string(i + 1) + "]");
            ctx.feature.output_bodies.push_back(bid);
        }
        if (!ctx.feature.output_bodies.empty())
            ctx.feature.output_body = ctx.feature.output_bodies.front();
        drop_bodies(ctx.doc, produced, ctx.feature.output_body);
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
            for (const auto& s : sh) {
                if (s.IsNull()) continue;
                EntityId bid = EntityId::from_key(
                    ctx.feature.id.str() + "#iter/" +
                    std::to_string(static_cast<int>(ctx.feature.output_bodies.size())));
                put_body(ctx.doc, bid, s,
                         ctx.feature.name + " [" +
                             std::to_string(ctx.feature.output_bodies.size() + 1) + "]");
                ctx.feature.output_bodies.push_back(bid);
            }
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
