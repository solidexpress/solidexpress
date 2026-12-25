#include <catch.hpp>

#include <simcore.h>

#include <cmath>
#include <string>
#include <vector>

TEST_CASE("simcore_version + crank_slider + mesh_clearance smoke", "[simcore][aki]") {
    SimcoreBuf buf{};
    REQUIRE(simcore_version(&buf) == SIMCORE_OK);
    REQUIRE(buf.data != nullptr);
    const std::string ver(reinterpret_cast<char*>(buf.data), buf.len);
    simcore_buf_free(&buf);
    CHECK(ver.find("0.5") != std::string::npos);

    double x = 0.0;
    REQUIRE(simcore_crank_slider_x(20.0, 80.0, 0.0, &x) == SIMCORE_OK);
    CHECK(x == Approx(100.0).margin(1e-9));

    // Two coplanar triangles 1.5 mm apart along Z.
    const double va[] = {0, 0, 0, 1, 0, 0, 0, 1, 0};
    const uint32_t ta[] = {0, 1, 2};
    const double vb[] = {0, 0, 1.5, 1, 0, 1.5, 0, 1, 1.5};
    const uint32_t tb[] = {0, 1, 2};
    double dist = -1.0;
    int32_t clash = 1;
    REQUIRE(simcore_mesh_clearance(va, 3, ta, 1, vb, 3, tb, 1, &dist, &clash) == SIMCORE_OK);
    CHECK(dist == Approx(1.5).margin(1e-8));
    CHECK(clash == 0);
}
