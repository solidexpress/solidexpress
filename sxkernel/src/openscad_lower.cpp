#include "openscad_ast.hpp"

#include "sx/variables.hpp"

#include <algorithm>
#include <cmath>
#include <sstream>

namespace sx::oscad {
namespace {

bool is_2d_kind(Kind k) {
    return k == Kind::Square || k == Kind::Circle || k == Kind::Polygon || k == Kind::Text;
}

bool node_is_2d(const Node& n) {
    if (is_2d_kind(n.kind)) return true;
    if (n.kind == Kind::Offset) {
        const std::string mode = n.args.value("mode", "2d");
        return mode == "2d" || mode == "prism";
    }
    if (n.kind == Kind::Hull || n.kind == Kind::Union || n.kind == Kind::Difference ||
        n.kind == Kind::Intersection || n.kind == Kind::Minkowski || n.kind == Kind::Translate ||
        n.kind == Kind::Rotate || n.kind == Kind::Scale || n.kind == Kind::Color ||
        n.kind == Kind::Group || n.kind == Kind::If || n.kind == Kind::For ||
        n.kind == Kind::Projection || n.kind == Kind::Resize) {
        if (n.children.empty()) return false;
        return node_is_2d(n.children[0]);
    }
    return false;
}

bool as_number(const json& j, double* out) {
    if (j.is_number()) {
        *out = j.get<double>();
        return true;
    }
    if (j.is_boolean()) {
        *out = j.get<bool>() ? 1.0 : 0.0;
        return true;
    }
    if (!out) return false;
    std::string f = formula_of(j);
    if (f.empty() || f == "undef" || f == "true" || f == "false") {
        if (f == "true") {
            *out = 1.0;
            return true;
        }
        if (f == "false") {
            *out = 0.0;
            return true;
        }
        return false;
    }
    try {
        double v = eval_expression(f, {});
        if (!std::isfinite(v)) return false;
        *out = v;
        return true;
    } catch (...) {
        return false;
    }
}

bool vec3_of(const json& j, double v[3]) {
    v[0] = v[1] = v[2] = 0;
    if (j.is_number()) {
        v[0] = v[1] = v[2] = j.get<double>();
        return true;
    }
    if (j.is_array()) {
        for (size_t i = 0; i < 3 && i < j.size(); ++i) {
            if (j[i].is_number()) v[i] = j[i].get<double>();
        }
        return true;
    }
    return false;
}

bool is_translate(const Node& n, double v[3], Node* child) {
    if (n.kind != Kind::Translate || n.children.empty()) return false;
    json t = n.args.contains("v") ? n.args["v"] : n.args.value("_pos", json::array());
    if (t.is_array() && !t.empty() && t[0].is_array()) t = t[0];
    if (!vec3_of(t, v)) return false;
    if (child) *child = n.children[0];
    return true;
}

bool is_sphere(const Node& n, double* r) {
    if (n.kind != Kind::Sphere) return false;
    if (n.args.contains("r") && as_number(n.args["r"], r)) return true;
    if (n.args.contains("d") && as_number(n.args["d"], r)) {
        *r *= 0.5;
        return true;
    }
    json pos = n.args.value("_pos", json::array());
    if (!pos.empty() && as_number(pos[0], r)) return true;
    return false;
}

bool is_circle(const Node& n, double* r) {
    if (n.kind != Kind::Circle) return false;
    if (n.args.contains("r") && as_number(n.args["r"], r)) return true;
    if (n.args.contains("d") && as_number(n.args["d"], r)) {
        *r *= 0.5;
        return true;
    }
    json pos = n.args.value("_pos", json::array());
    if (!pos.empty() && as_number(pos[0], r)) return true;
    return false;
}

bool is_cylinder(const Node& n, double* r, double* h, double* r2) {
    if (n.kind != Kind::Cylinder) return false;
    *r = 1;
    *h = 1;
    *r2 = -1;
    json pos = n.args.value("_pos", json::array());
    double v = 0;
    if (n.args.contains("h") && as_number(n.args["h"], &v)) *h = v;
    else if (pos.size() >= 1 && as_number(pos[0], &v))
        *h = v;
    if (n.args.contains("r") && as_number(n.args["r"], &v))
        *r = v;
    else if (n.args.contains("d") && as_number(n.args["d"], &v))
        *r = v * 0.5;
    else if (pos.size() >= 2 && as_number(pos[1], &v))
        *r = v;
    if (n.args.contains("r1") && as_number(n.args["r1"], &v)) *r = v;
    if (n.args.contains("r2") && as_number(n.args["r2"], &v)) *r2 = v;
    if (n.args.contains("d1") && as_number(n.args["d1"], &v)) *r = v * 0.5;
    if (n.args.contains("d2") && as_number(n.args["d2"], &v)) *r2 = v * 0.5;
    return true;
}

bool is_cone(const Node& n, double* r, double* h) {
    double r2 = -1;
    if (!is_cylinder(n, r, h, &r2)) return false;
    if (r2 < 0) return false;
    return std::abs(*r - r2) > 1e-9;
}

bool is_box(const Node& n, double s[3]) {
    if (n.kind != Kind::Cube) return false;
    s[0] = s[1] = s[2] = 1;
    if (n.args.contains("size")) {
        vec3_of(n.args["size"], s);
        return true;
    }
    json pos = n.args.value("_pos", json::array());
    if (!pos.empty()) {
        vec3_of(pos[0].is_array() || pos[0].is_number() ? pos[0] : pos, s);
        return true;
    }
    return true;
}

bool is_convex_prim(const Node& n) {
    return n.kind == Kind::Cube || n.kind == Kind::Sphere || n.kind == Kind::Cylinder ||
           n.kind == Kind::Square || n.kind == Kind::Circle || n.kind == Kind::Polyhedron ||
           n.kind == Kind::Hull;
}

bool is_convex_or_xformed(const Node& n) {
    if (is_convex_prim(n)) return true;
    if ((n.kind == Kind::Translate || n.kind == Kind::Rotate || n.kind == Kind::Scale ||
         n.kind == Kind::Mirror || n.kind == Kind::Multmatrix || n.kind == Kind::Color ||
         n.kind == Kind::Resize) &&
        n.children.size() == 1)
        return is_convex_or_xformed(n.children[0]);
    if ((n.kind == Kind::Group || n.kind == Kind::Union) && n.children.size() == 1)
        return is_convex_or_xformed(n.children[0]);
    return false;
}

bool is_halfspace_box(const Node& n) {
    const Node* x = &n;
    int guard = 0;
    while (x && guard++ < 8) {
        if (x->kind == Kind::Translate || x->kind == Kind::Rotate || x->kind == Kind::Scale ||
            x->kind == Kind::Mirror || x->kind == Kind::Multmatrix || x->kind == Kind::Color ||
            x->kind == Kind::Resize) {
            if (x->children.size() != 1) return false;
            x = &x->children[0];
            continue;
        }
        break;
    }
    if (!x) return false;
    double sz[3];
    if (!is_box(*x, sz)) return false;
    const double mx = std::max(sz[0], std::max(sz[1], sz[2]));
    return mx >= 40.0;
}

bool is_convex_csg(const Node& n) {
    if (is_convex_or_xformed(n)) return true;
    if (n.kind == Kind::Intersection && !n.children.empty()) {
        for (const auto& c : n.children) {
            if (c.kind == Kind::Empty || c.kind == Kind::Assign) continue;
            if (!is_convex_csg(c)) return false;
        }
        return true;
    }
    if (n.kind == Kind::Difference && n.children.size() >= 2) {
        const Node* pos = nullptr;
        for (const auto& c : n.children) {
            if (c.kind == Kind::Empty || c.kind == Kind::Assign) continue;
            if (!pos) {
                pos = &c;
                continue;
            }
            if (!is_halfspace_box(c)) return false;
        }
        return pos && is_convex_csg(*pos);
    }
    if ((n.kind == Kind::Group || n.kind == Kind::Union) && n.children.size() == 1)
        return is_convex_csg(n.children[0]);
    return false;
}

bool is_translated_cylinder(const Node& n, double* r, double* h, double* r2, double zoff[3]) {
    zoff[0] = zoff[1] = zoff[2] = 0;
    Node inner;
    if (is_translate(n, zoff, &inner)) return is_cylinder(inner, r, h, r2);
    return is_cylinder(n, r, h, r2);
}

bool node_equal(const Node& a, const Node& b) {
    if (a.kind != b.kind || a.name != b.name || a.condition != b.condition || a.var != b.var)
        return false;
    if (a.args.dump() != b.args.dump()) return false;
    if (a.range.dump() != b.range.dump()) return false;
    if (a.children.size() != b.children.size()) return false;
    for (size_t i = 0; i < a.children.size(); ++i) {
        if (!node_equal(a.children[i], b.children[i])) return false;
    }
    return true;
}

bool is_half_space_clipped_sphere(const Node& n, double* r, bool* keep_bottom) {
    if (n.kind != Kind::Difference || n.children.size() < 2) return false;
    if (!is_sphere(n.children[0], r)) return false;
    double v[3] = {0, 0, 0};
    Node box_n;
    if (is_translate(n.children[1], v, &box_n)) {
        // v filled
    } else {
        box_n = n.children[1];
    }
    double sz[3];
    if (!is_box(box_n, sz)) return false;
    const double x0 = v[0], y0 = v[1], z0 = v[2];
    const bool covers_xy =
        x0 <= -*r + 1e-6 && x0 + sz[0] >= *r - 1e-6 && y0 <= -*r + 1e-6 && y0 + sz[1] >= *r - 1e-6;
    if (!covers_xy) return false;
    if (z0 >= -1e-4 && z0 + sz[2] >= *r - 1e-4) {
        if (keep_bottom) *keep_bottom = true;
        return true;
    }
    if (z0 + sz[2] <= 1e-4 && z0 <= -*r + 1e-4) {
        if (keep_bottom) *keep_bottom = false;
        return true;
    }
    return false;
}

Node make_offset(Node child, double r, const std::string& mode, const std::string& tier, int line) {
    Node o;
    o.kind = Kind::Offset;
    o.line = line;
    o.args["r"] = r;
    o.args["mode"] = mode;
    o.lowered = true;
    o.lower_tier = tier;
    o.children.push_back(std::move(child));
    return o;
}

Node make_hull_sum(Node a, Node b, const std::string& tier, int line) {
    Node o;
    o.kind = Kind::Hull;
    o.line = line;
    o.args["minkowski_sum"] = true;
    o.args["dim"] = "3d";
    o.lowered = true;
    o.lower_tier = tier;
    o.children.push_back(std::move(a));
    o.children.push_back(std::move(b));
    return o;
}

Node make_translate(double v[3], Node child, int line) {
    Node o;
    o.kind = Kind::Translate;
    o.line = line;
    o.args["v"] = json::array({v[0], v[1], v[2]});
    o.children.push_back(std::move(child));
    return o;
}

void lower_list(std::vector<Node>& nodes, LowerResult& st);

bool lower_one(Node& n, LowerResult& st) {
    lower_list(n.children, st);
    if (n.kind != Kind::Minkowski) {
        // fake-shell: difference { minkowski-lowered-as-offset; original }
        if (n.kind == Kind::Difference && n.children.size() == 2) {
            Node& a = n.children[0];
            if (a.kind == Kind::Offset && a.args.value("mode", "") == "3d" &&
                a.children.size() == 1 && node_equal(n.children[1], a.children[0])) {
                // Move the offset node out first. `n.children = a.children` would
                // destroy `a` (it aliases n.children[0]) while copying its
                // children — heap-use-after-free, SIGSEGV on macOS Clang.
                Node offset = std::move(a);
                n.kind = Kind::Offset;
                n.args = std::move(offset.args);
                n.args["mode"] = "shell";
                n.lowered = true;
                n.lower_tier = "fake_shell";
                n.children = std::move(offset.children);
                st.lowered++;
                st.tiers.push_back("fake_shell");
                return true;
            }
        }
        return false;
    }
    if (!n.args.value("_synthetic", false)) st.seen++;
    // Pairwise fold 3+ children.
    if (n.children.size() > 2) {
        Node acc = n.children[0];
        for (size_t i = 1; i < n.children.size(); ++i) {
            Node m;
            m.kind = Kind::Minkowski;
            m.line = n.line;
            m.args["_synthetic"] = true;
            m.children.push_back(std::move(acc));
            m.children.push_back(n.children[i]);
            acc = std::move(m);
        }
        n = std::move(acc);
        st.tiers.push_back("nary_fold");
        lower_one(n, st);
        return true;
    }
    if (n.children.size() < 2) {
        st.diagnostic++;
        st.warnings.push_back("minkowski() needs 2 children at line " + std::to_string(n.line));
        return false;
    }
    Node a = n.children[0];
    Node b = n.children[1];
    // Commutativity: round kernels (sphere/cylinder/circle) as second operand.
    // Do not swap a box with a non-kernel second child — that turns
    // minkowski(cube, clipped-sphere) into box_kernel of the difference.
    double kr = 0, kh = 0, kr2 = -1;
    auto round_kernel = [&](const Node& x) {
        return is_sphere(x, &kr) || is_circle(x, &kr) || is_cylinder(x, &kr, &kh, &kr2);
    };
    if (round_kernel(a) && !round_kernel(b)) std::swap(a, b);

    // Translation factoring: minkowski(A, translate(v) B) -> translate(v) minkowski(A,B)
    double tv[3];
    Node inner;
    if (is_translate(b, tv, &inner)) {
        Node m;
        m.kind = Kind::Minkowski;
        m.line = n.line;
        m.args["_synthetic"] = true;
        m.children.push_back(std::move(a));
        m.children.push_back(std::move(inner));
        Node wrapped = make_translate(tv, std::move(m), n.line);
        n = std::move(wrapped);
        st.tiers.push_back("translate_factor");
        lower_one(n.children[0], st);
        return true;
    }
    if (is_translate(a, tv, &inner)) {
        Node m;
        m.kind = Kind::Minkowski;
        m.line = n.line;
        m.args["_synthetic"] = true;
        m.children.push_back(std::move(inner));
        m.children.push_back(std::move(b));
        Node wrapped = make_translate(tv, std::move(m), n.line);
        n = std::move(wrapped);
        st.tiers.push_back("translate_factor");
        lower_one(n.children[0], st);
        return true;
    }

    // Distribute over union: minkowski(union(A1,A2), B) == union(minkowski(A1,B), minkowski(A2,B))
    if (a.kind == Kind::Union && a.children.size() >= 2) {
        Node u;
        u.kind = Kind::Union;
        u.line = n.line;
        u.lowered = true;
        u.lower_tier = "distribute_union";
        for (auto& ch : a.children) {
            Node m;
            m.kind = Kind::Minkowski;
            m.line = n.line;
            m.args["_synthetic"] = true;
            m.children.push_back(std::move(ch));
            m.children.push_back(b);
            u.children.push_back(std::move(m));
        }
        n = std::move(u);
        st.tiers.push_back("distribute_union");
        lower_list(n.children, st);
        st.lowered++;
        return true;
    }

    double r = 0, h = 0, r2 = -1;
    double sz[3];

    // Sphere / disk rounding
    if (is_sphere(b, &r) || (node_is_2d(a) && is_circle(b, &r))) {
        auto pyramidish = [&](auto&& self, const Node& x) -> bool {
            if (x.kind == Kind::Hull) return true;
            if ((x.kind == Kind::Intersection || x.kind == Kind::Difference) &&
                is_convex_csg(x))
                return true;
            double cr = 0, ch = 0, cr2 = -1;
            if (is_cone(x, &cr, &ch)) return true;
            if (is_cylinder(x, &cr, &ch, &cr2) && cr2 >= 0 && std::abs(cr - cr2) > 1e-9)
                return true;
            if ((x.kind == Kind::Scale || x.kind == Kind::Rotate || x.kind == Kind::Translate ||
                 x.kind == Kind::Mirror || x.kind == Kind::Multmatrix || x.kind == Kind::Color) &&
                x.children.size() == 1)
                return self(self, x.children[0]);
            return false;
        };
        // Hollow tapered cup ⊕ ball: expand outer frustum, shrink inner, and
        // raise the cavity floor by r so the bottom stays filled.
        if (!node_is_2d(a) && is_sphere(b, &r) && a.kind == Kind::Difference) {
            const Node* outer = nullptr;
            const Node* inner = nullptr;
            for (const auto& c : a.children) {
                if (c.kind == Kind::Empty || c.kind == Kind::Assign) continue;
                if (!outer)
                    outer = &c;
                else {
                    inner = &c;
                    break;
                }
            }
            double or1 = 0, oh = 0, or2 = -1, ir1 = 0, ih = 0, ir2 = -1, tv[3];
            if (outer && inner && is_cylinder(*outer, &or1, &oh, &or2) &&
                is_translated_cylinder(*inner, &ir1, &ih, &ir2, tv)) {
                Node o = make_offset(*outer, r, "hollow_frustum", "sphere_round", n.line);
                o.args["r1"] = or1;
                o.args["r2"] = or2 < 0 ? or1 : or2;
                o.args["h"] = oh;
                o.args["ir1"] = ir1;
                o.args["ir2"] = ir2 < 0 ? ir1 : ir2;
                o.args["ih"] = ih;
                o.args["iz"] = tv[2];
                n = std::move(o);
                st.lowered++;
                st.tiers.push_back("sphere_round");
                st.tiers.push_back("hollow_frustum");
                return true;
            }
        }
        // Convex pyramid/hull/clipped-convex ⊕ sphere is the vertex-sum hull.
        // 3d offset of a faceted pyramid often grows a second inner solid and
        // is the 19s path on shoji-lamps__roof.
        if (!node_is_2d(a) && is_sphere(b, &r) && pyramidish(pyramidish, a)) {
            n = make_hull_sum(std::move(a), std::move(b), "convex_hull_sum", n.line);
            st.lowered++;
            st.tiers.push_back("convex_hull_sum");
            return true;
        }
        const char* tier = is_sphere(b, &r) ? "sphere_round" : "2d_disk";
        const std::string mode = node_is_2d(a) ? "2d" : "3d";
        n = make_offset(std::move(a), r, mode, tier, n.line);
        st.lowered++;
        st.tiers.push_back(tier);
        return true;
    }

    // Cylinder rounding on 2D / prisms: XY radial expand + Z height h.
    // A sloped/clipped convex solid ⊕ disk is {a+b} (Model-M keycap corners),
    // not an XY-only radial of the bottom wire. Plain cubes stay cylinder_round.
    if (is_cylinder(b, &r, &h, &r2) && (r2 < 0 || std::abs(r - r2) < 1e-9) && !node_is_2d(a) &&
        is_convex_csg(a) && !is_convex_or_xformed(a)) {
        n = make_hull_sum(std::move(a), std::move(b), "convex_hull_sum", n.line);
        st.lowered++;
        st.tiers.push_back("convex_hull_sum");
        return true;
    }
    if (is_cylinder(b, &r, &h, &r2) && (r2 < 0 || std::abs(r - r2) < 1e-9)) {
        const bool d2 = node_is_2d(a);
        const char* mode = d2 ? "prism" : "radial";
        Node o = make_offset(std::move(a), r, mode, "cylinder_round", n.line);
        o.args["extra_h"] = h;
        if (b.args.contains("center") && b.args["center"].is_boolean())
            o.args["center"] = b.args["center"];
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("cylinder_round");
        return true;
    }

    // Cone chamfer: convex solid + cone is the exact hull of {a+b}.
    if (is_cone(b, &r, &h) || (is_cylinder(b, &r, &h, &r2) && r2 >= 0 && std::abs(r - r2) > 1e-9)) {
        double r_top = r2;
        if (r_top < 0) {
            double ignore_h = 0;
            is_cylinder(b, &r, &h, &r_top);
        }
        if (is_convex_prim(a)) {
            n = make_hull_sum(std::move(a), std::move(b), "cone_chamfer", n.line);
        } else {
            Node o = make_offset(std::move(a), r, "chamfer", "cone_chamfer", n.line);
            o.args["r2"] = r_top < 0 ? r : r_top;
            o.args["h"] = h;
            n = std::move(o);
        }
        st.lowered++;
        st.tiers.push_back("cone_chamfer");
        return true;
    }

    // Clipped half-sphere kernel before box_kernel (cube + difference).
    bool keep_bottom = true;
    if (is_half_space_clipped_sphere(b, &r, &keep_bottom)) {
        Node o = make_offset(std::move(a), r, keep_bottom ? "bottom_round" : "top_round",
                             "half_sphere", n.line);
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("half_sphere");
        return true;
    }
    if (is_half_space_clipped_sphere(a, &r, &keep_bottom) && (is_box(b, sz) || is_convex_prim(b))) {
        Node o = make_offset(std::move(b), r, keep_bottom ? "bottom_round" : "top_round",
                             "half_sphere", n.line);
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("half_sphere");
        return true;
    }

    // Convex-on-convex (including rotated/scaled cones and polyhedra): hull of
    // vertex sums {a+b}. Must run before box_kernel so a cube kernel does not
    // collapse a transformed cone to an AABB.
    if (is_convex_or_xformed(a) && is_convex_or_xformed(b)) {
        n = make_hull_sum(std::move(a), std::move(b), "convex_hull_sum", n.line);
        st.lowered++;
        st.tiers.push_back("convex_hull_sum");
        return true;
    }

    // Axis-aligned box kernel: per-axis expand, not isotropic max/2.
    if (is_box(b, sz) && !is_convex_or_xformed(a)) {
        Node o = make_offset(std::move(a), 0.0, "expand", "box_kernel", n.line);
        o.args["dx"] = sz[0];
        o.args["dy"] = sz[1];
        o.args["dz"] = sz[2];
        if (b.args.contains("center") && b.args["center"].is_boolean())
            o.args["kernel_center"] = b.args["center"];
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("box_kernel");
        return true;
    }

    // Exact 2D Minkowski
    if (node_is_2d(a) && node_is_2d(b)) {
        if (is_circle(b, &r) || is_circle(a, &r)) {
            Node solid = is_circle(b, &r) ? std::move(a) : std::move(b);
            n = make_offset(std::move(solid), r, "2d", "2d_minkowski", n.line);
            st.lowered++;
            st.tiers.push_back("2d_minkowski");
            return true;
        }
        // polygon + square / generic 2D: hull of minkowski vertices via 2d hull sum
        Node o;
        o.kind = Kind::Hull;
        o.line = n.line;
        o.args["minkowski_sum"] = true;
        o.args["dim"] = "2d";
        o.lowered = true;
        o.lower_tier = "2d_minkowski";
        o.children.push_back(std::move(a));
        o.children.push_back(std::move(b));
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("2d_minkowski");
        return true;
    }

    // Remaining: structured diagnostic, keep node so emit can skip geometry.
    st.diagnostic++;
    std::ostringstream os;
    os << "minkowski() not lowered at line " << n.line << " (" << kind_name(a.kind) << " + "
       << kind_name(b.kind) << ")";
    st.warnings.push_back(os.str());
    st.tiers.push_back("diagnostic");
    n.args["_unlowered"] = true;
    n.args["_diag"] = os.str();
    return false;
}

void lower_list(std::vector<Node>& nodes, LowerResult& st) {
    for (auto& n : nodes) lower_one(n, st);
}

}  // namespace

LowerResult lower_minkowski(std::vector<Node>& nodes) {
    LowerResult st;
    lower_list(nodes, st);
    return st;
}

}  // namespace sx::oscad
