#include <catch.hpp>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <memory>
#include <random>
#include <vector>

#include "sx/sketch.hpp"
#include "sx/solver.hpp"

using namespace sx;

namespace {

// planegcs orders its parameter and constraint maps by pointer. Before the fix
// the order followed malloc addresses, so the same sketch solved to slightly
// (or very) different places depending on heap history. This builds the spanner
// "C" sketch (ellipse + centerlines + jaw + dimensions, deliberately not pinned
// to the origin and with a redundant pair) and returns every param bit-exactly.
std::vector<uint64_t> solve_spanner_c() {
    Sketch sk("SpannerC");
    constexpr double kPi = 3.14159265358979323846;
    const double a17 = 17.0 * kPi / 180.0;
    auto hcl = sk.add_line(-40, 0, 80, 0);
    sk.set_construction(hcl, true);
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, a17 + kPi * 0.5);
    auto cl17 = sk.add_line(-50 * std::cos(a17), -50 * std::sin(a17), 80 * std::cos(a17), 80 * std::sin(a17));
    sk.set_construction(cl17, true);
    sk.add_constraint(ConstraintType::Angle, {{hcl, PointRole::Self}, {cl17, PointRole::Self}}, a17);
    auto jaw = sk.add_line(-24.95, 5.44, -5.82, 11.29);
    sk.add_constraint(ConstraintType::Parallel, {{jaw, PointRole::Self}, {cl17, PointRole::Self}}, 0.0);
    sk.add_constraint(ConstraintType::PointOnLine, {{jaw, PointRole::Start}, {hcl, PointRole::Self}}, 0.0);
    sk.add_constraint(ConstraintType::Distance, {{ell, PointRole::Start}, {ell, PointRole::End}}, 55.0);
    sk.add_constraint(ConstraintType::Distance, {{ell, PointRole::MinorStart}, {ell, PointRole::MinorEnd}}, 50.0);
    sk.add_constraint(ConstraintType::Distance, {{jaw, PointRole::Start}, {jaw, PointRole::End}}, 20.0);
    auto solver = make_planegcs_backend();
    solver->solve(sk);
    std::vector<uint64_t> bits;
    for (size_t i = 0; i < sk.param_count(); ++i) {
        double v = sk.param(i);
        uint64_t u;
        std::memcpy(&u, &v, sizeof u);
        bits.push_back(u);
    }
    return bits;
}

}  // namespace

TEST_CASE("planegcs solve does not depend on heap layout", "[sketch][solver][determinism]") {
    const auto first = solve_spanner_c();
    REQUIRE_FALSE(first.empty());
    std::mt19937 rng(12345);
    std::vector<std::unique_ptr<char[]>> keep;
    for (int round = 0; round < 40; ++round) {
        // Shuffle the heap: odd-sized blocks, some kept, some freed out of order.
        for (int i = 0; i < 200; ++i) {
            auto block = std::make_unique<char[]>(8 + rng() % 400);
            if (rng() % 3 == 0) keep.push_back(std::move(block));
        }
        if (keep.size() > 50) keep.erase(keep.begin() + (rng() % 20), keep.begin() + 40);
        REQUIRE(solve_spanner_c() == first);  // bit-identical, not Approx
    }
}
