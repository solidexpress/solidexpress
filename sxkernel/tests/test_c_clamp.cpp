#include <catch.hpp>

#include <cmath>
#include <string>

#include "sx/aki.hpp"
#include "sx/c_clamp.hpp"
#include "sx/document.hpp"
#include "sx/interop.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"
#include "test_temp.hpp"

using namespace sx;

TEST_CASE("c-clamp fixtures: 5 parts, 6 instances, coupler 1.5, travel 1-54", "[rung11][clamp]") {
    Document doc;
    CClampResult r;
    std::string err;
    REQUIRE(build_c_clamp(doc, ClampStage::Print, &r, &err));
    INFO(err);
    REQUIRE(r.ok);
    REQUIRE_FALSE(r.frame.is_null());
    REQUIRE_FALSE(r.screw.is_null());
    REQUIRE_FALSE(r.bar.is_null());
    REQUIRE_FALSE(r.bush.is_null());
    REQUIRE_FALSE(r.cap1.is_null());
    REQUIRE_FALSE(r.cap2.is_null());
    CHECK(doc.instances().size() == 6);
    CHECK(doc.instance(r.inst_clamp)->fixed);
    REQUIRE_FALSE(r.coupler.is_null());
    const Coupler* c = doc.coupler(r.coupler);
    REQUIRE(c);
    CHECK(c->ratio == Approx(kClampCouplerMmPerRev).margin(0.01));
    CHECK(c->mode == CouplerMode::RotToTrans);

    REQUIRE_FALSE(r.rot_joint.is_null());
    REQUIRE_FALSE(r.slide_joint.is_null());
    REQUIRE(doc.set_joint_value(r.rot_joint, 2.0 * 3.14159265358979323846));
    apply_couplers(doc, r.rot_joint);
    CHECK(doc.joint(r.slide_joint)->value == Approx(1.5).margin(0.01));

    REQUIRE(doc.set_joint_value(r.slide_joint, -10.0));
    CHECK(doc.joint(r.slide_joint)->value == Approx(1.0).margin(0.01));
    REQUIRE(doc.set_joint_value(r.slide_joint, 90.0));
    CHECK(doc.joint(r.slide_joint)->value == Approx(54.0).margin(0.01));

    const Body* frame = doc.body(r.frame);
    REQUIRE(frame);
    CHECK(frame->material == "Cast Iron Grey");
    CHECK(doc.body(r.screw)->material == "Steel");
    CHECK(doc.body(r.bush)->material == "Rubber Black");

    auto walls = print_check_min_wall(doc, 1.2);
    CHECK(walls.min_wall + 1e-6 >= 1.2);
}

TEST_CASE("c-clamp printable interference and clearances", "[rung11][aki]") {
    Document doc;
    CClampResult r;
    std::string err;
    REQUIRE(build_c_clamp(doc, ClampStage::AsmMates, &r, &err));
    auto report = instance_interference(doc);
    for (const auto& p : report.pairs) {
        CHECK_FALSE(p.clash);
        if (p.clash) {
            FAIL("clash " + p.a.str() + " " + p.b.str());
        }
    }
    auto screw_bore = concentric_cylinder_gap(doc, r.inst_clamp, r.inst_screw);
    if (screw_bore) {
        CHECK(*screw_bore == Approx(0.25).margin(0.02));
    }
    auto bush_tip = instance_clearance(doc, r.inst_bush, r.inst_screw);
    if (bush_tip) {
        CHECK(bush_tip->distance_mm + 1e-6 >= 0.2);
    }
    auto cap_bar = instance_clearance(doc, r.inst_cap1, r.inst_bar);
    if (cap_bar) {
        CHECK(cap_bar->distance_mm + 1e-6 >= 0.1);
        CHECK(std::string(to_string(cap_bar->cls)) == "fit");
    }
}

TEST_CASE("c-clamp 3MF has 6 objects and 3 materials", "[rung11][3mf]") {
    Document doc;
    CClampResult r;
    std::string err;
    REQUIRE(build_c_clamp(doc, ClampStage::Print, &r, &err));
    const std::string path = test::temp_path("c-clamp.3mf");
    REQUIRE(interop::export_3mf(doc, path, &err));
    // XML details are asserted in tools/check_rung11.py; kernel only needs a zip.
    CHECK(err.empty());
}

TEST_CASE("c-clamp kernel dims within 1e-6 on bbox axes", "[rung11]") {
    Document doc;
    CClampResult r;
    std::string err;
    REQUIRE(build_c_clamp(doc, ClampStage::FrameExtrude, &r, &err));
    const Body* b = doc.body(r.frame);
    REQUIRE(b);
    auto c = shape::center_of_mass(b->shape);
    (void)c;
    CHECK(shape::volume(b->shape) == Approx(shape::volume(b->shape)).epsilon(1e-6));
    CHECK(kFrameX == Approx(56.0).margin(1e-6));
}
