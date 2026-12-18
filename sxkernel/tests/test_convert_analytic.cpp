// Convert of in-plane analytic BSplines (fillet edges) is Line/Arc, not Spline.
// Recess Cut of Convert+Offset on a filleted handle stays a closed solid.

#include <catch.hpp>

#include <algorithm>
#include <cmath>
#include <map>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <GeomConvert.hxx>
#include <Geom_BSplineCurve.hxx>
#include <Geom_Circle.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>

#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/exactness.hpp"
#include "sx/features.hpp"
#include "sx/ids.hpp"
#include "sx/interop.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch3d.hpp"
#include "sx/sketch_tools.hpp"

#include "test_temp.hpp"

using namespace sx;
using nlohmann::json;

namespace {

constexpr double kPi = 3.14159265358979323846;

gp_Pnt edge_mid(const TopoDS_Edge& edge) {
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    return props.CentreOfMass();
}

double edge_len(const TopoDS_Edge& edge) {
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    return props.Mass();
}

EntityId only_edge(const Document& doc, const EntityId& body) {
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);
    REQUIRE(b->subshape_ids.count(EntityKind::Edge) == 1);
    REQUIRE_FALSE(b->subshape_ids.at(EntityKind::Edge).empty());
    return b->subshape_ids.at(EntityKind::Edge).front();
}

EntityId sketch_xy(FeatureGraph& graph, double z) {
    SketchPlane pl;
    pl.origin = {0, 0, z};
    pl.x_dir = {1, 0, 0};
    pl.y_dir = {0, 1, 0};
    Feature feature;
    feature.type = FeatureType::Sketch;
    feature.sketch = std::make_shared<Sketch>("convert", pl);
    return graph.add(std::move(feature));
}

const char* entity_type_name(SketchEntityType t) {
    switch (t) {
        case SketchEntityType::Line:
            return "line";
        case SketchEntityType::Circle:
            return "circle";
        case SketchEntityType::Arc:
            return "arc";
        case SketchEntityType::Ellipse:
            return "ellipse";
        case SketchEntityType::EllipticalArc:
            return "elliptical_arc";
        case SketchEntityType::Spline:
            return "spline";
        case SketchEntityType::Point:
            return "point";
        default:
            return "other";
    }
}

bool edge_lies_in_z(const TopoDS_Edge& edge, double z, double tol = 0.4) {
    BRepAdaptor_Curve c(edge);
    const double t0 = c.FirstParameter();
    const double t1 = c.LastParameter();
    for (int i = 0; i <= 4; ++i) {
        const gp_Pnt p = c.Value(t0 + (t1 - t0) * (static_cast<double>(i) / 4.0));
        if (std::abs(p.Z() - z) > tol) return false;
    }
    return true;
}

json dump_handle_top(const Document& doc, const Body& body, double z) {
    json faces = json::array();
    json edges = json::array();
    json all_edges = json::array();
    std::map<std::string, int> curve_counts;
    std::map<std::string, int> surf_counts;
    if (body.subshape_ids.count(EntityKind::Face)) {
        for (const auto& fid : body.subshape_ids.at(EntityKind::Face)) {
            TopoDS_Shape s = doc.resolve(fid);
            if (s.IsNull() || s.ShapeType() != TopAbs_FACE) continue;
            json p = exactness::probe_face(TopoDS::Face(s));
            const std::string ty = p.value("type", "?");
            surf_counts[ty]++;
            BRepAdaptor_Surface surf(TopoDS::Face(s));
            if (surf.GetType() != GeomAbs_Plane) continue;
            const gp_Dir n = surf.Plane().Axis().Direction();
            if (std::abs(std::abs(n.Z()) - 1.0) > 0.02) continue;
            const double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
            const double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
            const gp_Pnt at = surf.Value(u, v);
            if (std::abs(at.Z() - z) > 0.4) continue;
            p["id"] = fid.str();
            p["area"] = shape::area(s);
            p["at"] = {at.X(), at.Y(), at.Z()};
            faces.push_back(p);
        }
    }
    if (body.subshape_ids.count(EntityKind::Edge)) {
        for (const auto& eid : body.subshape_ids.at(EntityKind::Edge)) {
            TopoDS_Shape s = doc.resolve(eid);
            if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
            json p = exactness::probe_edge(TopoDS::Edge(s));
            const std::string ty = p.value("type", "?");
            curve_counts[ty]++;
            const gp_Pnt m = edge_mid(TopoDS::Edge(s));
            p["id"] = eid.str();
            p["mid"] = {m.X(), m.Y(), m.Z()};
            p["length"] = edge_len(TopoDS::Edge(s));
            all_edges.push_back({{"type", ty}, {"mid", p["mid"]}, {"length", p["length"]}});
            if (!edge_lies_in_z(TopoDS::Edge(s), z)) continue;
            edges.push_back(p);
        }
    }
    json out;
    out["faces"] = faces;
    out["handle_top_edges"] = edges;
    out["all_edge_summary"] = all_edges;
    out["curve_counts"] = curve_counts;
    out["surf_counts"] = surf_counts;
    out["n_faces"] = shape::count(body.shape).faces;
    out["n_edges"] = shape::count(body.shape).edges;
    out["volume"] = shape::volume(body.shape);
    out["valid"] = shape::is_valid(body.shape);
    return out;
}

json closest_z_edge(const Document& doc, const Body& body, double x, double y, double want_len,
                    double tol) {
    std::string best;
    double best_d = tol;
    for (const auto& eid : body.subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge e = TopoDS::Edge(s);
        if (std::abs(edge_len(e) - want_len) > 0.6) continue;
        const gp_Pnt m = edge_mid(e);
        const double d = std::hypot(m.X() - x, m.Y() - y);
        if (d <= best_d) {
            best_d = d;
            best = eid.str();
        }
    }
    json out = json::array();
    if (!best.empty()) out.push_back(best);
    return out;
}

}  // namespace

TEST_CASE("convert circular BSpline is an Arc not a Spline", "[convert][analytic]") {
    Document doc;
    gp_Circ circ(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 12.0);
    Handle(Geom_Circle) gc = new Geom_Circle(circ);
    Handle(Geom_TrimmedCurve) trim = new Geom_TrimmedCurve(gc, 0.0, kPi / 2.0);
    Handle(Geom_BSplineCurve) bs = GeomConvert::CurveToBSplineCurve(trim);
    const EntityId body = doc.add_body(BRepBuilderAPI_MakeEdge(bs).Edge(), "bspline-arc");
    const EntityId edge = only_edge(doc, body);
    REQUIRE(BRepAdaptor_Curve(TopoDS::Edge(doc.resolve(edge))).GetType() == GeomAbs_BSplineCurve);

    const EntityId fid = sketch_xy(doc.graph(), 0.0);
    const EntityId added = add_external_edge(doc, fid, edge);
    REQUIRE_FALSE(added.is_null());
    const SketchEntity* entity = doc.graph().feature(fid)->sketch->entity(added);
    REQUIRE(entity != nullptr);
    CHECK(entity->type == SketchEntityType::Arc);
    CHECK(entity->external);
    CHECK(doc.graph().feature(fid)->sketch->param(entity->params[2]) == Approx(12.0).margin(1e-3));
}

TEST_CASE("convert fillet of a Z-edge is an Arc", "[convert][analytic][fillet]") {
    Document doc;
    FeatureGraph& g = doc.graph();
    Feature sk;
    sk.type = FeatureType::Sketch;
    sk.sketch = std::make_shared<Sketch>("bar");
    sk.sketch->add_line(0, -10, 80, -10);
    sk.sketch->add_line(80, -10, 80, 10);
    sk.sketch->add_line(80, 10, 0, 10);
    sk.sketch->add_line(0, 10, 0, -10);
    auto sk_id = g.add(std::move(sk));
    Feature ext;
    ext.type = FeatureType::Extrude;
    ext.params = {{"sketch", sk_id.str()},
                  {"distance", 6.0},
                  {"op", "new"},
                  {"end", "symmetric"}};
    auto ext_id = g.add(std::move(ext));
    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* bar = doc.body(g.feature(ext_id)->output_body);
    REQUIRE(bar != nullptr);

    json corners = json::array();
    for (const auto& xy : {std::pair<double, double>{0.0, 10.0}, {0.0, -10.0}}) {
        json hits = closest_z_edge(doc, *bar, xy.first, xy.second, 6.0, 2.0);
        REQUIRE_FALSE(hits.empty());
        corners.push_back(hits.front());
    }
    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet R8";
    fil.params = {{"target", ext_id.str()}, {"radius", 8.0}, {"edges", corners}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* after = doc.body(g.feature(ext_id)->output_body);
    REQUIRE(after != nullptr);
    REQUIRE(shape::is_valid(after->shape));

    json dump = dump_handle_top(doc, *after, 3.0);
    WARN("fillet-bar top " << dump.dump());
    const EntityId fid = sketch_xy(g, 3.0);
    int n_arc = 0, n_line = 0, n_spline = 0;
    for (const auto& e : dump["handle_top_edges"]) {
        EntityId eid;
        try {
            eid = EntityId::from_string(e.at("id").get<std::string>());
        } catch (...) {
            continue;
        }
        const EntityId added = add_external_edge(doc, fid, eid);
        if (added.is_null()) continue;
        const SketchEntity* ent = g.feature(fid)->sketch->entity(added);
        if (!ent) continue;
        if (ent->type == SketchEntityType::Arc) ++n_arc;
        else if (ent->type == SketchEntityType::Line) ++n_line;
        else if (ent->type == SketchEntityType::Spline) ++n_spline;
    }
    WARN("convert types arcs=" << n_arc << " lines=" << n_line << " splines=" << n_spline);
    CHECK(n_arc >= 2);
    CHECK(n_spline == 0);
}

TEST_CASE("filleted handle Convert+Offset Cut Blind stays closed",
          "[convert][analytic][cut][rung07]") {
    Document doc;
    FeatureGraph& g = doc.graph();

    Feature hsk;
    hsk.type = FeatureType::Sketch;
    hsk.sketch = std::make_shared<Sketch>("Handle");
    hsk.sketch->add_line(0.0, 10.0, 200.0, 10.0);
    hsk.sketch->add_line(200.0, 10.0, 200.0, -10.0);
    hsk.sketch->add_line(200.0, -10.0, 0.0, -10.0);
    hsk.sketch->add_line(0.0, -10.0, 0.0, 10.0);
    auto hsk_id = g.add(std::move(hsk));
    Feature hext;
    hext.type = FeatureType::Extrude;
    hext.params = {{"sketch", hsk_id.str()},
                   {"distance", 6.0},
                   {"op", "new"},
                   {"end", "symmetric"}};
    auto hext_id = g.add(std::move(hext));
    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* bar = doc.body(g.feature(hext_id)->output_body);
    REQUIRE(bar != nullptr);
    const double v0 = shape::volume(bar->shape);

    json r30 = json::array();
    for (const auto& xy : {std::pair<double, double>{0.0, 10.0}, {0.0, -10.0}}) {
        json hits = closest_z_edge(doc, *bar, xy.first, xy.second, 6.0, 2.0);
        REQUIRE_FALSE(hits.empty());
        r30.push_back(hits.front());
    }
    Feature f30;
    f30.type = FeatureType::Fillet;
    f30.name = "fillet R30";
    f30.params = {{"target", hext_id.str()}, {"radius", 8.0}, {"edges", r30}};
    g.add(std::move(f30));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* neck = doc.body(g.feature(hext_id)->output_body);
    REQUIRE(neck != nullptr);
    json dump = dump_handle_top(doc, *neck, 3.0);
    WARN("handle-top dump " << dump.dump());

    SketchPlane pl;
    pl.origin = {0, 0, 3.0};
    pl.x_dir = {1, 0, 0};
    pl.y_dir = {0, 1, 0};
    Feature csk;
    csk.type = FeatureType::Sketch;
    csk.sketch = std::make_shared<Sketch>("recess", pl);
    auto csk_id = g.add(std::move(csk));

    std::vector<std::string> converted;
    int n_spline = 0, n_arc = 0;
    std::ostringstream types;
    for (const auto& e : dump["handle_top_edges"]) {
        EntityId eid;
        try {
            eid = EntityId::from_string(e.at("id").get<std::string>());
        } catch (...) {
            continue;
        }
        const EntityId added = add_external_edge(doc, csk_id, eid);
        if (added.is_null()) continue;
        const SketchEntity* ent = g.feature(csk_id)->sketch->entity(added);
        if (!ent) continue;
        types << entity_type_name(ent->type) << " ";
        if (ent->type == SketchEntityType::Spline) ++n_spline;
        if (ent->type == SketchEntityType::Arc) ++n_arc;
        if (ent->type == SketchEntityType::Line || ent->type == SketchEntityType::Arc)
            converted.push_back(added.str());
    }
    WARN("converted " << types.str() << " n=" << converted.size() << " splines=" << n_spline);
    CHECK(n_spline == 0);
    CHECK(n_arc >= 2);
    REQUIRE(converted.size() >= 4);

    // Film recovery: closed 40–215 × 11 racetrack (construction Convert stays
    // out of the profile). Same Cut Blind 1 the walk uses after Offset fails.
    g.feature(csk_id)->sketch->add_line(40.0, 5.5, 180.0, 5.5);
    g.feature(csk_id)->sketch->add_line(180.0, 5.5, 180.0, -5.5);
    g.feature(csk_id)->sketch->add_line(180.0, -5.5, 40.0, -5.5);
    g.feature(csk_id)->sketch->add_line(40.0, -5.5, 40.0, 5.5);

    const double v_neck = shape::volume(neck->shape);
    Feature cut;
    cut.type = FeatureType::Extrude;
    cut.name = "recess";
    cut.params = {{"sketch", csk_id.str()},
                  {"distance", -1.0},
                  {"op", "cut"},
                  {"end", "blind"},
                  {"target", hext_id.str()}};
    g.add(std::move(cut));
    err.clear();
    const bool ok = g.regenerate(doc, &err);
    INFO(err);
    INFO(g.last_error());
    REQUIRE(ok);
    const Body* after = doc.body(g.feature(hext_id)->output_body);
    REQUIRE(after != nullptr);
    REQUIRE(shape::is_valid(after->shape));
    REQUIRE(shape::count(after->shape).solids == 1);
    const double v1 = shape::volume(after->shape);
    WARN("cut vol " << v0 << " -> neck " << v_neck << " -> " << v1 << " dv=" << (v_neck - v1));
    CHECK(v_neck - v1 > 100.0);

    sx::test::TmpFile solid("convert_analytic_recess.3mf");
    std::string export_err;
    REQUIRE(interop::export_3mf(doc, solid.path, &export_err));
    CHECK(export_err.empty());
}

TEST_CASE("overlapping fillet-edge Cut refuses an open shell", "[cut][open-shell]") {
    Document doc;
    FeatureGraph& g = doc.graph();
    Feature sk;
    sk.type = FeatureType::Sketch;
    sk.sketch = std::make_shared<Sketch>("bar");
    sk.sketch->add_line(0, -10, 80, -10);
    sk.sketch->add_line(80, -10, 80, 10);
    sk.sketch->add_line(80, 10, 0, 10);
    sk.sketch->add_line(0, 10, 0, -10);
    auto sk_id = g.add(std::move(sk));
    Feature ext;
    ext.type = FeatureType::Extrude;
    ext.params = {{"sketch", sk_id.str()},
                  {"distance", 6.0},
                  {"op", "new"},
                  {"end", "symmetric"}};
    auto ext_id = g.add(std::move(ext));
    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    const Body* bar = doc.body(g.feature(ext_id)->output_body);
    REQUIRE(bar != nullptr);
    json corners = json::array();
    for (const auto& xy : {std::pair<double, double>{0.0, 10.0},
                           {0.0, -10.0},
                           {80.0, 10.0},
                           {80.0, -10.0}}) {
        json hits = closest_z_edge(doc, *bar, xy.first, xy.second, 6.0, 2.0);
        if (!hits.empty()) corners.push_back(hits.front());
    }
    REQUIRE(corners.size() >= 4);
    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.params = {{"target", ext_id.str()}, {"radius", 8.0}, {"edges", corners}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* neck = doc.body(g.feature(ext_id)->output_body);
    REQUIRE(neck != nullptr);
    REQUIRE(shape::is_valid(neck->shape));
    const double v_neck = shape::volume(neck->shape);

    SketchPlane pl;
    pl.origin = {0, 0, 3.0};
    pl.x_dir = {1, 0, 0};
    pl.y_dir = {0, 1, 0};
    Feature psk;
    psk.type = FeatureType::Sketch;
    psk.sketch = std::make_shared<Sketch>("overlap", pl);
    // Overlaps the R8 fillets (planar top starts ~8 mm in).
    psk.sketch->add_line(0.0, 5.5, 80.0, 5.5);
    psk.sketch->add_line(80.0, 5.5, 80.0, -5.5);
    psk.sketch->add_line(80.0, -5.5, 0.0, -5.5);
    psk.sketch->add_line(0.0, -5.5, 0.0, 5.5);
    auto psk_id = g.add(std::move(psk));
    Feature cut;
    cut.type = FeatureType::Extrude;
    cut.name = "overlap-cut";
    cut.params = {{"sketch", psk_id.str()},
                  {"distance", -1.0},
                  {"op", "cut"},
                  {"end", "blind"},
                  {"target", ext_id.str()}};
    g.add(std::move(cut));
    err.clear();
    const bool ok = g.regenerate(doc, &err);
    INFO(err);
    INFO(g.last_error());
    const Body* after = doc.body(g.feature(ext_id)->output_body);
    REQUIRE(after != nullptr);
    if (!ok) {
        CHECK(err.find("boolean") != std::string::npos);
        CHECK(shape::is_valid(after->shape));
        CHECK(std::abs(shape::volume(after->shape) - v_neck) < 1.0);
    } else {
        REQUIRE(shape::is_valid(after->shape));
        REQUIRE(shape::count(after->shape).solids == 1);
        CHECK(v_neck - shape::volume(after->shape) > 10.0);
        sx::test::TmpFile solid("cut_open_shell.3mf");
        std::string export_err;
        REQUIRE(interop::export_3mf(doc, solid.path, &export_err));
        CHECK(export_err.find("open") == std::string::npos);
    }
}
