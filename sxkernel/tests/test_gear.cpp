#include <catch.hpp>
#include <cmath>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/gear.hpp"
#include "sx/interop.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "test_temp.hpp"

#include <BRepAlgoAPI_Section.hxx>
#include <BRep_Tool.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>

#include <chrono>
#include <limits>
#include <vector>

using namespace sx;

namespace {
constexpr double kPi = 3.14159265358979323846;

int face_count(const TopoDS_Shape& s) {
    int n = 0;
    for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next()) ++n;
    return n;
}

double wrap_pi(double a) {
    while (a > kPi) a -= 2.0 * kPi;
    while (a < -kPi) a += 2.0 * kPi;
    return a;
}

double expected_twist_rad(double z, double h, double beta_deg, double rp, int hand) {
    const double beta = beta_deg * kPi / 180.0;
    const double half = 0.5 * h;
    const double phi_max = static_cast<double>(hand) * half * std::tan(beta) / std::max(1e-9, rp);
    if (z <= half) return phi_max * (z / std::max(1e-9, half));
    return phi_max * (1.0 - (z - half) / std::max(1e-9, half));
}

std::vector<gp_Pnt> section_points(const TopoDS_Shape& solid, double z) {
    BRepAlgoAPI_Section sec(solid, gp_Pln(gp_Pnt(0, 0, z), gp_Dir(0, 0, 1)));
    sec.Approximation(true);
    sec.Build();
    std::vector<gp_Pnt> pts;
    if (!sec.IsDone()) return pts;
    for (TopExp_Explorer ex(sec.Shape(), TopAbs_VERTEX); ex.More(); ex.Next()) {
        pts.push_back(BRep_Tool::Pnt(TopoDS::Vertex(ex.Current())));
    }
    return pts;
}

double pattern_phase(const std::vector<gp_Pnt>& pts, int teeth, bool internal, double tip_r) {
    double sr = 0.0, cr = 0.0;
    int n = 0;
    const double z = static_cast<double>(std::max(1, teeth));
    for (const auto& p : pts) {
        const double rad = std::hypot(p.X(), p.Y());
        if (internal) {
            if (rad > tip_r * 1.08 || rad < tip_r * 0.70) continue;
        } else {
            if (rad < tip_r * 0.92) continue;
        }
        const double a = std::atan2(p.Y(), p.X());
        sr += std::sin(z * a);
        cr += std::cos(z * a);
        ++n;
    }
    if (n < 3) return std::numeric_limits<double>::quiet_NaN();
    return std::atan2(sr, cr) / z;
}

double measured_twist(const TopoDS_Shape& solid, double z, double z0, int teeth, bool internal,
                      double tip_r) {
    const double p0 = pattern_phase(section_points(solid, z0), teeth, internal, tip_r);
    const double pz = pattern_phase(section_points(solid, z), teeth, internal, tip_r);
    REQUIRE(std::isfinite(p0));
    REQUIRE(std::isfinite(pz));
    return wrap_pi(pz - p0);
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
    INFO(err);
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
    CHECK(r.min_clearance_mm == Approx(kFitFreeMm).margin(0.03));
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
    auto md_rp = measure::min_distance(doc, r.inst_ring, r.inst_planets.front());
    REQUIRE(md_rp);
    CHECK(md_rp->distance == Approx(kFitFreeMm).margin(0.03));
    {
        sx::test::TmpFile mf("sx_rung16_gearbox.3mf");
        std::string xerr;
        REQUIRE(interop::export_3mf(doc, mf.path, &xerr));
        CHECK(xerr.empty());
    }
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

TEST_CASE("spur gear stays straight through height", "[gear][rung16][helix]") {
    Document doc;
    GearParams p;
    p.teeth = 16;
    p.module_mm = 2.0;
    p.height_mm = 8.0;
    p.helix_angle_deg = 0.0;
    p.backlash_mm = 0.30;
    GearResult r;
    std::string err;
    REQUIRE(add_gear(doc, p, &r, &err));
    CHECK_FALSE(r.herringbone);
    const TopoDS_Shape& s = doc.body(r.body)->shape;
    const double h = p.height_mm;
    const double z0 = 0.15;
    for (double z : {0.25 * h, 0.5 * h, 0.75 * h, h - 0.15}) {
        const double tw = measured_twist(s, z, z0, p.teeth, false, r.tip_radius_mm);
        INFO(z);
        CHECK(tw == Approx(0.0).margin(0.03));
    }
}

TEST_CASE("herringbone tooth rotation reverses at mid-height", "[gear][rung16][helix]") {
    const double h = kGearHeightMm;
    const double beta = kGearHelixDeg;
    const double zs[] = {0.25 * h, 0.5 * h, 0.75 * h, h - 0.20};
    const double z0 = 0.20;

    auto check_body = [&](const GearParams& p, int want_hand) {
        Document doc;
        GearParams gp = p;
        gp.helix_angle_deg = beta;
        gp.helix_hand = want_hand;
        gp.height_mm = h;
        gp.module_mm = kGearModuleMm;
        gp.pressure_angle_deg = kGearPressureDeg;
        gp.backlash_mm = kFitFreeMm;
        GearResult r;
        std::string err;
        const auto t0 = std::chrono::steady_clock::now();
        REQUIRE(add_gear(doc, gp, &r, &err));
        const double ms =
            std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
        INFO(err);
        INFO(r.error);
        INFO(ms);
        CHECK(r.herringbone);
        CHECK(r.helix_hand == want_hand);
        CHECK(ms < 120000.0);
        const TopoDS_Shape& s = doc.body(r.body)->shape;
        const int faces = face_count(s);
        INFO(faces);
        CHECK(faces > 4);
        CHECK(faces < 800);
        for (double z : zs) {
            const double got = measured_twist(s, z, z0, gp.teeth, gp.internal,
                                              gp.internal ? r.tip_radius_mm : r.tip_radius_mm);
            const double want = expected_twist_rad(z, h, beta, r.pitch_radius_mm, want_hand) -
                                expected_twist_rad(z0, h, beta, r.pitch_radius_mm, want_hand);
            INFO(z);
            INFO(got);
            INFO(want);
            CHECK(got == Approx(want).margin(0.06));
        }
        const double q = measured_twist(s, 0.25 * h, z0, gp.teeth, gp.internal, r.tip_radius_mm);
        const double m = measured_twist(s, 0.50 * h, z0, gp.teeth, gp.internal, r.tip_radius_mm);
        const double u = measured_twist(s, 0.75 * h, z0, gp.teeth, gp.internal, r.tip_radius_mm);
        CHECK(std::abs(m) > std::abs(q) * 0.8);
        CHECK(q == Approx(u).margin(0.06));
        CHECK(q * static_cast<double>(want_hand) > 0.0);
        return r;
    };

    GearParams sun;
    sun.teeth = kGearSunTeeth;
    sun.bore_diameter_mm = kGearBoreSunMm;
    sun.name = "sun";
    GearResult rs = check_body(sun, 1);

    GearParams planet;
    planet.teeth = kGearPlanetTeeth;
    planet.bore_diameter_mm = kGearBorePlanetMm;
    planet.name = "planet";
    GearResult rp = check_body(planet, -1);

    GearParams ring;
    ring.teeth = kGearRingTeeth;
    ring.internal = true;
    ring.name = "ring";
    GearResult rr = check_body(ring, -1);

    CHECK(rs.helix_hand == -rp.helix_hand);
    CHECK(rp.helix_hand == rr.helix_hand);
}
