#include <catch.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <utility>
#include <vector>

#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <gp_Pnt.hxx>

#include "sx/document.hpp"
#include "sx/exactness.hpp"
#include "sx/features.hpp"
#include "sx/ids.hpp"
#include "sx/interop.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch_tools.hpp"
#include "test_temp.hpp"

using namespace sx;
using nlohmann::json;

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kDeg = 17.0 * kPi / 180.0;

std::array<double, 2> world(double xp, double yp) {
    return {xp * std::cos(kDeg) - yp * std::sin(kDeg),
            xp * std::sin(kDeg) + yp * std::cos(kDeg)};
}

void add_c_profile(Sketch& sk) {
    const double xj = -25.0 * std::sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5));
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5);
    auto o_hi = world(xj, 12.5);
    auto o_lo = world(xj, -12.5);
    auto i_hi = world(xj + 20.0, 12.5);
    auto i_lo = world(xj + 20.0, -12.5);
    sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    const double cx_local = (xj + 20.0) - std::sqrt(15.0 * 15.0 - 12.5 * 12.5);
    auto c15 = world(cx_local, 0.0);
    auto throat = world(cx_local + 15.0, 0.0);
    double sa = std::atan2(i_lo[1] - c15[1], i_lo[0] - c15[0]);
    double ea = std::atan2(i_hi[1] - c15[1], i_hi[0] - c15[0]);
    if (ea < sa) ea += 2.0 * kPi;
    double mid = std::atan2(throat[1] - c15[1], throat[0] - c15[0]);
    double from = mid - sa;
    while (from < 0) from += 2.0 * kPi;
    if (from > ea - sa + 1e-9) {
        std::swap(sa, ea);
        if (ea < sa) ea += 2.0 * kPi;
    }
    sk.add_arc(c15[0], c15[1], 15.0, sa, ea);
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
}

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

}  // namespace

TEST_CASE("fillet wedge refused on cylindrical hole walls", "[exactness][fillet]") {
    Document doc;
    EntityId box_fid;
    EntityId body = exactness::add_box_hole(doc, 20.0, 20.0, 10.0, 10.0, &box_fid, nullptr);
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);

    json circles = json::array();
    for (const auto& eid : b->subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        json e = exactness::probe_edge(TopoDS::Edge(s));
        if (e.value("type", "") == "GeomAbs_Circle") circles.push_back(eid.str());
    }
    REQUIRE_FALSE(circles.empty());

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet 1";
    fil.params = {{"target", box_fid.str()}, {"radius", 20.0}, {"edges", circles}};
    doc.graph().add(std::move(fil));
    std::string err;
    const bool ok = doc.graph().regenerate(doc, &err);
    INFO(err);
    bool refused = false;
    for (const auto& w : doc.graph().warnings())
        if (w.second.find("walls not planar") != std::string::npos) refused = true;
    REQUIRE((!ok || refused));
}

TEST_CASE("fillet wedge recovers R30 on elliptical C neck", "[exactness][fillet][rung07]") {
    Document doc;
    FeatureGraph& g = doc.graph();

    Feature csk;
    csk.type = FeatureType::Sketch;
    csk.sketch = std::make_shared<Sketch>("C");
    add_c_profile(*csk.sketch);
    auto csk_id = g.add(std::move(csk));
    Feature cext;
    cext.type = FeatureType::Extrude;
    cext.params = {{"sketch", csk_id.str()},
                   {"distance", 10.0},
                   {"op", "new"},
                   {"end", "midplane"}};
    auto cext_id = g.add(std::move(cext));

    Feature hsk;
    hsk.type = FeatureType::Sketch;
    hsk.sketch = std::make_shared<Sketch>("Handle");
    hsk.sketch->add_line(22.0, 10.0, 80.0, 10.0);
    hsk.sketch->add_line(80.0, 10.0, 80.0, -10.0);
    hsk.sketch->add_line(80.0, -10.0, 22.0, -10.0);
    hsk.sketch->add_line(22.0, -10.0, 22.0, 10.0);
    auto hsk_id = g.add(std::move(hsk));
    Feature hext;
    hext.type = FeatureType::Extrude;
    hext.params = {{"sketch", hsk_id.str()},
                   {"distance", 6.0},
                   {"op", "fuse"},
                   {"end", "midplane"},
                   {"target", cext_id.str()}};
    g.add(std::move(hext));

    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* body = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(body != nullptr);
    REQUIRE(shape::is_valid(body->shape));
    const double v0 = shape::volume(body->shape);

    json necks = json::array();
    for (const auto& eid : body->subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge e = TopoDS::Edge(s);
        if (std::abs(edge_len(e) - 6.0) > 0.6) continue;
        const gp_Pnt m = edge_mid(e);
        if (std::abs(m.Y() - 10.0) <= 0.6 || std::abs(m.Y() + 10.0) <= 0.6) {
            if (m.X() > 15.0 && m.X() < 35.0) necks.push_back(eid.str());
        }
    }
    REQUIRE(necks.size() >= 2);

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet R30";
    fil.params = {{"target", cext_id.str()}, {"radius", 30.0}, {"edges", necks}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* after = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(after != nullptr);
    REQUIRE(shape::is_valid(after->shape));
    REQUIRE(shape::count(after->shape).solids == 1);
    const double dv = shape::volume(after->shape) - v0;
    WARN("C-neck R30 v0=" << v0 << " after=" << shape::volume(after->shape) << " dv=" << dv
                          << " edges=" << necks.size());
    CHECK(std::abs(dv) > 1.0);
    // Two Z-edges, analytic V_30 = 858. Clip/wedge must not leave ~half.
    CHECK(dv == Approx(858.0).margin(120.0));
    // Walk 7 A26: R30 on the 17° crotch left 2 T-junction 3MF edges (n=4,
    // 4 µm at z=±3). Fuzzy fuse must keep the mesh closed.
    sx::test::TmpFile mf("sx_c_neck_r30.3mf");
    std::string export_err;
    REQUIRE(interop::export_3mf(doc, mf.path, &export_err));
    INFO(export_err);
}

TEST_CASE("R30 mixed neck plus a long plate edge still wedges the neck",
          "[exactness][fillet][rung07]") {
    // Walk 7 A24: graph_add_fillet of both 6 mm crotches plus a long
    // handle-top edge used to refuse the whole set (limit 26) before
    // the void-wedge ran. Drop the extras; R30 still lands.
    // confirm-r24: tessellated crotch XY drift >1 mm still hit !neck
    // refuse; XY_ALIGN_MM is 5.0 so a 2.5 mm off-vertical 6 mm Z-edge
    // still wedges. confirm-r32 rematch covers a 10 mm C-generator pick.
    Document doc;
    FeatureGraph& g = doc.graph();

    Feature csk;
    csk.type = FeatureType::Sketch;
    csk.sketch = std::make_shared<Sketch>("C");
    add_c_profile(*csk.sketch);
    auto csk_id = g.add(std::move(csk));
    Feature cext;
    cext.type = FeatureType::Extrude;
    cext.params = {{"sketch", csk_id.str()},
                   {"distance", 10.0},
                   {"op", "new"},
                   {"end", "midplane"}};
    auto cext_id = g.add(std::move(cext));

    Feature hsk;
    hsk.type = FeatureType::Sketch;
    hsk.sketch = std::make_shared<Sketch>("Handle");
    hsk.sketch->add_line(22.0, 10.0, 80.0, 10.0);
    hsk.sketch->add_line(80.0, 10.0, 80.0, -10.0);
    hsk.sketch->add_line(80.0, -10.0, 22.0, -10.0);
    hsk.sketch->add_line(22.0, -10.0, 22.0, 10.0);
    auto hsk_id = g.add(std::move(hsk));
    Feature hext;
    hext.type = FeatureType::Extrude;
    hext.params = {{"sketch", hsk_id.str()},
                   {"distance", 6.0},
                   {"op", "fuse"},
                   {"end", "midplane"},
                   {"target", cext_id.str()}};
    g.add(std::move(hext));

    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* body = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(body != nullptr);
    const double v0 = shape::volume(body->shape);

    json mixed = json::array();
    json long_edge;
    for (const auto& eid : body->subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge e = TopoDS::Edge(s);
        const double len = edge_len(e);
        const gp_Pnt m = edge_mid(e);
        if (std::abs(len - 6.0) <= 0.6 &&
            (std::abs(m.Y() - 10.0) <= 0.6 || std::abs(m.Y() + 10.0) <= 0.6) &&
            m.X() > 15.0 && m.X() < 35.0) {
            mixed.push_back(eid.str());
        } else if (len > 40.0 && std::abs(m.Z()) < 0.6 && long_edge.is_null()) {
            long_edge = eid.str();
        }
    }
    REQUIRE(mixed.size() >= 2);
    REQUIRE_FALSE(long_edge.is_null());
    mixed.push_back(long_edge);

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet R30 mixed";
    fil.params = {{"target", cext_id.str()}, {"radius", 30.0}, {"edges", mixed}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* after = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(after != nullptr);
    REQUIRE(shape::is_valid(after->shape));
    const double dv = shape::volume(after->shape) - v0;
    WARN("mixed R30 dv=" << dv << " edges=" << mixed.size());
    CHECK(dv == Approx(858.0).margin(120.0));
}

void add_twelve_point(Sketch& sk, double cx, double cy, double af) {
    const double outer = af / std::sqrt(3.0);
    const double inner = (af * 0.5) / std::cos(15.0 * kPi / 180.0);
    std::array<std::array<double, 2>, 24> pts{};
    for (int k = 0; k < 24; ++k) {
        const double ang = static_cast<double>(k) * 15.0 * kPi / 180.0;
        const double radius = (k % 2) == 0 ? outer : inner;
        pts[static_cast<size_t>(k)] = {cx + std::cos(ang) * radius, cy + std::sin(ang) * radius};
    }
    for (int i = 0; i < 24; ++i) {
        const auto& a = pts[static_cast<size_t>(i)];
        const auto& b = pts[static_cast<size_t>((i + 23) % 24)];
        sk.add_line(a[0], a[1], b[0], b[1]);
    }
}

TEST_CASE("fillet R20 on 12-point ring neck stays valid", "[exactness][fillet][rung07]") {
    Document doc;
    FeatureGraph& g = doc.graph();

    Feature rsk;
    rsk.type = FeatureType::Sketch;
    rsk.sketch = std::make_shared<Sketch>("Ring");
    rsk.sketch->add_circle(240.0, 0.0, 16.5);
    add_twelve_point(*rsk.sketch, 240.0, 0.0, 25.0);
    auto rsk_id = g.add(std::move(rsk));
    Feature rext;
    rext.type = FeatureType::Extrude;
    rext.params = {{"sketch", rsk_id.str()},
                   {"distance", 10.0},
                   {"op", "new"},
                   {"end", "midplane"}};
    auto rext_id = g.add(std::move(rext));

    Feature hsk;
    hsk.type = FeatureType::Sketch;
    hsk.sketch = std::make_shared<Sketch>("Handle");
    hsk.sketch->add_line(80.0, 10.0, 226.876, 10.0);
    hsk.sketch->add_line(226.876, 10.0, 226.876, -10.0);
    hsk.sketch->add_line(226.876, -10.0, 80.0, -10.0);
    hsk.sketch->add_line(80.0, -10.0, 80.0, 10.0);
    auto hsk_id = g.add(std::move(hsk));
    Feature hext;
    hext.type = FeatureType::Extrude;
    hext.params = {{"sketch", hsk_id.str()},
                   {"distance", 6.0},
                   {"op", "fuse"},
                   {"end", "midplane"},
                   {"target", rext_id.str()}};
    g.add(std::move(hext));

    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* body = doc.body(g.feature(rext_id)->output_body);
    REQUIRE(body != nullptr);
    REQUIRE(shape::is_valid(body->shape));

    json necks = json::array();
    for (const auto& eid : body->subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape s = doc.resolve(eid);
        if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge e = TopoDS::Edge(s);
        if (std::abs(edge_len(e) - 6.0) > 0.6) continue;
        const gp_Pnt m = edge_mid(e);
        if (std::abs(std::abs(m.Y()) - 10.0) > 0.6) continue;
        if (m.X() > 220.0 && m.X() < 232.0) necks.push_back(eid.str());
    }
    REQUIRE(necks.size() >= 2);

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet R20";
    fil.params = {{"target", rext_id.str()}, {"radius", 20.0}, {"edges", necks}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* after = doc.body(g.feature(rext_id)->output_body);
    REQUIRE(after != nullptr);
    REQUIRE(shape::is_valid(after->shape));
    REQUIRE(shape::count(after->shape).solids == 1);
}

void add_af_hex(Sketch& sk, double cx, double cy, double af, double rot) {
    const double R = af / std::sqrt(3.0);
    std::array<std::array<double, 2>, 6> p{};
    for (int i = 0; i < 6; ++i) {
        const double a = rot + static_cast<double>(i) * kPi / 3.0;
        p[static_cast<size_t>(i)] = {cx + R * std::cos(a), cy + R * std::sin(a)};
    }
    for (int i = 0; i < 6; ++i) {
        const auto& a = p[static_cast<size_t>(i)];
        const auto& b = p[static_cast<size_t>((i + 1) % 6)];
        sk.add_line(a[0], a[1], b[0], b[1]);
    }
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

TEST_CASE("rung07 replica neck volume after R30 and R20", "[exactness][fillet][rung07][replica]") {
    Document doc;
    FeatureGraph& g = doc.graph();

    Feature csk;
    csk.type = FeatureType::Sketch;
    csk.sketch = std::make_shared<Sketch>("C");
    add_c_profile(*csk.sketch);
    auto csk_id = g.add(std::move(csk));
    Feature cext;
    cext.type = FeatureType::Extrude;
    cext.params = {{"sketch", csk_id.str()},
                   {"distance", 10.0},
                   {"op", "new"},
                   {"end", "midplane"}};
    auto cext_id = g.add(std::move(cext));

    Feature rsk;
    rsk.type = FeatureType::Sketch;
    rsk.sketch = std::make_shared<Sketch>("Ring");
    rsk.sketch->add_circle(240.0, 0.0, 16.5);
    add_af_hex(*rsk.sketch, 240.0, 0.0, 25.0, 0.0);
    add_af_hex(*rsk.sketch, 240.0, 0.0, 25.0, kPi / 6.0);
    auto rsk_id = g.add(std::move(rsk));
    Feature rext;
    rext.type = FeatureType::Extrude;
    rext.params = {{"sketch", rsk_id.str()},
                   {"distance", 10.0},
                   {"op", "fuse"},
                   {"end", "midplane"},
                   {"target", cext_id.str()}};
    g.add(std::move(rext));

    Feature hsk;
    hsk.type = FeatureType::Sketch;
    hsk.sketch = std::make_shared<Sketch>("Handle");
    hsk.sketch->add_line(22.944, 10.0, 226.876, 10.0);
    hsk.sketch->add_line(226.876, 10.0, 226.876, -10.0);
    hsk.sketch->add_line(226.876, -10.0, 22.944, -10.0);
    hsk.sketch->add_line(22.944, -10.0, 22.944, 10.0);
    auto hsk_id = g.add(std::move(hsk));
    Feature hext;
    hext.type = FeatureType::Extrude;
    hext.params = {{"sketch", hsk_id.str()},
                   {"distance", 6.0},
                   {"op", "fuse"},
                   {"end", "midplane"},
                   {"target", cext_id.str()}};
    g.add(std::move(hext));

    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* boss = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(boss != nullptr);
    const double v_boss = shape::volume(boss->shape);
    WARN("replica boss " << v_boss);

    json r30 = json::array();
    for (const auto& xy : {std::pair<double, double>{22.944, 10.0}, {23.929, -10.0}}) {
        json hits = closest_z_edge(doc, *boss, xy.first, xy.second, 6.0, 12.0);
        REQUIRE_FALSE(hits.empty());
        r30.push_back(hits.front());
    }
    REQUIRE(r30.size() >= 2);

    Feature f30;
    f30.type = FeatureType::Fillet;
    f30.name = "fillet R30";
    f30.params = {{"target", cext_id.str()}, {"radius", 30.0}, {"edges", r30}};
    g.add(std::move(f30));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* after30 = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(after30 != nullptr);
    const double v30 = shape::volume(after30->shape);
    WARN("replica after R30 " << v30 << " dv=" << (v30 - v_boss) << " edges=" << r30.size());

    json r20 = json::array();
    for (const auto& xy : {std::pair<double, double>{226.876, 10.0}, {226.876, -10.0}}) {
        json hits = closest_z_edge(doc, *after30, xy.first, xy.second, 6.0, 12.0);
        REQUIRE_FALSE(hits.empty());
        r20.push_back(hits.front());
    }
    REQUIRE(r20.size() >= 2);

    Feature f20;
    f20.type = FeatureType::Fillet;
    f20.name = "fillet R20";
    f20.params = {{"target", cext_id.str()}, {"radius", 20.0}, {"edges", r20}};
    g.add(std::move(f20));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* neck = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(neck != nullptr);
    const double v_neck = shape::volume(neck->shape);
    WARN("replica neck " << v_neck << " dv20=" << (v_neck - v30));
    // Rectangular west cap is a T-junction; R30 stays ~542. R20 is the Ø33
    // crotch and must land both edges (analytic 170).
    CHECK(v30 - v_boss > 400.0);
    CHECK(v_neck - v30 > 100.0);
    // Filled 4 µm T-junctions (walk A34 3MF 38979.7) must not blow V_NECK.
    // Warned 0.01 mm floor (was silent 0-fuzz) adds ~1 % vs 42733.
    CHECK(v_neck < 42733.0 * 1.02);
    sx::test::TmpFile mf("sx_rung07_replica_neck.3mf");
    std::string export_err;
    REQUIRE(interop::export_3mf(doc, mf.path, &export_err));
    INFO(export_err);
}

TEST_CASE("R30 rematches a nearby non-neck pick to the 6mm crotch",
          "[exactness][fillet][rung07]") {
    // Walk 7 A24 confirm-r32: `_z_edge_near` dir.z≥0.9 picked a 6 mm-ish
    // fragment that missed is_neck (XY drift), so graph_add_fillet died
    // as limit 26 and the UI retry echoed the same warning. Film
    // z_edges_near requires XY≤0.6 and R30 landed. Kernel rematch from
    // the pick XY must still wedge the handle-thick crotch, not refuse.
    Document doc;
    FeatureGraph& g = doc.graph();

    Feature csk;
    csk.type = FeatureType::Sketch;
    csk.sketch = std::make_shared<Sketch>("C");
    add_c_profile(*csk.sketch);
    auto csk_id = g.add(std::move(csk));
    Feature cext;
    cext.type = FeatureType::Extrude;
    cext.params = {{"sketch", csk_id.str()},
                   {"distance", 10.0},
                   {"op", "new"},
                   {"end", "midplane"}};
    auto cext_id = g.add(std::move(cext));

    Feature hsk;
    hsk.type = FeatureType::Sketch;
    hsk.sketch = std::make_shared<Sketch>("Handle");
    hsk.sketch->add_line(22.0, 10.0, 80.0, 10.0);
    hsk.sketch->add_line(80.0, 10.0, 80.0, -10.0);
    hsk.sketch->add_line(80.0, -10.0, 22.0, -10.0);
    hsk.sketch->add_line(22.0, -10.0, 22.0, 10.0);
    auto hsk_id = g.add(std::move(hsk));
    Feature hext;
    hext.type = FeatureType::Extrude;
    hext.params = {{"sketch", hsk_id.str()},
                   {"distance", 6.0},
                   {"op", "fuse"},
                   {"end", "midplane"},
                   {"target", cext_id.str()}};
    g.add(std::move(hext));

    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* body = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(body != nullptr);
    const double v0 = shape::volume(body->shape);

    json wrong = json::array();
    for (const auto& xy : {std::pair<double, double>{22.0, 10.0}, {22.0, -10.0}}) {
        std::string best;
        double best_d = 8.0;
        for (const auto& eid : body->subshape_ids.at(EntityKind::Edge)) {
            TopoDS_Shape s = doc.resolve(eid);
            if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) continue;
            const TopoDS_Edge e = TopoDS::Edge(s);
            const double len = edge_len(e);
            const gp_Pnt m = edge_mid(e);
            // Skip the real 6 mm handle necks; seed rematch from a nearby
            // non-neck (2 mm C stub or a short T-junction remnant).
            if (std::abs(len - 6.0) <= 0.6 &&
                (std::abs(m.Y() - 10.0) <= 0.6 || std::abs(m.Y() + 10.0) <= 0.6) &&
                m.X() > 15.0 && m.X() < 35.0)
                continue;
            const double d = std::hypot(m.X() - xy.first, m.Y() - xy.second);
            if (d < best_d) {
                best_d = d;
                best = eid.str();
            }
        }
        REQUIRE_FALSE(best.empty());
        wrong.push_back(best);
    }
    REQUIRE(wrong.size() >= 2);

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet R30 rematch";
    fil.params = {{"target", cext_id.str()}, {"radius", 30.0}, {"edges", wrong}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* after = doc.body(g.feature(cext_id)->output_body);
    REQUIRE(after != nullptr);
    REQUIRE(shape::is_valid(after->shape));
    const double dv = shape::volume(after->shape) - v0;
    WARN("rematch R30 dv=" << dv << " picks=" << wrong.size());
    CHECK(dv == Approx(858.0).margin(120.0));
    sx::test::TmpFile mf("sx_r30_rematch_neck.3mf");
    std::string export_err;
    REQUIRE(interop::export_3mf(doc, mf.path, &export_err));
    INFO(export_err);
}

TEST_CASE("fillet r=30 on a thick plate edge set is refused", "[fillet][rung03]") {
    // Rung-3 N8: r=30 on the z=30 face (corners + outline) must not apply.
    // Neck rematch / crumb-skip must not keep only the long verticals.
    Document doc;
    FeatureGraph& g = doc.graph();
    Feature sk;
    sk.type = FeatureType::Sketch;
    sk.sketch = std::make_shared<Sketch>("Plate");
    sk.sketch->add_line(-60.0, -60.0, 60.0, -60.0);
    sk.sketch->add_line(60.0, -60.0, 60.0, 60.0);
    sk.sketch->add_line(60.0, 60.0, -60.0, 60.0);
    sk.sketch->add_line(-60.0, 60.0, -60.0, -60.0);
    auto sk_id = g.add(std::move(sk));
    Feature ext;
    ext.type = FeatureType::Extrude;
    ext.params = {{"sketch", sk_id.str()},
                  {"distance", 30.0},
                  {"op", "new"},
                  {"end", "blind"}};
    auto ext_id = g.add(std::move(ext));
    std::string err;
    REQUIRE(g.regenerate(doc, &err));
    INFO(err);
    const Body* body = doc.body(g.feature(ext_id)->output_body);
    REQUIRE(body != nullptr);
    json ids = json::array();
    for (const auto& eid : body->subshape_ids.at(EntityKind::Edge)) ids.push_back(eid.str());
    REQUIRE(ids.size() >= 8);

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.name = "fillet r30";
    fil.params = {{"target", ext_id.str()}, {"radius", 30.0}, {"edges", ids}};
    g.add(std::move(fil));
    err.clear();
    REQUIRE_FALSE(g.regenerate(doc, &err));
    INFO(err);
    CHECK(err.find("limit") != std::string::npos);
}

