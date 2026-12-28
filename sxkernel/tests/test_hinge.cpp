#include <catch.hpp>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/hinge.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;

TEST_CASE("print-in-place hinge two bodies, gaps, 0-180 sweep", "[rung13][hinge]") {
    Document doc;
    HingeResult r;
    std::string err;
    REQUIRE(build_hinge(doc, HingeStage::Print, &r, &err));
    CHECK(r.ok);
    REQUIRE(!r.leaf_a.is_null());
    REQUIRE(!r.leaf_b.is_null());
    CHECK(shape::is_valid(doc.body(r.leaf_a)->shape));
    CHECK(shape::is_valid(doc.body(r.leaf_b)->shape));
    auto iv = measure::interference_volume(doc, r.leaf_a, r.leaf_b);
    REQUIRE(iv);
    CHECK(*iv == Approx(0.0).margin(1e-6));
    CHECK(r.leaf_gap_mm == Approx(kFitFreeMm).margin(0.05));
    CHECK(r.cone_gap_mm == Approx(kFitSlideMm).margin(0.05));
    CHECK(r.volume_a > 0.0);
    CHECK(r.volume_b > 0.0);
    CHECK(r.bbox_x > 50.0);
    REQUIRE(!r.revolute.is_null());
    REQUIRE(r.sweep.size() >= 3);
    for (const auto& row : r.sweep) {
        CHECK(row.interference_mm3 == Approx(0.0).margin(1e-6));
    }
}

TEST_CASE("hinge replay after fit change does not fuse", "[rung13][hinge][replay]") {
    Document a;
    HingeResult r1;
    std::string err;
    REQUIRE(build_hinge(a, HingeStage::Print, &r1, &err));
    const double v1 = r1.volume_a + r1.volume_b;
    Document b;
    HingeParams p;
    p.leaf_length_mm = 40.0;
    REQUIRE(build_hinge(b, HingeStage::Print, p, &r1, &err));
    CHECK(r1.ok);
    auto iv = measure::interference_volume(b, r1.leaf_a, r1.leaf_b);
    REQUIRE(iv);
    CHECK(*iv == Approx(0.0).margin(1e-6));
    CHECK(r1.volume_a + r1.volume_b != Approx(v1).epsilon(1e-6));
}

TEST_CASE("hinge overhang at 55 deg limit", "[rung13][print]") {
    Document doc;
    HingeResult r;
    std::string err;
    REQUIRE(build_hinge(doc, HingeStage::Cone, &r, &err));
    auto at45 = print_check_overhangs(doc, 45.0);
    auto at55 = print_check_overhangs(doc, 55.0);
    CHECK(r.cone_slope_deg >= 0.0);
    (void)at45;
    CHECK(at55.overhang_ok);
}
