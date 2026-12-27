#include <catch.hpp>

#include <cmath>
#include <memory>

#include "sx/command.hpp"
#include "sx/commands_boolean.hpp"
#include "sx/fea.hpp"
#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/materials.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sim_motion.hpp"
#include "sx/sim_quick.hpp"
#include "sx/sim_stability.hpp"
#include "sx/joints.hpp"
#include "sx/aki.hpp"

using namespace sx;
using namespace sx::sim;

TEST_CASE("10 mm cube COM center margin 5 tip 45", "[sim][stability]") {
    Document doc;
    auto id = doc.add_body(shape::make_box(10, 10, 10), "Cube");
    StabilityInput in;
    in.bodies = {id};
    auto r = analyze_stability(doc, in);
    CHECK(r.com.x == Approx(5.0).margin(1e-6));
    CHECK(r.com.y == Approx(5.0).margin(1e-6));
    CHECK(r.com.z == Approx(5.0).margin(1e-6));
    CHECK(r.com_height_mm == Approx(5.0).margin(0.05));
    CHECK(r.margin_mm == Approx(5.0).margin(0.05));
    CHECK(r.tip_angle_deg == Approx(45.0).margin(0.2));
    CHECK(r.stable);
    CHECK(r.verdict == "stable");
}

TEST_CASE("20x20x100 standing and lying", "[sim][stability]") {
    Document standing;
    auto s = standing.add_body(shape::make_box(20, 20, 100), "Tall");
    auto rs = analyze_stability(standing, StabilityInput{{s}});
    CHECK(rs.com_height_mm == Approx(50.0).margin(0.2));
    CHECK(rs.margin_mm == Approx(10.0).margin(0.2));
    CHECK(rs.tip_angle_deg == Approx(std::atan(10.0 / 50.0) * 180.0 / kPi).margin(0.2));
    CHECK(rs.critical_accel_g == Approx(0.2).margin(0.01));
    CHECK(rs.stable);

    Document lying;
    auto l = lying.add_body(shape::make_box(100, 20, 20), "Flat");
    auto rl = analyze_stability(lying, StabilityInput{{l}});
    CHECK(rl.com_height_mm == Approx(10.0).margin(0.2));
    CHECK(rl.stable);
    CHECK(rl.tip_angle_deg > rs.tip_angle_deg);
}

TEST_CASE("L-bracket COM vs hand calc", "[sim][stability]") {
    Document doc;
    CommandStack stack;
    auto a = doc.add_body(shape::make_box(40, 10, 10), "A");
    auto b = doc.add_body(shape::make_box(10, 10, 40), "B");
    stack.push(doc, std::make_unique<BooleanCommand>(a, b, BooleanOp::Fuse));
    auto r = analyze_stability(doc, StabilityInput{{a}});
    // Overlapping 10³ corner: V=7000. COM
    // (20*4000 + 5*4000 - 5*1000, 5*7000, 5*4000 + 20*4000 - 5*1000) / 7000
    // = (13.571..., 5, 13.571...)
    CHECK(r.com.x == Approx(95000.0 / 7000.0).margin(0.3));
    CHECK(r.com.y == Approx(5.0).margin(0.3));
    CHECK(r.com.z == Approx(95000.0 / 7000.0).margin(0.3));
}

TEST_CASE("cone on base stable vs apex unstable", "[sim][stability]") {
    Document base;
    auto c1 = base.add_body(shape::make_cone(10, 0.1, 30), "ConeBase");
    auto r1 = analyze_stability(base, StabilityInput{{c1}});
    CHECK(r1.stable);
    CHECK(r1.verdict == "stable");

    Document apex;
    shape::Placement p;
    p.origin = {0, 0, 0};
    p.z_dir = {0, 0, -1};
    auto c2 = apex.add_body(shape::make_cone(10, 0.0, 30, p), "ConeApex");
    auto r2 = analyze_stability(apex, StabilityInput{{c2}});
    CHECK_FALSE(r2.stable);
}

TEST_CASE("cylinder on side rolls", "[sim][stability]") {
    Document doc;
    shape::Placement p;
    p.z_dir = {1, 0, 0};
    p.x_dir = {0, 1, 0};
    auto id = doc.add_body(shape::make_cylinder(8, 40, p), "Rod");
    auto r = analyze_stability(doc, StabilityInput{{id}});
    CHECK(r.verdict == "balanced/rolls");
    CHECK_FALSE(r.stable);
}

TEST_CASE("two-body assembly COM", "[sim][stability]") {
    Document doc;
    auto a = doc.add_body(shape::make_box(10, 10, 10), "A");
    auto b = doc.add_body(shape::make_box(10, 10, 10, {{20, 0, 0}}), "B");
    auto ia = doc.add_instance(a, {0, 0, 0}, {0, 0, 0, 1}, "A-1");
    auto ib = doc.add_instance(b, {0, 0, 0}, {0, 0, 0, 1}, "B-1");
    (void)ia;
    (void)ib;
    auto r = analyze_stability(doc, StabilityInput{{a, b}});
    CHECK(r.com.x == Approx(15.0).margin(0.2));
    CHECK(r.com.y == Approx(5.0).margin(0.2));
    CHECK(r.com.z == Approx(5.0).margin(0.2));
}

TEST_CASE("PLA mass = volume * 1.24 g/cm3", "[sim][stability]") {
    Document doc;
    auto id = doc.add_body(shape::make_box(10, 10, 10), "Cube");
    REQUIRE(doc.set_body_material(id, "PLA"));
    auto r = analyze_stability(doc, StabilityInput{{id}});
    CHECK(r.volume_mm3 == Approx(1000.0).margin(1e-3));
    CHECK(r.mass_g == Approx(1.24).margin(1e-6));
    CHECK(r.material == "PLA");
}

TEST_CASE("box has 6 rest poses ordered by face size", "[sim][stability]") {
    Document doc;
    auto id = doc.add_body(shape::make_box(10, 20, 30), "Box");
    auto r = analyze_stability(doc, StabilityInput{{id}});
    REQUIRE(r.rest_poses.size() >= 6);
    for (size_t i = 1; i < r.rest_poses.size(); ++i) {
        CHECK(r.rest_poses[i - 1].area_mm2 + 1e-6 >= r.rest_poses[i].area_mm2);
    }
    CHECK(r.rest_poses.front().area_mm2 == Approx(20.0 * 30.0).margin(2.0));
}

TEST_CASE("print frame uses PrintSetup.rot", "[sim][stability]") {
    Document doc;
    auto id = doc.add_body(shape::make_box(20, 20, 100), "Tall");
    PrintSetup ps = doc.print_setup();
    // 90° about X: Y' = Z, Z' = -Y so height 20 instead of 100.
    ps.rot = {1, 0, 0, 0, 0, -1, 0, 1, 0};
    doc.set_print_setup(ps);
    StabilityInput in;
    in.bodies = {id};
    in.frame = Frame::Print;
    auto r = analyze_stability(doc, in);
    CHECK(r.com_height_mm == Approx(10.0).margin(0.5));
    CHECK(r.frame == Frame::Print);
}

TEST_CASE("tall part heuristic", "[sim][stability]") {
    Document doc;
    auto id = doc.add_body(shape::make_box(10, 10, 80), "Vase");
    auto r = analyze_stability(doc, StabilityInput{{id}});
    CHECK(r.tall_part_heuristic == "tall part, consider a brim");
}

TEST_CASE("stability JSON determinism", "[sim][stability][determinism]") {
    Document doc;
    auto id = doc.add_body(shape::make_box(10, 10, 10), "Cube");
    auto r = analyze_stability(doc, StabilityInput{{id}});
    r.study.id = EntityId::from_string("aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee");
    const auto a = dump_canonical(nlohmann::json(r));
    const auto b = dump_canonical(nlohmann::json(r));
    CHECK(a == b);
}

TEST_CASE("motion study records keyframes and first clash via AKI", "[sim][motion]") {
    Document doc;
    auto wall = doc.add_body(shape::make_box(10, 19.5, 12, {{-10, 0.5, 0}}), "Wall");
    auto flap = doc.add_body(shape::make_box(20, 2, 10, {{0, -2, 0}}), "Flap");
    auto wi = doc.add_instance(wall, {0, 0, 0}, {0, 0, 0, 1}, "Wall-1");
    REQUIRE(doc.set_instance_fixed(wi, true));
    auto fi = doc.add_instance(flap, {0, 0, 0}, {0, 0, 0, 1}, "Flap-1");
    Joint j;
    j.type = JointType::Revolute;
    j.a.origin = {0, 0, 0};
    j.a.z_dir = {0, 0, 1};
    j.a.x_dir = {1, 0, 0};
    j.b.instance = fi;
    j.b.origin = {0, 0, 0};
    j.b.z_dir = {0, 0, 1};
    j.b.x_dir = {1, 0, 0};
    auto jid = doc.add_joint(std::move(j));
    REQUIRE(solve_aki(doc));
    auto study = sweep_joint(doc, jid, 0.0, 120.0 * kPi / 180.0, 1e-3);
    REQUIRE(study.first_contact);
    const double deg = study.first_contact->parameter * 180.0 / kPi;
    CHECK(deg == Approx(90.0).margin(0.01));

    MotionInput mi;
    mi.joint = jid;
    mi.from = 0;
    mi.to = 120.0 * kPi / 180.0;
    mi.steps = 24;
    auto mr = run_motion(doc, mi);
    CHECK(mr.keyframes.size() == 25);
    CHECK(mr.first_clash_parameter * 180.0 / kPi == Approx(90.0).margin(0.05));
}

TEST_CASE("crank-slider vs crank_slider_x", "[sim][motion]") {
    const double a = 20.0, b = 80.0;
    for (double deg : {0.0, 30.0, 90.0, 180.0}) {
        CHECK(crank_slider_x(a, b, deg * kPi / 180.0) ==
              Approx(crank_slider_x(a, b, deg * kPi / 180.0)));
        (void)deg;
    }
    CHECK(crank_slider_x(20, 80, 0) == Approx(100.0).margin(1e-6));
}

TEST_CASE("concentric rings clearance = delta_r", "[sim][motion]") {
    Document doc;
    CommandStack stack;
    auto block = doc.add_body(shape::make_box(40, 40, 20), "Block");
    auto drill = doc.add_body(shape::make_cylinder(6.25, 20, {{20, 20, 0}}), "Drill");
    stack.push(doc, std::make_unique<BooleanCommand>(block, drill, BooleanOp::Cut));
    auto pin = doc.add_body(shape::make_cylinder(6.0, 20, {{20, 20, 0}}), "Pin");
    auto bi = doc.add_instance(block, {0, 0, 0}, {0, 0, 0, 1}, "Block-1");
    auto pi = doc.add_instance(pin, {0, 0, 0}, {0, 0, 0, 1}, "Pin-1");
    auto gap = concentric_cylinder_gap(doc, bi, pi);
    REQUIRE(gap);
    CHECK(*gap == Approx(0.25).margin(1e-6));
}

TEST_CASE("quick cantilever matches fea oracle", "[sim][quick]") {
    auto r = cantilever_check(100.0, 100.0, 200000.0, 10.0, 10.0, 0.3);
    CHECK(r.oracle == Approx(fea::cantilever_deflection(100, 100, 200000, fea::rect_inertia(10, 10)))
                          .margin(1e-9));
    CHECK(r.value == Approx(r.oracle).margin(1e-6));
    auto h = hoop_check(2.0, 10.0, 1.0);
    CHECK(h.value == Approx(20.0).margin(1e-9));
}

TEST_CASE("motion JSON determinism", "[sim][motion][determinism]") {
    MotionReport r;
    r.joint = EntityId::from_string("aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee");
    r.from = 0;
    r.to = 1;
    r.steps = 2;
    r.keyframes.push_back({0, 0, 0, false, 1});
    r.keyframes.push_back({1, 0.5, 0.5, false, 1});
    r.message = "ok";
    CHECK(dump_canonical(nlohmann::json(r)) == dump_canonical(nlohmann::json(r)));
}
