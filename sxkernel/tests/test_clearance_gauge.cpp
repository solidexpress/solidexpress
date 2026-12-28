#include <catch.hpp>

#include "test_temp.hpp"

#include <chrono>
#include <cmath>
#include <regex>
#include <string>

#include <miniz.h>

#include "sx/clearance_gauge.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;
using sx::test::TmpFile;

namespace {

std::string model_xml(const std::string& path) {
    mz_zip_archive zip{};
    REQUIRE(mz_zip_reader_init_file(&zip, path.c_str(), 0));
    size_t sz = 0;
    void* p = mz_zip_reader_extract_file_to_heap(&zip, "3D/3dmodel.model", &sz, 0);
    REQUIRE(p != nullptr);
    std::string xml(static_cast<char*>(p), sz);
    mz_free(p);
    mz_zip_reader_end(&zip);
    return xml;
}

int count_re(const std::string& xml, const std::string& re) {
    std::regex r(re);
    return static_cast<int>(std::distance(std::sregex_iterator(xml.begin(), xml.end(), r),
                                          std::sregex_iterator()));
}

}  // namespace

TEST_CASE("clearance gauge gaps measure 0.50/0.40/0.30/0.20/0.15 ±0.005", "[print][gauge][aki]") {
    Document doc;
    ClearanceGaugeSpec spec;
    spec.include_coupon = false;
    ClearanceGaugeResult r;
    std::string err;
    REQUIRE(insert_clearance_gauge(doc, spec, &r, &err));
    REQUIRE(r.stations.size() == 5);
    REQUIRE(!r.base.is_null());
    // insert_clearance_gauge fills measured_mm; re-measure stays consistent.
    CHECK(r.stations[0].measured_mm > 0.0);
    REQUIRE(measure_gauge_gaps(doc, &r));
    const double want[] = {0.50, 0.40, 0.30, 0.20, 0.15};
    for (int i = 0; i < 5; ++i) {
        CHECK(r.stations[static_cast<size_t>(i)].gap_mm == Approx(want[i]));
        CHECK(r.stations[static_cast<size_t>(i)].ok);
        CHECK(r.stations[static_cast<size_t>(i)].measured_mm ==
              Approx(want[i]).margin(kGaugeGapTolMm));
    }
}

TEST_CASE("clearance gauge exports multi-object 3MF", "[print][gauge][3mf]") {
    Document doc;
    ClearanceGaugeSpec spec;
    spec.include_coupon = false;
    ClearanceGaugeResult r;
    std::string err;
    REQUIRE(insert_clearance_gauge(doc, spec, &r, &err));
    TmpFile mf("sx_gauge.3mf");
    REQUIRE(interop::export_3mf(doc, mf.path, &err));
    const std::string xml = model_xml(mf.path);
    CHECK(xml.find("unit=\"millimeter\"") != std::string::npos);
    CHECK(count_re(xml, "<object\\s") >= 6);
    CHECK(xml.find("<item ") != std::string::npos);
}

TEST_CASE("0.25 freed calibrates per-side fits and regenerates coupon < 2s",
          "[print][gauge][calibrate]") {
    auto parsed = parse_fit_calibration("0.25 freed");
    REQUIRE(parsed.ok);
    CHECK(parsed.freed_gap_mm == Approx(0.25));
    CHECK(parsed.slide_mm == Approx(0.25));
    CHECK(parsed.snug_mm == Approx(0.15));
    CHECK(parsed.press_mm == Approx(0.05));
    CHECK(parsed.free_mm == Approx(0.35));

    Document doc;
    ClearanceGaugeSpec spec;
    spec.include_coupon = true;
    ClearanceGaugeResult r;
    std::string err;
    REQUIRE(insert_clearance_gauge(doc, spec, &r, &err));
    REQUIRE(!r.coupon.is_null());
    const Body* coupon0 = doc.body(r.coupon);
    REQUIRE(coupon0);
    const double v0 = shape::volume(coupon0->shape);

    PrinterFitProfile p = doc.active_fit_profile();
    apply_calibration(p, parsed);
    const auto t0 = std::chrono::steady_clock::now();
    REQUIRE(doc.upsert_fit_profile(p, true));
    const auto ms = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    CHECK(ms < 2.0);
    const Body* coupon1 = doc.body(r.coupon);
    REQUIRE(coupon1);
    const double v1 = shape::volume(coupon1->shape);
    REQUIRE(v1 < v0);
    CHECK(doc.active_fit_profile().slide_mm == Approx(0.25));
}

TEST_CASE("calibration accepts smallest freed of a checklist", "[print][gauge][calibrate]") {
    auto c = parse_fit_calibration("0.50 0.40 0.30 freed");
    REQUIRE(c.ok);
    CHECK(c.freed_gap_mm == Approx(0.30));
    CHECK(c.slide_mm == Approx(0.30));
}
