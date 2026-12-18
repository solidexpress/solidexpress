#include <catch.hpp>

#include <array>
#include <cmath>
#include <memory>
#include <random>
#include <string>
#include <vector>

#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <gp_Pnt.hxx>

#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch_tools.hpp"

using namespace sx;

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kDeg = 17.0 * kPi / 180.0;

std::array<double, 2> world(double xp, double yp) {
    return {xp * std::cos(kDeg) - yp * std::sin(kDeg),
            xp * std::sin(kDeg) + yp * std::cos(kDeg)};
}

struct RegionSnap {
    size_t n = 0;
    std::vector<double> area, cx, cy;
};

RegionSnap snap_faces(const std::vector<TopoDS_Shape>& faces) {
    RegionSnap s;
    s.n = faces.size();
    for (const auto& f : faces) {
        GProp_GProps props;
        BRepGProp::SurfaceProperties(f, props);
        s.area.push_back(props.Mass());
        gp_Pnt c = props.CentreOfMass();
        s.cx.push_back(c.X());
        s.cy.push_back(c.Y());
    }
    return s;
}

Sketch make_spanner_chr() {
    Sketch sk("Spanner");
    const double xj = -25.0 * std::sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5));
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5);
    auto o_hi = world(xj, 12.5);
    auto o_lo = world(xj, -12.5);
    auto i_hi = world(xj + 20.0, 12.5);
    auto i_lo = world(xj + 20.0, -12.5);
    sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    const double cx_local = (xj + 20.0) - std::sqrt(15.0 * 15.0 - 12.5 * 12.5);
    auto c15 = world(cx_local, 0.0);
    auto throat = world(cx_local + 15.0, 0.0);
    double sa = std::atan2(i_lo[1] - c15[1], i_lo[0] - c15[0]);
    double ea = std::atan2(i_hi[1] - c15[1], i_hi[0] - c15[0]);
    if (ea < sa) ea += 2.0 * kPi;
    double mid = std::atan2(throat[1] - c15[1], throat[0] - c15[0]);
    double from = mid - sa;
    while (from < 0) from += 2.0 * kPi;
    if (from > ea - sa + 1e-9) {
        std::swap(sa, ea);
        if (ea < sa) ea += 2.0 * kPi;
    }
    sk.add_arc(c15[0], c15[1], 15.0, sa, ea);
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
    sk.add_circle(240.0, 0.0, 16.5);
    sk.add_line(22.944, 10.0, 226.876, 10.0);
    sk.add_line(23.929, -10.0, 226.876, -10.0);
    return sk;
}

RegionSnap build_once() {
    Sketch sk = make_spanner_chr();
    std::string err;
    auto faces = sk.contour_faces(&err);
    INFO(err);
    return snap_faces(faces);
}

}  // namespace

TEST_CASE("spanner C+ring+handle region order is heap-independent",
          "[determinism][regions]") {
    const auto first = build_once();
    REQUIRE(first.n >= 3);
    std::mt19937 rng(424242);
    std::vector<std::unique_ptr<char[]>> keep;
    for (int round = 0; round < 40; ++round) {
        for (int i = 0; i < 200; ++i) {
            auto block = std::make_unique<char[]>(8 + rng() % 400);
            if (rng() % 3 == 0) keep.push_back(std::move(block));
        }
        if (keep.size() > 50) keep.erase(keep.begin() + (rng() % 20), keep.begin() + 40);
        const auto got = build_once();
        REQUIRE(got.n == first.n);
        REQUIRE(got.area.size() == first.area.size());
        for (size_t i = 0; i < first.n; ++i) {
            REQUIRE(got.area[i] == Approx(first.area[i]).margin(1e-9));
            REQUIRE(got.cx[i] == Approx(first.cx[i]).margin(1e-9));
            REQUIRE(got.cy[i] == Approx(first.cy[i]).margin(1e-9));
        }
    }
}
