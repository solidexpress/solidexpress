#include <catch.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <utility>
#include <vector>

#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch_tools.hpp"
#include "sx/solver.hpp"

using namespace sx;
using namespace sx::sketch_tools;

TEST_CASE("fillet_corner rounds a perpendicular L", "[sketchtools]") {
    Sketch sk("FilletL");
    auto la = sk.add_line(0, 0, 10, 0);
    auto lb = sk.add_line(10, 0, 10, 10);
    size_t n_before = sk.entities().size();

    std::string arc_id = fillet_corner(sk, la.str(), lb.str(), 3.0);
    REQUIRE_FALSE(arc_id.empty());
    REQUIRE(sk.entities().size() == n_before + 1);

    EntityId aid = EntityId::from_string(arc_id);
    const SketchEntity* arc = sk.entity(aid);
    REQUIRE(arc != nullptr);
    REQUIRE(arc->type == SketchEntityType::Arc);
    REQUIRE(sk.param(arc->params[2]) == Approx(3.0).margin(1e-9));

    // Trimmed ends are 3 units from the old corner (10, 0).
    auto a_end = *sk.point_pos({la, PointRole::End});
    auto b_start = *sk.point_pos({lb, PointRole::Start});
    REQUIRE(std::hypot(a_end[0] - 10.0, a_end[1] - 0.0) == Approx(3.0).margin(1e-9));
    REQUIRE(std::hypot(b_start[0] - 10.0, b_start[1] - 0.0) == Approx(3.0).margin(1e-9));

    auto arc_s = *sk.point_pos({aid, PointRole::Start});
    auto arc_e = *sk.point_pos({aid, PointRole::End});
    auto dist = [](std::array<double, 2> p, std::array<double, 2> q) {
        return std::hypot(p[0] - q[0], p[1] - q[1]);
    };
    bool match =
        (dist(arc_s, a_end) < 1e-9 && dist(arc_e, b_start) < 1e-9) ||
        (dist(arc_s, b_start) < 1e-9 && dist(arc_e, a_end) < 1e-9);
    REQUIRE(match);
}

TEST_CASE("fillet_corner fails when lines do not touch", "[sketchtools]") {
    Sketch sk("NoTouch");
    auto la = sk.add_line(0, 0, 10, 0);
    auto lb = sk.add_line(10, 1, 10, 10);
    size_t n_before = sk.entities().size();

    std::string arc_id = fillet_corner(sk, la.str(), lb.str(), 2.0);
    REQUIRE(arc_id.empty());
    REQUIRE(sk.entities().size() == n_before);
}

TEST_CASE("fillet_corner fails when radius exceeds segment", "[sketchtools]") {
    Sketch sk("BigR");
    auto la = sk.add_line(0, 0, 10, 0);
    auto lb = sk.add_line(10, 0, 10, 10);
    size_t n_before = sk.entities().size();

    std::string arc_id = fillet_corner(sk, la.str(), lb.str(), 12.0);
    REQUIRE(arc_id.empty());
    REQUIRE(sk.entities().size() == n_before);
}

TEST_CASE("offset_entities offsets a line by +2", "[sketchtools]") {
    Sketch sk("OffLine");
    auto la = sk.add_line(0, 0, 10, 0);
    auto ids = offset_entities(sk, {la.str()}, 2.0);
    REQUIRE(ids.size() == 1);

    EntityId nid = EntityId::from_string(ids[0]);
    const SketchEntity* ne = sk.entity(nid);
    REQUIRE(ne != nullptr);
    REQUIRE(ne->type == SketchEntityType::Line);

    // Original untouched; left of +X is +Y, so offset line at y=2.
    auto o0 = *sk.point_pos({la, PointRole::Start});
    auto o1 = *sk.point_pos({la, PointRole::End});
    REQUIRE(o0[0] == Approx(0.0));
    REQUIRE(o0[1] == Approx(0.0));
    REQUIRE(o1[0] == Approx(10.0));
    REQUIRE(o1[1] == Approx(0.0));

    auto n0 = *sk.point_pos({nid, PointRole::Start});
    auto n1 = *sk.point_pos({nid, PointRole::End});
    REQUIRE(n0[0] == Approx(0.0).margin(1e-9));
    REQUIRE(n0[1] == Approx(2.0).margin(1e-9));
    REQUIRE(n1[0] == Approx(10.0).margin(1e-9));
    REQUIRE(n1[1] == Approx(2.0).margin(1e-9));
    REQUIRE(std::hypot(n0[0] - o0[0], n0[1] - o0[1]) == Approx(2.0).margin(1e-9));
    REQUIRE(std::hypot(n1[0] - o1[0], n1[1] - o1[1]) == Approx(2.0).margin(1e-9));
}

TEST_CASE("offset_entities offsets circles with Concentric and Diameter",
          "[sketchtools][rung03]") {
    Sketch sk("OffCirc");
    auto c = sk.add_circle(0, 0, 35);

    auto inward = offset_entities(sk, {c.str()}, -5.0);
    REQUIRE(inward.size() == 1);
    EntityId nid = EntityId::from_string(inward[0]);
    const SketchEntity* ne = sk.entity(nid);
    REQUIRE(ne->type == SketchEntityType::Circle);
    REQUIRE(sk.param(ne->params[0]) == Approx(0.0));
    REQUIRE(sk.param(ne->params[1]) == Approx(0.0));
    REQUIRE(sk.param(ne->params[2]) == Approx(30.0).margin(1e-9));
    REQUIRE(sk.param(sk.entity(c)->params[2]) == Approx(35.0));

    bool has_concentric = false;
    bool has_diameter = false;
    for (const auto& con : sk.constraints()) {
        if (con.type == ConstraintType::Concentric && con.refs.size() >= 2) {
            if ((con.refs[0].entity == nid && con.refs[1].entity == c) ||
                (con.refs[1].entity == nid && con.refs[0].entity == c)) {
                has_concentric = true;
            }
        }
        if (con.type == ConstraintType::Distance && con.refs.size() >= 2 &&
            ((con.refs[0].entity == nid && con.refs[1].entity == c) ||
             (con.refs[1].entity == nid && con.refs[0].entity == c)) &&
            con.driving) {
            has_diameter = std::abs(con.value + 5.0) < 1e-9 || std::abs(con.value - 5.0) < 1e-9;
        }
    }
    REQUIRE(has_concentric);
    REQUIRE(has_diameter);

    auto outward = offset_entities(sk, {c.str()}, 5.0);
    REQUIRE(outward.size() == 1);
    EntityId oid = EntityId::from_string(outward[0]);
    REQUIRE(sk.param(sk.entity(oid)->params[2]) == Approx(40.0).margin(1e-9));

    size_t n_before = sk.entities().size();
    REQUIRE(offset_entities(sk, {c.str()}, -35.0).empty());
    REQUIRE(offset_entities(sk, {c.str()}, -40.0).empty());
    REQUIRE(offset_entities(sk, {c.str()}, 0.0).empty());
    REQUIRE(sk.entities().size() == n_before);
}

TEST_CASE("offset_entities offsets arcs with Concentric and Radius",
          "[sketchtools][rung07]") {
    Sketch sk("OffArc");
    const double pi = 3.14159265358979323846;
    auto a = sk.add_arc(0, 0, 30.0, 0.0, pi / 2.0);

    auto outward = offset_entities(sk, {a.str()}, 5.0);
    REQUIRE(outward.size() == 1);
    EntityId nid = EntityId::from_string(outward[0]);
    const SketchEntity* ne = sk.entity(nid);
    REQUIRE(ne != nullptr);
    REQUIRE(ne->type == SketchEntityType::Arc);
    REQUIRE(sk.param(ne->params[0]) == Approx(0.0));
    REQUIRE(sk.param(ne->params[1]) == Approx(0.0));
    REQUIRE(sk.param(ne->params[2]) == Approx(35.0).margin(1e-9));
    REQUIRE(sk.param(ne->params[3]) == Approx(0.0).margin(1e-9));
    REQUIRE(sk.param(ne->params[4]) == Approx(pi / 2.0).margin(1e-9));
    REQUIRE(sk.param(sk.entity(a)->params[2]) == Approx(30.0));

    bool has_concentric = false;
    bool has_radius = false;
    for (const auto& con : sk.constraints()) {
        if (con.type == ConstraintType::Concentric && con.refs.size() >= 2) {
            if ((con.refs[0].entity == nid && con.refs[1].entity == a) ||
                (con.refs[1].entity == nid && con.refs[0].entity == a)) {
                has_concentric = true;
            }
        }
        if (con.type == ConstraintType::Distance && con.refs.size() >= 2 &&
            ((con.refs[0].entity == nid && con.refs[1].entity == a) ||
             (con.refs[1].entity == nid && con.refs[0].entity == a)) &&
            con.driving) {
            has_radius = std::abs(con.value - 5.0) < 1e-9;
        }
    }
    REQUIRE(has_concentric);
    REQUIRE(has_radius);

    auto inward = offset_entities(sk, {a.str()}, -5.0);
    REQUIRE(inward.size() == 1);
    EntityId iid = EntityId::from_string(inward[0]);
    REQUIRE(sk.param(sk.entity(iid)->params[2]) == Approx(25.0).margin(1e-9));

    size_t n_before = sk.entities().size();
    REQUIRE(offset_entities(sk, {a.str()}, -30.0).empty());
    REQUIRE(offset_entities(sk, {a.str()}, 0.0).empty());
    REQUIRE(sk.entities().size() == n_before);
}

TEST_CASE("trim_entity shortens horizontal at cross near right end",
          "[sketchtools][trim]") {
    Sketch sk("TrimCross");
    auto h = sk.add_line(0, 0, 10, 0);
    auto v = sk.add_line(5, -5, 5, 5);
    size_t n_before = sk.entities().size();

    REQUIRE(trim_entity(sk, h.str(), 8.0, 0.0));
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.entity(h) != nullptr);

    auto start = *sk.point_pos({h, PointRole::Start});
    auto end = *sk.point_pos({h, PointRole::End});
    REQUIRE(start[0] == Approx(0.0).margin(1e-9));
    REQUIRE(start[1] == Approx(0.0).margin(1e-9));
    REQUIRE(end[0] == Approx(5.0).margin(1e-9));
    REQUIRE(end[1] == Approx(0.0).margin(1e-9));
    // Vertical unchanged.
    auto vs = *sk.point_pos({v, PointRole::Start});
    REQUIRE(vs[0] == Approx(5.0));
}

TEST_CASE("trim_entity splits line crossed by two parallels",
          "[sketchtools][trim]") {
    Sketch sk("TrimMid");
    auto h = sk.add_line(0, 0, 10, 0);
    sk.add_line(3, -2, 3, 2);
    sk.add_line(7, -2, 7, 2);
    size_t n_before = sk.entities().size();

    REQUIRE(trim_entity(sk, h.str(), 5.0, 0.0));
    // Original removed, two remnants added → +1 entity.
    REQUIRE(sk.entities().size() == n_before + 1);
    REQUIRE(sk.entity(h) == nullptr);

    std::vector<const SketchEntity*> remnants;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Line) {
            auto p0 = *sk.point_pos({e.id, PointRole::Start});
            auto p1 = *sk.point_pos({e.id, PointRole::End});
            // Horizontal remnants only (y≈0 both ends, length < 10).
            if (std::abs(p0[1]) < 1e-9 && std::abs(p1[1]) < 1e-9 &&
                std::abs(p1[0] - p0[0]) < 9.5)
                remnants.push_back(&e);
        }
    }
    REQUIRE(remnants.size() == 2);

    auto span_x = [&](const SketchEntity* e) {
        double x0 = sk.param(e->params[0]);
        double x1 = sk.param(e->params[2]);
        return std::make_pair(std::min(x0, x1), std::max(x0, x1));
    };
    auto a = span_x(remnants[0]);
    auto b = span_x(remnants[1]);
    // One segment [0,3], one [7,10]; gap between the parallels.
    bool gap_ok =
        (std::abs(a.first - 0.0) < 1e-9 && std::abs(a.second - 3.0) < 1e-9 &&
         std::abs(b.first - 7.0) < 1e-9 && std::abs(b.second - 10.0) < 1e-9) ||
        (std::abs(b.first - 0.0) < 1e-9 && std::abs(b.second - 3.0) < 1e-9 &&
         std::abs(a.first - 7.0) < 1e-9 && std::abs(a.second - 10.0) < 1e-9);
    REQUIRE(gap_ok);
}

TEST_CASE("trim_entity splits line at a 3-point arc diameter",
          "[sketchtools][trim]") {
    Sketch sk("TrimArcDiam");
    auto h = sk.add_line(30, 210, 30, 60);
    sk.add_constraint(ConstraintType::Vertical, {{h, PointRole::Self}});
    auto r10 = sk.add_arc(20, 210, 10, 0.0, 1.57079632679);
    sk.add_constraint(ConstraintType::Coincident,
                      {{h, PointRole::Start}, {r10, PointRole::Start}});
    // Eastern semicircle: CCW from (30,130) to (30,170) through (50,150).
    const double pi = std::acos(-1.0);
    sk.add_arc(30, 150, 20, -pi / 2.0, pi / 2.0);
    size_t n_before = sk.entities().size();

    REQUIRE(trim_entity(sk, h.str(), 30.0, 150.0));
    REQUIRE(sk.entities().size() == n_before + 1);
    REQUIRE(sk.entity(h) == nullptr);

    std::vector<std::pair<double, double>> segs;
    int vertical_remnants = 0;
    int r10_kept = 0;
    for (const auto& e : sk.entities()) {
        if (e.type != SketchEntityType::Line) continue;
        double x0 = sk.param(e.params[0]);
        double y0 = sk.param(e.params[1]);
        double x1 = sk.param(e.params[2]);
        double y1 = sk.param(e.params[3]);
        if (std::abs(x0 - 30.0) > 1e-6 || std::abs(x1 - 30.0) > 1e-6) continue;
        segs.push_back(std::minmax(y0, y1));
        bool is_v = false;
        for (const auto& c : sk.constraints()) {
            if (c.type != ConstraintType::Vertical) continue;
            for (const auto& r : c.refs)
                if (r.entity == e.id && r.role == PointRole::Self) is_v = true;
        }
        if (is_v) ++vertical_remnants;
        for (const auto& c : sk.constraints()) {
            if (c.type != ConstraintType::Coincident) continue;
            bool on_line = false;
            bool on_r10 = false;
            for (const auto& r : c.refs) {
                if (r.entity == e.id) on_line = true;
                if (r.entity == r10) on_r10 = true;
            }
            if (on_line && on_r10) ++r10_kept;
        }
    }
    REQUIRE(segs.size() == 2);
    std::sort(segs.begin(), segs.end());
    REQUIRE(segs[0].first == Approx(60.0).margin(1e-6));
    REQUIRE(segs[0].second == Approx(130.0).margin(1e-6));
    REQUIRE(segs[1].first == Approx(170.0).margin(1e-6));
    REQUIRE(segs[1].second == Approx(210.0).margin(1e-6));
    REQUIRE(vertical_remnants == 2);
    REQUIRE(r10_kept == 1);
}

TEST_CASE("trim_entity returns false with no intersections",
          "[sketchtools][trim]") {
    Sketch sk("TrimNone");
    auto h = sk.add_line(0, 0, 10, 0);
    sk.add_line(0, 5, 10, 5);  // parallel, no intersection
    size_t n_before = sk.entities().size();
    uint64_t rev = sk.revision();

    REQUIRE_FALSE(trim_entity(sk, h.str(), 5.0, 0.0));
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.revision() == rev);
    auto s = *sk.point_pos({h, PointRole::Start});
    auto e = *sk.point_pos({h, PointRole::End});
    REQUIRE(s[0] == Approx(0.0));
    REQUIRE(e[0] == Approx(10.0));
}

TEST_CASE("trim_entity opens gap on line through circle", "[sketchtools][trim]") {
    Sketch sk("TrimLineCirc");
    auto h = sk.add_line(-10, 0, 10, 0);
    sk.add_circle(0, 0, 5);
    size_t n_before = sk.entities().size();

    // Pick inside the circle → remove middle chord between intersections.
    REQUIRE(trim_entity(sk, h.str(), 0.0, 0.0));
    REQUIRE(sk.entities().size() == n_before + 1);
    REQUIRE(sk.entity(h) == nullptr);

    std::vector<std::pair<double, double>> segs;
    for (const auto& e : sk.entities()) {
        if (e.type != SketchEntityType::Line) continue;
        double x0 = sk.param(e.params[0]);
        double y0 = sk.param(e.params[1]);
        double x1 = sk.param(e.params[2]);
        double y1 = sk.param(e.params[3]);
        if (std::abs(y0) > 1e-6 || std::abs(y1) > 1e-6) continue;
        segs.push_back(std::minmax(x0, x1));
    }
    REQUIRE(segs.size() == 2);
    std::sort(segs.begin(), segs.end());
    REQUIRE(segs[0].first == Approx(-10.0).margin(1e-9));
    REQUIRE(segs[0].second == Approx(-5.0).margin(1e-9));
    REQUIRE(segs[1].first == Approx(5.0).margin(1e-9));
    REQUIRE(segs[1].second == Approx(10.0).margin(1e-9));
}

TEST_CASE("trim_entity replaces circle with remaining arc",
          "[sketchtools][trim]") {
    Sketch sk("TrimCirc");
    auto c = sk.add_circle(0, 0, 5);
    // Two vertical chords → four intersections; pick near +X (angle 0).
    sk.add_line(-2, -10, -2, 10);
    sk.add_line(2, -10, 2, 10);
    size_t n_before = sk.entities().size();

    REQUIRE(trim_entity(sk, c.str(), 5.0, 0.0));
    REQUIRE(sk.entities().size() == n_before);  // circle → arc (same count)
    REQUIRE(sk.entity(c) == nullptr);

    const SketchEntity* arc = nullptr;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Arc) {
            arc = &e;
            break;
        }
    }
    REQUIRE(arc != nullptr);
    REQUIRE(sk.param(arc->params[0]) == Approx(0.0).margin(1e-9));
    REQUIRE(sk.param(arc->params[1]) == Approx(0.0).margin(1e-9));
    REQUIRE(sk.param(arc->params[2]) == Approx(5.0).margin(1e-9));

    // Removed the short east arc between the two +X-side hits; remaining is long.
    double sa = sk.param(arc->params[3]);
    double ea = sk.param(arc->params[4]);
    double sweep = ea - sa;
    while (sweep < 0) sweep += 2.0 * 3.14159265358979323846;
    REQUIRE(sweep > 3.14159265358979323846);  // more than half remains
}

TEST_CASE("trim_entity keeps the quarter circle against two construction lines",
          "[sketchtools][trim]") {
    Sketch sk("TrimConstrElbow");
    auto hx = sk.add_line(0, 0, 40, 0);
    auto hy = sk.add_line(0, 0, 0, 40);
    sk.set_construction(hx, true);
    sk.set_construction(hy, true);
    auto c = sk.add_circle(15, 15, 15);

    // Outer pick (away from the corner). The kept arc is the inner quarter.
    REQUIRE(trim_entity(sk, c.str(), 30.0, 15.0));
    REQUIRE(sk.entity(c) == nullptr);
    REQUIRE(sk.entity(hx) != nullptr);
    REQUIRE(sk.entity(hy) != nullptr);
    REQUIRE(sk.is_construction(hx));
    REQUIRE(sk.is_construction(hy));

    const SketchEntity* arc = nullptr;
    int arcs = 0;
    int lines = 0;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Arc) {
            arc = &e;
            ++arcs;
        } else if (e.type == SketchEntityType::Line) {
            ++lines;
        }
    }
    REQUIRE(arcs == 1);
    REQUIRE(lines == 2);
    REQUIRE(arc != nullptr);
    REQUIRE(sk.param(arc->params[2]) == Approx(15.0).margin(1e-6));

    double sa = sk.param(arc->params[3]);
    double ea = sk.param(arc->params[4]);
    double sweep = ea - sa;
    while (sweep < 0) sweep += 2.0 * 3.14159265358979323846;
    REQUIRE(sweep == Approx(3.14159265358979323846 / 2.0).margin(3.14159265358979323846 / 180.0));

    auto at = [&](double ang) {
        return std::pair<double, double>{
            sk.param(arc->params[0]) + 15.0 * std::cos(ang),
            sk.param(arc->params[1]) + 15.0 * std::sin(ang)};
    };
    auto p0 = at(sa);
    auto p1 = at(ea);
    auto near = [](std::pair<double, double> p, double x, double y) {
        return std::hypot(p.first - x, p.second - y) < 1e-4;
    };
    bool ends = (near(p0, 15, 0) && near(p1, 0, 15)) || (near(p0, 0, 15) && near(p1, 15, 0));
    REQUIRE(ends);
}

TEST_CASE("trim_entity ignores a construction line when a solid line already cuts",
          "[sketchtools][trim]") {
    Sketch sk("TrimSolidWins");
    auto c = sk.add_circle(0, 0, 10);
    sk.add_line(-20, 0, 20, 0);
    auto v = sk.add_line(0, -20, 0, 20);
    sk.set_construction(v, true);

    REQUIRE(trim_entity(sk, c.str(), 0.0, 10.0));
    const SketchEntity* arc = nullptr;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Arc) arc = &e;
    }
    REQUIRE(arc != nullptr);
    REQUIRE(sk.param(arc->params[2]) == Approx(10.0).margin(1e-6));
    double sa = sk.param(arc->params[3]);
    double ea = sk.param(arc->params[4]);
    double sweep = ea - sa;
    while (sweep < 0) sweep += 2.0 * 3.14159265358979323846;
    REQUIRE(sweep == Approx(3.14159265358979323846).margin(1e-3));
    REQUIRE(sk.is_construction(v));
}

TEST_CASE("extend_entity lengthens line to perpendicular ahead",
          "[sketchtools][extend]") {
    Sketch sk("ExtAhead");
    auto h = sk.add_line(0, 0, 5, 0);
    sk.add_line(10, -5, 10, 5);
    size_t n_before = sk.entities().size();

    REQUIRE(extend_entity(sk, h.str(), 4.5, 0.0));
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.entity(h) != nullptr);

    auto start = *sk.point_pos({h, PointRole::Start});
    auto end = *sk.point_pos({h, PointRole::End});
    REQUIRE(start[0] == Approx(0.0).margin(1e-9));
    REQUIRE(start[1] == Approx(0.0).margin(1e-9));
    REQUIRE(end[0] == Approx(10.0).margin(1e-9));
    REQUIRE(end[1] == Approx(0.0).margin(1e-9));
}

TEST_CASE("extend_entity returns false with nothing ahead",
          "[sketchtools][extend]") {
    Sketch sk("ExtNone");
    auto h = sk.add_line(0, 0, 5, 0);
    sk.add_line(0, 5, 10, 5);  // parallel, no intersection
    size_t n_before = sk.entities().size();
    uint64_t rev = sk.revision();

    REQUIRE_FALSE(extend_entity(sk, h.str(), 4.5, 0.0));
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.revision() == rev);
    auto s = *sk.point_pos({h, PointRole::Start});
    auto e = *sk.point_pos({h, PointRole::End});
    REQUIRE(s[0] == Approx(0.0));
    REQUIRE(e[0] == Approx(5.0));
}

TEST_CASE("extend_entity picks nearest endpoint (extends start)",
          "[sketchtools][extend]") {
    Sketch sk("ExtStart");
    auto h = sk.add_line(5, 0, 10, 0);
    sk.add_line(0, -5, 0, 5);  // ahead of the start end
    size_t n_before = sk.entities().size();

    // Pick near start → extend start leftward to x=0.
    REQUIRE(extend_entity(sk, h.str(), 5.2, 0.0));
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.entity(h) != nullptr);

    auto start = *sk.point_pos({h, PointRole::Start});
    auto end = *sk.point_pos({h, PointRole::End});
    REQUIRE(start[0] == Approx(0.0).margin(1e-9));
    REQUIRE(start[1] == Approx(0.0).margin(1e-9));
    REQUIRE(end[0] == Approx(10.0).margin(1e-9));
    REQUIRE(end[1] == Approx(0.0).margin(1e-9));
}

TEST_CASE("pattern_entities copies line with dx=15 count=3",
          "[sketchtools][skpattern]") {
    Sketch sk("PatLine");
    auto la = sk.add_line(0, 0, 10, 0);
    size_t n_before = sk.entities().size();

    auto ids = pattern_entities(sk, {la.str()}, 15.0, 0.0, 3);
    REQUIRE(ids.size() == 2);
    REQUIRE(sk.entities().size() == n_before + 2);

    // Original untouched.
    auto o0 = *sk.point_pos({la, PointRole::Start});
    auto o1 = *sk.point_pos({la, PointRole::End});
    REQUIRE(o0[0] == Approx(0.0));
    REQUIRE(o0[1] == Approx(0.0));
    REQUIRE(o1[0] == Approx(10.0));
    REQUIRE(o1[1] == Approx(0.0));

    EntityId c1 = EntityId::from_string(ids[0]);
    EntityId c2 = EntityId::from_string(ids[1]);
    auto a0 = *sk.point_pos({c1, PointRole::Start});
    auto a1 = *sk.point_pos({c1, PointRole::End});
    REQUIRE(a0[0] == Approx(15.0).margin(1e-9));
    REQUIRE(a0[1] == Approx(0.0).margin(1e-9));
    REQUIRE(a1[0] == Approx(25.0).margin(1e-9));
    REQUIRE(a1[1] == Approx(0.0).margin(1e-9));

    auto b0 = *sk.point_pos({c2, PointRole::Start});
    auto b1 = *sk.point_pos({c2, PointRole::End});
    REQUIRE(b0[0] == Approx(30.0).margin(1e-9));
    REQUIRE(b0[1] == Approx(0.0).margin(1e-9));
    REQUIRE(b1[0] == Approx(40.0).margin(1e-9));
    REQUIRE(b1[1] == Approx(0.0).margin(1e-9));
}

TEST_CASE("pattern_entities copies circle with dy=10 count=2",
          "[sketchtools][skpattern]") {
    Sketch sk("PatCirc");
    auto c = sk.add_circle(1, 2, 5);
    size_t n_before = sk.entities().size();

    auto ids = pattern_entities(sk, {c.str()}, 0.0, 10.0, 2);
    REQUIRE(ids.size() == 1);
    REQUIRE(sk.entities().size() == n_before + 1);

    REQUIRE(sk.param(sk.entity(c)->params[0]) == Approx(1.0));
    REQUIRE(sk.param(sk.entity(c)->params[1]) == Approx(2.0));
    REQUIRE(sk.param(sk.entity(c)->params[2]) == Approx(5.0));

    EntityId nid = EntityId::from_string(ids[0]);
    const SketchEntity* ne = sk.entity(nid);
    REQUIRE(ne != nullptr);
    REQUIRE(ne->type == SketchEntityType::Circle);
    REQUIRE(sk.param(ne->params[0]) == Approx(1.0).margin(1e-9));
    REQUIRE(sk.param(ne->params[1]) == Approx(12.0).margin(1e-9));
    REQUIRE(sk.param(ne->params[2]) == Approx(5.0).margin(1e-9));
}

TEST_CASE("pattern_entities count=1 leaves sketch unchanged",
          "[sketchtools][skpattern]") {
    Sketch sk("PatOne");
    auto la = sk.add_line(0, 0, 10, 0);
    size_t n_before = sk.entities().size();
    uint64_t rev = sk.revision();

    auto ids = pattern_entities(sk, {la.str()}, 15.0, 0.0, 1);
    REQUIRE(ids.empty());
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.revision() == rev);
}

TEST_CASE("pattern_entities propagates construction flag",
          "[sketchtools][skpattern]") {
    Sketch sk("PatConstr");
    auto la = sk.add_line(0, 0, 5, 0);
    sk.set_construction(la, true);

    auto ids = pattern_entities(sk, {la.str()}, 10.0, 0.0, 2);
    REQUIRE(ids.size() == 1);
    EntityId nid = EntityId::from_string(ids[0]);
    REQUIRE(sk.is_construction(nid));
    REQUIRE(sk.entity(nid)->type == SketchEntityType::Line);
}

namespace {
constexpr double kPi = 3.14159265358979323846;
constexpr double kSpannerDeg = 17.0 * kPi / 180.0;

std::array<double, 2> spanner_world(double xp, double yp) {
    return {xp * std::cos(kSpannerDeg) - yp * std::sin(kSpannerDeg),
            xp * std::sin(kSpannerDeg) + yp * std::cos(kSpannerDeg)};
}

double spanner_x_jaw() {
    return -25.0 * std::sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5));
}

const SketchEntity* first_of(const Sketch& sk, SketchEntityType t) {
    for (const auto& e : sk.entities()) {
        if (e.type == t) return &e;
    }
    return nullptr;
}
}  // namespace

TEST_CASE("trim_entity replaces ellipse with remaining elliptical arc",
          "[sketchtools][trim][rung07]") {
    Sketch sk("TrimEllipse");
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kSpannerDeg + kPi * 0.5);
    const double xj = spanner_x_jaw();
    auto o_hi = spanner_world(xj, 12.5);
    auto o_lo = spanner_world(xj, -12.5);
    auto i_hi = spanner_world(xj + 20.0, 12.5);
    auto i_lo = spanner_world(xj + 20.0, -12.5);
    sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    auto pick = spanner_world(-25.0, 0.0);
    size_t n_before = sk.entities().size();

    REQUIRE(trim_entity(sk, ell.str(), pick[0], pick[1]));
    REQUIRE(sk.entity(ell) == nullptr);
    REQUIRE(sk.entities().size() == n_before);
    const SketchEntity* arc = first_of(sk, SketchEntityType::EllipticalArc);
    REQUIRE(arc != nullptr);
    auto ax = sk.ellipse_axes(arc->id);
    REQUIRE(ax.has_value());
    REQUIRE((*ax)[2] == Approx(27.5).margin(1e-6));
    REQUIRE((*ax)[3] == Approx(25.0).margin(1e-6));
    double sa = sk.param(arc->params[5]);
    double ea = sk.param(arc->params[6]);
    double sweep = ea - sa;
    while (sweep < 0) sweep += 2.0 * kPi;
    REQUIRE(sweep > kPi);
}

TEST_CASE("trim_entity shortens a line that crosses an ellipse",
          "[sketchtools][trim][rung07]") {
    Sketch sk("LineVsEllipse");
    sk.add_ellipse(0.0, 0.0, 10.0, 5.0, 0.0);
    auto ln = sk.add_line(-20.0, 0.0, 20.0, 0.0);
    REQUIRE(trim_entity(sk, ln.str(), 0.0, 0.0));
    REQUIRE(sk.entity(ln) == nullptr);
    int lines = 0;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Line) ++lines;
    }
    REQUIRE(lines == 2);
}

TEST_CASE("trim_entity on an uncut ellipse returns false",
          "[sketchtools][trim][rung07]") {
    Sketch sk("NoCut");
    auto ell = sk.add_ellipse(0.0, 0.0, 10.0, 5.0, 0.0);
    size_t n_before = sk.entities().size();
    REQUIRE_FALSE(trim_entity(sk, ell.str(), 10.0, 0.0));
    REQUIRE(sk.entities().size() == n_before);
    REQUIRE(sk.entity(ell) != nullptr);
    REQUIRE(sk.entity(ell)->type == SketchEntityType::Ellipse);
}

TEST_CASE("trim_entity does not collapse a handle that already meets the ellipse",
          "[sketchtools][trim][rung07]") {
    Sketch sk("HandleNoCollapse");
    const double deg = 17.0 * 3.14159265358979323846 / 180.0;
    sk.add_ellipse(0.0, 0.0, 27.5, 25.0, deg + 3.14159265358979323846 * 0.5);
    sk.add_circle(240.0, 0.0, 16.5);
    auto ln = sk.add_line(22.944, 10.0, 226.876, 10.0);
    REQUIRE_FALSE(trim_entity(sk, ln.str(), 18.0, 10.0));
    REQUIRE(sk.entity(ln) != nullptr);
    CHECK(sk.param(sk.entity(ln)->params[0]) == Approx(22.944).margin(1e-6));
    CHECK(sk.param(sk.entity(ln)->params[2]) == Approx(226.876).margin(1e-6));
}

TEST_CASE("trim_entity still cuts a strip whose overflow end drifted",
          "[sketchtools][trim][rung07][overflow]") {
    Sketch sk("HandleDriftTrim");
    const double deg = 17.0 * 3.14159265358979323846 / 180.0;
    sk.add_ellipse(0.0, 0.0, 27.5, 25.0, deg + 3.14159265358979323846 * 0.5);
    sk.add_circle(240.0, 0.0, 16.5);
    auto ln = sk.add_line(20.0, 10.0, 226.876, 10.0);
    REQUIRE(trim_entity(sk, ln.str(), 18.0, 10.0));
    REQUIRE(sk.entity(ln) != nullptr);
    auto x0 = sk.param(sk.entity(ln)->params[0]);
    auto x1 = sk.param(sk.entity(ln)->params[2]);
    double left = std::min(x0, x1);
    CHECK(left == Approx(22.944).margin(0.4));
}

TEST_CASE("point-on-ellipse Self survives trim to a live elliptical arc",
          "[sketchtools][trim][rung07][solver]") {
    Sketch sk("JawOnArc");
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kSpannerDeg + kPi * 0.5);
    const double xj = spanner_x_jaw();
    auto o_hi = spanner_world(xj, 12.5);
    auto o_lo = spanner_world(xj, -12.5);
    auto i_hi = spanner_world(xj + 20.0, 12.5);
    auto i_lo = spanner_world(xj + 20.0, -12.5);
    auto jaw = sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    sk.add_constraint(ConstraintType::Coincident,
                      {{jaw, PointRole::Start}, {ell, PointRole::Self}});
    auto pick = spanner_world(-25.0, 0.0);
    REQUIRE(trim_entity(sk, ell.str(), pick[0], pick[1]));
    REQUIRE(sk.entity(ell) == nullptr);
    const SketchEntity* arc = first_of(sk, SketchEntityType::EllipticalArc);
    REQUIRE(arc != nullptr);
    bool on_arc = false;
    for (const auto& c : sk.constraints()) {
        if (c.type != ConstraintType::Coincident || c.refs.size() < 2) continue;
        bool jaw_end = (c.refs[0].entity == jaw && c.refs[0].role == PointRole::Start)
            || (c.refs[1].entity == jaw && c.refs[1].role == PointRole::Start);
        bool arc_self = (c.refs[0].entity == arc->id && c.refs[0].role == PointRole::Self)
            || (c.refs[1].entity == arc->id && c.refs[1].role == PointRole::Self);
        if (jaw_end && arc_self) on_arc = true;
    }
    CHECK(on_arc);
    auto solver = make_planegcs_backend();
    auto result = solver->solve(sk);
    REQUIRE(result.ok());
    auto start = *sk.point_pos({jaw, PointRole::Start});
    CHECK(start[0] == Approx(o_hi[0]).margin(0.2));
    CHECK(start[1] == Approx(o_hi[1]).margin(0.2));
}

TEST_CASE("handle coincident on live elliptical_arc survives trim and re-solve",
          "[sketchtools][trim][rung07][solver]") {
    Sketch sk("A18WestArc");
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kSpannerDeg + kPi * 0.5);
    auto pin = sk.add_point(0.0, 0.0);
    sk.add_constraint(ConstraintType::Fix, {{pin, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{ell, PointRole::Center}, {pin, PointRole::Self}});
    // Axis vertices are not arc start/end. Pin the curve with points-on-Self
    // so trim remaps them onto the remaining elliptical arc.
    auto maj_xy = *sk.point_pos({ell, PointRole::Start});
    auto min_xy = *sk.point_pos({ell, PointRole::MinorStart});
    auto pmaj = sk.add_point(maj_xy[0], maj_xy[1]);
    auto pmin = sk.add_point(min_xy[0], min_xy[1]);
    sk.add_constraint(ConstraintType::Fix, {{pmaj, PointRole::Self}});
    sk.add_constraint(ConstraintType::Fix, {{pmin, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{pmaj, PointRole::Self}, {ell, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{pmin, PointRole::Self}, {ell, PointRole::Self}});
    const double xj = spanner_x_jaw();
    auto o_hi = spanner_world(xj, 12.5);
    auto o_lo = spanner_world(xj, -12.5);
    auto i_hi = spanner_world(xj + 20.0, 12.5);
    auto i_lo = spanner_world(xj + 20.0, -12.5);
    auto jaw_hi = sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    auto jaw_lo = sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    sk.add_constraint(ConstraintType::Coincident,
                      {{jaw_hi, PointRole::Start}, {ell, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{jaw_lo, PointRole::Start}, {ell, PointRole::Self}});
    auto pick = spanner_world(-25.0, 0.0);
    REQUIRE(trim_entity(sk, ell.str(), pick[0], pick[1]));
    const SketchEntity* arc = first_of(sk, SketchEntityType::EllipticalArc);
    REQUIRE(arc != nullptr);
    EntityId arc_id = arc->id;

    auto cl = sk.add_line(-40.0, 0.0, 80.0, 0.0);
    sk.set_construction(cl, true);
    sk.add_constraint(ConstraintType::Fix, {{cl, PointRole::Self}});
    auto hi = sk.add_line(18.0, 10.0, 226.876, 10.0);
    sk.add_constraint(ConstraintType::Horizontal, {{hi, PointRole::Self}});
    sk.add_constraint(ConstraintType::Distance,
                      {{hi, PointRole::Start}, {cl, PointRole::Self}}, 10.0);
    sk.add_constraint(ConstraintType::Coincident,
                      {{hi, PointRole::Start}, {arc_id, PointRole::Self}});
    REQUIRE(trim_entity(sk, hi.str(), 18.0, 10.0));

    auto solver = make_planegcs_backend();
    auto first = solver->solve(sk);
    INFO("first status=" << static_cast<int>(first.status) << " residual=" << first.residual
                         << " dofs=" << first.dofs);
    REQUIRE(first.ok());
    auto left = [&]() {
        const SketchEntity* e = sk.entity(hi);
        REQUIRE(e != nullptr);
        double x0 = sk.param(e->params[0]), y0 = sk.param(e->params[1]);
        double x1 = sk.param(e->params[2]), y1 = sk.param(e->params[3]);
        return x0 <= x1 ? std::array<double, 2>{x0, y0} : std::array<double, 2>{x1, y1};
    };
    auto up = left();
    CHECK(up[1] == Approx(10.0).margin(0.05));
    CHECK(up[0] == Approx(22.944).margin(0.15));

    auto second = solver->solve(sk);
    REQUIRE(second.ok());
    up = left();
    CHECK(up[1] == Approx(10.0).margin(0.05));
    CHECK(up[0] == Approx(22.944).margin(0.15));

    bool still_on_arc = false;
    for (const auto& c : sk.constraints()) {
        if (c.type != ConstraintType::Coincident || c.refs.size() < 2) continue;
        bool on_arc = c.refs[0].entity == arc_id || c.refs[1].entity == arc_id;
        bool on_hi = c.refs[0].entity == hi || c.refs[1].entity == hi;
        if (on_arc && on_hi) still_on_arc = true;
    }
    CHECK(still_on_arc);
}

TEST_CASE("offset_entities samples an elliptical_arc to a parallel spline",
          "[sketchtools][offset][rung07]") {
    Sketch sk("OffEllArc");
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kSpannerDeg + kPi * 0.5);
    const double xj = spanner_x_jaw();
    auto o_hi = spanner_world(xj, 12.5);
    auto o_lo = spanner_world(xj, -12.5);
    sk.add_line(o_hi[0], o_hi[1], o_hi[0] + 1.0, o_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], o_lo[0] + 1.0, o_lo[1]);
    auto pick = spanner_world(-25.0, 0.0);
    REQUIRE(trim_entity(sk, ell.str(), pick[0], pick[1]));
    const SketchEntity* arc = first_of(sk, SketchEntityType::EllipticalArc);
    REQUIRE(arc != nullptr);
    auto ids = offset_entities(sk, {arc->id.str()}, -5.0);
    REQUIRE(ids.size() == 1);
    EntityId nid = EntityId::from_string(ids[0]);
    const SketchEntity* ne = sk.entity(nid);
    REQUIRE(ne != nullptr);
    REQUIRE(ne->type == SketchEntityType::Spline);
    auto fits = sk.spline_fit_points(nid);
    REQUIRE(fits.size() >= 8);
    auto ax = sk.ellipse_axes(arc->id);
    REQUIRE(ax.has_value());
    auto dist_to_ellipse = [&](const std::array<double, 2>& p) {
        const double cx = (*ax)[0], cy = (*ax)[1], rx = (*ax)[2], ry = (*ax)[3], ang = (*ax)[4];
        const double ca = std::cos(ang), sa = std::sin(ang);
        const double dx = p[0] - cx, dy = p[1] - cy;
        const double xl = dx * ca + dy * sa;
        const double yl = -dx * sa + dy * ca;
        const double t = std::atan2(yl / ry, xl / rx);
        const double u = rx * std::cos(t), v = ry * std::sin(t);
        const double qx = cx + u * ca - v * sa;
        const double qy = cy + u * sa + v * ca;
        return std::hypot(p[0] - qx, p[1] - qy);
    };
    CHECK(dist_to_ellipse(fits[fits.size() / 2]) == Approx(5.0).margin(0.35));
    CHECK(dist_to_ellipse(fits.front()) == Approx(5.0).margin(0.35));
    CHECK(dist_to_ellipse(fits.back()) == Approx(5.0).margin(0.35));
}

TEST_CASE("offset Convert-style C-head chain stays closed",
          "[sketchtools][offset][rung07]") {
    Sketch sk("OffCHead");
    // Remaining +X arc through (27.5, 0); lines meet the arc at y=±10.
    const double x_hit = 27.5 * std::sqrt(1.0 - (10.0 / 25.0) * (10.0 / 25.0));
    auto arc = sk.add_elliptical_arc(0.0, 0.0, 27.5, 25.0, 0.0, -1.0, 1.0);
    auto top = sk.add_line(x_hit, 10.0, 40.0, 10.0);
    auto bot = sk.add_line(40.0, -10.0, x_hit, -10.0);
    auto ids = offset_entities(sk, {top.str(), arc.str(), bot.str()}, -5.0);
    REQUIRE(ids.size() == 3);
    int n_spline = 0;
    for (const auto& sid : ids) {
        const SketchEntity* e = sk.entity(EntityId::from_string(sid));
        REQUIRE(e != nullptr);
        if (e->type == SketchEntityType::Spline) ++n_spline;
    }
    REQUIRE(n_spline == 1);
    auto solver = make_planegcs_backend();
    REQUIRE(solver->solve(sk).ok());
}

TEST_CASE("trim mirrored strip to a 17-degree ellipse pins both hits",
          "[sketchtools][trim][rung07]") {
    Sketch sk("MirrorTrimEllipse");
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kSpannerDeg + kPi * 0.5);
    auto cl = sk.add_line(-40.0, 0.0, 80.0, 0.0);
    sk.set_construction(cl, true);
    auto pin = sk.add_point(0.0, 0.0);
    sk.add_constraint(ConstraintType::Fix, {{pin, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{ell, PointRole::Center}, {pin, PointRole::Self}});
    sk.add_constraint(ConstraintType::Fix, {{cl, PointRole::Self}});
    auto hi = sk.add_line(18.0, 10.0, 100.0, 10.0);
    sk.add_constraint(ConstraintType::Horizontal, {{hi, PointRole::Self}});
    sk.add_constraint(ConstraintType::Distance,
                      {{hi, PointRole::Start}, {cl, PointRole::Self}}, 10.0);
    auto copies = mirror_entities(sk, {hi.str()}, cl.str());
    REQUIRE(copies.size() == 1);
    EntityId lo = EntityId::from_string(copies[0]);
    REQUIRE(trim_entity(sk, hi.str(), 18.0, 10.0));
    REQUIRE(trim_entity(sk, lo.str(), 18.0, -10.0));
    auto solver = make_planegcs_backend();
    auto result = solver->solve(sk);
    REQUIRE(result.ok());
    REQUIRE(result.conflicting.empty());
    REQUIRE(result.dofs >= 0);
    const SketchEntity* eh = sk.entity(hi);
    const SketchEntity* el = sk.entity(lo);
    REQUIRE(eh != nullptr);
    REQUIRE(el != nullptr);
    auto left_of = [&](const SketchEntity* e) {
        double x0 = sk.param(e->params[0]), y0 = sk.param(e->params[1]);
        double x1 = sk.param(e->params[2]), y1 = sk.param(e->params[3]);
        return x0 <= x1 ? std::array<double, 2>{x0, y0} : std::array<double, 2>{x1, y1};
    };
    auto up = left_of(eh);
    auto dn = left_of(el);
    CHECK(up[1] == Approx(10.0).margin(0.05));
    CHECK(dn[1] == Approx(-10.0).margin(0.05));
    CHECK(up[0] == Approx(22.944).margin(0.4));
    CHECK(dn[0] == Approx(23.929).margin(0.4));
    bool hi_on_ell = false;
    bool lo_on_ell = false;
    bool start_symmetric = false;
    for (const auto& c : sk.constraints()) {
        if (c.type == ConstraintType::Symmetric && c.refs.size() >= 2) {
            bool hi_start = false, lo_start = false;
            for (const auto& r : c.refs) {
                if (r.entity == hi && r.role == PointRole::Start) hi_start = true;
                if (r.entity == lo && r.role == PointRole::Start) lo_start = true;
            }
            if (hi_start && lo_start) start_symmetric = true;
        }
        if (c.type != ConstraintType::Coincident || c.refs.size() < 2) continue;
        bool on_ell = (c.refs[0].entity == ell || c.refs[1].entity == ell);
        if (!on_ell) continue;
        if (c.refs[0].entity == hi || c.refs[1].entity == hi) hi_on_ell = true;
        if (c.refs[0].entity == lo || c.refs[1].entity == lo) lo_on_ell = true;
    }
    CHECK(hi_on_ell);
    CHECK(lo_on_ell);
    CHECK_FALSE(start_symmetric);
}

TEST_CASE("offset racetrack stays closed after solve", "[sketchtools][offset][l8]") {
    Sketch sk("Racetrack");
    const double pi = 3.14159265358979323846;
    auto top = sk.add_line(0, 30, 180, 30);
    auto bot = sk.add_line(180, -30, 0, -30);
    auto left = sk.add_arc(0, 0, 30, pi * 0.5, pi * 1.5);
    auto right = sk.add_arc(180, 0, 30, -pi * 0.5, pi * 0.5);
    auto ids = offset_entities(sk, {top.str(), bot.str(), left.str(), right.str()}, 5.0);
    REQUIRE(ids.size() == 4);
    auto solver = make_planegcs_backend();
    REQUIRE(solver->solve(sk).ok());
    std::string err;
    TopoDS_Shape face = sk.profile_face(&err);
    INFO(err);
    REQUIRE_FALSE(face.IsNull());
    REQUIRE(std::abs(sx::shape::area(face)) > 100.0);
}

TEST_CASE("wrench blank UI-offset seeds still pin both contacts",
          "[sketchtools][blank][ui]") {
    Sketch sk("WrenchBlankUI");
    auto c1 = sk.add_circle(0.0, 0.0, 10.0);
    auto c2 = sk.add_circle(200.0, 0.0, 22.5);
    const double dist = 200.0;
    const double along = (22.5 - 10.0) / dist;
    const double perp = std::sqrt(std::max(0.0, 1.0 - along * along));
    sk.add_constraint(ConstraintType::Fix, {{c1, PointRole::Center}});
    sk.add_constraint(ConstraintType::Fix, {{c2, PointRole::Center}});
    sk.add_constraint(ConstraintType::Radius, {{c1, PointRole::Self}}, 10.0);
    sk.add_constraint(ConstraintType::Radius, {{c2, PointRole::Self}}, 22.5);
    auto add_tan = [&](double sign) {
        double nx = along;
        double ny = perp * sign;
        double ax = 0.0 - nx * 10.0, ay = 0.0 - ny * 10.0;
        double bx = 200.0 - nx * 22.5, by = 0.0 - ny * 22.5;
        // UI clicks 0.3 mm outside the rim, then infers tangent + distance.
        auto ln = sk.add_line(ax - nx * 0.3, ay - ny * 0.3, bx - nx * 0.3, by - ny * 0.3);
        sk.add_constraint(ConstraintType::Tangent, {{ln, PointRole::Self}, {c1, PointRole::Self}});
        sk.add_constraint(ConstraintType::Tangent, {{ln, PointRole::Self}, {c2, PointRole::Self}});
        sk.add_constraint(ConstraintType::Distance, {{ln, PointRole::Start}, {c1, PointRole::Center}}, 10.0);
        sk.add_constraint(ConstraintType::Distance, {{ln, PointRole::End}, {c2, PointRole::Center}}, 22.5);
        return ln;
    };
    add_tan(1.0);
    add_tan(-1.0);
    auto solver = make_planegcs_backend();
    auto result = solver->solve(sk);
    INFO("status=" << static_cast<int>(result.status) << " residual=" << result.residual
                   << " dofs=" << result.dofs << " conflicting=" << result.conflicting.size());
    CHECK(result.ok());
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    INFO(err << " n=" << outlines.size());
    REQUIRE_FALSE(outlines.empty());
    double min_x = 1e9;
    double max_x = -1e9;
    for (const auto& o : outlines) {
        min_x = std::min(min_x, o.min[0]);
        max_x = std::max(max_x, o.min[0] + o.size[0]);
    }
    INFO("bbox x " << min_x << " .. " << max_x);
    CHECK(min_x == Approx(-10.0).margin(0.2));
    CHECK(max_x == Approx(222.5).margin(0.2));
}

TEST_CASE("wrench blank two circles and external tangents keep min x -10",
          "[sketchtools][blank]") {
    Sketch sk("WrenchBlank");
    auto c1 = sk.add_circle(0.0, 0.0, 10.0);
    auto c2 = sk.add_circle(200.0, 0.0, 22.5);
    const double dist = 200.0;
    const double along = (22.5 - 10.0) / dist;
    const double perp = std::sqrt(std::max(0.0, 1.0 - along * along));
    sk.add_constraint(ConstraintType::Fix, {{c1, PointRole::Center}});
    sk.add_constraint(ConstraintType::Fix, {{c2, PointRole::Center}});
    auto add_tan = [&](double sign) {
        double nx = along;
        double ny = perp * sign;
        double ax = 0.0 - nx * 10.0, ay = 0.0 - ny * 10.0;
        double bx = 200.0 - nx * 22.5, by = 0.0 - ny * 22.5;
        auto ln = sk.add_line(ax, ay, bx, by);
        sk.add_constraint(ConstraintType::Tangent, {{ln, PointRole::Self}, {c1, PointRole::Self}});
        sk.add_constraint(ConstraintType::Tangent, {{ln, PointRole::Self}, {c2, PointRole::Self}});
        sk.add_constraint(ConstraintType::Distance, {{ln, PointRole::Start}, {c1, PointRole::Center}}, 10.0);
        sk.add_constraint(ConstraintType::Distance, {{ln, PointRole::End}, {c2, PointRole::Center}}, 22.5);
        return ln;
    };
    add_tan(1.0);
    add_tan(-1.0);
    auto solver = make_planegcs_backend();
    auto result = solver->solve(sk);
    INFO("status=" << static_cast<int>(result.status) << " residual=" << result.residual
                   << " dofs=" << result.dofs);
    REQUIRE(result.ok());
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    INFO(err << " n=" << outlines.size());
    REQUIRE_FALSE(outlines.empty());
    CHECK(result.residual <= 1e-6);
    double min_x = 1e9;
    double max_x = -1e9;
    for (const auto& o : outlines) {
        min_x = std::min(min_x, o.min[0]);
        max_x = std::max(max_x, o.min[0] + o.size[0]);
    }
    CHECK(min_x == Approx(-10.0).margin(0.2));
    CHECK(max_x == Approx(222.5).margin(0.2));
}
