#include <catch.hpp>

#include "test_temp.hpp"
#include <cstdio>
#include <string>

#include <miniz.h>

#include "sx/cards.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sxp.hpp"

using namespace sx;
using sx::test::TmpFile;

TEST_CASE("sxp save/load round trip preserves bodies, ids and cards", "[sxp]") {
    TmpFile f("roundtrip.sxp");

    Document doc;
    auto box_id = doc.add_body(shape::make_box(10, 20, 30), "Box 1");
    auto cyl_id = doc.add_body(shape::make_cylinder(5, 15), "Cyl 1");
    auto face_id = doc.subshape_id(box_id, EntityKind::Face, 3);

    doc.cards().set_alias(face_id, "the shiny side");
    doc.cards().set_notes(box_id, "primary housing block");

    std::string err;
    REQUIRE(save_sxp(doc, f.path, &err));

    Document loaded;
    REQUIRE(load_sxp(loaded, f.path, &err));

    // Bodies restored with the same ids and geometry.
    REQUIRE(loaded.body_ids().size() == 2);
    const Body* box = loaded.body(box_id);
    REQUIRE(box != nullptr);
    REQUIRE(box->name == "Box 1");
    REQUIRE(shape::volume(box->shape) == Approx(6000.0).epsilon(1e-6));
    REQUIRE(loaded.body(cyl_id) != nullptr);

    // Subshape ids restored exactly.
    REQUIRE(loaded.subshape_id(box_id, EntityKind::Face, 3) == face_id);
    REQUIRE(!loaded.resolve(face_id).IsNull());

    // Free-text card sections survived the round trip.
    const Card* fc = loaded.cards().find(face_id);
    REQUIRE(fc != nullptr);
    REQUIRE(fc->aliases == "the shiny side");
    const Card* bc = loaded.cards().find(box_id);
    REQUIRE(bc != nullptr);
    REQUIRE(bc->notes == "primary housing block");
}

TEST_CASE("load_sxp unknown feature type is a named error", "[sxp][l11]") {
    TmpFile src("unknown-feat-src.sxp");
    TmpFile f("unknown-feat.sxp");
    Document doc;
    Feature skf;
    skf.type = FeatureType::Sketch;
    skf.name = "S";
    skf.sketch = std::make_shared<Sketch>("S");
    skf.sketch->add_line(0, 0, 10, 0);
    doc.graph().add(std::move(skf));
    std::string err;
    REQUIRE(save_sxp(doc, src.path, &err));

    mz_zip_archive in = {};
    REQUIRE(mz_zip_reader_init_file(&in, src.path.c_str(), 0));
    mz_zip_archive out = {};
    REQUIRE(mz_zip_writer_init_file(&out, f.path.c_str(), 0));
    const mz_uint n = mz_zip_reader_get_num_files(&in);
    for (mz_uint i = 0; i < n; ++i) {
        char name[512];
        mz_zip_reader_get_filename(&in, i, name, sizeof(name));
        size_t sz = 0;
        void* p = mz_zip_reader_extract_to_heap(&in, i, &sz, 0);
        REQUIRE(p != nullptr);
        std::string body(static_cast<char*>(p), sz);
        mz_free(p);
        if (std::string(name) == "features.json") {
            auto pos = body.find("\"sketch\"");
            REQUIRE(pos != std::string::npos);
            body.replace(pos, 8, "\"wormhole_pad\"");
        }
        REQUIRE(mz_zip_writer_add_mem(&out, name, body.data(), body.size(), MZ_DEFAULT_COMPRESSION));
    }
    REQUIRE(mz_zip_writer_finalize_archive(&out));
    mz_zip_writer_end(&out);
    mz_zip_reader_end(&in);

    Document loaded;
    REQUIRE_FALSE(load_sxp(loaded, f.path, &err));
    REQUIRE(err.find("wormhole_pad") != std::string::npos);
}

TEST_CASE("load_sxp fails cleanly on nonsense", "[sxp]") {
    Document doc;
    std::string err;
    REQUIRE(!load_sxp(doc, sx::test::temp_path("does_not_exist_sx.sxp"), &err));
    REQUIRE(!err.empty());

    TmpFile f("garbage.sxp");
    FILE* fp = fopen(f.path.c_str(), "wb");
    fputs("this is not a zip", fp);
    fclose(fp);
    REQUIRE(!load_sxp(doc, f.path, &err));
}

TEST_CASE("sxp round-trips Document::Kind", "[sxp]") {
    TmpFile assembly_file("kind-assembly.sxp");
    Document assembly;
    assembly.set_kind(Document::Kind::Assembly);
    std::string err;
    REQUIRE(save_sxp(assembly, assembly_file.path, &err));

    Document loaded_assembly;
    REQUIRE(load_sxp(loaded_assembly, assembly_file.path, &err));
    REQUIRE(loaded_assembly.kind() == Document::Kind::Assembly);

    TmpFile part_file("kind-part.sxp");
    Document part;
    REQUIRE(part.kind() == Document::Kind::Part);
    REQUIRE(save_sxp(part, part_file.path, &err));
    Document loaded_part;
    REQUIRE(load_sxp(loaded_part, part_file.path, &err));
    REQUIRE(loaded_part.kind() == Document::Kind::Part);

    TmpFile legacy("kind-legacy.sxp");
    Document box;
    box.add_body(shape::make_box(1, 1, 1), "Box");
    REQUIRE(save_sxp(box, legacy.path, &err));
    Document loaded_legacy;
    REQUIRE(load_sxp(loaded_legacy, legacy.path, &err));
    REQUIRE(loaded_legacy.kind() == Document::Kind::Part);
}

TEST_CASE("save then load twice is stable", "[sxp]") {
    TmpFile f1("stable1.sxp");
    TmpFile f2("stable2.sxp");

    Document doc;
    doc.add_body(shape::make_torus(20, 5), "T");
    std::string err;
    REQUIRE(save_sxp(doc, f1.path, &err));

    Document d2;
    REQUIRE(load_sxp(d2, f1.path, &err));
    REQUIRE(save_sxp(d2, f2.path, &err));

    Document d3;
    REQUIRE(load_sxp(d3, f2.path, &err));
    REQUIRE(d3.body_ids().size() == 1);
    REQUIRE(d3.body_ids()[0] == doc.body_ids()[0]);
}
