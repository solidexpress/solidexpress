#include <catch.hpp>

#include <cmath>
#include <string>

#include <BRepAlgoAPI_Common.hxx>
#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/exact_value.hpp"
#include "sx/interop.hpp"
#include "sx/pliers.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"
#include "test_temp.hpp"

using namespace sx;

TEST_CASE("exact_value pliers fractions: 3/8 in is 9.525 mm", "[rung12][exact_value]") {
    auto a = parse_exact("3/8 in", {}, ExactKind::Length);
    REQUIRE(a.ok);
    CHECK(a.value == Approx(9.525));
    auto b = parse_exact("1/8 in", {}, ExactKind::Length);
    REQUIRE(b.ok);
    CHECK(b.value == Approx(kPlierNose));
    auto c = parse_exact("1/32 in", {}, ExactKind::Length);
    REQUIRE(c.ok);
    CHECK(c.value == Approx(kPlierSerrPitch));
    auto d = parse_exact("1/2 in", {}, ExactKind::Length);
    REQUIRE(d.ok);
    CHECK(d.value == Approx(kPlierPinH));
    auto e = parse_exact("1 1/2 in", {}, ExactKind::Length);
    REQUIRE(e.ok);
    CHECK(e.value == Approx(1.5 * kMmPerInch));
}

TEST_CASE("pliers pin and handle fixtures", "[rung12][pliers]") {
    Document doc;
    PliersResult r;
    std::string err;
    REQUIRE(build_pliers(doc, PliersStage::Serrations, &r, &err));
    INFO(err);
    REQUIRE(r.ok);
    REQUIRE_FALSE(r.pin.is_null());
    REQUIRE_FALSE(r.handle.is_null());
    const Body* pin = doc.body(r.pin);
    const Body* h = doc.body(r.handle);
    REQUIRE(pin);
    REQUIRE(h);
    Bnd_Box bp, bh;
    BRepBndLib::Add(pin->shape, bp);
    BRepBndLib::Add(h->shape, bh);
    double xmin, ymin, zmin, xmax, ymax, zmax;
    bp.Get(xmin, ymin, zmin, xmax, ymax, zmax);
    CHECK(std::abs((xmax - xmin) - kPlierPinD) < 1e-6);
    CHECK(std::abs((zmax - zmin) - kPlierPinH) < 1e-6);
    bh.Get(xmin, ymin, zmin, xmax, ymax, zmax);
    CHECK((zmax - zmin) == Approx(kPlierLap).margin(1e-4));
    CHECK(shape::volume(h->shape) > 1.0);
    REQUIRE_FALSE(r.handle_spline.is_null());
    const double v0 = shape::volume(doc.body(r.handle_spline)->shape);
    Document d2;
    PliersResult r2;
    REQUIRE(build_pliers(d2, PliersStage::Serrations, &r2, &err));
    const double v1 = shape::volume(d2.body(r2.handle_spline)->shape);
    CHECK(std::abs(v1 - v0) / std::max(v0, 1.0) < 1e-6);
}

TEST_CASE("pliers assembly revolute 0-30 and sweep table", "[rung12][aki]") {
    Document doc;
    PliersResult r;
    std::string err;
    REQUIRE(build_pliers(doc, PliersStage::Motion, &r, &err));
    INFO(err);
    REQUIRE(r.ok);
    CHECK(doc.instances().size() == 3);
    REQUIRE_FALSE(r.revolute.is_null());
    const Joint* j = doc.joint(r.revolute);
    REQUIRE(j);
    CHECK(j->has_limits);
    CHECK(j->limit_min == Approx(0.0));
    CHECK(j->limit_max == Approx(30.0 * 3.14159265358979323846 / 180.0).margin(1e-9));
    REQUIRE(r.sweep.size() == 31);
    CHECK(r.sweep.front().theta_deg == Approx(0.0));
    CHECK(r.sweep.back().theta_deg == Approx(30.0));
    CHECK(r.sweep.front().tip_gap_mm == Approx(0.0).margin(1e-9));
    CHECK(r.sweep.back().tip_gap_mm == Approx(pliers_tip_gap_mm(30.0)).margin(1e-9));
    CHECK(pliers_tip_gap_mm(30.0) == Approx(12.7).margin(1e-9));
    for (const auto& row : r.sweep) {
        CHECK(row.interference_mm3 == Approx(0.0).margin(1e-4));
    }
    REQUIRE(doc.set_joint_value(r.revolute, 1.0));
    CHECK(doc.joint(r.revolute)->value == Approx(30.0 * 3.14159265358979323846 / 180.0).margin(1e-9));
}

TEST_CASE("pliers print variant hole, fine detail, 3MF objects", "[rung12][print][3mf]") {
    Document doc;
    PliersResult r;
    std::string err;
    REQUIRE(build_pliers(doc, PliersStage::Print, &r, &err));
    INFO(err);
    REQUIRE(r.print_variant);
    auto fine = pliers_fine_detail_json(0.4);
    CHECK(fine["pass"].get<bool>());
    CHECK(fine["pitch_mm"].get<double>() == Approx(kPlierSerrPitch).margin(1e-9));
    CHECK(fine["wedge_overhang_deg"].get<double>() == Approx(45.0));
    CHECK(std::string(fine["rule"].get<std::string>()).find("2 beads") != std::string::npos);

    auto report = instance_interference(doc);
    for (const auto& p : report.pairs) {
        const Instance* ia = doc.instance(p.a);
        const Instance* ib = doc.instance(p.b);
        if (!ia || !ib) continue;
        const bool pin_pair =
            ia->source_body == r.pin || ib->source_body == r.pin;
        if (pin_pair) CHECK_FALSE(p.clash);
    }

    const std::string path = test::temp_path("pliers.3mf");
    REQUIRE(interop::export_3mf(doc, path, &err));
}

TEST_CASE("pliers kernel dims within 1e-6 on pin axes", "[rung12]") {
    Document doc;
    PliersResult r;
    std::string err;
    REQUIRE(build_pliers(doc, PliersStage::Pin, &r, &err));
    const Body* pin = doc.body(r.pin);
    REQUIRE(pin);
    Bnd_Box b;
    BRepBndLib::Add(pin->shape, b);
    double xmin, ymin, zmin, xmax, ymax, zmax;
    b.Get(xmin, ymin, zmin, xmax, ymax, zmax);
    CHECK(std::abs((xmax - xmin) - kPlierPinD) < 1e-6);
    CHECK(std::abs((ymax - ymin) - kPlierPinD) < 1e-6);
    CHECK(std::abs((zmax - zmin) - kPlierPinH) < 1e-6);
    const double vol = shape::volume(pin->shape);
    const double want = 3.14159265358979323846 * (0.5 * kPlierPinD) * (0.5 * kPlierPinD) * kPlierPinH;
    CHECK(std::abs(vol - want) / want < 1e-6);
}
