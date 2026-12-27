#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/select_rule.hpp"
#include "sx/selector_grammar.hpp"
#include "sx/shape_utils.hpp"
#include "sx/topo_ref.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRep_Tool.hxx>
#include <TopoDS.hxx>
#include <gp_Pnt.hxx>
#include <cmath>

using namespace sx;
using nlohmann::json;

namespace {

void require_ok(const std::string& err) { REQUIRE(err.empty()); }

EntityId add_box(Document& doc, double a, double b, double c) {
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    auto fid = doc.graph().add(std::move(box));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    require_ok(err);
    return fid;
}

json all_edge_ids(const Document& doc, const EntityId& body) {
    json arr = json::array();
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);
    for (const auto& e : b->subshape_ids.at(EntityKind::Edge)) arr.push_back(e.str());
    return arr;
}

EntityId fillet_all_edges(Document& doc, const EntityId& box_fid, double r) {
    EntityId body = doc.graph().feature(box_fid)->output_body;
    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.params = {{"target", box_fid.str()}, {"radius", r}, {"edges", all_edge_ids(doc, body)}};
    auto fid = doc.graph().add(std::move(fil));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    require_ok(err);
    return fid;
}

EntityId add_hole(Document& doc, const EntityId& box_fid, double dia, double x, double y, double z) {
    Feature hole;
    hole.type = FeatureType::Hole;
    hole.params = {{"target", box_fid.str()},
                   {"type", "simple"},
                   {"position", json::array({x, y, z})},
                   {"direction", json::array({0.0, 0.0, -1.0})},
                   {"diameter", dia},
                   {"depth", 0.0},
                   {"cb_diameter", 0.0},
                   {"cb_depth", 0.0},
                   {"cs_diameter", 0.0},
                   {"cs_angle_deg", 90.0}};
    auto fid = doc.graph().add(std::move(hole));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    require_ok(err);
    return fid;
}

TopoRef first_kind(const Document& doc, EntityKind k) {
    for (const auto& r : list_topo_refs(doc))
        if (r.kind == k) return r;
    FAIL("no ref of requested kind");
    return {};
}

std::string dump_refs(const std::vector<TopoRef>& refs) {
    std::string s;
    for (const auto& r : refs) {
        s += r.str();
        s += '\n';
    }
    return s;
}

}  // namespace

TEST_CASE("topo refs survive dim edit and 20 rebuilds", "[topo][refs]") {
    Document doc;
    auto box_fid = add_box(doc, 40, 30, 20);
    fillet_all_edges(doc, box_fid, 2.0);
    add_hole(doc, box_fid, 10.0, 20.0, 15.0, 20.0);

    EntityId body = doc.graph().feature(box_fid)->output_body;
    REQUIRE(doc.body(body) != nullptr);

    const Body* b0 = doc.body(body);
    REQUIRE(b0 != nullptr);
    TopoRef face, edge, vert;
    double best_face_z = 1e9, best_edge_z = 1e9, best_vert_z = 1e9;
    for (const auto& fid : b0->subshape_ids.at(EntityKind::Face)) {
        TopoDS_Shape s = doc.resolve(fid);
        if (s.IsNull() || s.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(s));
        if (surf.GetType() != GeomAbs_Plane) continue;
        if (std::abs(surf.Plane().Axis().Direction().Z()) < 0.9) continue;
        double z = surf.Plane().Location().Z();
        if (z < best_face_z) {
            best_face_z = z;
            face = *topo_ref_of(doc, fid);
        }
    }
    for (const auto& eid : b0->subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        BRepAdaptor_Curve c(TopoDS::Edge(s));
        gp_Pnt a = c.Value(c.FirstParameter());
        gp_Pnt bpt = c.Value(c.LastParameter());
        double z = 0.5 * (a.Z() + bpt.Z());
        // Prefer a bottom straight remnant (fillet inset) so a height edit
        // does not move the geometry — not a hole rim that can go blind.
        if (c.GetType() != GeomAbs_Line) continue;
        if (z < 1.0 && z < best_edge_z) {
            best_edge_z = z;
            edge = *topo_ref_of(doc, eid);
        }
    }
    for (const auto& vid : b0->subshape_ids.at(EntityKind::Vertex)) {
        TopoDS_Shape s = doc.resolve(vid);
        if (s.IsNull() || s.ShapeType() != TopAbs_VERTEX) continue;
        double z = BRep_Tool::Pnt(TopoDS::Vertex(s)).Z();
        if (z < best_vert_z) {
            best_vert_z = z;
            vert = *topo_ref_of(doc, vid);
        }
    }
    REQUIRE(!face.id.is_null());
    REQUIRE(!edge.id.is_null());
    REQUIRE(!vert.id.is_null());
    auto face_s = face.str();
    auto edge_s = edge.str();
    auto vert_s = vert.str();

    REQUIRE(parse_topo_ref(doc, face_s)->id == face.id);
    REQUIRE(parse_topo_ref(doc, edge_s)->kind == EntityKind::Edge);
    REQUIRE(parse_topo_ref(doc, vert_s)->kind == EntityKind::Vertex);

    auto before = dump_refs(list_topo_refs(doc));

    json p = doc.graph().feature(box_fid)->params;
    p["c"] = 28.0;
    REQUIRE(doc.graph().set_params(box_fid, p));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    require_ok(err);

    auto face2 = parse_topo_ref(doc, face_s);
    auto edge2 = parse_topo_ref(doc, edge_s);
    auto vert2 = parse_topo_ref(doc, vert_s);
    INFO("face " << face_s << " edge " << edge_s << " vert " << vert_s);
    INFO("released " << doc.last_released_ids().size());
    bool edge_on_body = false;
    const Body* b1 = doc.body(body);
    if (b1) {
        for (const auto& e : b1->subshape_ids.at(EntityKind::Edge))
            if (e.str() == edge.id.str()) edge_on_body = true;
    }
    INFO("edge still on body " << edge_on_body);
    REQUIRE(face2.has_value());
    REQUIRE(edge2.has_value());
    REQUIRE(vert2.has_value());
    REQUIRE(face2->kind == EntityKind::Face);
    REQUIRE(edge2->kind == EntityKind::Edge);
    REQUIRE(vert2->kind == EntityKind::Vertex);

    std::string last = dump_refs(list_topo_refs(doc));
    for (int i = 0; i < 20; ++i) {
        REQUIRE(doc.graph().regenerate(doc, &err));
        require_ok(err);
        REQUIRE(dump_refs(list_topo_refs(doc)) == last);
    }
    (void)before;
}

TEST_CASE("select_rule covers the ten rules", "[topo][select_rule]") {
    Document doc;
    auto box_fid = add_box(doc, 40, 40, 20);
    fillet_all_edges(doc, box_fid, 3.0);
    add_hole(doc, box_fid, 10.0, 20.0, 20.0, 20.0);
    EntityId body = doc.graph().feature(box_fid)->output_body;
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);

    // Pick a circular edge (fillet or hole rim) as the tangent seed.
    TopoRef circ_edge;
    for (const auto& eid : b->subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        BRepAdaptor_Curve c(TopoDS::Edge(s));
        if (c.GetType() == GeomAbs_Circle &&
            std::abs(c.LastParameter() - c.FirstParameter()) < 1.6 * 3.141592653589793) {
            circ_edge = *topo_ref_of(doc, eid);
            break;
        }
    }
    REQUIRE(!circ_edge.id.is_null());

    auto tan = select_rule(doc, {circ_edge}, SelectRule::TangentConnected);
    REQUIRE(tan.status.ok());
    REQUIRE(tan.refs.size() >= 4);

    auto loop = select_rule(doc, {circ_edge}, SelectRule::Loop);
    REQUIRE(loop.status.ok());
    REQUIRE(loop.refs.size() >= 3);

    auto chain = select_rule(doc, {circ_edge}, SelectRule::Chain);
    REQUIRE(chain.status.ok());
    REQUIRE(chain.refs.size() >= 1);

    auto eqr = select_rule(doc, {circ_edge}, SelectRule::EqualRadius);
    REQUIRE(eqr.status.ok());
    REQUIRE(eqr.refs.size() >= 1);

    auto eql = select_rule(doc, {circ_edge}, SelectRule::EqualLength);
    REQUIRE(eql.status.ok());
    REQUIRE(eql.refs.size() >= 1);

    TopoRef planar;
    for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
        TopoDS_Shape s = doc.resolve(fid);
        if (s.IsNull() || s.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(s));
        if (surf.GetType() == GeomAbs_Plane) {
            planar = *topo_ref_of(doc, fid);
            break;
        }
    }
    REQUIRE(!planar.id.is_null());
    auto par = select_rule(doc, {planar}, SelectRule::ParallelFaces);
    REQUIRE(par.status.ok());
    REQUIRE(par.refs.size() >= 2);

    auto fillets = select_rule(doc, {circ_edge}, SelectRule::SameSizeFillet);
    REQUIRE(fillets.status.ok());
    REQUIRE(fillets.refs.size() >= 1);

    auto holes = select_rule(doc, {planar}, SelectRule::HoleFaces);
    REQUIRE(holes.status.ok());
    REQUIRE(holes.refs.size() >= 1);

    auto connected = select_rule(doc, {planar}, SelectRule::ConnectedToEndFace);
    REQUIRE(connected.status.ok());
    REQUIRE(connected.refs.size() >= 2);

    auto valid = valid_select_rules(doc, {circ_edge});
    REQUIRE_FALSE(valid.empty());
    bool has_tan = false, has_par = false;
    for (auto r : valid)
        if (r == SelectRule::TangentConnected) has_tan = true;
    for (auto r : valid_select_rules(doc, {planar}))
        if (r == SelectRule::ParallelFaces) has_par = true;
    REQUIRE(has_tan);
    REQUIRE(has_par);
    auto valid_edge = valid_select_rules(doc, {circ_edge});
    bool edge_parallel = false;
    for (auto r : valid_edge)
        if (r == SelectRule::ParallelFaces) edge_parallel = true;
    REQUIRE_FALSE(edge_parallel);
}

TEST_CASE("select_rule bounded_faces pocket interior", "[topo][select_rule]") {
    Document doc;
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 40.0}, {"b", 40.0}, {"c", 20.0}};
    auto box_fid = doc.graph().add(std::move(box));
    Feature tool;
    tool.type = FeatureType::Primitive;
    tool.params = {{"kind", "box"},
                   {"a", 20.0},
                   {"b", 20.0},
                   {"c", 15.0},
                   {"origin", json::array({10.0, 10.0, 10.0})}};
    auto tool_fid = doc.graph().add(std::move(tool));
    Feature cut;
    cut.type = FeatureType::Boolean;
    cut.params = {{"op", "cut"}, {"target", box_fid.str()}, {"tool", tool_fid.str()}};
    doc.graph().add(std::move(cut));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    require_ok(err);

    EntityId body = doc.graph().feature(box_fid)->output_body;
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);

    TopoRef pocket_bottom, top_rim;
    for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
        TopoDS_Shape s = doc.resolve(fid);
        if (s.IsNull() || s.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(s));
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = surf.Plane().Axis().Direction();
        gp_Pnt loc = surf.Plane().Location();
        if (std::abs(n.Z()) < 0.9) continue;
        // Pocket floor sits at z≈10 with +Z or -Z normal; outer top at z≈20.
        if (std::abs(loc.Z() - 10.0) < 1.5 || std::abs(surf.Plane().Location().Z() - 10) < 8) {
            // Classify by area: pocket floor is 20x20; outer top is remaining rim.
        }
        double area = 0;
        {
            // Use describe as a fallback: pick by Z of a point on the plane.
        }
        (void)area;
        gp_Pnt p = surf.Plane().Location();
        if (n.Z() > 0.9 && p.Z() > 15.0) top_rim = *topo_ref_of(doc, fid);
        if (std::abs(n.Z()) > 0.9 && p.Z() > 8.0 && p.Z() < 12.5) pocket_bottom = *topo_ref_of(doc, fid);
    }
    // Fallback: largest +Z vs mid-Z planar faces via list.
    if (pocket_bottom.id.is_null() || top_rim.id.is_null()) {
        double best_top_z = -1e9, best_mid = 1e9;
        for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
            auto sh = doc.resolve(fid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
            BRepAdaptor_Surface surf(TopoDS::Face(sh));
            if (surf.GetType() != GeomAbs_Plane) continue;
            if (std::abs(surf.Plane().Axis().Direction().Z()) < 0.9) continue;
            double z = surf.Plane().Location().Z();
            if (z > best_top_z) {
                best_top_z = z;
                top_rim = *topo_ref_of(doc, fid);
            }
        }
        for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
            auto sh = doc.resolve(fid);
            if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
            BRepAdaptor_Surface surf(TopoDS::Face(sh));
            if (surf.GetType() != GeomAbs_Plane) continue;
            if (std::abs(surf.Plane().Axis().Direction().Z()) < 0.9) continue;
            double z = surf.Plane().Location().Z();
            if (fid == top_rim.id) continue;
            if (std::abs(z - 10.0) < std::abs(best_mid - 10.0)) {
                best_mid = z;
                pocket_bottom = *topo_ref_of(doc, fid);
            }
        }
    }
    REQUIRE(!pocket_bottom.id.is_null());
    REQUIRE(!top_rim.id.is_null());
    REQUIRE(pocket_bottom.id != top_rim.id);

    auto bounded = select_rule(doc, {pocket_bottom, top_rim}, SelectRule::BoundedFaces);
    REQUIRE(bounded.status.ok());
    // Pocket floor + 4 walls; must not swallow the outer sides or the rim.
    REQUIRE(bounded.refs.size() >= 5);
    REQUIRE(bounded.refs.size() <= 9);
    bool has_floor = false, has_rim = false;
    for (const auto& r : bounded.refs) {
        if (r.id == pocket_bottom.id) has_floor = true;
        if (r.id == top_rim.id) has_rim = true;
    }
    REQUIRE(has_floor);
    REQUIRE_FALSE(has_rim);
}

TEST_CASE("selector grammar parses and rejects", "[topo][selector_grammar]") {
    Document doc;
    auto box_fid = add_box(doc, 40, 30, 20);
    add_hole(doc, box_fid, 10.0, 20.0, 15.0, 20.0);

    auto top = eval_selector(doc, "top faces");
    REQUIRE(top.status.ok());
    REQUIRE(top.refs.size() >= 1);
    REQUIRE(top.summary.find("top") != std::string::npos);

    auto top_e = eval_selector(doc, "top edges");
    REQUIRE(top_e.status.ok());
    REQUIRE(top_e.refs.size() >= 4);

    auto vert = eval_selector(doc, "vertical edges");
    REQUIRE(vert.status.ok());
    REQUIRE(vert.refs.size() >= 4);

    auto holes = eval_selector(doc, "holes Ø10");
    REQUIRE(holes.status.ok());
    REQUIRE(holes.refs.size() >= 1);

    auto holes_in = eval_selector(doc, "holes 10mm");
    REQUIRE(holes_in.status.ok());
    REQUIRE(holes_in.refs.size() == holes.refs.size());

    auto inch = eval_selector(doc, "holes 10/25.4 in");
    REQUIRE(inch.status.ok());

    auto bad = eval_selector(doc, "xyzzy not a selector");
    REQUIRE_FALSE(bad.status.ok());
    REQUIRE_FALSE(bad.status.message.empty());
    REQUIRE(bad.refs.empty());

    auto empty = eval_selector(doc, "   ");
    REQUIRE_FALSE(empty.status.ok());

    auto front = eval_selector(doc, "front faces");
    REQUIRE(front.status.ok());
    REQUIRE_FALSE(front.refs.empty());
    auto plus_z = eval_selector(doc, "+z faces");
    REQUIRE(plus_z.status.ok());
    REQUIRE(plus_z.refs.size() == front.refs.size());
    auto planar = eval_selector(doc, "planar faces");
    REQUIRE(planar.status.ok());
    REQUIRE(planar.refs.size() >= 6);
    auto cyl = eval_selector(doc, "cylindrical faces");
    REQUIRE(cyl.status.ok());
    REQUIRE(cyl.refs.size() >= 1);
    auto largest = eval_selector(doc, "largest face");
    REQUIRE(largest.status.ok());
    REQUIRE(largest.refs.size() == 1);
    auto vert_f = eval_selector(doc, "vertical faces");
    REQUIRE(vert_f.status.ok());
    REQUIRE(vert_f.refs.size() >= 1);
    auto horiz = eval_selector(doc, "horizontal faces");
    REQUIRE(horiz.status.ok());
    REQUIRE(horiz.refs.size() >= 1);
    REQUIRE(eval_selector(doc, "back faces").status.ok());
    REQUIRE(eval_selector(doc, "left faces").status.ok());
    REQUIRE(eval_selector(doc, "right faces").status.ok());
    REQUIRE(eval_selector(doc, "-x faces").status.ok());
    REQUIRE(eval_selector(doc, "smallest face").status.ok());
}
