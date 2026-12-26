#include <catch.hpp>

#include <cmath>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;
using nlohmann::json;

TEST_CASE("PrinterFitProfile labels fits per side", "[print][fit]") {
    const auto p = default_fit_profile();
    CHECK(std::string(PrinterFitProfile::kFitsUnit) == "mm per side");
    CHECK(p.press_mm == Approx(0.025));
    CHECK(p.snug_mm == Approx(0.10));
    CHECK(p.slide_mm == Approx(0.20));
    CHECK(p.free_mm == Approx(0.30));
    CHECK(p.press_mm >= 0.00);
    CHECK(p.press_mm <= 0.05);
    CHECK(p.fit_mm(FitClass::Snug) == Approx(0.10));
    CHECK(p.hole_diameter_addend_mm(FitClass::Snug) == Approx(2.0 * (0.10 + p.hole_compensation_mm)));
    auto j = fit_profile_public_json(p);
    CHECK(j["fits_label"] == "per side");
    CHECK(j["fits_per_side_mm"]["slide"] == Approx(0.20));
    auto profiles = default_fit_profiles();
    REQUIRE(profiles.size() >= 2);
    CHECK(profiles[0].filament == "pla");
    CHECK(profiles[1].filament == "petg");
}

TEST_CASE("named fit hole regenerates when profile changes", "[print][fit][hole]") {
    Document doc;
    FeatureGraph& graph = doc.graph();
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 20.0}, {"b", 20.0}, {"c", 10.0}};
    auto box_fid = graph.add(std::move(box));

    Feature hole;
    hole.type = FeatureType::Hole;
    hole.params = {{"target", box_fid.str()},
                   {"type", "simple"},
                   {"position", json::array({10.0, 10.0, 10.0})},
                   {"direction", json::array({0.0, 0.0, -1.0})},
                   {"nominal", 10.0},
                   {"fit", "snug"},
                   {"depth", 0.0}};
    graph.add(std::move(hole));

    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    EntityId body_id = graph.feature(box_fid)->output_body;
    const double vol0 = 20.0 * 20.0 * 10.0;
    const auto& prof = doc.active_fit_profile();
    const double d1 = 10.0 + prof.hole_diameter_addend_mm(FitClass::Snug);
    const double drop1 = vol0 - shape::volume(doc.body(body_id)->shape);
    REQUIRE(drop1 == Approx(M_PI * 0.25 * d1 * d1 * 10.0).epsilon(0.03));

    PrinterFitProfile edited = prof;
    edited.snug_mm = 0.20;
    REQUIRE(doc.upsert_fit_profile(edited, true));
    const double d2 = 10.0 + doc.active_fit_profile().hole_diameter_addend_mm(FitClass::Snug);
    REQUIRE(d2 > d1);
    const double drop2 = vol0 - shape::volume(doc.body(body_id)->shape);
    REQUIRE(drop2 == Approx(M_PI * 0.25 * d2 * d2 * 10.0).epsilon(0.03));
    REQUIRE(drop2 > drop1);
}

TEST_CASE("named fit thread volume tracks per-side clearance", "[print][fit][thread]") {
    Document doc;
    FeatureGraph& graph = doc.graph();
    Feature cyl;
    cyl.type = FeatureType::Primitive;
    cyl.params = {{"kind", "cylinder"}, {"a", 10.0}, {"b", 30.0}};
    auto cyl_fid = graph.add(std::move(cyl));
    Feature thread;
    thread.type = FeatureType::Thread;
    thread.params = {{"target", cyl_fid.str()},
                     {"axis_point", json::array({0.0, 0.0, 0.0})},
                     {"axis_dir", json::array({0.0, 0.0, 1.0})},
                     {"major_radius", 10.0},
                     {"pitch", 3.0},
                     {"turns", 8.0},
                     {"depth", 1.5},
                     {"profile_angle_deg", 60.0},
                     {"fit", "press"}};
    graph.add(std::move(thread));
    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    EntityId body_id = graph.feature(cyl_fid)->output_body;
    const double v_press = shape::volume(doc.body(body_id)->shape);

    PrinterFitProfile edited = doc.active_fit_profile();
    edited.press_mm = 0.05;
    REQUIRE(doc.upsert_fit_profile(edited, true));
    const double v_looser = shape::volume(doc.body(body_id)->shape);
    REQUIRE(v_looser < v_press);
}
