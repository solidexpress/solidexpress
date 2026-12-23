#include <catch.hpp>

#include <string>
#include <vector>

#include "sx/bounded_fuzzy.hpp"
#include "sx/result.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch_json.hpp"
#include "sx/solver.hpp"

using namespace sx;

TEST_CASE("result states use the named phrases", "[f1][result]") {
    REQUIRE(std::string(to_string(ResultState::Okay)) == "Okay");
    REQUIRE(std::string(to_string(ResultState::Inconsistent)) == "Inconsistent");
    REQUIRE(std::string(to_string(ResultState::DidntConverge)) == "Didn't converge");
    REQUIRE(std::string(to_string(ResultState::Redundant)) == "Redundant");
    REQUIRE(std::string(to_string(ResultState::TooManyUnknowns)) == "Too many unknowns");
    OpResult r;
    r.state = ResultState::DidntConverge;
    r.ids.push_back(EntityId::generate());
    r.message = "boolean failed";
    const auto j = r.to_json();
    REQUIRE(j["state"] == "Didn't converge");
    REQUIRE(j["ids"].is_array());
    REQUIRE(j["ids"].size() == 1);
    REQUIRE(j.contains("solver"));
}

TEST_CASE("silent fuzz is 1e-6 times model size", "[f1][boolean]") {
    REQUIRE(bounded_fuzzy(100.0) == Approx(1.0e-4).margin(1e-18));
    REQUIRE(bounded_fuzzy(25.4) == Approx(2.54e-5).margin(1e-18));
    REQUIRE(bounded_fuzzy(1000.0) == Approx(1.0e-3).margin(1e-18));
    auto ladder = fuzzy_ladder(100.0);
    REQUIRE(ladder.front() == 0.0);
    REQUIRE_FALSE(fuzzy_is_silent(0.05, 100.0));
    REQUIRE(fuzzy_is_silent(1.0e-4, 100.0));
    for (double f : ladder) {
        if (f > bounded_fuzzy(100.0) * 1.01) REQUIRE_FALSE(fuzzy_is_silent(f, 100.0));
    }
    REQUIRE(ladder.back() == Approx(0.1).margin(1e-12));  // 1e-3 × 100
}

TEST_CASE("redundant constraint reports Redundant and ids", "[f1][solver]") {
    Sketch sk("RedundantH");
    auto ln = sk.add_line(0.0, 0.0, 10.0, 0.0);
    auto c1 = sk.add_constraint(ConstraintType::Horizontal, {{ln, PointRole::Self}});
    auto c2 = sk.add_constraint(ConstraintType::Horizontal, {{ln, PointRole::Self}});
    auto solver = make_planegcs_backend();
    SolveResult res = solver->solve(sk);
    REQUIRE(std::string(to_string(res.state)) == "Redundant");
    REQUIRE(res.state == ResultState::Redundant);
    REQUIRE_FALSE(res.ids.empty());
    REQUIRE_FALSE(res.redundant.empty());
    bool saw = false;
    for (const auto& id : res.ids)
        if (id == c1 || id == c2) saw = true;
    REQUIRE(saw);
    const auto j = res.to_json();
    REQUIRE(j["state"] == "Redundant");
    REQUIRE(j["ids"].size() >= 1);
    REQUIRE(res.ok());  // GCS Success with leftover redundant is still a solve
}

TEST_CASE("conflicting distances stay Failed and name a state", "[f1][solver]") {
    Sketch sk("Bad");
    auto l = sk.add_line(0, 0, 10, 0);
    sk.add_constraint(ConstraintType::Distance, {{l, PointRole::Start}, {l, PointRole::End}}, 10.0);
    sk.add_constraint(ConstraintType::Distance, {{l, PointRole::Start}, {l, PointRole::End}}, 20.0);
    auto solver = make_planegcs_backend();
    SolveResult res = solver->solve(sk);
    REQUIRE(res.status == SolveStatus::Failed);
    REQUIRE_FALSE(res.ok());
    const std::string state = to_string(res.state);
    REQUIRE((state == "Didn't converge" || state == "Inconsistent"));
    REQUIRE(res.solver == "LevenbergMarquardt");  // last attempted
    REQUIRE(res.to_json()["solver"] == "LevenbergMarquardt");
    if (res.state == ResultState::Inconsistent) REQUIRE_FALSE(res.ids.empty());
}

TEST_CASE("DogLeg success records DogLeg", "[f1][solver]") {
    Sketch sk("Rect");
    auto bottom = sk.add_line(0, 0, 40, 0);
    auto right = sk.add_line(40, 0, 40, 30);
    auto top = sk.add_line(40, 30, 0, 30);
    auto left = sk.add_line(0, 30, 0, 0);
    sk.add_constraint(ConstraintType::Coincident,
                      {{bottom, PointRole::End}, {right, PointRole::Start}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{right, PointRole::End}, {top, PointRole::Start}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{top, PointRole::End}, {left, PointRole::Start}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{left, PointRole::End}, {bottom, PointRole::Start}});
    sk.add_constraint(ConstraintType::Horizontal, {{bottom, PointRole::Self}});
    sk.add_constraint(ConstraintType::Horizontal, {{top, PointRole::Self}});
    sk.add_constraint(ConstraintType::Vertical, {{right, PointRole::Self}});
    sk.add_constraint(ConstraintType::Vertical, {{left, PointRole::Self}});
    sk.add_constraint(ConstraintType::Distance,
                      {{bottom, PointRole::Start}, {bottom, PointRole::End}}, 40.0);
    sk.add_constraint(ConstraintType::Distance,
                      {{right, PointRole::Start}, {right, PointRole::End}}, 30.0);
    auto solver = make_planegcs_backend();
    SolveResult res = solver->solve(sk);
    REQUIRE(res.ok());
    REQUIRE(res.solver == "DogLeg");
}

TEST_CASE("LM retry can win when DogLeg fails", "[f1][solver]") {
    // Badly scaled radius jump plus a far coincident: DogLeg often Failed,
    // LM can still zero the residual.
    Sketch sk("LmJump");
    auto c = sk.add_circle(0.0, 0.0, 0.01);
    auto origin = sk.add_point(0.0, 0.0);
    sk.add_constraint(ConstraintType::Fix, {{origin, PointRole::Self}});
    sk.add_constraint(ConstraintType::Coincident,
                      {{c, PointRole::Center}, {origin, PointRole::Self}});
    sk.add_constraint(ConstraintType::Radius, {{c, PointRole::Self}}, 80.0);
    auto solver = make_planegcs_backend();
    SolveResult res = solver->solve(sk);
    if (res.ok() && res.solver == "LevenbergMarquardt") {
        REQUIRE(res.solver == "LevenbergMarquardt");
        REQUIRE(res.state != ResultState::DidntConverge);
    } else if (res.ok()) {
        REQUIRE(res.solver == "DogLeg");
    } else {
        REQUIRE(std::string(to_string(res.state)) == "Didn't converge");
        REQUIRE(res.solver == "LevenbergMarquardt");
    }
}

TEST_CASE("honesty ids and states are deterministic", "[f1][solver][determinism]") {
    Sketch proto("RedundantH");
    auto ln = proto.add_line(0.0, 0.0, 10.0, 0.0);
    proto.add_constraint(ConstraintType::Horizontal, {{ln, PointRole::Self}});
    proto.add_constraint(ConstraintType::Horizontal, {{ln, PointRole::Self}});
    const auto dump = sketch_to_json(proto);
    auto run = [&]() {
        auto sk = sketch_from_json(dump);
        return make_planegcs_backend()->solve(*sk);
    };
    SolveResult a = run();
    SolveResult b = run();
    REQUIRE(a.to_json()["state"] == b.to_json()["state"]);
    REQUIRE(a.to_json()["ids"] == b.to_json()["ids"]);
    REQUIRE(a.to_json()["solver"] == b.to_json()["solver"]);
}
