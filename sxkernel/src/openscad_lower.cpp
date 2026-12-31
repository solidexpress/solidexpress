#include "openscad_ast.hpp"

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
        n.kind == Kind::Group || n.kind == Kind::If || n.kind == Kind::For) {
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
    return false;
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
    if (n.args.contains("h") && n.args["h"].is_number()) *h = n.args["h"].get<double>();
    else if (pos.size() >= 1 && pos[0].is_number()) *h = pos[0].get<double>();
    if (n.args.contains("r") && n.args["r"].is_number()) *r = n.args["r"].get<double>();
    else if (n.args.contains("d") && n.args["d"].is_number())
        *r = n.args["d"].get<double>() * 0.5;
    else if (pos.size() >= 2 && pos[1].is_number())
        *r = pos[1].get<double>();
    if (n.args.contains("r1") && n.args["r1"].is_number()) *r = n.args["r1"].get<double>();
    if (n.args.contains("r2") && n.args["r2"].is_number()) *r2 = n.args["r2"].get<double>();
    if (n.args.contains("d1") && n.args["d1"].is_number()) *r = n.args["d1"].get<double>() * 0.5;
    if (n.args.contains("d2") && n.args["d2"].is_number()) *r2 = n.args["d2"].get<double>() * 0.5;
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

bool looks_kernel(const Node& n) {
    double x;
    double s[3];
    double h, r2;
    return is_sphere(n, &x) || is_circle(n, &x) || is_cylinder(n, &x, &h, &r2) || is_box(n, s);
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
        if (n.kind == Kind::Difference && n.children.size() >= 2) {
            Node& a = n.children[0];
            if (a.kind == Kind::Offset && a.args.value("mode", "") == "3d" &&
                a.children.size() == 1) {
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
    // Commutativity: kernel as second operand.
    if (looks_kernel(a) && !looks_kernel(b)) std::swap(a, b);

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
        const char* tier = is_sphere(b, &r) ? "sphere_round" : "2d_disk";
        const std::string mode = node_is_2d(a) ? "2d" : "3d";
        n = make_offset(std::move(a), r, mode, tier, n.line);
        st.lowered++;
        st.tiers.push_back(tier);
        return true;
    }

    // Cylinder rounding on 2D / prisms
    if (is_cylinder(b, &r, &h, &r2) && (r2 < 0 || std::abs(r - r2) < 1e-9)) {
        const bool d2 = node_is_2d(a);
        Node o = make_offset(std::move(a), r, d2 ? "prism" : "3d", "cylinder_round", n.line);
        o.args["extra_h"] = h;
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("cylinder_round");
        return true;
    }

    // Cone chamfer
    if (is_cone(b, &r, &h) || (is_cylinder(b, &r, &h, &r2) && r2 >= 0 && std::abs(r - r2) > 1e-9)) {
        Node o = make_offset(std::move(a), std::max(r, r2 < 0 ? r : r2), "chamfer", "cone_chamfer",
                             n.line);
        o.args["h"] = h;
        n = std::move(o);
        st.lowered++;
        st.tiers.push_back("cone_chamfer");
        return true;
    }

    // Axis-aligned box kernel
    if (is_box(b, sz)) {
        Node o = make_offset(std::move(a), std::max(sz[0], std::max(sz[1], sz[2])) * 0.5, "expand",
                             "box_kernel", n.line);
        o.args["dx"] = sz[0];
        o.args["dy"] = sz[1];
        o.args["dz"] = sz[2];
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

    // Convex-on-convex 3D hull of {a+b}
    if (is_convex_prim(a) && is_convex_prim(b)) {
        n = make_hull_sum(std::move(a), std::move(b), "convex_hull_sum", n.line);
        st.lowered++;
        st.tiers.push_back("convex_hull_sum");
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
