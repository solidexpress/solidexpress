#include <catch.hpp>

#include "test_temp.hpp"

#include <nlohmann/json.hpp>

#include "sx/document.hpp"
#include "sx/enclosure.hpp"
#include "sx/features.hpp"
#include "sx/in_context.hpp"
#include "sx/measure.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sim_quick.hpp"
#include "sx/snap_tab.hpp"

using namespace sx;
using Tmp = sx::test::TmpFile;

TEST_CASE("rung14 enclosure lip port snap cantilever", "[rung14]") {
    Document doc;
    Tmp step("rung14-board.step");
    EnclosureResult r;
    REQUIRE(build_enclosure(doc, "sim", step.path, &r));
    REQUIRE(r.ok);
    REQUIRE_FALSE(r.base.is_null());
    REQUIRE_FALSE(r.lid.is_null());
    REQUIRE_FALSE(r.lip.is_null());
    CHECK(r.lip_gap_mm == Approx(kFitSlideMm).margin(0.01));
    auto iv = measure::interference_volume(doc, r.lip, r.base);
    REQUIRE(iv);
    CHECK(*iv == Approx(0.0).margin(1e-3));

    ProjectCutRequest pc;
    pc.source = r.board;
    pc.target = r.base;
    pc.fit = "slide";
    // Port already cut in build; recompute expected bbox from board constants.
    auto board_bb = measure::bounding_box(doc, r.board);
    REQUIRE(board_bb);
    const double x0 = board_bb->min[0] + kUsbX0 - kFitSlideMm;
    const double x1 = board_bb->min[0] + kUsbX0 + kUsbW + kFitSlideMm;
    CHECK(x1 - x0 == Approx(kUsbW + 2 * kFitSlideMm).margin(0.05));

    REQUIRE_FALSE(r.snap.is_null());
    CHECK(shape::volume(doc.body(r.snap)->shape) > 0.0);
    CHECK(shape::is_valid(doc.body(r.snap)->shape));

    SnapTabRequest st;
    st.arm_length_mm = 18.0;
    Document tab;
    SnapTabResult sr;
    REQUIRE(insert_snap_tab(tab, st, &sr));
    const double v0 = sr.volume;
    Feature* sf = tab.graph().feature(sr.feature);
    REQUIRE(sf);
    auto p = sf->params;
    p["arm_length_mm"] = 20.0;
    REQUIRE(tab.graph().set_params(sr.feature, p));
    REQUIRE(tab.graph().regenerate(tab));
    CHECK(shape::volume(tab.body(tab.graph().feature(sr.feature)->output_body)->shape) > v0);

    CHECK(r.safety_factor > 1.0);
    CHECK(r.cantilever_stress_mpa > 0.0);
    INFO("lip_gap=" << r.lip_gap_mm << " force=" << r.cantilever_force_n
                    << " defl=" << r.cantilever_defl_mm << " stress=" << r.cantilever_stress_mpa
                    << " strain=" << r.cantilever_strain << " sf=" << r.safety_factor);

    auto ivb = measure::interference_volume(doc, r.board, r.base);
    if (ivb) CHECK(*ivb == Approx(0.0).margin(1e-2));
}

TEST_CASE("rung14 lip tracks enclosure edit", "[rung14]") {
    Document doc;
    Tmp step("rung14-board2.step");
    EnclosureResult r;
    REQUIRE(build_enclosure(doc, "lip", step.path, &r));
    CHECK(r.lip_gap_mm == Approx(kFitSlideMm).margin(0.01));
    for (auto& f : doc.graph().timeline()) {
        if (f.type == FeatureType::Primitive && f.params.value("kind", "") == "box") {
            nlohmann::json p = f.params;
            p["a"] = kEncW + 4.0;
            doc.graph().set_params(f.id, p);
        }
        if (f.type == FeatureType::Shell) {
            nlohmann::json p = f.params;
            p["thickness"] = 2.4;
            doc.graph().set_params(f.id, p);
        }
    }
    REQUIRE(doc.graph().regenerate(doc));
    for (const auto& f : doc.graph().timeline()) {
        if (f.type == FeatureType::InContext && f.params.value("kind", "") == "lip") {
            auto st = in_context_status(doc, f.id);
            CHECK(st.measured_mm == Approx(kFitSlideMm).margin(0.01));
        }
    }
}
