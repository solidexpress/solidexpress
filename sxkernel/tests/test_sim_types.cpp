#include <catch.hpp>

#include "sx/sim_types.hpp"

using namespace sx::sim;

TEST_CASE("sim types JSON round-trip", "[sim][types]") {
    StabilityInput in;
    in.bodies.push_back(sx::EntityId::generate());
    in.frame = Frame::Print;
    in.gravity_dir = {0, 0, -1};
    in.contact_tol_mm = 0.05;
    in.material = std::string{"PLA"};
    nlohmann::json j = in;
    StabilityInput in2;
    from_json(j, in2);
    CHECK(in2.frame == Frame::Print);
    CHECK(in2.contact_tol_mm == Approx(0.05));
    CHECK(in2.material == "PLA");
    CHECK(in2.bodies.size() == 1);
    CHECK(in2.bodies[0] == in.bodies[0]);

    StabilityReport r;
    r.study = StudyId::generate();
    r.mass_g = 1.24;
    r.volume_mm3 = 1000.0;
    r.com = {5, 5, 5};
    r.support_polygon = {{0, 0, 0}, {10, 0, 0}, {10, 10, 0}, {0, 10, 0}};
    r.stable = true;
    r.margin_mm = 5.0;
    r.tip_angle_deg = 45.0;
    r.critical_accel_g = 1.0;
    r.com_height_mm = 5.0;
    r.verdict = "stable";
    r.frame = Frame::AsPlaced;
    r.material = "PLA";
    RestPose p;
    p.area_mm2 = 100.0;
    p.margin_mm = 5.0;
    p.tip_angle_deg = 45.0;
    r.rest_poses.push_back(p);
    nlohmann::json jr = r;
    StabilityReport r2;
    from_json(jr, r2);
    CHECK(r2.mass_g == Approx(1.24));
    CHECK(r2.volume_mm3 == Approx(1000.0));
    CHECK(r2.com.x == Approx(5.0));
    CHECK(r2.support_polygon.size() == 4);
    CHECK(r2.stable);
    CHECK(r2.margin_mm == Approx(5.0));
    CHECK(r2.rest_poses.size() == 1);
    CHECK(r2.verdict == "stable");

    MotionReport m;
    m.joint = sx::EntityId::generate();
    m.from = 0;
    m.to = 1.57;
    m.steps = 12;
    m.keyframes.push_back({0, 0.0, 0.0, false, 1.0});
    m.first_clash_frame = 7;
    nlohmann::json jm = m;
    MotionReport m2;
    from_json(jm, m2);
    CHECK(m2.steps == 12);
    CHECK(m2.keyframes.size() == 1);
    CHECK(m2.first_clash_frame == 7);

    DropPayload d;
    d.height_mm = 40.0;
    DropBody b;
    b.id = sx::EntityId::generate();
    b.mass_g = 12.4;
    b.vertices_mm = {0, 0, 0, 10, 0, 0, 0, 10, 0};
    d.parts.push_back(b);
    nlohmann::json jd = d;
    DropPayload d2;
    from_json(jd, d2);
    CHECK(d2.height_mm == Approx(40.0));
    CHECK(d2.parts.size() == 1);
    CHECK(d2.parts[0].vertices_mm.size() == 9);

    QuickReport q;
    q.kind = "cantilever";
    q.value = 0.2;
    q.unit = "mm";
    q.oracle = 0.2;
    nlohmann::json jq = q;
    QuickReport q2;
    from_json(jq, q2);
    CHECK(q2.value == Approx(0.2));
    CHECK(q2.unit == "mm");
}

TEST_CASE("sim types JSON dump is byte-identical across repeats", "[sim][types][determinism]") {
    StabilityReport r;
    r.study.id = sx::EntityId::from_string("aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee");
    r.mass_g = 1.24;
    r.volume_mm3 = 1000.0;
    r.com = {5, 5, 5};
    r.stable = true;
    r.margin_mm = 5;
    r.tip_angle_deg = 45;
    r.critical_accel_g = 1;
    r.com_height_mm = 5;
    r.verdict = "stable";
    r.material = "PLA";
    const std::string a = dump_canonical(nlohmann::json(r));
    const std::string b = dump_canonical(nlohmann::json(r));
    CHECK(a == b);
}

TEST_CASE("unit helpers", "[sim][types]") {
    CHECK(mass_g_from_mm3(1000.0, 1.24) == Approx(1.24));
    CHECK(deg_from_rad(kPi / 4.0) == Approx(45.0));
    CHECK(mm_to_physics(10.0) == Approx(1.0));
}
