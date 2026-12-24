#include "sx/select_rule.hpp"

#include "sx/document.hpp"
#include "sx/naming.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepGProp.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_Shape.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopExp.hxx>
#include <TopoDS.hxx>
#include <gp_Ax1.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include "sx/occt_types.hpp"

#include <algorithm>
#include <cmath>
#include <unordered_map>
#include <unordered_set>

namespace sx {
namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kTanDot = 0.998;  // ~3.6 deg

const char* kRuleNames[] = {
    "tangent_connected", "loop",           "chain",
    "equal_radius",      "equal_length",   "parallel_faces",
    "same_size_fillet",  "hole_faces",     "bounded_faces",
    "connected_to_end_face",
};

int occt_index(const sx::occt::ShapeIndexedMap& map, const TopoDS_Shape& s) {
    return map.Contains(s) ? map.FindIndex(s) : 0;
}

struct BodyTopo {
    EntityId body;
    const Body* b = nullptr;
    sx::occt::ShapeIndexedMap faces, edges, verts;
    sx::occt::ShapeIndexedDataMapOfList edge_faces, vert_edges, face_edges, edge_verts;
    std::vector<EntityId> face_ids, edge_ids, vert_ids;

    explicit BodyTopo(const Document& doc, const EntityId& bid) : body(bid), b(doc.body(bid)) {
        if (!b) return;
        TopExp::MapShapes(b->shape, TopAbs_FACE, faces);
        TopExp::MapShapes(b->shape, TopAbs_EDGE, edges);
        TopExp::MapShapes(b->shape, TopAbs_VERTEX, verts);
        // Ancestors go up: vertex→edge→face. Invert for face→edge / edge→vertex.
        TopExp::MapShapesAndAncestors(b->shape, TopAbs_EDGE, TopAbs_FACE, edge_faces);
        TopExp::MapShapesAndAncestors(b->shape, TopAbs_VERTEX, TopAbs_EDGE, vert_edges);
        for (int i = 1; i <= edge_faces.Extent(); ++i) {
            const TopoDS_Shape& e = edge_faces.FindKey(i);
            const sx::occt::ShapeList& fs = edge_faces.FindFromIndex(i);
            for (const TopoDS_Shape& f : fs) {
                if (!face_edges.Contains(f)) face_edges.Add(f, sx::occt::ShapeList());
                face_edges.ChangeFromKey(f).Append(e);
            }
        }
        for (int i = 1; i <= vert_edges.Extent(); ++i) {
            const TopoDS_Shape& v = vert_edges.FindKey(i);
            const sx::occt::ShapeList& es = vert_edges.FindFromIndex(i);
            for (const TopoDS_Shape& e : es) {
                if (!edge_verts.Contains(e)) edge_verts.Add(e, sx::occt::ShapeList());
                edge_verts.ChangeFromKey(e).Append(v);
            }
        }
        auto fit = b->subshape_ids.find(EntityKind::Face);
        auto eit = b->subshape_ids.find(EntityKind::Edge);
        auto vit = b->subshape_ids.find(EntityKind::Vertex);
        if (fit != b->subshape_ids.end()) face_ids = fit->second;
        if (eit != b->subshape_ids.end()) edge_ids = eit->second;
        if (vit != b->subshape_ids.end()) vert_ids = vit->second;
    }

    EntityId id_of(EntityKind k, const TopoDS_Shape& s) const {
        int i = 0;
        const std::vector<EntityId>* ids = nullptr;
        if (k == EntityKind::Face) {
            i = occt_index(faces, s);
            ids = &face_ids;
        } else if (k == EntityKind::Edge) {
            i = occt_index(edges, s);
            ids = &edge_ids;
        } else {
            i = occt_index(verts, s);
            ids = &vert_ids;
        }
        if (i < 1 || !ids || static_cast<size_t>(i) > ids->size()) return {};
        return (*ids)[static_cast<size_t>(i - 1)];
    }

    TopoDS_Shape shape_of(const EntityId& id, EntityKind k) const {
        const std::vector<EntityId>* ids = &face_ids;
        const sx::occt::ShapeIndexedMap* map = &faces;
        if (k == EntityKind::Edge) {
            ids = &edge_ids;
            map = &edges;
        } else if (k == EntityKind::Vertex) {
            ids = &vert_ids;
            map = &verts;
        }
        for (size_t i = 0; i < ids->size(); ++i) {
            if ((*ids)[i] == id) return map->FindKey(static_cast<int>(i + 1));
        }
        return {};
    }
};

std::vector<TopoRef> sort_unique(const Document& doc, std::vector<TopoRef> refs) {
    std::sort(refs.begin(), refs.end());
    refs.erase(std::unique(refs.begin(), refs.end()), refs.end());
    struct Row {
        std::string key;
        TopoRef ref;
    };
    std::vector<Row> rows;
    rows.reserve(refs.size());
    for (const auto& r : refs) {
        const Body* b = doc.body(r.body);
        std::string key = r.id.str();
        if (b) {
            auto loc = doc.find_subshape(r.id);
            if (loc) {
                auto sigs = naming::signatures(b->shape, r.kind);
                size_t idx = static_cast<size_t>(loc->index - 1);
                if (idx < sigs.size()) key = naming::quantized_key(sigs[idx], r.kind) + "|" + r.id.str();
            }
        }
        rows.push_back({key, r});
    }
    std::stable_sort(rows.begin(), rows.end(),
                     [](const Row& a, const Row& b) { return a.key < b.key; });
    std::vector<TopoRef> out;
    out.reserve(rows.size());
    for (auto& row : rows) out.push_back(row.ref);
    return out;
}

TopoRef make_ref(const BodyTopo& t, EntityKind k, const TopoDS_Shape& s) {
    return TopoRef{t.id_of(k, s), k, t.body};
}

double edge_length(const TopoDS_Edge& e) {
    GProp_GProps props;
    BRepGProp::LinearProperties(e, props);
    return props.Mass();
}

double face_area(const TopoDS_Face& f) {
    GProp_GProps props;
    BRepGProp::SurfaceProperties(f, props);
    return props.Mass();
}

bool nearly(double a, double b, double tol) {
    return std::abs(a - b) <= tol || std::abs(a - b) <= tol * std::max({1.0, std::abs(a), std::abs(b)});
}

gp_Dir curve_tangent_at_vertex(const TopoDS_Edge& e, const TopoDS_Vertex& v) {
    BRepAdaptor_Curve c(e);
    gp_Pnt want = BRep_Tool::Pnt(v);
    double u0 = c.FirstParameter();
    double u1 = c.LastParameter();
    gp_Pnt p0 = c.Value(u0);
    gp_Pnt p1 = c.Value(u1);
    double u = (p0.Distance(want) <= p1.Distance(want)) ? u0 : u1;
    gp_Pnt p;
    gp_Vec d;
    c.D1(u, p, d);
    if (d.Magnitude() < 1e-12) return gp_Dir(1, 0, 0);
    if (u == u1) d.Reverse();
    return gp_Dir(d);
}

bool edges_g1(const TopoDS_Edge& a, const TopoDS_Edge& b, const TopoDS_Vertex& v) {
    gp_Dir da = curve_tangent_at_vertex(a, v);
    gp_Dir db = curve_tangent_at_vertex(b, v);
    return std::abs(da.Dot(db)) >= kTanDot;
}

bool faces_g1(const TopoDS_Face& a, const TopoDS_Face& b, const TopoDS_Edge& e) {
    GeomAbs_Shape c = BRep_Tool::Continuity(e, a, b);
    if (c >= GeomAbs_G1) return true;
    BRepAdaptor_Surface sa(a), sb(b);
    if (sa.GetType() == GeomAbs_Plane && sb.GetType() == GeomAbs_Plane) {
        gp_Dir na = sa.Plane().Axis().Direction();
        gp_Dir nb = sb.Plane().Axis().Direction();
        return std::abs(na.Dot(nb)) >= kTanDot;
    }
    return false;
}

std::optional<double> circular_radius(const TopoDS_Shape& s, EntityKind k) {
    if (k == EntityKind::Edge && s.ShapeType() == TopAbs_EDGE) {
        BRepAdaptor_Curve c(TopoDS::Edge(s));
        if (c.GetType() == GeomAbs_Circle) return c.Circle().Radius();
        return std::nullopt;
    }
    if (k == EntityKind::Face && s.ShapeType() == TopAbs_FACE) {
        BRepAdaptor_Surface surf(TopoDS::Face(s));
        if (surf.GetType() == GeomAbs_Cylinder) return surf.Cylinder().Radius();
        if (surf.GetType() == GeomAbs_Torus) return surf.Torus().MinorRadius();
        if (surf.GetType() == GeomAbs_Sphere) return surf.Sphere().Radius();
        if (surf.GetType() == GeomAbs_Cone) {
            // Use radius at mid-parameter.
            double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
            return surf.Cone().RefRadius() + v * std::sin(surf.Cone().SemiAngle());
        }
        return std::nullopt;
    }
    return std::nullopt;
}

bool is_full_revolution(const TopoDS_Face& f) {
    BRepAdaptor_Surface surf(f);
    double span = std::abs(surf.LastUParameter() - surf.FirstUParameter());
    return span > 1.9 * kPi;
}

bool is_planar(const TopoDS_Face& f, gp_Dir* n = nullptr) {
    BRepAdaptor_Surface surf(f);
    if (surf.GetType() != GeomAbs_Plane) return false;
    if (n) *n = surf.Plane().Axis().Direction();
    return true;
}

bool is_line_edge(const TopoDS_Edge& e, gp_Dir* d = nullptr) {
    BRepAdaptor_Curve c(e);
    if (c.GetType() != GeomAbs_Line) return false;
    if (d) *d = c.Line().Direction();
    return true;
}

bool is_hole_face(const TopoDS_Face& f) {
    BRepAdaptor_Surface surf(f);
    auto t = surf.GetType();
    if (t != GeomAbs_Cylinder && t != GeomAbs_Cone) return false;
    gp_Ax1 axis = (t == GeomAbs_Cylinder) ? surf.Cylinder().Axis() : surf.Cone().Axis();
    GProp_GProps props;
    BRepGProp::SurfaceProperties(f, props);
    gp_Pnt c = props.CentreOfMass();
    gp_Vec to_axis = gp_Vec(c.XYZ() - axis.Location().XYZ());
    gp_Vec ax(axis.Direction().XYZ());
    gp_Vec radial = to_axis - ax * to_axis.Dot(ax);
    if (radial.Magnitude() < 1e-9) return is_full_revolution(f);
    // Solid faces have outward normals; a hole wall's outward normal points
    // toward the hole axis.
    gp_Pnt p;
    gp_Vec du, dv;
    double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
    double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
    surf.D1(u, v, p, du, dv);
    gp_Vec n = du.Crossed(dv);
    if (f.Orientation() == TopAbs_REVERSED) n.Reverse();
    if (n.Magnitude() < 1e-12) return is_full_revolution(f);
    return n.Dot(radial) < 0.0 || is_full_revolution(f);
}

bool is_fillet_face(const TopoDS_Face& f) {
    BRepAdaptor_Surface surf(f);
    auto t = surf.GetType();
    if (t != GeomAbs_Cylinder && t != GeomAbs_Torus) return false;
    return !is_full_revolution(f);
}

std::vector<TopoDS_Edge> neighbor_edges(const BodyTopo& t, const TopoDS_Edge& e) {
    std::vector<TopoDS_Edge> out;
    if (!t.edge_verts.Contains(e)) return out;
    std::unordered_set<int> seen;
    seen.insert(occt_index(t.edges, e));
    const sx::occt::ShapeList& vs = t.edge_verts.FindFromKey(e);
    for (const TopoDS_Shape& v : vs) {
        if (!t.vert_edges.Contains(v)) continue;
        const sx::occt::ShapeList& es = t.vert_edges.FindFromKey(v);
        for (const TopoDS_Shape& n : es) {
            int i = occt_index(t.edges, n);
            if (i < 1 || seen.count(i)) continue;
            seen.insert(i);
            out.push_back(TopoDS::Edge(n));
        }
    }
    return out;
}

std::vector<TopoDS_Face> neighbor_faces(const BodyTopo& t, const TopoDS_Face& f) {
    std::vector<TopoDS_Face> out;
    if (!t.face_edges.Contains(f)) return out;
    std::unordered_set<int> seen;
    seen.insert(occt_index(t.faces, f));
    const sx::occt::ShapeList& es = t.face_edges.FindFromKey(f);
    for (const TopoDS_Shape& e : es) {
        if (!t.edge_faces.Contains(e)) continue;
        const sx::occt::ShapeList& fs = t.edge_faces.FindFromKey(e);
        for (const TopoDS_Shape& n : fs) {
            int i = occt_index(t.faces, n);
            if (i < 1 || seen.count(i)) continue;
            seen.insert(i);
            out.push_back(TopoDS::Face(n));
        }
    }
    return out;
}

TopoDS_Vertex shared_vertex(const BodyTopo& t, const TopoDS_Edge& a, const TopoDS_Edge& b) {
    if (!t.edge_verts.Contains(a) || !t.edge_verts.Contains(b)) return {};
    const sx::occt::ShapeList& va = t.edge_verts.FindFromKey(a);
    for (const TopoDS_Shape& v : va) {
        const sx::occt::ShapeList& vb = t.edge_verts.FindFromKey(b);
        for (const TopoDS_Shape& w : vb) {
            if (v.IsSame(w)) return TopoDS::Vertex(v);
        }
    }
    return {};
}

TopoDS_Edge shared_edge(const BodyTopo& t, const TopoDS_Face& a, const TopoDS_Face& b) {
    if (!t.face_edges.Contains(a) || !t.face_edges.Contains(b)) return {};
    const sx::occt::ShapeList& ea = t.face_edges.FindFromKey(a);
    for (const TopoDS_Shape& e : ea) {
        const sx::occt::ShapeList& eb = t.face_edges.FindFromKey(b);
        for (const TopoDS_Shape& f : eb) {
            if (e.IsSame(f)) return TopoDS::Edge(e);
        }
    }
    return {};
}

std::vector<TopoRef> flood_edges(const Document& doc, const BodyTopo& t,
                                 const std::vector<TopoDS_Edge>& seeds, bool g1_only,
                                 bool fillet_chain) {
    std::vector<int> stack;
    std::unordered_set<int> seen;
    for (const auto& e : seeds) {
        int i = occt_index(t.edges, e);
        if (i < 1 || seen.count(i)) continue;
        seen.insert(i);
        stack.push_back(i);
    }
    std::optional<double> r0;
    if (fillet_chain && !seeds.empty()) r0 = circular_radius(seeds[0], EntityKind::Edge);
    while (!stack.empty()) {
        int i = stack.back();
        stack.pop_back();
        TopoDS_Edge cur = TopoDS::Edge(t.edges(i));
        for (const auto& n : neighbor_edges(t, cur)) {
            int ni = occt_index(t.edges, n);
            if (ni < 1 || seen.count(ni)) continue;
            TopoDS_Vertex v = shared_vertex(t, cur, n);
            if (v.IsNull()) continue;
            if (g1_only && !edges_g1(cur, n, v)) continue;
            if (fillet_chain && r0) {
                auto rn = circular_radius(n, EntityKind::Edge);
                if (!rn || !nearly(*rn, *r0, 1e-4)) continue;
            }
            seen.insert(ni);
            stack.push_back(ni);
        }
    }
    std::vector<TopoRef> out;
    for (int i : seen) out.push_back(make_ref(t, EntityKind::Edge, t.edges(i)));
    return sort_unique(doc, std::move(out));
}

std::vector<TopoRef> flood_faces_g1(const Document& doc, const BodyTopo& t,
                                    const std::vector<TopoDS_Face>& seeds) {
    std::vector<int> stack;
    std::unordered_set<int> seen;
    for (const auto& f : seeds) {
        int i = occt_index(t.faces, f);
        if (i < 1 || seen.count(i)) continue;
        seen.insert(i);
        stack.push_back(i);
    }
    while (!stack.empty()) {
        int i = stack.back();
        stack.pop_back();
        TopoDS_Face cur = TopoDS::Face(t.faces(i));
        for (const auto& n : neighbor_faces(t, cur)) {
            int ni = occt_index(t.faces, n);
            if (ni < 1 || seen.count(ni)) continue;
            TopoDS_Edge e = shared_edge(t, cur, n);
            if (e.IsNull() || !faces_g1(cur, n, e)) continue;
            seen.insert(ni);
            stack.push_back(ni);
        }
    }
    std::vector<TopoRef> out;
    for (int i : seen) out.push_back(make_ref(t, EntityKind::Face, t.faces(i)));
    return sort_unique(doc, std::move(out));
}

std::vector<TopoRef> loop_from_edge(const Document& doc, const BodyTopo& t, const TopoDS_Edge& seed) {
    // Prefer the smallest face-bounding wire that contains the seed.
    if (t.edge_faces.Contains(seed)) {
        const sx::occt::ShapeList& fs = t.edge_faces.FindFromKey(seed);
        int best_n = 1 << 30;
        std::vector<TopoRef> best;
        for (const TopoDS_Shape& fsx : fs) {
            TopoDS_Face f = TopoDS::Face(fsx);
            if (!t.face_edges.Contains(f)) continue;
            const sx::occt::ShapeList& es = t.face_edges.FindFromKey(f);
            std::vector<TopoRef> loop;
            int n = 0;
            for (const TopoDS_Shape& e : es) {
                ++n;
                loop.push_back(make_ref(t, EntityKind::Edge, e));
            }
            if (n > 0 && n < best_n) {
                best_n = n;
                best = std::move(loop);
            }
        }
        if (!best.empty()) return sort_unique(doc, std::move(best));
    }
    return flood_edges(doc, t, {seed}, false, false);
}

SelectRuleResult ok_refs(const Document& doc, std::vector<TopoRef> refs) {
    SelectRuleResult r;
    r.status.state = ResultState::Okay;
    r.refs = sort_unique(doc, std::move(refs));
    return r;
}

SelectRuleResult fail(const char* msg) {
    SelectRuleResult r;
    r.status.state = ResultState::Inconsistent;
    r.status.message = msg;
    return r;
}

const BodyTopo* topo_for(std::unordered_map<std::string, BodyTopo>& cache, const Document& doc,
                         const EntityId& body) {
    std::string k = body.str();
    auto it = cache.find(k);
    if (it == cache.end()) it = cache.emplace(k, BodyTopo(doc, body)).first;
    return it->second.b ? &it->second : nullptr;
}

}  // namespace

const char* to_string(SelectRule r) {
    auto i = static_cast<size_t>(r);
    if (i >= sizeof(kRuleNames) / sizeof(kRuleNames[0])) return "";
    return kRuleNames[i];
}

std::optional<SelectRule> select_rule_from_string(const std::string& s) {
    for (size_t i = 0; i < sizeof(kRuleNames) / sizeof(kRuleNames[0]); ++i) {
        if (s == kRuleNames[i]) return static_cast<SelectRule>(i);
    }
    return std::nullopt;
}

std::vector<SelectRule> valid_select_rules(const Document& doc, const std::vector<TopoRef>& seeds) {
    std::vector<SelectRule> out;
    if (seeds.empty()) return out;
    bool any_edge = false, any_face = false, any_vert = false;
    bool circ = false, planar = false, line = false, fillet = false, hole = false;
    std::unordered_map<std::string, BodyTopo> cache;
    for (const auto& s : seeds) {
        any_edge |= s.kind == EntityKind::Edge;
        any_face |= s.kind == EntityKind::Face;
        any_vert |= s.kind == EntityKind::Vertex;
        const BodyTopo* t = topo_for(cache, doc, s.body);
        if (!t) continue;
        TopoDS_Shape sh = t->shape_of(s.id, s.kind);
        if (sh.IsNull()) continue;
        if (circular_radius(sh, s.kind)) circ = true;
        if (s.kind == EntityKind::Face) {
            TopoDS_Face f = TopoDS::Face(sh);
            gp_Dir n;
            if (is_planar(f, &n)) planar = true;
            if (is_fillet_face(f)) fillet = true;
            if (is_hole_face(f)) hole = true;
        }
        if (s.kind == EntityKind::Edge && is_line_edge(TopoDS::Edge(sh))) line = true;
    }
    if (any_edge || any_face) out.push_back(SelectRule::TangentConnected);
    if (any_edge || any_face || any_vert) out.push_back(SelectRule::Loop);
    if (any_edge) out.push_back(SelectRule::Chain);
    if (circ) out.push_back(SelectRule::EqualRadius);
    if (any_edge) out.push_back(SelectRule::EqualLength);
    if (planar) out.push_back(SelectRule::ParallelFaces);
    if (fillet || circ) out.push_back(SelectRule::SameSizeFillet);
    if (any_face || hole || circ) out.push_back(SelectRule::HoleFaces);
    if (any_face) out.push_back(SelectRule::BoundedFaces);
    if (any_face) out.push_back(SelectRule::ConnectedToEndFace);
    (void)line;
    return out;
}

SelectRuleResult select_rule(const Document& doc, const std::vector<TopoRef>& seeds, SelectRule rule,
                             const SelectRuleParams& params) {
    if (seeds.empty()) return fail("select_rule needs a seed");
    std::unordered_map<std::string, BodyTopo> cache;
    const BodyTopo* t0 = topo_for(cache, doc, seeds[0].body);
    if (!t0) return fail("seed body missing");

    auto seed_shapes = [&](EntityKind k) {
        std::vector<TopoDS_Shape> out;
        for (const auto& s : seeds) {
            if (s.kind != k) continue;
            const BodyTopo* t = topo_for(cache, doc, s.body);
            if (!t) continue;
            auto sh = t->shape_of(s.id, s.kind);
            if (!sh.IsNull()) out.push_back(sh);
        }
        return out;
    };

    switch (rule) {
        case SelectRule::TangentConnected: {
            auto e = seed_shapes(EntityKind::Edge);
            if (!e.empty()) {
                std::vector<TopoDS_Edge> es;
                for (const auto& s : e) es.push_back(TopoDS::Edge(s));
                return ok_refs(doc, flood_edges(doc, *t0, es, true, false));
            }
            auto f = seed_shapes(EntityKind::Face);
            if (!f.empty()) {
                std::vector<TopoDS_Face> fs;
                for (const auto& s : f) fs.push_back(TopoDS::Face(s));
                return ok_refs(doc, flood_faces_g1(doc, *t0, fs));
            }
            return fail("tangent_connected needs an edge or face seed");
        }
        case SelectRule::Loop: {
            auto e = seed_shapes(EntityKind::Edge);
            if (!e.empty()) return ok_refs(doc, loop_from_edge(doc, *t0, TopoDS::Edge(e[0])));
            auto f = seed_shapes(EntityKind::Face);
            if (!f.empty() && t0->face_edges.Contains(f[0])) {
                std::vector<TopoRef> loop;
                const sx::occt::ShapeList& es = t0->face_edges.FindFromKey(f[0]);
                for (const TopoDS_Shape& ed : es)
                    loop.push_back(make_ref(*t0, EntityKind::Edge, ed));
                return ok_refs(doc, std::move(loop));
            }
            auto v = seed_shapes(EntityKind::Vertex);
            if (!v.empty() && t0->vert_edges.Contains(v[0])) {
                std::vector<TopoDS_Edge> es;
                const sx::occt::ShapeList& eds = t0->vert_edges.FindFromKey(v[0]);
                for (const TopoDS_Shape& ed : eds) es.push_back(TopoDS::Edge(ed));
                return ok_refs(doc, flood_edges(doc, *t0, es, false, false));
            }
            return fail("loop needs an edge, face, or vertex seed");
        }
        case SelectRule::Chain: {
            auto e = seed_shapes(EntityKind::Edge);
            if (e.empty()) return fail("chain needs an edge seed");
            std::vector<TopoDS_Edge> es;
            for (const auto& s : e) es.push_back(TopoDS::Edge(s));
            auto r = circular_radius(es[0], EntityKind::Edge);
            bool fillet = r.has_value();
            return ok_refs(doc, flood_edges(doc, *t0, es, false, fillet));
        }
        case SelectRule::EqualRadius: {
            std::optional<double> want;
            if (params.radius > 0) want = params.radius;
            if (params.diameter > 0) want = 0.5 * params.diameter;
            EntityKind out_kind = EntityKind::Edge;
            for (const auto& s : seeds) {
                const BodyTopo* t = topo_for(cache, doc, s.body);
                if (!t) continue;
                auto sh = t->shape_of(s.id, s.kind);
                auto r = circular_radius(sh, s.kind);
                if (r && !want) want = r;
                if (s.kind == EntityKind::Face) out_kind = EntityKind::Face;
            }
            if (!want) return fail("equal_radius needs a circular/cylindrical seed");
            std::vector<TopoRef> hits;
            const auto& ids = (out_kind == EntityKind::Face) ? t0->face_ids : t0->edge_ids;
            const auto& map = (out_kind == EntityKind::Face) ? t0->faces : t0->edges;
            for (int i = 1; i <= map.Extent(); ++i) {
                auto r = circular_radius(map(i), out_kind);
                if (r && nearly(*r, *want, params.tolerance))
                    hits.push_back(make_ref(*t0, out_kind, map(i)));
            }
            (void)ids;
            return ok_refs(doc, std::move(hits));
        }
        case SelectRule::EqualLength: {
            auto e = seed_shapes(EntityKind::Edge);
            if (e.empty()) return fail("equal_length needs an edge seed");
            double len = edge_length(TopoDS::Edge(e[0]));
            std::vector<TopoRef> hits;
            for (int i = 1; i <= t0->edges.Extent(); ++i) {
                TopoDS_Edge ed = TopoDS::Edge(t0->edges(i));
                if (nearly(edge_length(ed), len, params.tolerance))
                    hits.push_back(make_ref(*t0, EntityKind::Edge, ed));
            }
            return ok_refs(doc, std::move(hits));
        }
        case SelectRule::ParallelFaces: {
            auto f = seed_shapes(EntityKind::Face);
            if (f.empty()) return fail("parallel_faces needs a planar face seed");
            gp_Dir n0;
            if (!is_planar(TopoDS::Face(f[0]), &n0)) return fail("seed face is not planar");
            gp_Pnt c0;
            {
                GProp_GProps props;
                BRepGProp::SurfaceProperties(TopoDS::Face(f[0]), props);
                c0 = props.CentreOfMass();
            }
            std::vector<TopoRef> hits;
            for (int i = 1; i <= t0->faces.Extent(); ++i) {
                TopoDS_Face fa = TopoDS::Face(t0->faces(i));
                gp_Dir n;
                if (!is_planar(fa, &n)) continue;
                double dot = n.Dot(n0);
                if (std::abs(dot) < kTanDot) continue;
                if (params.same_normal && dot < 0) continue;
                if (params.coplanar) {
                    GProp_GProps props;
                    BRepGProp::SurfaceProperties(fa, props);
                    gp_Pnt c = props.CentreOfMass();
                    if (std::abs(gp_Vec(c, c0).Dot(n0)) > params.tolerance) continue;
                }
                hits.push_back(make_ref(*t0, EntityKind::Face, fa));
            }
            return ok_refs(doc, std::move(hits));
        }
        case SelectRule::SameSizeFillet: {
            std::optional<double> want;
            if (params.radius > 0) want = params.radius;
            for (const auto& s : seeds) {
                const BodyTopo* t = topo_for(cache, doc, s.body);
                if (!t) continue;
                auto sh = t->shape_of(s.id, s.kind);
                auto r = circular_radius(sh, s.kind);
                if (r && !want) want = r;
            }
            if (!want) return fail("same_size_fillet needs a fillet radius");
            std::vector<TopoRef> hits;
            for (int i = 1; i <= t0->faces.Extent(); ++i) {
                TopoDS_Face fa = TopoDS::Face(t0->faces(i));
                if (!is_fillet_face(fa)) continue;
                auto r = circular_radius(fa, EntityKind::Face);
                if (r && nearly(*r, *want, params.tolerance))
                    hits.push_back(make_ref(*t0, EntityKind::Face, fa));
            }
            if (hits.empty()) {
                for (int i = 1; i <= t0->edges.Extent(); ++i) {
                    auto r = circular_radius(t0->edges(i), EntityKind::Edge);
                    if (r && nearly(*r, *want, params.tolerance))
                        hits.push_back(make_ref(*t0, EntityKind::Edge, t0->edges(i)));
                }
            }
            return ok_refs(doc, std::move(hits));
        }
        case SelectRule::HoleFaces: {
            std::optional<double> want;
            if (params.diameter > 0) want = 0.5 * params.diameter;
            if (params.radius > 0) want = params.radius;
            for (const auto& s : seeds) {
                const BodyTopo* t = topo_for(cache, doc, s.body);
                if (!t) continue;
                auto sh = t->shape_of(s.id, s.kind);
                auto r = circular_radius(sh, s.kind);
                if (r && want == std::nullopt && s.kind == EntityKind::Face &&
                    is_hole_face(TopoDS::Face(sh)))
                    want = r;
            }
            std::vector<TopoRef> hits;
            for (int i = 1; i <= t0->faces.Extent(); ++i) {
                TopoDS_Face fa = TopoDS::Face(t0->faces(i));
                if (!is_hole_face(fa)) continue;
                auto r = circular_radius(fa, EntityKind::Face);
                if (want && r && !nearly(*r, *want, params.tolerance)) continue;
                hits.push_back(make_ref(*t0, EntityKind::Face, fa));
            }
            return ok_refs(doc, std::move(hits));
        }
        case SelectRule::BoundedFaces: {
            auto faces = seed_shapes(EntityKind::Face);
            auto edges = seed_shapes(EntityKind::Edge);
            if (faces.empty()) return fail("bounded_faces needs a face seed");
            std::unordered_set<int> stop_f, stop_e;
            for (size_t i = 1; i < faces.size(); ++i)
                stop_f.insert(occt_index(t0->faces, faces[i]));
            for (const auto& e : edges) stop_e.insert(occt_index(t0->edges, e));
            int start = occt_index(t0->faces, faces[0]);
            std::vector<int> stack{start};
            std::unordered_set<int> seen{start};
            while (!stack.empty()) {
                int i = stack.back();
                stack.pop_back();
                TopoDS_Face cur = TopoDS::Face(t0->faces(i));
                if (!t0->face_edges.Contains(cur)) continue;
                const sx::occt::ShapeList& es = t0->face_edges.FindFromKey(cur);
                for (const TopoDS_Shape& e : es) {
                    int ei = occt_index(t0->edges, e);
                    if (ei >= 1 && stop_e.count(ei)) continue;
                    if (!t0->edge_faces.Contains(e)) continue;
                    const sx::occt::ShapeList& fs = t0->edge_faces.FindFromKey(e);
                    for (const TopoDS_Shape& n : fs) {
                        int ni = occt_index(t0->faces, n);
                        if (ni < 1 || seen.count(ni) || stop_f.count(ni)) continue;
                        seen.insert(ni);
                        stack.push_back(ni);
                    }
                }
            }
            std::vector<TopoRef> hits;
            for (int i : seen) hits.push_back(make_ref(*t0, EntityKind::Face, t0->faces(i)));
            return ok_refs(doc, std::move(hits));
        }
        case SelectRule::ConnectedToEndFace: {
            auto f = seed_shapes(EntityKind::Face);
            if (f.empty()) return fail("connected_to_end_face needs a face seed");
            std::vector<TopoRef> hits;
            hits.push_back(make_ref(*t0, EntityKind::Face, f[0]));
            if (t0->face_edges.Contains(f[0])) {
                const sx::occt::ShapeList& es = t0->face_edges.FindFromKey(f[0]);
                for (const TopoDS_Shape& e : es) {
                    hits.push_back(make_ref(*t0, EntityKind::Edge, e));
                    if (!t0->edge_faces.Contains(e)) continue;
                    const sx::occt::ShapeList& fs = t0->edge_faces.FindFromKey(e);
                    for (const TopoDS_Shape& n : fs) {
                        if (n.IsSame(f[0])) continue;
                        hits.push_back(make_ref(*t0, EntityKind::Face, n));
                    }
                }
            }
            return ok_refs(doc, std::move(hits));
        }
    }
    (void)face_area;
    return fail("unknown select rule");
}

}  // namespace sx
