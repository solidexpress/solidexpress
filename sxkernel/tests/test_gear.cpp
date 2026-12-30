#include <catch.hpp>
#include <cmath>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/gear.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

#include <TopExp_Explorer.hxx>
#include <TopAbs_ShapeEnum.hxx>

using namespace sx;

namespace {
int face_count(const TopoDS_Shape& s) {
    int n = 0;
    for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next()) ++n;
    return n;
}
}  // namespace

TEST_CASE("planetary ratio refusals", "[gear][rung16]") {
    std::string code, err;
    CHECK_FALSE(validate_planetary_ratio(12, 12, 35, 3, &code, &err));
    CHECK(code == "gear.invalid_ratio");
    CHECK_FALSE(validate_planetary_ratio(12, 12, 36, 5, &code, &err));
    CHECK(code == "gear.invalid_ratio");
    CHECK(validate_planetary_ratio(12, 12, 36, 3, &code, &err));
    CHECK(validate_gear_params(GearParams{}, &code, &err));
    GearParams bad;
    bad.teeth = 2;
    CHECK_FALSE(validate_gear_params(bad, &code, &err));
    CHECK(code == "gear.invalid_params");
}

TEST_CASE("involute spur gear is a solid", "[gear][rung16]") {
    Document doc;
    GearParams p;
    p.teeth = 16;
    p.module_mm = 2.0;
    p.height_mm = 8.0;
    p.helix_angle_deg = 0.0;
    p.bore_diameter_mm = 6.0;
    p.backlash_mm = 0.30;
    GearResult r;
    std::string err;
    REQUIRE(add_gear(doc, p, &r, &err));
    CHECK(r.ok);
    REQUIRE(!r.body.is_null());
    CHECK(shape::is_valid(doc.body(r.body)->shape));
    CHECK(r.volume > 0.0);
    CHECK(face_count(doc.body(r.body)->shape) > 0);
    CHECK(r.pitch_radius_mm == Approx(16.0).margin(1e-9));
}

TEST_CASE("herringbone planetary gearbox, ratio, clearance, sweep", "[gear][rung16]") {
    Document doc;
    GearboxParams p;
    GearboxResult r;
    std::string err;
    REQUIRE(build_planetary(doc, p, &r, &err));
    INFO(err);
    INFO(r.error);
    CHECK(r.ok);
    CHECK(r.z_sun == 12);
    CHECK(r.z_planet == 12);
    CHECK(r.z_ring == 36);
    CHECK(r.planets.size() == 3);
    CHECK(doc.body_ids().size() >= 5);
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        REQUIRE(b);
        CHECK(face_count(b->shape) > 0);
    }
    CHECK(r.carrier_sun_ratio == Approx(12.0 / 48.0).epsilon(0.001));
    CHECK(std::abs(r.measured_ratio - r.carrier_sun_ratio) / r.carrier_sun_ratio < 0.001);
    CHECK(r.backlash_mm == Approx(kFitFreeMm).margin(0.03));
    CHECK(r.min_clearance_mm + 1e-9 >= 0.27);
    REQUIRE(!r.joint_sun.is_null());
    REQUIRE(!r.joint_carrier.is_null());
    CHECK(r.sweep.size() >= 4);
    for (const auto& row : r.sweep) {
        INFO(row.parameter);
        INFO(row.min_clearance_mm);
        CHECK_FALSE(row.clash);
    }
    CHECK(r.interference_ok);
    auto iv = measure::interference_volume(doc, r.inst_sun, r.inst_planets.front());
    if (iv) CHECK(*iv == Approx(0.0).margin(1.0));
    auto md = measure::min_distance(doc, r.inst_sun, r.inst_planets.front());
    REQUIRE(md);
    CHECK(md->distance >= kFitFreeMm - 0.03);
    CHECK(r.overhang_ok);
    auto over = print_check_overhangs(doc, 45.0);
    CHECK(over.overhang_ok);
    auto clr = print_check_clearance(doc);
    for (const auto& pair : clr) {
        CHECK(pair.cls != "clash");
    }
}

TEST_CASE("feature.gear internal ring", "[gear][rung16]") {
    Document doc;
    GearParams p;
    p.teeth = 36;
    p.internal = true;
    p.module_mm = 2.0;
    p.height_mm = 12.0;
    p.helix_angle_deg = 25.0;
    p.backlash_mm = 0.30;
    GearResult r;
    std::string err;
    const bool added = add_gear(doc, p, &r, &err);
    INFO(err);
    INFO(r.error);
    REQUIRE(added);
    CHECK(r.internal);
    CHECK(r.herringbone);
    CHECK(r.volume > 0.0);
    CHECK(face_count(doc.body(r.body)->shape) > 0);
}
