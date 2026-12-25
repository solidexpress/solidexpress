#include <catch.hpp>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;

TEST_CASE("overhang support percent is monotonic in 30-70 threshold", "[print][checks]") {
    Document doc;
    // Cone 20→0 over 20 mm: slant ~45°, so the 30°–70° slider actually moves.
    const EntityId body = doc.add_body(shape::make_cone(20, 0, 20), "cone");
    PrintSetup s = doc.print_setup();
    double prev = 1e9;
    std::vector<double> samples;
    for (double deg : {30.0, 40.0, 50.0, 60.0, 70.0}) {
        s.overhang_deg = deg;
        const PrintReport r = print_analyze_with(doc, body, s);
        REQUIRE(r.support_area_pct <= prev + 1e-6);
        samples.push_back(r.support_area_pct);
        prev = r.support_area_pct;
    }
    CHECK(samples.front() >= samples.back());
}

TEST_CASE("min wall flags <1.2 mm and clears >=1.2 mm", "[print][checks]") {
    Document thin;
    thin.add_body(shape::make_box(20, 20, 1.0), "thin");
    auto r_thin = print_check_min_wall(thin, 1.2);
    CHECK_FALSE(r_thin.wall_ok);
    REQUIRE_FALSE(r_thin.wall_violations.empty());
    CHECK(r_thin.wall_violations.front().thickness_mm < 1.2);

    Document ok;
    ok.add_body(shape::make_box(20, 20, 1.2), "ok");
    auto r_ok = print_check_min_wall(ok, 1.2);
    CHECK(r_ok.wall_ok);
    CHECK(r_ok.wall_violations.empty());
}

TEST_CASE("bed-face detection picks the largest flat face", "[print][checks]") {
    Document doc;
    doc.add_body(shape::make_box(40, 20, 10), "plate");
    auto faces = print_detect_bed_faces(doc);
    REQUIRE_FALSE(faces.empty());
    CHECK(faces.front().area_mm2 == Approx(40.0 * 20.0).margin(1.0));
    for (size_t i = 1; i < faces.size(); ++i) {
        CHECK(faces[i].area_mm2 <= faces.front().area_mm2 + 1e-6);
    }
}

TEST_CASE("print-together clearance groups call simcore/AKI", "[print][checks][aki]") {
    Document doc;
    doc.set_kind(Document::Kind::Assembly);
    const auto src = doc.add_body(shape::make_box(10, 10, 10), "Box");
    REQUIRE(!doc.add_instance(src, {0, 0, 0}, {0, 0, 0, 1}, "A").is_null());
    REQUIRE(!doc.add_instance(src, {20, 0, 0}, {0, 0, 0, 1}, "B").is_null());
    auto pairs = print_check_clearance(doc);
    REQUIRE_FALSE(pairs.empty());
    CHECK(pairs.front().cls == "ok");
    CHECK(pairs.front().distance_mm == Approx(10.0).margin(0.5));

    Document clash;
    clash.set_kind(Document::Kind::Assembly);
    const auto csrc = clash.add_body(shape::make_box(10, 10, 10), "Box");
    clash.add_instance(csrc, {0, 0, 0}, {0, 0, 0, 1}, "A");
    clash.add_instance(csrc, {5, 0, 0}, {0, 0, 0, 1}, "B");
    auto cp = print_check_clearance(clash);
    REQUIRE_FALSE(cp.empty());
    CHECK(cp.front().cls == "clash");
}
