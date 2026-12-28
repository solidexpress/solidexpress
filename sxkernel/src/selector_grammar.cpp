#include "sx/selector_grammar.hpp"

#include "sx/document.hpp"
#include "sx/exact_value.hpp"
#include "sx/naming.hpp"
#include "sx/query.hpp"
#include "sx/select_rule.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <gp_Dir.hxx>

#include <algorithm>
#include <cctype>
#include <cmath>
#include <optional>
#include <sstream>

namespace sx {
namespace {

std::string lower_ascii(std::string s) {
    for (char& c : s) {
        if (static_cast<unsigned char>(c) < 128)
            c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    }
    return s;
}

std::string fold_query(std::string q) {
    // Normalise diameter/radius glyphs before lowercasing.
    auto replace_all = [](std::string& s, const std::string& a, const std::string& b) {
        size_t p = 0;
        while ((p = s.find(a, p)) != std::string::npos) {
            s.replace(p, a.size(), b);
            p += b.size();
        }
    };
    replace_all(q, "Ø", " d");
    replace_all(q, "ø", " d");
    replace_all(q, "⌀", " d");
    replace_all(q, "×", "x");
    q = lower_ascii(q);
    std::string out;
    out.reserve(q.size());
    bool sp = false;
    for (char c : q) {
        if (std::isspace(static_cast<unsigned char>(c))) {
            if (!sp && !out.empty()) out.push_back(' ');
            sp = true;
        } else {
            out.push_back(c);
            sp = false;
        }
    }
    while (!out.empty() && out.back() == ' ') out.pop_back();
    return out;
}

SelectorResult bad(const std::string& msg) {
    SelectorResult r;
    r.status.state = ResultState::Inconsistent;
    r.status.message = msg;
    r.summary = msg;
    return r;
}

SelectorResult ok(const Document& doc, std::vector<TopoRef> refs, const std::string& summary) {
    SelectorResult r;
    r.status.state = ResultState::Okay;
    auto all = list_topo_refs(doc);
    std::vector<TopoRef> ordered;
    for (const auto& t : all) {
        for (const auto& h : refs) {
            if (h.id == t.id) {
                ordered.push_back(h);
                break;
            }
        }
    }
    r.refs = std::move(ordered);
    r.summary = summary;
    return r;
}

bool is_top_face(const Document& doc, const TopoRef& r) {
    if (r.kind != EntityKind::Face) return false;
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return false;
    BRepAdaptor_Surface surf(TopoDS::Face(s));
    if (surf.GetType() != GeomAbs_Plane) return false;
    gp_Dir n = surf.Plane().Axis().Direction();
    if (TopoDS::Face(s).Orientation() == TopAbs_REVERSED) n.Reverse();
    return n.Z() > 0.9;
}

bool is_bottom_face(const Document& doc, const TopoRef& r) {
    if (r.kind != EntityKind::Face) return false;
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return false;
    BRepAdaptor_Surface surf(TopoDS::Face(s));
    if (surf.GetType() != GeomAbs_Plane) return false;
    gp_Dir n = surf.Plane().Axis().Direction();
    if (TopoDS::Face(s).Orientation() == TopAbs_REVERSED) n.Reverse();
    return n.Z() < -0.9;
}

bool is_vertical_edge(const Document& doc, const TopoRef& r) {
    if (r.kind != EntityKind::Edge) return false;
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) return false;
    BRepAdaptor_Curve c(TopoDS::Edge(s));
    if (c.GetType() != GeomAbs_Line) return false;
    return std::abs(c.Line().Direction().Z()) > 0.9;
}

bool is_horizontal_edge(const Document& doc, const TopoRef& r) {
    if (r.kind != EntityKind::Edge) return false;
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) return false;
    BRepAdaptor_Curve c(TopoDS::Edge(s));
    if (c.GetType() != GeomAbs_Line) return false;
    return std::abs(c.Line().Direction().Z()) < 0.1;
}

std::optional<gp_Dir> planar_face_dir(const Document& doc, const TopoRef& r) {
    if (r.kind != EntityKind::Face) return std::nullopt;
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return std::nullopt;
    BRepAdaptor_Surface surf(TopoDS::Face(s));
    if (surf.GetType() != GeomAbs_Plane) return std::nullopt;
    gp_Dir n = surf.Plane().Axis().Direction();
    if (TopoDS::Face(s).Orientation() == TopAbs_REVERSED) n.Reverse();
    return n;
}

bool is_axis_face(const Document& doc, const TopoRef& r, int axis, double sign) {
    auto n = planar_face_dir(doc, r);
    if (!n) return false;
    const double c = axis == 0 ? n->X() : axis == 1 ? n->Y() : n->Z();
    return sign > 0 ? c > 0.9 : c < -0.9;
}

bool is_planar_face(const Document& doc, const TopoRef& r) {
    return planar_face_dir(doc, r).has_value();
}

bool is_cylindrical_face(const Document& doc, const TopoRef& r) {
    if (r.kind != EntityKind::Face) return false;
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return false;
    BRepAdaptor_Surface surf(TopoDS::Face(s));
    return surf.GetType() == GeomAbs_Cylinder;
}

bool is_vertical_face(const Document& doc, const TopoRef& r) {
    auto n = planar_face_dir(doc, r);
    if (!n) return false;
    return std::abs(n->Z()) < 0.1;
}

bool is_horizontal_face(const Document& doc, const TopoRef& r) {
    auto n = planar_face_dir(doc, r);
    if (!n) return false;
    return std::abs(n->Z()) > 0.9;
}

double face_area_of(const Document& doc, const TopoRef& r) {
    TopoDS_Shape s = doc.resolve(r.id);
    if (s.IsNull() || s.ShapeType() != TopAbs_FACE) return 0.0;
    GProp_GProps gp;
    BRepGProp::SurfaceProperties(TopoDS::Face(s), gp);
    return gp.Mass();
}

std::optional<double> parse_length_token(const std::string& tok) {
    auto r = parse_exact(tok, {}, ExactKind::Length);
    if (r.ok) return r.value;
    return std::nullopt;
}

std::vector<TopoRef> filter_kind(const Document& doc, EntityKind k,
                                 bool (*pred)(const Document&, const TopoRef&)) {
    std::vector<TopoRef> out;
    for (const auto& r : list_topo_refs(doc)) {
        if (r.kind == k && pred(doc, r)) out.push_back(r);
    }
    return out;
}

}  // namespace

SelectorResult eval_selector(const Document& doc, const std::string& query) {
    const std::string q = fold_query(query);
    if (q.empty()) return bad("selector query is empty");

    auto axis_faces = [&](int axis, double sign, const std::string& summary) {
        std::vector<TopoRef> refs;
        for (const auto& r : list_topo_refs(doc)) {
            if (is_axis_face(doc, r, axis, sign)) refs.push_back(r);
        }
        return ok(doc, std::move(refs), summary);
    };

    if (q == "top faces" || q == "top face") {
        auto refs = filter_kind(doc, EntityKind::Face, is_top_face);
        return ok(doc, std::move(refs), "top faces");
    }
    if (q == "front faces" || q == "front face" || q == "+z faces" || q == "+z face")
        return axis_faces(2, 1.0, q);
    if (q == "back faces" || q == "back face" || q == "-z faces" || q == "-z face")
        return axis_faces(2, -1.0, q);
    if (q == "right faces" || q == "right face" || q == "+x faces" || q == "+x face")
        return axis_faces(0, 1.0, q);
    if (q == "left faces" || q == "left face" || q == "-x faces" || q == "-x face")
        return axis_faces(0, -1.0, q);
    if (q == "+y faces" || q == "+y face") return axis_faces(1, 1.0, q);
    if (q == "-y faces" || q == "-y face") return axis_faces(1, -1.0, q);
    if (q == "planar faces" || q == "planar face") {
        auto refs = filter_kind(doc, EntityKind::Face, is_planar_face);
        return ok(doc, std::move(refs), "planar faces");
    }
    if (q == "cylindrical faces" || q == "cylindrical face") {
        auto refs = filter_kind(doc, EntityKind::Face, is_cylindrical_face);
        return ok(doc, std::move(refs), "cylindrical faces");
    }
    if (q == "vertical faces" || q == "vertical face") {
        auto refs = filter_kind(doc, EntityKind::Face, is_vertical_face);
        return ok(doc, std::move(refs), "vertical faces");
    }
    if (q == "horizontal faces" || q == "horizontal face") {
        auto refs = filter_kind(doc, EntityKind::Face, is_horizontal_face);
        return ok(doc, std::move(refs), "horizontal faces");
    }
    if (q == "largest face" || q == "smallest face") {
        std::vector<TopoRef> faces;
        for (const auto& r : list_topo_refs(doc)) {
            if (r.kind == EntityKind::Face) faces.push_back(r);
        }
        if (faces.empty()) return bad("no faces");
        auto it = (q.find("largest") != std::string::npos)
                      ? std::max_element(faces.begin(), faces.end(),
                                         [&](const TopoRef& a, const TopoRef& b) {
                                             return face_area_of(doc, a) < face_area_of(doc, b);
                                         })
                      : std::min_element(faces.begin(), faces.end(),
                                         [&](const TopoRef& a, const TopoRef& b) {
                                             return face_area_of(doc, a) < face_area_of(doc, b);
                                         });
        return ok(doc, {*it}, q);
    }
    if (q == "top edges" || q == "top edge") {
        std::vector<TopoRef> refs;
        for (const auto& face : filter_kind(doc, EntityKind::Face, is_top_face)) {
            for (const auto& eid : edges_of_face(doc, face.id)) {
                auto tr = topo_ref_of(doc, eid);
                if (tr) refs.push_back(*tr);
            }
        }
        return ok(doc, std::move(refs), "top edges");
    }
    if (q == "bottom faces" || q == "bottom face") {
        auto refs = filter_kind(doc, EntityKind::Face, is_bottom_face);
        return ok(doc, std::move(refs), "bottom faces");
    }
    if (q == "vertical edges" || q == "vertical edge") {
        auto refs = filter_kind(doc, EntityKind::Edge, is_vertical_edge);
        return ok(doc, std::move(refs), "vertical edges");
    }
    if (q == "horizontal edges" || q == "horizontal edge") {
        auto refs = filter_kind(doc, EntityKind::Edge, is_horizontal_edge);
        return ok(doc, std::move(refs), "horizontal edges");
    }
    if (q == "parallel to top") {
        auto tops = filter_kind(doc, EntityKind::Face, is_top_face);
        if (tops.empty()) return bad("no top face to compare");
        auto r = select_rule(doc, {tops[0]}, SelectRule::ParallelFaces, {});
        if (!r.status.ok()) return bad(r.status.message);
        return ok(doc, std::move(r.refs), "faces parallel to top");
    }

    auto from_pos = q.find(" from ");
    if (from_pos != std::string::npos) {
        std::string head = q.substr(0, from_pos);
        std::string ref_text = query;
        // Use original tail after the last "from".
        auto raw = query;
        auto fl = fold_query(raw);
        auto fp = fl.find(" from ");
        // Re-extract from original by scanning compact ref / uuid in the tail.
        std::string tail = q.substr(from_pos + 6);
        auto seed = parse_topo_ref(doc, tail);
        if (!seed) {
            // Allow a leading kind word: "edge <uuid>"
            auto sp = tail.find(' ');
            if (sp != std::string::npos) seed = parse_topo_ref(doc, tail.substr(sp + 1));
        }
        if (!seed) return bad("selector seed ref is not a known face, edge, or vertex");
        SelectRule rule;
        if (head == "tangent" || head == "tangent connected")
            rule = SelectRule::TangentConnected;
        else if (head == "loop")
            rule = SelectRule::Loop;
        else if (head == "chain")
            rule = SelectRule::Chain;
        else
            return bad("unknown selector rule '" + head + "'");
        auto r = select_rule(doc, {*seed}, rule, {});
        if (!r.status.ok()) return bad(r.status.message);
        return ok(doc, std::move(r.refs), head + " from " + seed->str());
    }

    if (q.rfind("holes", 0) == 0) {
        SelectRuleParams p;
        if (q.size() > 5) {
            std::string rest = q.substr(5);
            while (!rest.empty() && (rest[0] == ' ' || rest[0] == 'd')) rest.erase(rest.begin());
            if (rest.empty()) return bad("holes selector needs a diameter (mm/in)");
            auto dim = parse_length_token(rest);
            if (!dim) return bad("holes selector needs a diameter (mm/in)");
            p.diameter = *dim;
        }
        // Collect any face seed so hole_faces can run on the first body.
        std::vector<TopoRef> seeds;
        for (const auto& r : list_topo_refs(doc)) {
            if (r.kind == EntityKind::Face) {
                seeds.push_back(r);
                break;
            }
        }
        if (seeds.empty()) return bad("no faces to query for holes");
        auto r = select_rule(doc, seeds, SelectRule::HoleFaces, p);
        if (!r.status.ok()) return bad(r.status.message);
        std::ostringstream ss;
        ss << "hole faces";
        if (p.diameter > 0) ss << " Ø" << p.diameter << " mm";
        return ok(doc, std::move(r.refs), ss.str());
    }

    if (q.rfind("fillets", 0) == 0) {
        SelectRuleParams p;
        std::string rest = q.size() > 7 ? q.substr(7) : "";
        while (!rest.empty() && (rest[0] == ' ' || rest[0] == 'r')) rest.erase(rest.begin());
        if (rest.empty()) return bad("fillets selector needs a radius (R / mm / in)");
        auto rad = parse_length_token(rest);
        if (!rad) return bad("fillets selector needs a radius (R / mm / in)");
        p.radius = *rad;
        std::vector<TopoRef> seeds;
        for (const auto& r : list_topo_refs(doc)) {
            if (r.kind == EntityKind::Face) {
                seeds.push_back(r);
                break;
            }
        }
        if (seeds.empty()) return bad("no faces to query for fillets");
        auto r = select_rule(doc, seeds, SelectRule::SameSizeFillet, p);
        if (!r.status.ok()) return bad(r.status.message);
        std::ostringstream ss;
        ss << "fillet faces R" << p.radius << " mm";
        return ok(doc, std::move(r.refs), ss.str());
    }

    return bad("unknown selector syntax: \"" + query + "\"");
}

}  // namespace sx
