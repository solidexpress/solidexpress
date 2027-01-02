#include "openscad_ast.hpp"

#include "sx/features.hpp"
#include "sx/openscad_import.hpp"

#include <cmath>
#include <functional>
#include <sstream>

namespace sx::oscad {
namespace {

json ident_matrix() {
    return json::array({1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1});
}

json translate_matrix(const json& v) {
    json m = ident_matrix();
    json t = v;
    if (t.is_array() && !t.empty() && t[0].is_array()) t = t[0];
    if (t.is_array()) {
        if (t.size() > 0) m[3] = as_param(t[0]);
        if (t.size() > 1) m[7] = as_param(t[1]);
        if (t.size() > 2) m[11] = as_param(t[2]);
    } else {
        m[3] = as_param(t);
    }
    return m;
}

json scale_matrix(const json& v) {
    json m = ident_matrix();
    json t = v;
    if (t.is_array() && !t.empty() && t[0].is_array()) t = t[0];
    if (t.is_number() || t.is_object() || t.is_string()) {
        json s = as_param(t);
        m[0] = m[5] = m[10] = s;
        return m;
    }
    if (t.is_array()) {
        if (t.size() > 0) m[0] = as_param(t[0]);
        if (t.size() > 1) m[5] = as_param(t[1]);
        if (t.size() > 2) m[10] = as_param(t[2]);
    }
    return m;
}

json rotate_axis_angle(const json& a, const json& axis) {
    json t = axis;
    if (t.is_array() && !t.empty() && t[0].is_array()) t = t[0];
    double deg = 0, kx = 0, ky = 0, kz = 1;
    bool numeric = a.is_number();
    if (numeric) deg = a.get<double>();
    if (!t.is_array() || t.size() < 2) return json();
    auto axis_num = [&](size_t i, double* o) {
        if (i < t.size() && t[i].is_number()) {
            *o = t[i].get<double>();
            return true;
        }
        numeric = false;
        return false;
    };
    axis_num(0, &kx);
    axis_num(1, &ky);
    if (t.size() > 2) axis_num(2, &kz);
    else kz = 0;
    if (!numeric) return json();
    double len = std::hypot(kx, std::hypot(ky, kz));
    if (len < 1e-15) return ident_matrix();
    kx /= len;
    ky /= len;
    kz /= len;
    const double th = deg * 3.14159265358979323846 / 180.0;
    const double c = std::cos(th), s = std::sin(th), u = 1.0 - c;
    json m = ident_matrix();
    m[0] = u * kx * kx + c;
    m[1] = u * kx * ky - kz * s;
    m[2] = u * kx * kz + ky * s;
    m[4] = u * kx * ky + kz * s;
    m[5] = u * ky * ky + c;
    m[6] = u * ky * kz - kx * s;
    m[8] = u * kx * kz - ky * s;
    m[9] = u * ky * kz + kx * s;
    m[10] = u * kz * kz + c;
    return m;
}

json rotate_matrix(const json& v) {
    // OpenSCAD rotate([x,y,z]) degrees, XYZ intrinsic. Emit numeric when possible;
    // otherwise a Z-only formula via cos/sin (P30c uses degrees).
    json t = v;
    if (t.is_array() && !t.empty() && t[0].is_array()) t = t[0];
    double x = 0, y = 0, z = 0;
    bool numeric = true;
    auto num = [&](const json& j, double* o) {
        if (j.is_number()) {
            *o = j.get<double>();
            return true;
        }
        numeric = false;
        return false;
    };
    if (t.is_number()) {
        z = t.get<double>();
    } else if (t.is_array()) {
        if (t.size() > 0) num(t[0], &x);
        if (t.size() > 1) num(t[1], &y);
        if (t.size() > 2) num(t[2], &z);
        if (t.size() == 1) {
            z = x;
            x = 0;
        }
    } else {
        numeric = false;
    }
    json m = ident_matrix();
    if (!numeric) {
        json a = t.is_array() && t.size() == 1 ? t[0] : (t.is_array() && t.size() > 2 ? t[2] : t);
        std::string f = formula_of(a);
        m[0] = "=" + std::string("cos(") + f + ")";
        m[1] = "=" + std::string("-sin(") + f + ")";
        m[4] = "=" + std::string("sin(") + f + ")";
        m[5] = "=" + std::string("cos(") + f + ")";
        return m;
    }
    const double kPi = 3.14159265358979323846;
    auto rx = x * kPi / 180.0, ry = y * kPi / 180.0, rz = z * kPi / 180.0;
    double cx = std::cos(rx), sx = std::sin(rx);
    double cy = std::cos(ry), sy = std::sin(ry);
    double cz = std::cos(rz), sz = std::sin(rz);
    // R = Rz * Ry * Rx
    double r00 = cz * cy;
    double r01 = cz * sy * sx - sz * cx;
    double r02 = cz * sy * cx + sz * sx;
    double r10 = sz * cy;
    double r11 = sz * sy * sx + cz * cx;
    double r12 = sz * sy * cx - cz * sx;
    double r20 = -sy;
    double r21 = cy * sx;
    double r22 = cy * cx;
    m[0] = r00;
    m[1] = r01;
    m[2] = r02;
    m[4] = r10;
    m[5] = r11;
    m[6] = r12;
    m[8] = r20;
    m[9] = r21;
    m[10] = r22;
    return m;
}

json mirror_matrix(const json& v) {
    json t = v;
    if (t.is_array() && !t.empty() && t[0].is_array()) t = t[0];
    double n[3] = {1, 0, 0};
    if (t.is_array()) {
        for (size_t i = 0; i < 3 && i < t.size(); ++i)
            if (t[i].is_number()) n[i] = t[i].get<double>();
    }
    double len = std::hypot(n[0], std::hypot(n[1], n[2]));
    if (len < 1e-15) len = 1;
    n[0] /= len;
    n[1] /= len;
    n[2] /= len;
    json m = ident_matrix();
    for (int i = 0; i < 3; ++i)
        for (int j = 0; j < 3; ++j) m[i * 4 + j] = (i == j ? 1.0 : 0.0) - 2.0 * n[i] * n[j];
    return m;
}

json arg_or_pos(const Node& n, const char* key, size_t idx) {
    if (n.args.contains(key)) return n.args[key];
    json pos = n.args.value("_pos", json::array());
    if (idx < pos.size()) return pos[idx];
    return json();
}

json feat(const std::string& type, const std::string& name, json params) {
    return json{{"type", type}, {"name", name}, {"params", std::move(params)}};
}

json wrap_transform(json matrix, json children, const std::string& name, json color = json(),
                    const std::string& combine = {}) {
    json steps = children.is_array() ? std::move(children) : json::array();
    if (steps.empty()) return json();
    json params;
    params["matrix"] = std::move(matrix);
    params["consume"] = true;
    params["steps"] = std::move(steps);
    if (combine == "separate_bodies") params["combine"] = combine;
    if (!color.is_null() && !color.is_discarded()) params["color"] = std::move(color);
    return feat("transform", name, std::move(params));
}

json emit_node(const Node& n, const std::string& combine_hint);

json emit_list(const std::vector<Node>& nodes, const std::string& combine) {
    json steps = json::array();
    for (const auto& c : nodes) {
        if (c.kind == Kind::Empty) continue;
        json e = emit_node(c, combine);
        if (e.is_array()) {
            for (auto& x : e) steps.push_back(std::move(x));
        } else if (!e.is_null() && e.is_object()) {
            steps.push_back(std::move(e));
        }
    }
    return steps;
}

bool node_is_2d(const Node& n) {
    if (n.kind == Kind::Square || n.kind == Kind::Circle || n.kind == Kind::Polygon ||
        n.kind == Kind::Text || n.kind == Kind::Projection)
        return true;
    if (n.kind == Kind::Offset) {
        const std::string mode = n.args.value("mode", std::string("2d"));
        return mode == "2d" || mode == "prism";
    }
    if (n.kind == Kind::Hull || n.kind == Kind::Union || n.kind == Kind::Difference ||
        n.kind == Kind::Intersection || n.kind == Kind::Minkowski || n.kind == Kind::Translate ||
        n.kind == Kind::Rotate || n.kind == Kind::Scale || n.kind == Kind::Color ||
        n.kind == Kind::Group || n.kind == Kind::If || n.kind == Kind::For ||
        n.kind == Kind::Resize || n.kind == Kind::Mirror || n.kind == Kind::Multmatrix ||
        n.kind == Kind::Let) {
        if (n.children.empty()) return false;
        for (const auto& c : n.children) {
            if (c.kind == Kind::Empty || c.kind == Kind::Assign) continue;
            return node_is_2d(c);
        }
        return false;
    }
    return false;
}

bool is_xform_kind(Kind k) {
    return k == Kind::Translate || k == Kind::Rotate || k == Kind::Scale || k == Kind::Mirror ||
           k == Kind::Multmatrix || k == Kind::Color;
}

void mark_leaf_tools(json& st) {
    if (st.is_array()) {
        for (auto& x : st) mark_leaf_tools(x);
        return;
    }
    if (!st.is_object()) return;
    const std::string t = st.value("type", "");
    if (!st.contains("params") || !st["params"].is_object()) return;
    if (t == "transform") {
        st["params"]["combine"] = "separate_bodies";
        if (st["params"].contains("steps")) mark_leaf_tools(st["params"]["steps"]);
    } else if (t == "for_block") {
        const std::string cur = st["params"].value("combine", std::string("union"));
        if (cur != "intersection" && cur != "common" && cur != "difference" &&
            cur != "cut_compound")
            st["params"]["combine"] = "separate_bodies";
        if (st["params"].contains("steps")) mark_leaf_tools(st["params"]["steps"]);
    } else if (t == "if_block") {
        st["params"]["combine"] = "separate_bodies";
        if (st["params"].contains("then_steps")) mark_leaf_tools(st["params"]["then_steps"]);
        if (st["params"].contains("else_steps")) mark_leaf_tools(st["params"]["else_steps"]);
    } else if (t == "boolean" && st["params"].value("op", "") == "fuse" &&
               st["params"].contains("steps")) {
        mark_leaf_tools(st["params"]["steps"]);
    }
}

void splice_emit(const Node& n, const std::string& combine, bool flatten_union, json& steps) {
    if (n.kind == Kind::Empty || n.kind == Kind::Assign) return;
    if (n.kind == Kind::Group || (flatten_union && n.kind == Kind::Union)) {
        for (const auto& c : n.children) splice_emit(c, combine, flatten_union, steps);
        return;
    }
    if (flatten_union && is_xform_kind(n.kind)) {
        json leaves = json::array();
        for (const auto& c : n.children) splice_emit(c, "union", true, leaves);
        json e = emit_node(n, combine);
        if (e.is_object() && e.value("type", "") == "transform" && e.contains("params") &&
            e["params"].is_object()) {
            e["params"]["steps"] = std::move(leaves);
            e["params"]["combine"] = "separate_bodies";
            mark_leaf_tools(e);
            steps.push_back(std::move(e));
            return;
        }
    }
    Node copy = n;
    if (flatten_union && copy.kind == Kind::For) {
        const std::string cur = copy.args.value("combine", std::string("union"));
        if (cur != "intersection" && cur != "common" && cur != "difference")
            copy.args["combine"] = "separate_bodies";
    }
    json e = emit_node(copy, combine);
    if (flatten_union) mark_leaf_tools(e);
    if (e.is_array()) {
        // A nested union() that unwraps If/For must stay one fused body
        // when it is the first child of difference() (candleStand).
        if (!flatten_union && e.size() > 1) {
            steps.push_back(feat("boolean", "union",
                                 json{{"op", "fuse"}, {"steps", std::move(e)}}));
        } else {
            for (auto& x : e) steps.push_back(std::move(x));
        }
    } else if (!e.is_null() && e.is_object()) {
        steps.push_back(std::move(e));
    }
}

json boolean_of(const std::string& op, const std::vector<Node>& children, const std::string& name) {
    json steps = json::array();
    bool first_geom = true;
    const std::string combine = op == "cut" ? "cut_compound" : "union";
    for (const auto& c : children) {
        if (c.kind == Kind::Empty || c.kind == Kind::Assign) continue;
        const bool flatten_tools = (op == "cut" && !first_geom);
        splice_emit(c, combine, flatten_tools, steps);
        first_geom = false;
    }
    if (steps.empty()) return json();
    if (steps.size() == 1 && op == "fuse") return steps[0];
    // Top-level union() unwraps If/For onto the timeline (live regen).
    // Nested under difference() is re-wrapped in splice_emit.
    if (op == "fuse") {
        for (const auto& c : children) {
            if (c.kind == Kind::If || c.kind == Kind::For) return steps;
        }
    }
    bool d2 = !children.empty();
    for (const auto& c : children) {
        if (c.kind == Kind::Empty || c.kind == Kind::Assign) continue;
        if (!node_is_2d(c)) {
            d2 = false;
            break;
        }
    }
    if (d2) {
        std::string rb = "union";
        if (op == "cut")
            rb = "difference";
        else if (op == "common")
            rb = "intersection";
        return feat("region_boolean", name, json{{"op", rb}, {"steps", std::move(steps)}});
    }
    return feat("boolean", name, json{{"op", op}, {"steps", std::move(steps)}});
}

json primitive_cube(const Node& n) {
    json size = arg_or_pos(n, "size", 0);
    json a = 1, b = 1, c = 1;
    if (size.is_number() || size.is_object() || size.is_string()) {
        a = b = c = as_param(size);
    } else if (size.is_array()) {
        if (size.size() > 0) a = as_param(size[0]);
        if (size.size() > 1) b = as_param(size[1]);
        if (size.size() > 2) c = as_param(size[2]);
    }
    json params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    json center = n.args.contains("center") ? n.args["center"] : arg_or_pos(n, "center", 1);
    bool cen = false;
    if (center.is_boolean())
        cen = center.get<bool>();
    else if (center.is_number())
        cen = center.get<double>() != 0.0;
    if (cen) {
        auto half = [](const json& v) -> json {
            if (v.is_number()) return -v.get<double>() * 0.5;
            std::string f = v.is_string() ? v.get<std::string>() : formula_of(v);
            if (!f.empty() && f[0] == '=') f.erase(f.begin());
            return "=-(" + f + ")/2";
        };
        params["origin"] = json::array({half(a), half(b), half(c)});
    }
    return feat("primitive", "cube", std::move(params));
}

json primitive_cyl(const Node& n) {
    json h = n.args.contains("h") ? n.args["h"] : json();
    json r = n.args.contains("r") ? n.args["r"] : json();
    json d = n.args.contains("d") ? n.args["d"] : json();
    json r1 = n.args.contains("r1") ? n.args["r1"] : json();
    json r2 = n.args.contains("r2") ? n.args["r2"] : json();
    json center = n.args.contains("center") ? n.args["center"] : json();
    json pos = n.args.value("_pos", json::array());
    size_t npos = pos.size();
    // Trailing boolean is center=; a third numeric positional is r2, never center.
    if (npos > 0 && pos.back().is_boolean()) {
        if (center.is_null()) center = pos.back();
        npos -= 1;
    }
    if (h.is_null() && npos > 0) h = pos[0];
    if (r.is_null() && r1.is_null() && npos >= 2) {
        if (npos >= 3) {
            r1 = pos[1];
            r2 = pos[2];
        } else {
            r = pos[1];
        }
    }
    if (r.is_null() && !d.is_null()) {
        if (d.is_number())
            r = d.get<double>() * 0.5;
        else
            r = json("=" + formula_of(d) + "/2");
    }
    auto half_dim = [](const json& d) -> json {
        if (d.is_number()) return d.get<double>() * 0.5;
        if (d.is_boolean()) return d.get<bool>() ? 0.5 : 0.0;
        std::string f = formula_of(d);
        if (f.empty() || f == "undef") return 0.0;
        return json("=" + f + "/2");
    };
    if (r1.is_null() && n.args.contains("d1")) r1 = half_dim(n.args["d1"]);
    if (r2.is_null() && n.args.contains("d2")) r2 = half_dim(n.args["d2"]);
    if (r.is_null() && r1.is_null() && r2.is_null()) r = 1;
    if (h.is_null()) h = 1;
    json params;
    bool cone = !r1.is_null() || !r2.is_null();
    auto same_radius = [](const json& a, const json& b) {
        if (a.is_number() && b.is_number())
            return std::abs(a.get<double>() - b.get<double>()) < 1e-12;
        return false;
    };
    if (cone && !r1.is_null() && !r2.is_null() && same_radius(r1, r2)) {
        if (r.is_null()) r = r1;
        cone = false;
    }
    if (cone) {
        params = {{"kind", "cone"},
                  {"a", as_param(r1.is_null() ? r : r1)},
                  {"b", as_param(r2.is_null() ? r : r2)},
                  {"c", as_param(h)}};
    } else {
        if (r.is_null()) r = r1.is_null() ? r2 : r1;
        if (r.is_null()) r = 1;
        params = {{"kind", "cylinder"}, {"a", as_param(r)}, {"b", as_param(h)}, {"c", 0}};
    }
    if (center.is_null()) center = json(false);
    bool cen = center.is_boolean() ? center.get<bool>()
                                  : (center.is_number() && center.get<double>() != 0.0);
            if (cen) {
        if (h.is_number())
            params["origin"] = json::array({0, 0, -h.get<double>() * 0.5});
        else {
            std::string f = formula_of(h);
            if (!f.empty() && f[0] == '=') f.erase(f.begin());
            params["origin"] = json::array({0, 0, "=-(" + f + ")/2"});
        }
    }
    json fn = n.args.contains("$fn") ? n.args["$fn"] : json();
    if (!fn.is_null()) params["fn"] = as_param(fn);
    return feat("primitive", "cylinder", std::move(params));
}

json primitive_sphere(const Node& n) {
    json r = n.args.contains("r") ? n.args["r"] : json();
    json d = n.args.contains("d") ? n.args["d"] : json();
    json pos = n.args.value("_pos", json::array());
    if (r.is_null() && pos.size() > 0) r = pos[0];
    if (r.is_null() && !d.is_null()) {
        r = d.is_number() ? json(d.get<double>() * 0.5) : json("=" + formula_of(d) + "/2");
    }
    if (r.is_null()) r = 1;
    return feat("primitive", "sphere", json{{"kind", "sphere"}, {"a", as_param(r)}, {"b", 0}, {"c", 0}});
}

json primitive_square(const Node& n) {
    json size = arg_or_pos(n, "size", 0);
    json a = 1, b = 1;
    if (size.is_number() || size.is_object() || size.is_string()) {
        a = b = as_param(size);
    } else if (size.is_array()) {
        if (size.size() > 0) a = as_param(size[0]);
        if (size.size() > 1) b = as_param(size[1]);
    }
    json params = {{"kind", "square"}, {"a", a}, {"b", b}, {"c", 0}};
    json center = n.args.contains("center") ? n.args["center"] : arg_or_pos(n, "center", 1);
    bool scenter = false;
    if (center.is_boolean())
        scenter = center.get<bool>();
    else if (center.is_number())
        scenter = center.get<double>() != 0.0;
    if (scenter) {
        auto half = [](const json& v) -> json {
            if (v.is_number()) return -v.get<double>() * 0.5;
            std::string f = v.is_string() ? v.get<std::string>() : formula_of(v);
            if (!f.empty() && f[0] == '=') f.erase(f.begin());
            return "=-(" + f + ")/2";
        };
        params["origin"] = json::array({half(a), half(b), 0});
    }
    return feat("primitive", "square", std::move(params));
}

json primitive_circle(const Node& n) {
    json r = n.args.contains("r") ? n.args["r"] : json();
    json d = n.args.contains("d") ? n.args["d"] : json();
    json pos = n.args.value("_pos", json::array());
    if (r.is_null() && pos.size() > 0) r = pos[0];
    if (r.is_null() && !d.is_null())
        r = d.is_number() ? json(d.get<double>() * 0.5) : json("=" + formula_of(d) + "/2");
    if (r.is_null()) r = 1;
    json params = json{{"kind", "circle"}, {"a", as_param(r)}, {"b", 0}, {"c", 0}};
    json fn = n.args.contains("$fn") ? n.args["$fn"] : json();
    if (!fn.is_null()) params["fn"] = as_param(fn);
    return feat("primitive", "circle", std::move(params));
}

json emit_node(const Node& n, const std::string& combine_hint) {
    switch (n.kind) {
        case Kind::Empty:
            return json();
        case Kind::Group:
        case Kind::Let:
            if (n.children.size() == 1) return emit_node(n.children[0], combine_hint);
            if (combine_hint == "separate_bodies") {
                json steps = emit_list(n.children, combine_hint);
                return wrap_transform(ident_matrix(), std::move(steps), "group", json(),
                                      combine_hint);
            }
            return boolean_of("fuse", n.children, "group");
        case Kind::Assign:
            return json();
        case Kind::Cube:
            return primitive_cube(n);
        case Kind::Cylinder:
            return primitive_cyl(n);
        case Kind::Sphere:
            return primitive_sphere(n);
        case Kind::Square:
            return primitive_square(n);
        case Kind::Circle:
            return primitive_circle(n);
        case Kind::Polygon: {
            json pts = n.args.contains("points") ? n.args["points"] : arg_or_pos(n, "points", 0);
            json paths = n.args.contains("paths") ? n.args["paths"] : arg_or_pos(n, "paths", 1);
            pts = pts.is_null() ? json::array() : as_param(pts);
            json params = json{{"kind", "polygon"}, {"points", pts}};
            if (!paths.is_null()) params["paths"] = as_param(paths);
            return feat("primitive", "polygon", std::move(params));
        }
        case Kind::Polyhedron: {
            json verts = n.args.contains("points") ? n.args["points"] : n.args.value("vertices", json::array());
            json faces = n.args.contains("faces") ? n.args["faces"] : n.args.value("triangles", json::array());
            json pos = n.args.value("_pos", json::array());
            if ((verts.is_null() || verts.empty()) && pos.size() > 0) verts = pos[0];
            if ((faces.is_null() || faces.empty()) && pos.size() > 1) faces = pos[1];
            return feat("polyhedron", "polyhedron",
                        json{{"vertices", as_param(verts.is_null() ? json::array() : verts)},
                             {"faces", as_param(faces.is_null() ? json::array() : faces)}});
        }
        case Kind::Text: {
            json t = arg_or_pos(n, "text", 0);
            json h = arg_or_pos(n, "size", 1);
            if (h.is_null()) h = json(10);
            json font = arg_or_pos(n, "font", 2);
            json ha = arg_or_pos(n, "halign", 3);
            json va = arg_or_pos(n, "valign", 4);
            json sp = arg_or_pos(n, "spacing", 5);
            json dir = arg_or_pos(n, "direction", 6);
            json lang = arg_or_pos(n, "language", 7);
            json script = arg_or_pos(n, "script", 8);
            if (ha.is_null() || !ha.is_string()) ha = json("left");
            if (va.is_null() || !va.is_string()) va = json("baseline");
            json params = json{{"text", t.is_string() ? t : json(formula_of(t))},
                               {"mode", "2d"},
                               {"height", as_param(h)},
                               {"depth", 0},
                               {"halign", ha},
                               {"valign", va},
                               {"spacing", sp.is_null() ? json(1) : as_param(sp)}};
            if (font.is_string()) params["font"] = font;
            if (dir.is_string()) params["direction"] = dir;
            if (lang.is_string()) params["language"] = lang;
            if (script.is_string()) params["script"] = script;
            return feat("text", "text", std::move(params));
        }
        case Kind::Union:
            if (combine_hint == "separate_bodies") {
                json steps = emit_list(n.children, combine_hint);
                return wrap_transform(ident_matrix(), std::move(steps), "union", json(),
                                      combine_hint);
            }
            return boolean_of("fuse", n.children, "union");
        case Kind::Difference:
            return boolean_of("cut", n.children, "difference");
        case Kind::Intersection:
            return boolean_of("common", n.children, "intersection");
        case Kind::Hull: {
            json steps = json::array();
            for (const auto& c : n.children) splice_emit(c, "union", true, steps);
            std::function<void(json&)> mark_separate = [&](json& st) {
                if (!st.is_array()) return;
                for (auto& s : st) {
                    if (!s.is_object()) continue;
                    if (s.value("type", "") == "for_block" && s.contains("params") &&
                        s["params"].is_object()) {
                        s["params"]["combine"] = "separate_bodies";
                        if (s["params"].contains("steps")) mark_separate(s["params"]["steps"]);
                    }
                }
            };
            mark_separate(steps);
            std::string dim = n.args.value("dim", "3d");
            if (!n.args.contains("dim") && !n.children.empty()) {
                bool d2 = true;
                for (const auto& c : n.children) {
                    if (c.kind != Kind::Square && c.kind != Kind::Circle &&
                        c.kind != Kind::Polygon && c.kind != Kind::Offset &&
                        c.kind != Kind::Text) {
                        d2 = false;
                        break;
                    }
                }
                if (d2) dim = "2d";
            }
            json params = {{"dim", dim}, {"steps", steps}};
            if (n.args.value("minkowski_sum", false)) params["minkowski_sum"] = true;
            if (n.lowered) params["lower_tier"] = n.lower_tier;
            return feat("hull", "hull", std::move(params));
        }
        case Kind::Offset: {
            json steps = emit_list(n.children, "union");
            json params;
            params["steps"] = steps;
            json rv = n.args.contains("r") ? n.args["r"]
                                           : (n.args.contains("delta") ? n.args["delta"]
                                                                      : arg_or_pos(n, "r", 0));
            if (rv.is_null()) rv = json(0);
            params["r"] = as_param(rv);
            params["offset"] = params["r"];
            std::string mode = n.args.value("mode", "2d");
            if (mode.empty()) mode = "2d";
            std::string join = "round";
            if (n.args.contains("join_type") && n.args["join_type"].is_string()) {
                join = n.args["join_type"].get<std::string>();
            } else if (n.args.contains("r") && !n.args.contains("delta")) {
                join = "round";
            } else {
                bool chamfer = false;
                if (n.args.contains("chamfer")) {
                    if (n.args["chamfer"].is_boolean())
                        chamfer = n.args["chamfer"].get<bool>();
                    else if (n.args["chamfer"].is_number())
                        chamfer = n.args["chamfer"].get<double>() != 0.0;
                }
                if (chamfer)
                    join = "chamfer";
                else if (n.args.contains("delta"))
                    join = "miter";
            }
            params["mode"] = mode;
            params["join_type"] = join;
            if (n.args.contains("extra_h")) params["extra_h"] = as_param(n.args["extra_h"]);
            if (n.args.contains("h")) params["h"] = as_param(n.args["h"]);
            if (n.args.contains("r1")) params["r1"] = as_param(n.args["r1"]);
            if (n.args.contains("r2")) params["r2"] = as_param(n.args["r2"]);
            if (n.args.contains("ir1")) params["ir1"] = as_param(n.args["ir1"]);
            if (n.args.contains("ir2")) params["ir2"] = as_param(n.args["ir2"]);
            if (n.args.contains("ih")) params["ih"] = as_param(n.args["ih"]);
            if (n.args.contains("iz")) params["iz"] = as_param(n.args["iz"]);
            if (n.args.contains("dx")) params["dx"] = as_param(n.args["dx"]);
            if (n.args.contains("dy")) params["dy"] = as_param(n.args["dy"]);
            if (n.args.contains("dz")) params["dz"] = as_param(n.args["dz"]);
            if (n.args.contains("center")) params["center"] = n.args["center"];
            if (n.args.contains("kernel_center")) params["kernel_center"] = n.args["kernel_center"];
            if (n.lowered) params["lower_tier"] = n.lower_tier;
            if (mode == "2d") {
                json rb = json{{"op", "offset"},
                               {"r", params["r"]},
                               {"steps", steps},
                               {"join_type", join}};
                if (n.lowered) rb["lower_tier"] = n.lower_tier;
                return feat("region_boolean", "offset", std::move(rb));
            }
            return feat("offset", "offset", std::move(params));
        }
        case Kind::Translate: {
            json v = n.args.contains("v") ? n.args["v"] : arg_or_pos(n, "v", 0);
            return wrap_transform(translate_matrix(v), emit_list(n.children, combine_hint), "translate",
                                  json(), combine_hint);
        }
        case Kind::Rotate: {
            json a = n.args.contains("a") ? n.args["a"] : arg_or_pos(n, "a", 0);
            json axis = n.args.contains("v") ? n.args["v"] : json();
            json pos = n.args.value("_pos", json::array());
            if (axis.is_null() && pos.size() > 1) axis = pos[1];
            json mat;
            if (!axis.is_null() && axis.is_array()) mat = rotate_axis_angle(a, axis);
            if (mat.is_null() || !mat.is_array()) {
                json v = n.args.contains("a") ? n.args["a"]
                                              : (n.args.contains("v") ? n.args["v"] : arg_or_pos(n, "a", 0));
                mat = rotate_matrix(v);
            }
            return wrap_transform(mat, emit_list(n.children, combine_hint), "rotate", json(),
                                  combine_hint);
        }
        case Kind::Resize: {
            json ns = n.args.contains("newsize") ? n.args["newsize"] : arg_or_pos(n, "newsize", 0);
            json au = n.args.contains("auto") ? n.args["auto"] : json(false);
            json pos = n.args.value("_pos", json::array());
            if ((ns.is_null() || ns.empty()) && pos.size() > 0) ns = pos[0];
            if (pos.size() > 1 && !n.args.contains("auto")) au = pos[1];
            json params;
            params["matrix"] = ident_matrix();
            params["newsize"] = ns;
            params["auto"] = au;
            params["consume"] = true;
            params["steps"] = emit_list(n.children, combine_hint);
            if (combine_hint == "separate_bodies") params["combine"] = combine_hint;
            return feat("transform", "resize", std::move(params));
        }
        case Kind::Projection: {
            json cut = n.args.contains("cut") ? n.args["cut"] : json(false);
            json pos = n.args.value("_pos", json::array());
            if (pos.size() > 0 && (pos[0].is_boolean() || pos[0].is_number())) cut = pos[0];
            bool cutb = cut.is_boolean() ? cut.get<bool>()
                                        : (cut.is_number() && cut.get<double>() != 0.0);
            json rb = json{{"op", cutb ? "section" : "project"},
                           {"steps", emit_list(n.children, "union")}};
            return feat("region_boolean", "projection", std::move(rb));
        }
        case Kind::Scale: {
            json v = n.args.contains("v") ? n.args["v"] : arg_or_pos(n, "v", 0);
            return wrap_transform(scale_matrix(v), emit_list(n.children, combine_hint), "scale", json(),
                                  combine_hint);
        }
        case Kind::Mirror: {
            json v = n.args.contains("v") ? n.args["v"] : arg_or_pos(n, "v", 0);
            return wrap_transform(mirror_matrix(v), emit_list(n.children, combine_hint), "mirror", json(),
                                  combine_hint);
        }
        case Kind::Multmatrix: {
            json m = n.args.contains("m") ? n.args["m"] : arg_or_pos(n, "m", 0);
            json flat = json::array();
            if (m.is_array()) {
                for (const auto& row : m) {
                    if (row.is_array()) {
                        for (const auto& x : row) flat.push_back(as_param(x));
                    } else {
                        flat.push_back(as_param(row));
                    }
                }
            }
            while (flat.size() < 16) flat.push_back(0);
            return wrap_transform(flat, emit_list(n.children, combine_hint), "multmatrix", json(),
                                  combine_hint);
        }
        case Kind::Color: {
            json c = n.args.contains("c") ? n.args["c"] : arg_or_pos(n, "c", 0);
            json col = json::array({0.7, 0.7, 0.7});
            if (c.is_array() && c.size() >= 3) {
                col = json::array({as_param(c[0]), as_param(c[1]), as_param(c[2])});
            }
            return wrap_transform(ident_matrix(), emit_list(n.children, combine_hint), "color", col,
                                  combine_hint);
        }
        case Kind::LinearExtrude: {
            json h = n.args.contains("height") ? n.args["height"] : arg_or_pos(n, "height", 0);
            json twist = n.args.value("twist", json(0));
            json sc = n.args.value("scale", json(1));
            json sx = 1, sy = 1;
            if (sc.is_number() || sc.is_object() || sc.is_string())
                sx = sy = as_param(sc);
            else if (sc.is_array()) {
                if (sc.size() > 0) sx = as_param(sc[0]);
                if (sc.size() > 1) sy = as_param(sc[1]);
            }
            json params = {{"distance", as_param(h.is_null() ? json(1) : h)},
                           {"op", "new"},
                           {"twist_deg", as_param(twist)},
                           {"scale_x", sx},
                           {"scale_y", sy},
                           {"steps", emit_list(n.children, "union")}};
            if (n.args.contains("slices")) params["slices"] = as_param(n.args["slices"]);
            json center = n.args.value("center", json(false));
            if (center.is_boolean() && center.get<bool>()) params["symmetric"] = true;
            return feat("extrude", "linear_extrude", std::move(params));
        }
        case Kind::RotateExtrude: {
            json ang = n.args.contains("angle") ? n.args["angle"] : json(360);
            json ang_rad;
            if (ang.is_number())
                ang_rad = ang.get<double>() * 3.14159265358979323846 / 180.0;
            else
                ang_rad = "=(" + formula_of(ang) + ")*pi/180";
            // OpenSCAD 2D lives in XY; rotate_extrude revolves the XZ profile
            // obtained by (X, Y, 0) -> (X, 0, Y) = +90° about X.
            json profile = emit_list(n.children, "union");
            json mapped = json::array(
                {wrap_transform(rotate_matrix(json::array({90.0, 0.0, 0.0})), std::move(profile),
                                "rotate_extrude_xy_to_xz")});
            json params = {{"angle", ang_rad},
                           {"op", "new"},
                           {"axis_point", json::array({0.0, 0.0, 0.0})},
                           {"axis_dir", json::array({0.0, 0.0, 1.0})},
                           {"steps", std::move(mapped)}};
            return feat("revolve", "rotate_extrude", std::move(params));
        }
        case Kind::If: {
            json then_s = json::array();
            json else_s = json::array();
            if (!n.children.empty()) {
                json t = emit_node(n.children[0], combine_hint);
                if (t.is_array())
                    then_s = t;
                else if (t.is_object())
                    then_s = json::array({t});
            }
            if (n.children.size() > 1) {
                json e = emit_node(n.children[1], combine_hint);
                if (e.is_array())
                    else_s = e;
                else if (e.is_object())
                    else_s = json::array({e});
            }
            json params = {{"condition", n.condition.empty() ? json(1) : json("=" + n.condition)},
                           {"then_steps", then_s}};
            if (!else_s.empty()) params["else_steps"] = else_s;
            return feat("if_block", "if", std::move(params));
        }
        case Kind::For: {
            json params;
            params["var"] = n.var.empty() ? "i" : n.var;
            // OpenSCAD `for` always unions iterations. A parent `difference()`
            // used to pass combine_hint "cut_compound", which cut the first
            // iteration with the rest (dropping tools, aborting on a miss).
            // Only `intersection_for` / an explicit combine arg may override.
            std::string combine = n.args.value("combine", "union");
            if (combine == "intersection")
                combine = "common";
            else if (combine == "difference")
                combine = "cut_compound";
            else if (combine != "separate_bodies")
                combine = "union";
            params["combine"] = combine;
            json rng = n.range;
            if (rng.is_object() && rng.value("range", false)) {
                params["start"] = as_param(rng["start"]);
                params["step"] = as_param(rng["step"]);
                params["end"] = as_param(rng["end"]);
            } else if (rng.is_array()) {
                json list = json::array();
                for (const auto& x : rng) list.push_back(as_param(x));
                params["list"] = list;
            } else if (rng.is_object() && rng.contains("start")) {
                params["start"] = as_param(rng["start"]);
                params["step"] = as_param(rng.value("step", json(1)));
                params["end"] = as_param(rng["end"]);
            }
            json steps = emit_list(n.children, combine);
            params["steps"] = steps;
            return feat("for_block", "for", std::move(params));
        }
        case Kind::Minkowski: {
            // Unlowered: emit diagnostic-only empty group so import does not crash.
            json params = {{"op", "fuse"},
                           {"steps", emit_list(n.children, "union")},
                           {"_unlowered", true},
                           {"_diag", n.args.value("_diag", json("minkowski not lowered"))}};
            return feat("boolean", "minkowski", std::move(params));
        }
        case Kind::ModuleCall:
            return json();
    }
    return json();
}

}  // namespace

std::vector<json> emit_features(const std::vector<Node>& nodes) {
    json steps = emit_list(nodes, "union");
    std::vector<json> out;
    if (steps.is_array()) {
        for (auto& s : steps) out.push_back(std::move(s));
    }
    // Keep independent top-level objects as separate bodies. OpenSCAD's
    // implicit union of a *module* body is applied during expand_call
    // (2–32 children). Wrapping the whole document fused GEB's four
    // colored objects into one failing boolean (F14b10).
    return out;
}

}  // namespace sx::oscad
