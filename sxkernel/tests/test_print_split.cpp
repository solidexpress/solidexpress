#include <catch.hpp>

#include "test_temp.hpp"

#include <miniz.h>

#include <regex>
#include <string>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/print_split.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;
using sx::test::TmpFile;

namespace {

EntityId add_box(Document& doc, double a, double b, double c) {
    Feature prim;
    prim.type = FeatureType::Primitive;
    prim.params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    const EntityId fid = doc.graph().add(std::move(prim));
    REQUIRE(doc.graph().regenerate(doc));
    return doc.graph().feature(fid)->output_body;
}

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

TEST_CASE("auto-split long bar fits bed with dovetail clearance", "[print_split][rung15]") {
    Document doc;
    PrintSetup ps = doc.print_setup();
    ps.bed_x = 50;
    ps.bed_y = 50;
    ps.bed_z = 50;
    doc.set_print_setup(ps);
    const EntityId body = add_box(doc, 80, 20, 10);
    REQUIRE_FALSE(print_analyze_with(doc, body, ps).fits_bed);

    AutoSplitRequest req;
    req.targets = {body};
    req.margin_mm = 1.0;
    req.connector.kind = "dovetail";
    req.connector.clearance_fit = "snug";
    AutoSplitResult r;
    REQUIRE(insert_auto_split_for_bed(doc, req, &r));
    REQUIRE(r.ok);
    REQUIRE(r.piece_ids.size() >= 2);
    CHECK(r.all_fit_bed);
    CHECK(r.cut_count >= 1);
    for (const auto& id : r.piece_ids) {
        CHECK(print_analyze_with(doc, id, doc.print_setup()).fits_bed);
    }
    REQUIRE_FALSE(r.connectors.empty());
    const double expect = doc.active_fit_profile().fit_mm("snug");
    CHECK(r.connectors.front().clearance_mm == Approx(expect).margin(0.02));
    CHECK(r.connectors.front().measured_gap_mm == Approx(expect).margin(0.02));
    auto iv = measure::interference_volume(doc, r.piece_ids[0], r.piece_ids[1]);
    if (iv) CHECK(*iv == Approx(0.0).margin(1e-2));
}

TEST_CASE("peg connector clearance matches profile", "[print_split][rung15]") {
    Document doc;
    PrintSetup ps = doc.print_setup();
    ps.bed_x = 40;
    ps.bed_y = 40;
    ps.bed_z = 40;
    doc.set_print_setup(ps);
    const EntityId body = add_box(doc, 70, 16, 8);
    AutoSplitRequest req;
    req.targets = {body};
    req.connector.kind = "peg";
    req.connector.clearance_fit = "slide";
    AutoSplitResult r;
    REQUIRE(insert_auto_split_for_bed(doc, req, &r));
    REQUIRE_FALSE(r.connectors.empty());
    const double expect = doc.active_fit_profile().fit_mm("slide");
    CHECK(r.connectors.front().measured_gap_mm == Approx(expect).margin(0.02));
}

TEST_CASE("standalone dovetail library feature", "[print_split][rung15]") {
    Document doc;
    DovetailRequest req;
    req.spec.clearance_fit = "snug";
    DovetailResult r;
    REQUIRE(insert_dovetail_connector(doc, req, &r));
    CHECK(r.ok);
    REQUIRE_FALSE(r.male.is_null());
    REQUIRE_FALSE(r.female.is_null());
    CHECK(r.clearance_mm == Approx(doc.active_fit_profile().fit_mm("snug")).margin(0.02));
    CHECK(shape::volume(doc.body(r.male)->shape) > 0.0);
    CHECK(shape::volume(doc.body(r.female)->shape) > 0.0);
}

TEST_CASE("colour bands become distinct 3MF objects", "[print_split][rung15]") {
    Document doc;
    add_box(doc, 20, 20, 12);
    ColourSplitRequest req;
    req.bands = 3;
    ColourSplitResult r;
    REQUIRE(insert_colour_bands(doc, req, &r));
    CHECK(r.colour_count >= 3);
    CHECK(r.object_count >= 3);
    TmpFile mf("rung15-colour.3mf");
    std::string err;
    REQUIRE(interop::export_3mf(doc, mf.path, &err));
    const std::string xml = model_xml(mf.path);
    CHECK(xml.find("xmlns:sx=") != std::string::npos);
    CHECK(count_re(xml, "<object\\s") >= 3);
    CHECK(count_re(xml, "<base\\s") >= 3);
    CHECK(count_re(xml, "<m:color\\s") >= 3);
}

TEST_CASE("printable checklist fits_bed before and after split", "[print_split][rung15]") {
    Document doc;
    PrintSetup ps = doc.print_setup();
    ps.bed_x = 50;
    ps.bed_y = 50;
    ps.bed_z = 50;
    doc.set_print_setup(ps);
    const EntityId body = add_box(doc, 80, 20, 8);
    auto before = make_printable_checklist(doc);
    REQUIRE(before.steps.size() == 6);
    CHECK_FALSE(before.fits_bed);
    bool saw_bed = false;
    for (const auto& s : before.steps) {
        if (s.id == "fits_bed") {
            saw_bed = true;
            CHECK(s.status == "fail");
            CHECK(s.fix_command == "print.auto_split_for_bed");
        }
    }
    CHECK(saw_bed);
    AutoSplitRequest req;
    req.targets = {body};
    req.connector.kind = "none";
    AutoSplitResult split;
    REQUIRE(insert_auto_split_for_bed(doc, req, &split));
    auto after = make_printable_checklist(doc);
    CHECK(after.fits_bed);
    CHECK(after.steps.size() == 6);
}

TEST_CASE("auto-split then colour bands on command-like bodies", "[print_split][rung15]") {
    Document doc;
    PrintSetup ps;
    ps.bed_x = 50;
    ps.bed_y = 50;
    ps.bed_z = 50;
    doc.set_print_setup(ps);
    const EntityId body = doc.add_body(shape::make_box(80, 20, 12), "sign");
    AutoSplitRequest split_req;
    split_req.targets = {body};
    split_req.connector.kind = "none";
    AutoSplitResult split;
    REQUIRE(insert_auto_split_for_bed(doc, split_req, &split));
    ColourSplitRequest creq;
    creq.bands = 3;
    ColourSplitResult cr;
    REQUIRE(insert_colour_bands(doc, creq, &cr));
    CHECK(cr.colour_count >= 3);
}

TEST_CASE("sign 1.5x P1S bed splits to two bed-fitting pieces", "[print_split][rung15]") {
    Document doc;
    PrintSetup ps;
    ps.bed_x = 256;
    ps.bed_y = 256;
    ps.bed_z = 256;
    doc.set_print_setup(ps);
    const EntityId body = add_box(doc, 384, 90, 12);
    CHECK_FALSE(print_analyze_with(doc, body, ps).fits_bed);
    AutoSplitRequest req;
    req.targets = {body};
    req.margin_mm = 2.0;
    req.connector.kind = "dovetail";
    AutoSplitResult r;
    REQUIRE(insert_auto_split_for_bed(doc, req, &r));
    CHECK(r.piece_ids.size() >= 2);
    CHECK(r.all_fit_bed);
    for (const auto& p : r.pieces) {
        CHECK(p.dx <= 256.0 + 1e-6);
        CHECK(p.dy <= 256.0 + 1e-6);
        CHECK(p.dz <= 256.0 + 1e-6);
    }
}
