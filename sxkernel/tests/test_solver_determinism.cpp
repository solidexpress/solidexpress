#include <catch.hpp>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <memory>
#include <random>
#include <string>
#include <vector>

#ifdef __unix__
#include <sys/wait.h>
#include <unistd.h>
#endif

#include "sx/sketch.hpp"
#include "sx/solver.hpp"

using namespace sx;

namespace {

constexpr double kPi = 3.14159265358979323846;

void shuffle_heap(std::mt19937& rng, std::vector<std::unique_ptr<char[]>>& keep) {
    for (int i = 0; i < 200; ++i) {
        auto block = std::make_unique<char[]>(8 + rng() % 400);
        if (rng() % 3 == 0) keep.push_back(std::move(block));
    }
    if (keep.size() > 50) keep.erase(keep.begin() + (rng() % 20), keep.begin() + 40);
}

struct SolveSnap {
    std::vector<uint64_t> bits;
    int dofs = -1;
    std::vector<std::string> conflicting;
    std::vector<std::string> redundant;
    bool operator==(const SolveSnap& o) const {
        return bits == o.bits && dofs == o.dofs && conflicting == o.conflicting
            && redundant == o.redundant;
    }
};

SolveSnap snap_of(const Sketch& sk, const SolveResult& res) {
    SolveSnap s;
    s.dofs = res.dofs;
    for (const auto& id : res.conflicting) s.conflicting.push_back(id.str());
    for (const auto& id : res.redundant) s.redundant.push_back(id.str());
    for (size_t i = 0; i < sk.param_count(); ++i) {
        double v = sk.param(i);
        uint64_t u;
        std::memcpy(&u, &v, sizeof u);
        s.bits.push_back(u);
    }
    return s;
}

// Rung-7 / film_spanner "C": ellipse + centerlines + jaw + 55/50/20, not pinned.
Sketch make_spanner_c() {
    Sketch sk("SpannerC");
    const double a17 = 17.0 * kPi / 180.0;
    auto hcl = sk.add_line(-40, 0, 80, 0);
    sk.set_construction(hcl, true);
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, a17 + kPi * 0.5);
    auto cl17 = sk.add_line(-50 * std::cos(a17), -50 * std::sin(a17), 80 * std::cos(a17),
                           80 * std::sin(a17));
    sk.set_construction(cl17, true);
    sk.add_constraint(ConstraintType::Angle, {{hcl, PointRole::Self}, {cl17, PointRole::Self}}, a17);
    auto jaw = sk.add_line(-24.95, 5.44, -5.82, 11.29);
    sk.add_constraint(ConstraintType::Parallel, {{jaw, PointRole::Self}, {cl17, PointRole::Self}},
                      0.0);
    sk.add_constraint(ConstraintType::PointOnLine, {{jaw, PointRole::Start}, {hcl, PointRole::Self}},
                      0.0);
    sk.add_constraint(ConstraintType::Distance, {{ell, PointRole::Start}, {ell, PointRole::End}},
                      55.0);
    sk.add_constraint(ConstraintType::Distance,
                      {{ell, PointRole::MinorStart}, {ell, PointRole::MinorEnd}}, 50.0);
    sk.add_constraint(ConstraintType::Distance, {{jaw, PointRole::Start}, {jaw, PointRole::End}},
                      20.0);
    return sk;
}

// Rung-8 style fully constrained rectangle (H/V + two distances + origin pin).
Sketch make_rung08_rect() {
    Sketch sk("Rect");
    auto a = sk.add_line(0, 0, 40, 0);
    auto b = sk.add_line(40, 0, 40, 20);
    auto c = sk.add_line(40, 20, 0, 20);
    auto d = sk.add_line(0, 20, 0, 0);
    sk.add_constraint(ConstraintType::Horizontal, {{a, PointRole::Self}}, 0.0);
    sk.add_constraint(ConstraintType::Vertical, {{b, PointRole::Self}}, 0.0);
    sk.add_constraint(ConstraintType::Horizontal, {{c, PointRole::Self}}, 0.0);
    sk.add_constraint(ConstraintType::Vertical, {{d, PointRole::Self}}, 0.0);
    sk.add_constraint(ConstraintType::Distance, {{a, PointRole::Start}, {a, PointRole::End}}, 40.0);
    sk.add_constraint(ConstraintType::Distance, {{d, PointRole::Start}, {d, PointRole::End}}, 20.0);
    sk.add_constraint(ConstraintType::Fix, {{a, PointRole::Start}}, 0.0);
    return sk;
}

SolveSnap solve_once(Sketch (*make)()) {
    Sketch sk = make();
    auto solver = make_planegcs_backend();
    auto res = solver->solve(sk);
    return snap_of(sk, res);
}

void require_repeatable(Sketch (*make)(), int rounds) {
    const auto first = solve_once(make);
    REQUIRE_FALSE(first.bits.empty());
    std::mt19937 rng(12345);
    std::vector<std::unique_ptr<char[]>> keep;
    for (int round = 0; round < rounds; ++round) {
        shuffle_heap(rng, keep);
        REQUIRE(solve_once(make) == first);
    }
}

}  // namespace

TEST_CASE("planegcs solve does not depend on heap layout", "[sketch][solver][determinism]") {
    require_repeatable(make_spanner_c, 5);
    require_repeatable(make_rung08_rect, 5);
}

#ifdef __unix__
TEST_CASE("planegcs solve is bit-identical in a forked child",
          "[sketch][solver][determinism]") {
    const auto parent = solve_once(make_spanner_c);
    REQUIRE_FALSE(parent.bits.empty());
    int fds[2];
    REQUIRE(pipe(fds) == 0);
    pid_t pid = fork();
    REQUIRE(pid >= 0);
    if (pid == 0) {
        close(fds[0]);
        const auto child = solve_once(make_spanner_c);
        uint64_t n = child.bits.size();
        (void)!write(fds[1], &n, sizeof n);
        if (n) (void)!write(fds[1], child.bits.data(), n * sizeof(uint64_t));
        int32_t dofs = child.dofs;
        (void)!write(fds[1], &dofs, sizeof dofs);
        uint64_t nc = child.conflicting.size();
        (void)!write(fds[1], &nc, sizeof nc);
        for (const auto& s : child.conflicting) {
            uint64_t len = s.size();
            (void)!write(fds[1], &len, sizeof len);
            if (len) (void)!write(fds[1], s.data(), len);
        }
        uint64_t nr = child.redundant.size();
        (void)!write(fds[1], &nr, sizeof nr);
        for (const auto& s : child.redundant) {
            uint64_t len = s.size();
            (void)!write(fds[1], &len, sizeof len);
            if (len) (void)!write(fds[1], s.data(), len);
        }
        _exit(0);
    }
    close(fds[1]);
    auto read_full = [&](void* buf, size_t n) {
        auto* p = static_cast<char*>(buf);
        size_t got = 0;
        while (got < n) {
            ssize_t r = read(fds[0], p + got, n - got);
            REQUIRE(r > 0);
            got += static_cast<size_t>(r);
        }
    };
    uint64_t n = 0;
    read_full(&n, sizeof n);
    std::vector<uint64_t> bits(n);
    if (n) read_full(bits.data(), n * sizeof(uint64_t));
    int32_t dofs = 0;
    read_full(&dofs, sizeof dofs);
    REQUIRE(bits == parent.bits);
    REQUIRE(dofs == parent.dofs);
    uint64_t nc = 0;
    read_full(&nc, sizeof nc);
    std::vector<std::string> conflicting(nc);
    for (uint64_t i = 0; i < nc; ++i) {
        uint64_t len = 0;
        read_full(&len, sizeof len);
        conflicting[i].resize(len);
        if (len) read_full(conflicting[i].data(), len);
    }
    uint64_t nr = 0;
    read_full(&nr, sizeof nr);
    std::vector<std::string> redundant(nr);
    for (uint64_t i = 0; i < nr; ++i) {
        uint64_t len = 0;
        read_full(&len, sizeof len);
        redundant[i].resize(len);
        if (len) read_full(redundant[i].data(), len);
    }
    REQUIRE(conflicting == parent.conflicting);
    REQUIRE(redundant == parent.redundant);
    int status = 0;
    REQUIRE(waitpid(pid, &status, 0) == pid);
    REQUIRE(WIFEXITED(status));
    REQUIRE(WEXITSTATUS(status) == 0);
    close(fds[0]);
}
#endif
