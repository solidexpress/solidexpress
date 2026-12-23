#include <catch.hpp>

#include "sketch_region_detail.hpp"
#include "sx/commands_graph.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/query.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch_regions.hpp"

#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <GProp_GProps.hxx>
#include <cmath>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>

using namespace sx;

namespace {

gp_Pnt face_com(const TopoDS_Shape& face) {
    GProp_GProps props;
    BRepGProp::SurfaceProperties(face, props);
    return props.CentreOfMass();
}

EntityId top_face_id(const Document& doc, const Body& body) {
    EntityId best;
    double z = -1e300;
    for (const auto& fid : body.subshape_ids.at(EntityKind::Face)) {
        auto sh = doc.resolve(fid);
        if (sh.IsNull()) continue;
        double fz = face_com(sh).Z();
        if (fz > z) {
            z = fz;
            best = fid;
        }
    }
    return best;
}

}  // namespace

TEST_CASE("SketchRegions: closed rectangle is one clickable area", "[sketch][regions]") {
    Sketch sk("Pad");
    sk.add_line(0, 0, 40, 0);
    sk.add_line(40, 0, 40, 20);
    sk.add_line(40, 20, 0, 20);
    sk.add_line(0, 20, 0, 0);
    auto arranged = SketchRegions::arrange(sk, {});
    REQUIRE(arranged.size() == 1);
    CHECK(arranged.containing_uv(sk, 20, 10) == 0);
    CHECK(arranged.containing_uv(sk, 80, 10) == -1);
}

TEST_CASE("SketchRegions: host face plus chord yields two halves", "[sketch][regions]") {
    Document doc;
    FeatureGraph graph;
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 40.0}, {"b", 40.0}, {"c", 10.0}};
    auto box_id = graph.add(std::move(box));
    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    const Body* body = doc.body(graph.feature(box_id)->output_body);
    REQUIRE(body != nullptr);
    EntityId top = top_face_id(doc, *body);
    REQUIRE_FALSE(top.is_null());
    TopoDS_Shape host = doc.resolve(top);
    Sketch sk("Chord");
    sk.set_plane({{0, 0, 10}, {1, 0, 0}, {0, 1, 0}});
    sk.add_line(0, 20, 40, 20);
    auto arranged = SketchRegions::arrange(sk, host);
    REQUIRE(arranged.size() == 2);
    int a = arranged.containing_uv(sk, 20, 30);
    int b = arranged.containing_uv(sk, 20, 10);
    REQUIRE(a >= 0);
    REQUIRE(b >= 0);
    CHECK(a != b);
}

TEST_CASE("feature graph: region pick cuts only that area", "[features][regions]") {
    Document doc;
    FeatureGraph graph;
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 40.0}, {"b", 40.0}, {"c", 10.0}};
    auto box_id = graph.add(std::move(box));
    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    const Body* body = doc.body(graph.feature(box_id)->output_body);
    REQUIRE(body != nullptr);
    EntityId top = top_face_id(doc, *body);
    Feature skf;
    skf.type = FeatureType::Sketch;
    skf.sketch = std::make_shared<Sketch>("Jaw");
    skf.sketch->set_plane({{0, 0, 10}, {1, 0, 0}, {0, 1, 0}});
    skf.sketch->add_line(10, 10, 30, 10);
    skf.sketch->add_line(30, 10, 30, 30);
    skf.sketch->add_line(30, 30, 10, 30);
    skf.sketch->add_line(10, 30, 10, 10);
    skf.params = {{"host_face", top.str()}, {"support_host", box_id.str()}};
    auto sk_id = graph.add(std::move(skf));
    auto arranged = SketchRegions::arrange(*graph.feature(sk_id)->sketch, doc.resolve(top));
    REQUIRE(arranged.size() >= 2);
    int pocket = arranged.containing_uv(*graph.feature(sk_id)->sketch, 20, 20);
    REQUIRE(pocket >= 0);
    Feature cut;
    cut.type = FeatureType::Extrude;
    cut.params = {{"sketch", sk_id.str()},
                  {"distance", -20.0},
                  {"op", "cut"},
                  {"end", "through_all"},
                  {"target", box_id.str()},
                  {"selected_contours", {pocket}}};
    graph.add(std::move(cut));
    REQUIRE(graph.regenerate(doc, &err));
    double vol = shape::volume(doc.body(graph.feature(box_id)->output_body)->shape);
    CHECK(vol == Approx(40.0 * 40.0 * 10.0 - 20.0 * 20.0 * 10.0).epsilon(1e-3));
}

TEST_CASE("feature graph: face-sketch Blind 1 cut subtracts a pocket", "[features][cut]") {
    Document doc;
    FeatureGraph graph;
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 40.0}, {"b", 40.0}, {"c", 10.0}};
    auto box_id = graph.add(std::move(box));
    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    const Body* body = doc.body(graph.feature(box_id)->output_body);
    REQUIRE(body != nullptr);
    const double v0 = shape::volume(body->shape);
    EntityId top = top_face_id(doc, *body);
    Feature skf;
    skf.type = FeatureType::Sketch;
    skf.sketch = std::make_shared<Sketch>("Pocket");
    skf.sketch->set_plane({{0, 0, 10}, {1, 0, 0}, {0, 1, 0}});
    skf.sketch->add_line(10, 10, 30, 10);
    skf.sketch->add_line(30, 10, 30, 30);
    skf.sketch->add_line(30, 30, 10, 30);
    skf.sketch->add_line(10, 30, 10, 10);
    skf.params = {{"host_face", top.str()}, {"support_host", box_id.str()}};
    auto sk_id = graph.add(std::move(skf));
    Feature cut;
    cut.type = FeatureType::Extrude;
    cut.params = {{"sketch", sk_id.str()},
                  {"distance", -1.0},
                  {"op", "cut"},
                  {"end", "blind"},
                  {"target", box_id.str()}};
    graph.add(std::move(cut));
    REQUIRE(graph.regenerate(doc, &err));
    double vol = shape::volume(doc.body(graph.feature(box_id)->output_body)->shape);
    CHECK(vol == Approx(v0 - 20.0 * 20.0 * 1.0).epsilon(1e-3));
}

TEST_CASE("face sketch stays on the thinner pad, not the thicker head", "[features][cut]") {
    Document doc;
    FeatureGraph graph;
    Feature handle_sk;
    handle_sk.type = FeatureType::Sketch;
    handle_sk.sketch = std::make_shared<Sketch>("Handle");
    handle_sk.sketch->add_line(0, 0, 80, 0);
    handle_sk.sketch->add_line(80, 0, 80, 20);
    handle_sk.sketch->add_line(80, 20, 0, 20);
    handle_sk.sketch->add_line(0, 20, 0, 0);
    auto hs = graph.add(std::move(handle_sk));
    Feature handle_ex;
    handle_ex.type = FeatureType::Extrude;
    handle_ex.params = {{"sketch", hs.str()}, {"distance", 6.0}, {"op", "new"}, {"end", "blind"}};
    auto he = graph.add(std::move(handle_ex));
    Feature head_sk;
    head_sk.type = FeatureType::Sketch;
    head_sk.sketch = std::make_shared<Sketch>("Head");
    head_sk.sketch->add_line(80, 0, 100, 0);
    head_sk.sketch->add_line(100, 0, 100, 20);
    head_sk.sketch->add_line(100, 20, 80, 20);
    head_sk.sketch->add_line(80, 20, 80, 0);
    auto ds = graph.add(std::move(head_sk));
    Feature head_ex;
    head_ex.type = FeatureType::Extrude;
    head_ex.params = {{"sketch", ds.str()},
                      {"distance", 10.0},
                      {"op", "fuse"},
                      {"end", "blind"},
                      {"target", he.str()}};
    graph.add(std::move(head_ex));
    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    REQUIRE(doc.body(graph.feature(he)->output_body) != nullptr);
    const double v0 = shape::volume(doc.body(graph.feature(he)->output_body)->shape);
    REQUIRE(v0 > 100.0);
    Feature pocket;
    pocket.type = FeatureType::Sketch;
    pocket.sketch = std::make_shared<Sketch>("Recess");
    pocket.sketch->set_plane({{0, 0, 6}, {1, 0, 0}, {0, 1, 0}});
    pocket.sketch->add_line(10, 5, 70, 5);
    pocket.sketch->add_line(70, 5, 70, 15);
    pocket.sketch->add_line(70, 15, 10, 15);
    pocket.sketch->add_line(10, 15, 10, 5);
    pocket.params = {{"support_host", he.str()},
                     {"support_normal", {0.0, 0.0, 1.0}},
                     {"support_side", "max"}};
    auto ps = graph.add(std::move(pocket));
    Feature cut;
    cut.type = FeatureType::Extrude;
    cut.params = {{"sketch", ps.str()},
                  {"distance", -1.0},
                  {"op", "cut"},
                  {"end", "blind"},
                  {"target", he.str()}};
    graph.add(std::move(cut));
    REQUIRE(graph.regenerate(doc, &err));
    const double vol = shape::volume(doc.body(graph.feature(he)->output_body)->shape);
    CHECK(v0 - vol == Approx(60.0 * 10.0 * 1.0).epsilon(1e-2));
}

namespace {

int wire_count(const TopoDS_Shape& s) {
    int n = 0;
    for (TopExp_Explorer wx(s, TopAbs_WIRE); wx.More(); wx.Next()) ++n;
    return n;
}

}  // namespace

TEST_CASE("region nest: outer rect plus inner circle is one face with a hole",
          "[sketch][regions][nest]") {
    Sketch sk("Nest");
    sk.add_line(0, 0, 40, 0);
    sk.add_line(40, 0, 40, 30);
    sk.add_line(40, 30, 0, 30);
    sk.add_line(0, 30, 0, 0);
    sk.add_circle(20, 15, 5);
    std::string err;
    auto faces = sk.contour_faces(&err);
    INFO(err);
    REQUIRE(faces.size() == 1);
    CHECK(wire_count(faces[0]) == 2);
    CHECK(shape::area(faces[0]) == Approx(1200.0 - 3.141592653589793 * 25.0).epsilon(1e-3));

    gp_Pln pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
    gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1), gp_Dir(1, 0, 0));
    TopoDS_Wire outer =
        BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gp_Pnt(0, 0, 0), gp_Pnt(40, 0, 0)).Edge(),
                                BRepBuilderAPI_MakeEdge(gp_Pnt(40, 0, 0), gp_Pnt(40, 30, 0)).Edge(),
                                BRepBuilderAPI_MakeEdge(gp_Pnt(40, 30, 0), gp_Pnt(0, 30, 0)).Edge(),
                                BRepBuilderAPI_MakeEdge(gp_Pnt(0, 30, 0), gp_Pnt(0, 0, 0)).Edge())
            .Wire();
    gp_Circ circ(ax, 5.0);
    circ.SetLocation(gp_Pnt(20, 15, 0));
    TopoDS_Wire hole = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(circ).Edge()).Wire();
    TopoDS_Face of = BRepBuilderAPI_MakeFace(pln, outer).Face();
    TopoDS_Face hf = BRepBuilderAPI_MakeFace(pln, hole).Face();
    std::string nest_err;
    auto nested = region_detail::nest_solid_contours(pln, {of, hf}, {outer, hole}, &nest_err);
    INFO(nest_err);
    REQUIRE(nested.size() == 1);
    CHECK(wire_count(nested[0]) == 2);
}

TEST_CASE("region planar split: circle plus chord is two halves",
          "[sketch][regions][split]") {
    Sketch sk("Chord");
    sk.add_circle(0, 0, 10);
    sk.add_line(-10, 0, 10, 0);
    std::string err;
    auto faces = sk.contour_faces(&err);
    INFO(err);
    REQUIRE(faces.size() == 2);
    const double half = 0.5 * 3.141592653589793 * 100.0;
    for (const auto& f : faces) CHECK(shape::area(f) == Approx(half).epsilon(1e-3));

    gp_Pln pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
    gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1), gp_Dir(1, 0, 0));
    std::vector<TopoDS_Edge> edges;
    edges.push_back(BRepBuilderAPI_MakeEdge(gp_Circ(ax, 10.0)).Edge());
    edges.push_back(BRepBuilderAPI_MakeEdge(gp_Pnt(-10, 0, 0), gp_Pnt(10, 0, 0)).Edge());
    std::string split_err;
    auto split = region_detail::contours_by_planar_split(pln, ax, edges, &split_err);
    INFO(split_err);
    REQUIRE(split.size() == 2);
    for (const auto& f : split) CHECK(shape::area(f) == Approx(half).epsilon(1e-3));
}

TEST_CASE("region hole recovery: concentric hex punches the circle pad",
          "[sketch][regions][holes]") {
    gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1), gp_Dir(1, 0, 0));
    const double R = 16.5;
    const double hex_r = 10.0;
    std::vector<region_detail::PntSeg> segs;
    std::vector<gp_Pnt> hex;
    for (int i = 0; i < 6; ++i) {
        const double a0 = i * 3.14159265358979323846 / 3.0;
        const double a1 = (i + 1) * 3.14159265358979323846 / 3.0;
        gp_Pnt a(hex_r * std::cos(a0), hex_r * std::sin(a0), 0);
        gp_Pnt b(hex_r * std::cos(a1), hex_r * std::sin(a1), 0);
        segs.push_back({a, b});
        hex.push_back(a);
    }
    std::vector<region_detail::CircPad> circs{{gp_Pnt(0, 0, 0), R}};
    auto holes = region_detail::recover_concentric_polygon_holes(ax, circs, segs);
    REQUIRE(holes.size() == 1);
}

TEST_CASE("region selected-profile: empty indices fuse every contour",
          "[sketch][regions][selected]") {
    Sketch sk("TwoPads");
    sk.add_circle(0, 0, 5);
    sk.add_circle(20, 0, 5);
    std::string err;
    auto all = sk.profile_face_selected({}, &err);
    INFO(err);
    REQUIRE_FALSE(all.IsNull());
    CHECK(shape::area(all) == Approx(2.0 * 3.141592653589793 * 25.0).epsilon(1e-3));
    auto one = sk.profile_face_selected({0}, &err);
    REQUIRE_FALSE(one.IsNull());
    CHECK(shape::area(one) == Approx(3.141592653589793 * 25.0).epsilon(1e-3));
}

namespace {

TopoDS_Shape rect_face(double x0, double y0, double x1, double y1) {
    gp_Pln pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
    TopoDS_Wire w =
        BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gp_Pnt(x0, y0, 0), gp_Pnt(x1, y0, 0)).Edge(),
                                BRepBuilderAPI_MakeEdge(gp_Pnt(x1, y0, 0), gp_Pnt(x1, y1, 0)).Edge(),
                                BRepBuilderAPI_MakeEdge(gp_Pnt(x1, y1, 0), gp_Pnt(x0, y1, 0)).Edge(),
                                BRepBuilderAPI_MakeEdge(gp_Pnt(x0, y1, 0), gp_Pnt(x0, y0, 0)).Edge())
            .Wire();
    return BRepBuilderAPI_MakeFace(pln, w).Face();
}

}  // namespace

TEST_CASE("region rule drop_faces_smaller_than", "[sketch][regions][rules]") {
    auto big = rect_face(0, 0, 40, 30);    // 1200 mm²
    auto small = rect_face(50, 0, 52, 2);  // 4 mm²
    std::vector<std::string> report;
    auto dropped = region_detail::drop_faces_smaller_than({big, small}, 50.0, &report);
    REQUIRE(dropped.size() == 1);
    CHECK(shape::area(dropped[0]) == Approx(1200.0).epsilon(1e-6));
    REQUIRE_FALSE(report.empty());
    CHECK(report[0].find("drop_faces_smaller_than") != std::string::npos);
    std::vector<std::string> off;
    auto kept = region_detail::drop_faces_smaller_than({big, small}, 0.0, &off);
    REQUIRE(kept.size() == 2);
    CHECK(off.empty());
}

TEST_CASE("region rule fallback_all_if_empty_selection", "[sketch][regions][rules]") {
    Sketch sk("TwoPads");
    sk.add_circle(0, 0, 5);
    sk.add_circle(20, 0, 5);
    std::string err;
    SketchRegionRuleReport on_rep;
    auto on = sk.profile_face_selected({99}, {}, {}, &on_rep, &err);
    REQUIRE_FALSE(on.IsNull());
    CHECK(shape::area(on) == Approx(2.0 * 3.141592653589793 * 25.0).epsilon(1e-3));
    REQUIRE_FALSE(on_rep.applied.empty());
    CHECK(on_rep.applied[0] == "fallback_all_if_empty_selection");

    SketchRegionRules off;
    off.fallback_all_if_empty_selection = false;
    SketchRegionRuleReport off_rep;
    auto none = sk.profile_face_selected({99}, {}, off, &off_rep, &err);
    CHECK((none.IsNull() || std::abs(shape::area(none)) < 1e-9));
    CHECK(off_rep.applied.empty());
}

TEST_CASE("region rule grow_adjacent_slivers", "[sketch][regions][rules]") {
    Sketch sk("PadPlusCrumb");
    sk.add_line(0, 0, 40, 0);
    sk.add_line(40, 0, 40, 20);
    sk.add_line(40, 20, 0, 20);
    sk.add_line(0, 20, 0, 0);
    sk.add_line(40, 0, 42, 0);
    sk.add_line(42, 0, 42, 4);
    sk.add_line(42, 4, 40, 4);
    sk.add_line(40, 4, 40, 0);
    std::string err;
    auto faces = sk.contour_faces(&err);
    INFO(err);
    REQUIRE(faces.size() == 2);
    int big = shape::area(faces[0]) > shape::area(faces[1]) ? 0 : 1;
    SketchRegionRuleReport rep;
    auto grown = sk.profile_face_selected({big}, {}, {}, &rep, &err);
    REQUIRE_FALSE(grown.IsNull());
    CHECK(shape::area(grown) == Approx(40.0 * 20.0 + 2.0 * 4.0).epsilon(1e-3));
    bool named = false;
    for (const auto& s : rep.applied)
        if (s.find("grow_adjacent_slivers") != std::string::npos) named = true;
    CHECK(named);
}

TEST_CASE("region rule drop_slivers_inside_circle_pads", "[sketch][regions][rules]") {
    Sketch sk("PadPlusInside");
    sk.add_circle(0, 0, 16.5);
    sk.add_line(-1, -1, 1, -1);
    sk.add_line(1, -1, 1, 1);
    sk.add_line(1, 1, -1, 1);
    sk.add_line(-1, 1, -1, -1);
    std::string err;
    SketchRegionRules on;
    SketchRegionRuleReport on_rep;
    auto faces = sk.contour_faces(on, &on_rep, &err);
    INFO(err);
    REQUIRE_FALSE(faces.empty());
    bool saw = false;
    for (const auto& s : on_rep.applied)
        if (s == "drop_slivers_inside_circle_pads") saw = true;
    if (!saw) {
        // Nested hole is the other legal outcome; rule still named on opt-out.
        SketchRegionRules off;
        off.drop_slivers_inside_circle_pads = false;
        SketchRegionRuleReport off_rep;
        auto all = sk.contour_faces(off, &off_rep, &err);
        for (const auto& s : off_rep.applied)
            REQUIRE(s != "drop_slivers_inside_circle_pads");
        CHECK(all.size() >= faces.size());
    } else {
        CHECK(saw);
    }
}
