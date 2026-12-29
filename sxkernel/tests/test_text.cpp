#include <catch.hpp>

#include "test_temp.hpp"

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sxp.hpp"
#include "sx/text_feature.hpp"

using namespace sx;
using Tmp = sx::test::TmpFile;

namespace {

EntityId add_box(Document& doc, double a, double b, double c) {
    Feature f;
    f.type = FeatureType::Primitive;
    f.params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    const EntityId id = doc.graph().add(std::move(f));
    REQUIRE(doc.graph().regenerate(doc));
    return doc.graph().feature(id)->output_body;
}

}  // namespace

TEST_CASE("text raise cut flush planar", "[text]") {
    Document doc;
    const EntityId box = add_box(doc, 40, 20, 8);
    const double v0 = shape::volume(doc.body(box)->shape);

    TextRequest raise;
    raise.text = "SX-14";
    raise.mode = "raise";
    raise.target = box;
    raise.height_mm = 6.0;
    raise.depth_mm = 0.8;
    raise.stroke_mm = 0.8;
    raise.origin = {4, 4, 8};
    TextResult r;
    REQUIRE(insert_text_feature(doc, raise, &r));
    CHECK(r.ok);
    CHECK(r.min_stroke_mm == Approx(0.8).margin(1e-9));
    CHECK(r.nozzle_mm == Approx(doc.active_fit_profile().nozzle_mm).margin(1e-9));
    CHECK(r.printable_stroke);
    CHECK(shape::volume(doc.body(box)->shape) > v0);
    CHECK(shape::is_valid(doc.body(box)->shape));

    Document cutd;
    const EntityId box2 = add_box(cutd, 40, 20, 8);
    const double v1 = shape::volume(cutd.body(box2)->shape);
    TextRequest cut = raise;
    cut.mode = "cut";
    cut.target = box2;
    TextResult rc;
    REQUIRE(insert_text_feature(cutd, cut, &rc));
    CHECK(shape::volume(cutd.body(box2)->shape) < v1);

    Document flushd;
    const EntityId box3 = add_box(flushd, 40, 20, 8);
    TextRequest fl = raise;
    fl.mode = "flush";
    fl.target = box3;
    TextResult rf;
    REQUIRE(insert_text_feature(flushd, fl, &rf));
    CHECK_FALSE(rf.inlay.is_null());
    CHECK(shape::volume(flushd.body(rf.inlay)->shape) > 0.0);
    CHECK(shape::is_valid(flushd.body(rf.inlay)->shape));
}

TEST_CASE("text cylindrical wrap and stroke vs nozzle", "[text]") {
    Document doc;
    Feature cyl;
    cyl.type = FeatureType::Primitive;
    cyl.params = {{"kind", "cylinder"}, {"a", 12.0}, {"b", 30.0}};
    const EntityId cf = doc.graph().add(std::move(cyl));
    REQUIRE(doc.graph().regenerate(doc));
    const EntityId body = doc.graph().feature(cf)->output_body;

    TextRequest wr;
    wr.text = "AB";
    wr.mode = "raise";
    wr.target = body;
    wr.height_mm = 6.0;
    wr.depth_mm = 0.6;
    wr.stroke_mm = 0.8;
    wr.cylinder_radius = 12.0;
    wr.cylinder_axis = {0, 0, 1};
    wr.cylinder_origin = {0, 0, 0};
    wr.origin = {12, 0, 8};
    TextResult r;
    REQUIRE(insert_text_feature(doc, wr, &r));
    CHECK(r.printable_stroke);
    CHECK(shape::is_valid(doc.body(body)->shape));

    Document thin;
    const EntityId b2 = add_box(thin, 20, 20, 8);
    TextRequest bad;
    bad.text = "A";
    bad.mode = "raise";
    bad.target = b2;
    bad.height_mm = 2.0;
    bad.stroke_mm = 0.2;
    bad.origin = {2, 2, 8};
    TextResult rb;
    REQUIRE(insert_text_feature(thin, bad, &rb));
    CHECK(rb.min_stroke_mm == Approx(0.2).margin(1e-9));
    CHECK_FALSE(rb.printable_stroke);
    CHECK_FALSE(thin.graph().warnings().empty());
}

TEST_CASE("text refusals and sxp", "[text]") {
    Document doc;
    const EntityId box = add_box(doc, 20, 20, 8);
    TextRequest empty;
    empty.text = "";
    empty.target = box;
    TextResult r;
    CHECK_FALSE(insert_text_feature(doc, empty, &r));
    CHECK(r.code == "text.empty");

    TextRequest miss;
    miss.text = "A";
    TextResult r2;
    CHECK_FALSE(insert_text_feature(doc, miss, &r2));
    CHECK(r2.code == "text.invalid_target");

    TextRequest ok;
    ok.text = "A1";
    ok.target = box;
    ok.height_mm = 5;
    ok.stroke_mm = 0.8;
    ok.origin = {2, 2, 8};
    TextResult r3;
    REQUIRE(insert_text_feature(doc, ok, &r3));
    Tmp tmp("text.sxp");
    REQUIRE(save_sxp(doc, tmp.path));
    Document loaded;
    REQUIRE(load_sxp(loaded, tmp.path));
    REQUIRE(loaded.graph().regenerate(loaded));
    bool found = false;
    for (const auto& f : loaded.graph().timeline()) {
        if (f.type == FeatureType::Text) {
            found = true;
            CHECK(f.params.value("text", "") == "A1");
        }
    }
    CHECK(found);
}
