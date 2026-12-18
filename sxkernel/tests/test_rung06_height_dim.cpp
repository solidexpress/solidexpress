#include <catch.hpp>

#include <cmath>
#include <string>

#include "sx/sketch.hpp"
#include "sx/sketch_tools.hpp"
#include "sx/solver.hpp"

using namespace sx;

namespace {

double dist2(std::array<double, 2> a, std::array<double, 2> b) {
    const double dx = a[0] - b[0];
    const double dy = a[1] - b[1];
    return std::hypot(dx, dy);
}

void weld_arc(Sketch& sk, const EntityId& id, double sx, double sy, double ex, double ey) {
    SketchEntity* e = sk.entity_mut(id);
    REQUIRE(e != nullptr);
    REQUIRE(e->params.size() >= 9);
    sk.param_mut(e->params[5]) = sx;
    sk.param_mut(e->params[6]) = sy;
    sk.param_mut(e->params[7]) = ex;
    sk.param_mut(e->params[8]) = ey;
}

PointRole end_near(const Sketch& sk, const EntityId& id, double x, double y) {
    auto s = *sk.point_pos({id, PointRole::Start});
    auto e = *sk.point_pos({id, PointRole::End});
    return dist2(s, {x, y}) <= dist2(e, {x, y}) ? PointRole::Start : PointRole::End;
}

}  // namespace

// Walk 6 A12: driving 80 (R60 centre → baseline) must not open the R60–R12
// join. 3-point R12.5 is coincident to the R60 free end; the solver has to
// carry those arc endpoints when the height dim moves the centre.
TEST_CASE("driving 80 height keeps R60 endpoints coincident", "[rung06][solver][height]") {
    auto solver = make_planegcs_backend();
    Sketch sk("Candle80");

    auto origin = sk.add_point(0, 0);
    sk.set_construction(origin, true);
    sk.add_constraint(ConstraintType::Fix, {{origin, PointRole::Self}});

    auto axis = sk.add_line(0, 0, 0, 80);
    sk.add_constraint(ConstraintType::Vertical, {{axis, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{origin, PointRole::Self}, {axis, PointRole::Start}});

    auto top = sk.add_line(0, 80, 30, 80);
    sk.add_constraint(ConstraintType::Horizontal, {{top, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{axis, PointRole::End}, {top, PointRole::Start}});

    const double clipx = 108.998;
    auto base = sk.add_line(0, 0, clipx, 0);
    sk.add_constraint(ConstraintType::Horizontal, {{base, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{origin, PointRole::Self}, {base, PointRole::Start}});

    const double tanx = 97.861;
    const double tany = 20.517;
    auto r60 = sk.add_arc(90, 80, 60, 3.14159265359, 4.84);
    weld_arc(sk, r60, 30, 80, tanx, tany);
    sk.reconcile_arc_angles();
    const PointRole r60_stem = end_near(sk, r60, 30, 80);
    const PointRole r60_free = r60_stem == PointRole::Start ? PointRole::End : PointRole::Start;
    sk.add_constraint(ConstraintType::Coincident, {{top, PointRole::End}, {r60, r60_stem}});
    sk.add_constraint(ConstraintType::Tangent, {{top, PointRole::Self}, {r60, PointRole::Self}});
    sk.add_constraint(ConstraintType::Radius, {{r60, PointRole::Self}}, 60.0);

    const double c12x = 99.499;
    const double c12y = 8.125;
    double sa = std::atan2(tany - c12y, tanx - c12x);
    double ea = std::atan2(0.0 - c12y, clipx - c12x);
    auto r12 = sk.add_arc(c12x, c12y, 12.5, sa, ea);
    weld_arc(sk, r12, tanx, tany, clipx, 0);
    sk.reconcile_arc_angles();
    const PointRole r12_r60 = end_near(sk, r12, tanx, tany);
    const PointRole r12_clip = r12_r60 == PointRole::Start ? PointRole::End : PointRole::Start;
    sk.add_constraint(ConstraintType::Coincident, {{r60, r60_free}, {r12, r12_r60}});
    sk.add_constraint(ConstraintType::Tangent, {{r60, PointRole::Self}, {r12, PointRole::Self}});
    sk.add_constraint(ConstraintType::Radius, {{r12, PointRole::Self}}, 12.5);
    sk.add_constraint(ConstraintType::Coincident, {{r12, r12_clip}, {base, PointRole::End}});

    std::string err;
    REQUIRE_FALSE(sk.profile_face(&err).IsNull());

    // Current centre-to-baseline is 80. Drive 80 anyway (A12 types it) after a
    // 1 mm centre bump so the solve actually moves R60.
    SketchEntity* r60e = sk.entity_mut(r60);
    sk.param_mut(r60e->params[1]) = 81.0;
    auto height = sk.add_constraint(ConstraintType::Distance,
                                    {{r60, PointRole::Center}, {base, PointRole::Self}}, 80.0);

    auto res = solver->solve(sk);
    REQUIRE(res.ok());
    REQUIRE(sk.constraint_mut(height)->value == Approx(80.0));

    auto r60_c = *sk.point_pos({r60, PointRole::Center});
    REQUIRE(r60_c[1] == Approx(80.0).margin(0.05));

    auto a = *sk.point_pos({r60, r60_free});
    auto b = *sk.point_pos({r12, r12_r60});
    REQUIRE(dist2(a, b) <= 0.05);

    auto stem = *sk.point_pos({r60, r60_stem});
    auto top_end = *sk.point_pos({top, PointRole::End});
    REQUIRE(dist2(stem, top_end) <= 0.05);

    err.clear();
    REQUIRE_FALSE(sk.profile_face(&err).IsNull());
    REQUIRE(err.find("open loop") == std::string::npos);
}

// Walk 6 A7 interior-trim of the x=30 stem dropped Vertical, so A12's 80
// height dim rotated R60 (centre x 90→92.7) and the rebuilt R12 sat inside
// 224 mm. Remnants must stay vertical so 80 only lifts the centre in Y.
TEST_CASE("trim vertical stem then 80 keeps R60 centre on x=90",
          "[rung06][solver][height][trim]") {
    auto solver = make_planegcs_backend();
    Sketch sk("CandleTrim80");

    auto origin = sk.add_point(0, 0);
    sk.set_construction(origin, true);
    sk.add_constraint(ConstraintType::Fix, {{origin, PointRole::Self}});

    auto axis = sk.add_line(0, 0, 0, 220);
    sk.add_constraint(ConstraintType::Vertical, {{axis, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{origin, PointRole::Self}, {axis, PointRole::Start}});

    auto base = sk.add_line(0, 0, 90, 0);
    sk.add_constraint(ConstraintType::Horizontal, {{base, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{origin, PointRole::Self}, {base, PointRole::Start}});

    auto stem = sk.add_line(30, 210, 30, 60);
    sk.add_constraint(ConstraintType::Vertical, {{stem, PointRole::Self}});
    const double pi = std::acos(-1.0);
    auto r20 = sk.add_arc(30, 150, 20, -pi / 2.0, pi / 2.0);
    REQUIRE(sketch_tools::trim_entity(sk, stem.str(), 30.0, 150.0));
    REQUIRE(sk.entity(stem) == nullptr);

    EntityId lower;
    int vertical_n = 0;
    for (const auto& e : sk.entities()) {
        if (e.type != SketchEntityType::Line) continue;
        double y0 = sk.param(e.params[1]);
        double y1 = sk.param(e.params[3]);
        if (std::min(y0, y1) > 140.0) continue;
        if (std::abs(sk.param(e.params[0]) - 30.0) > 1e-6) continue;
        lower = e.id;
        for (const auto& c : sk.constraints()) {
            if (c.type != ConstraintType::Vertical) continue;
            for (const auto& r : c.refs)
                if (r.entity == e.id && r.role == PointRole::Self) ++vertical_n;
        }
    }
    REQUIRE(sk.entity(lower) != nullptr);
    REQUIRE(vertical_n >= 1);

    auto r60 = sk.add_arc(90, 60, 60, pi, 4.84);
    weld_arc(sk, r60, 30, 60, 97.861, 0.5);
    sk.reconcile_arc_angles();
    const PointRole r60_stem = end_near(sk, r60, 30, 60);
    const PointRole lower_tip = end_near(sk, lower, 30, 60);
    sk.add_constraint(ConstraintType::Coincident,
                      {{lower, lower_tip}, {r60, r60_stem}});
    sk.add_constraint(ConstraintType::Tangent,
                      {{lower, PointRole::Self}, {r60, PointRole::Self}});
    sk.add_constraint(ConstraintType::Radius, {{r60, PointRole::Self}}, 60.0);
    auto height = sk.add_constraint(ConstraintType::Distance,
                                    {{r60, PointRole::Center}, {base, PointRole::Self}},
                                    80.0);

    auto res = solver->solve(sk);
    REQUIRE(res.ok());
    REQUIRE(sk.constraint_mut(height)->value == Approx(80.0));
    auto c = *sk.point_pos({r60, PointRole::Center});
    REQUIRE(c[0] == Approx(90.0).margin(0.2));
    REQUIRE(c[1] == Approx(80.0).margin(0.2));
}
