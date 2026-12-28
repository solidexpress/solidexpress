#include <catch.hpp>

#include "sx/describe.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/solver.hpp"

#include <cmath>

using namespace sx;
using nlohmann::json;

namespace {

void require_ok(const std::string& err) { REQUIRE(err.empty()); }

EntityId add_box(Document& doc, double a, double b, double c) {
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    auto fid = doc.graph().add(std::move(box));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    require_ok(err);
    return fid;
}

}  // namespace

TEST_CASE("describe: box faces and edges are typed", "[describe]") {
    Document doc;
    add_box(doc, 10, 20, 30);
    auto d = describe_document(doc);
    REQUIRE(d["bodies"].size() == 1);
    const auto& b = d["bodies"][0];
    CHECK(b["volume"] == Approx(6000.0).margin(1e-6));
    CHECK(b["face_count"] == 6);
    CHECK(b["edge_count"] == 12);
    CHECK(b["watertight"] == true);
    int planes = 0;
    int tops = 0;
    for (const auto& f : b["faces"]) {
        CHECK(f["surface"] == "plane");
        CHECK(f.contains("ref"));
        CHECK(f["visible"] == true);
        CHECK(f["edges"].is_array());
        planes++;
        if (f["semantic_tag"] == "top") tops++;
        REQUIRE(f.contains("normal"));
        REQUIRE(f["normal"].size() == 3);
        REQUIRE(f.contains("centroid"));
        REQUIRE(f.contains("bbox"));
    }
    CHECK(planes == 6);
    auto compact = describe_document(doc, true);
    CHECK(compact["bodies"][0]["faces"].empty());
    CHECK(compact["bodies"][0]["face_count"] == 6);
    CHECK(tops >= 1);
    int lines = 0;
    for (const auto& e : b["edges"]) {
        CHECK(e["curve"] == "line");
        const double len = e["length"].get<double>();
        CHECK((len == Approx(10.0).margin(1e-6) || len == Approx(20.0).margin(1e-6) ||
               len == Approx(30.0).margin(1e-6)));
        CHECK(e["adjacent_faces"].size() == 2);
        lines++;
    }
    CHECK(lines == 12);
}

TEST_CASE("describe: cylinder inner vs outer", "[describe]") {
    Document doc;
    Feature cyl;
    cyl.type = FeatureType::Primitive;
    cyl.params = {{"kind", "cylinder"}, {"a", 10.0}, {"b", 20.0}, {"c", 0.0}};
    doc.graph().add(std::move(cyl));
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    auto d = describe_document(doc);
    int outer = 0;
    for (const auto& f : d["bodies"][0]["faces"]) {
        if (f["surface"] == "cylinder" && f["inner_outer"] == "outer") outer++;
    }
    CHECK(outer >= 1);
}

TEST_CASE("verify_spec: volume and bbox", "[describe]") {
    Document doc;
    add_box(doc, 10, 10, 10);
    auto d = describe_document(doc);
    const auto& b = d["bodies"][0];
    auto mn = b["bbox"]["min"];
    auto mx = b["bbox"]["max"];
    auto com = b["centre_of_mass"];
    json spec = {{"volume", 1000.0},
                 {"bodies", 1},
                 {"faces", 6},
                 {"edges", 12},
                 {"watertight", true},
                 {"bbox", json::array({mn[0], mn[1], mn[2], mx[0], mx[1], mx[2]})},
                 {"points_inside", json::array({json::array({com[0], com[1], com[2]})})},
                 {"points_outside", json::array({json::array({50.0, 0.0, 0.0})})},
                 {"tol", 1e-3},
                 {"volume_rel", 1e-6}};
    auto r = verify_spec(doc, spec);
    CHECK(r["ok"] == true);
    spec["volume"] = 2000.0;
    auto bad = verify_spec(doc, spec);
    CHECK(bad["ok"] == false);
    CHECK(bad["message"].get<std::string>().find("volume") != std::string::npos);
}

TEST_CASE("fillet_dry_run: box edge half-length", "[describe]") {
    Document doc;
    auto fid = add_box(doc, 10, 10, 10);
    const Feature* f = doc.graph().feature(fid);
    REQUIRE(f);
    auto dry = fillet_dry_run(doc, f->output_body, {});
    CHECK(dry["ok"] == true);
    CHECK(dry["max_radius"] == Approx(5.0).margin(1e-6));
    CHECK_FALSE(dry["limiting_edge"].get<std::string>().empty());
    auto sh = shell_dry_run(doc, f->output_body);
    CHECK(sh["max_thickness"] == Approx(5.0).margin(1e-6));
}

TEST_CASE("describe_sketch: regions and dof", "[describe]") {
    Sketch sk("s");
    sk.add_line(0, 0, 10, 0);
    sk.add_line(10, 0, 10, 10);
    sk.add_line(10, 10, 0, 10);
    sk.add_line(0, 10, 0, 0);
    auto backend = make_planegcs_backend();
    auto solved = backend->solve(sk);
    auto d = describe_sketch(sk, &solved);
    CHECK(d["entity_count"] == 4);
    CHECK(d["entities"].size() == 4);
    CHECK(d.contains("regions"));
    CHECK(d.contains("issues"));
    CHECK(d["dof"].is_number());
}
