#include <catch.hpp>

#include <simcore.h>

#include <cmath>
#include <string>

#include <gp_Dir.hxx>

#include "sx/aki.hpp"
#include "sx/command.hpp"
#include "sx/commands_boolean.hpp"
#include "sx/document.hpp"
#include "sx/entity.hpp"

#include <memory>
#include "sx/instances.hpp"
#include "sx/joints.hpp"
#include "sx/mates.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;

namespace {

constexpr double kPi = 3.14159265358979323846;

EntityId planar_face(const Document& doc, const EntityId& body, const gp_Dir& want) {
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);
    for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
        auto pl = mate_plane(doc, {}, fid);
        if (pl && pl->normal.IsEqual(want, 1e-6)) return fid;
    }
    return {};
}

EntityId cylinder_face(const Document& doc, const EntityId& body) {
    const Body* b = doc.body(body);
    REQUIRE(b != nullptr);
    for (const auto& fid : b->subshape_ids.at(EntityKind::Face)) {
        if (mate_axis(doc, {}, fid)) return fid;
    }
    return {};
}

}  // namespace

TEST_CASE("oracle 1: screw coupler 1.5 mm/rev", "[aki][oracle]") {
    Document doc;
    auto nut = doc.add_body(shape::make_box(10, 10, 10), "Nut");
    auto screw = doc.add_body(shape::make_cylinder(2, 40), "Screw");
    auto ni = doc.add_instance(nut, {0, 0, 0}, {0, 0, 0, 1}, "Nut-1");
    auto si = doc.add_instance(screw, {0, 0, 0}, {0, 0, 0, 1}, "Screw-1");
    Joint rot;
    rot.type = JointType::Revolute;
    rot.a.z_dir = {0, 0, 1};
    rot.b.instance = si;
    rot.b.z_dir = {0, 0, 1};
    auto rid = doc.add_joint(std::move(rot));
    Joint slide;
    slide.type = JointType::Slider;
    slide.a.z_dir = {0, 0, 1};
    slide.b.instance = ni;
    slide.b.z_dir = {0, 0, 1};
    auto sid = doc.add_joint(std::move(slide));
    Coupler c;
    c.driver = rid;
    c.driven = sid;
    c.ratio = 1.5;
    c.mode = CouplerMode::RotToTrans;
    REQUIRE_FALSE(doc.add_coupler(std::move(c)).is_null());

    REQUIRE(doc.set_joint_value(rid, 2.0 * kPi));
    apply_couplers(doc, rid);
    CHECK(doc.joint(sid)->value == Approx(1.5).margin(0.01));

    REQUIRE(doc.set_joint_value(rid, 4.0 * kPi));
    apply_couplers(doc, rid);
    CHECK(doc.joint(sid)->value == Approx(3.0).margin(0.01));
}

TEST_CASE("oracle 2: slider limit stops 1.0 and 54.0 mm", "[aki][oracle]") {
    Document doc;
    auto bar = doc.add_body(shape::make_box(8, 8, 8), "Bar");
    auto inst = doc.add_instance(bar, {0, 0, 0}, {0, 0, 0, 1}, "Bar-1");
    Joint j;
    j.type = JointType::Slider;
    j.b.instance = inst;
    j.has_limits = true;
    j.limit_min = 1.0;
    j.limit_max = 54.0;
    auto jid = doc.add_joint(std::move(j));
    REQUIRE(doc.set_joint_value(jid, -10.0));
    CHECK(doc.joint(jid)->value == Approx(1.0).margin(0.01));
    REQUIRE(doc.set_joint_value(jid, 90.0));
    CHECK(doc.joint(jid)->value == Approx(54.0).margin(0.01));
    REQUIRE(doc.set_joint_limits(jid, 1.0, 54.0, true));
    REQUIRE(doc.set_joint_value(jid, 20.0));
    CHECK(doc.joint(jid)->value == Approx(20.0).margin(0.01));
}

TEST_CASE("oracle 3: Ø12 pin in Ø12.5 bore = 0.25 mm", "[aki][oracle]") {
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
    auto pair = instance_clearance(doc, bi, pi);
    REQUIRE(pair);
    CHECK(pair->distance_mm == Approx(0.25).margin(1e-6));
    CHECK(pair->cls == PairClass::Fit);
}

TEST_CASE("oracle 4: revolute flap stop at 90°", "[aki][oracle]") {
    Document doc;
    // Flap in y≤0 along +X; wall in x≤0, y≥0.5. First contact at 90° (Y axis).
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
    if (!study.first_contact) FAIL(study.message);
    const double deg = study.first_contact->parameter * 180.0 / kPi;
    CHECK(deg == Approx(90.0).margin(0.01));
}

TEST_CASE("oracle 5: crank-slider matches simcore", "[aki][oracle]") {
    const double a = 20.0, b = 80.0;
    for (double deg : {0.0, 30.0, 90.0, 180.0}) {
        double sc = 0.0;
        REQUIRE(simcore_crank_slider_x(a, b, deg, &sc) == SIMCORE_OK);
        const double sxv = crank_slider_x(a, b, deg * kPi / 180.0);
        CHECK(sxv == Approx(sc).margin(1e-3));
    }
}

TEST_CASE("oracle 6: planetary gear coupler ratio within 0.1%", "[aki][oracle]") {
    Document doc;
    auto sun_b = doc.add_body(shape::make_cylinder(10, 4), "Sun");
    auto planet_b = doc.add_body(shape::make_cylinder(5, 4), "Planet");
    auto ring_b = doc.add_body(shape::make_cylinder(20, 4), "Ring");
    auto sun_i = doc.add_instance(sun_b, {0, 0, 0}, {0, 0, 0, 1}, "Sun-1");
    auto planet_i = doc.add_instance(planet_b, {15, 0, 0}, {0, 0, 0, 1}, "Planet-1");
    auto ring_i = doc.add_instance(ring_b, {0, 0, 0}, {0, 0, 0, 1}, "Ring-1");
    (void)ring_i;
    Joint sun;
    sun.type = JointType::Revolute;
    sun.a.z_dir = {0, 0, 1};
    sun.b.instance = sun_i;
    sun.b.z_dir = {0, 0, 1};
    auto sun_j = doc.add_joint(std::move(sun));
    Joint planet;
    planet.type = JointType::Revolute;
    planet.a.z_dir = {0, 0, 1};
    planet.b.instance = planet_i;
    planet.b.z_dir = {0, 0, 1};
    auto planet_j = doc.add_joint(std::move(planet));
    // Ring fixed, sun/planet: ω_p / ω_s = -Ns/Np = -10/5 = -2.
    const double ratio = -2.0;
    Coupler c;
    c.driver = sun_j;
    c.driven = planet_j;
    c.ratio = ratio;
    c.mode = CouplerMode::RotToRot;
    REQUIRE_FALSE(doc.add_coupler(std::move(c)).is_null());
    REQUIRE(doc.set_joint_value(sun_j, 0.4));
    apply_couplers(doc, sun_j);
    const double got = doc.joint(planet_j)->value / doc.joint(sun_j)->value;
    CHECK(got == Approx(ratio).epsilon(0.001));
}

TEST_CASE("as-built joint does not shift the instance", "[aki]") {
    Document doc;
    auto arm = doc.add_body(shape::make_box(30, 6, 6, {{10, 0, 0}}), "Arm");
    auto inst = doc.add_instance(arm, {5, 2, 1}, {0, 0, 0, 1}, "Arm-1");
    const auto t0 = doc.instance(inst)->translation;
    MateConnector a;
    a.origin = {0, 0, 0};
    a.z_dir = {0, 0, 1};
    a.x_dir = {1, 0, 0};
    MateConnector b;
    b.instance = inst;
    b.origin = {10, 3, 3};
    b.z_dir = {0, 0, 1};
    b.x_dir = {1, 0, 0};
    auto jid = add_as_built_joint(doc, JointType::Revolute, a, b, "as-built");
    REQUIRE_FALSE(jid.is_null());
    CHECK(doc.instance(inst)->translation[0] == Approx(t0[0]).margin(1e-6));
    CHECK(doc.instance(inst)->translation[1] == Approx(t0[1]).margin(1e-6));
    CHECK(doc.instance(inst)->translation[2] == Approx(t0[2]).margin(1e-6));
}

TEST_CASE("distance mate honors min/max stops", "[aki]") {
    Document doc;
    auto base = doc.add_body(shape::make_box(40, 40, 10), "Base");
    auto block = doc.add_body(shape::make_box(10, 10, 10, {{0, 0, 80}}), "Block");
    auto inst = doc.add_instance(block, {0, 0, 0}, {0, 0, 0, 1}, "Block-1");
    auto top = planar_face(doc, base, gp_Dir(0, 0, 1));
    auto bot = planar_face(doc, block, gp_Dir(0, 0, -1));
    Mate m;
    m.type = MateType::Distance;
    m.face_a = top;
    m.instance_b = inst;
    m.face_b = bot;
    m.offset = 80.0;
    m.has_limits = true;
    m.limit_min = 1.0;
    m.limit_max = 54.0;
    REQUIRE_FALSE(doc.add_mate(m).is_null());
    REQUIRE(solve_mates(doc));
    // Offset clamped to 54; block bottom sits at z=10+54.
    gp_Trsf t = transform_of(*doc.instance(inst));
    gp_Pnt p(0, 0, 80);
    p.Transform(t);
    CHECK(p.Z() == Approx(10.0 + 54.0).margin(0.05));
}
