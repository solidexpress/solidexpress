#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/openscad_import.hpp"
#include "sx/shape_utils.hpp"

using namespace sx;

TEST_CASE("openscad nested union of formula cubes", "[openscad][import]") {
    Document doc;
    const char* src = R"(
w = 40; // [20:2:80]
t = 4; // [2:0.5:8]
union() {
  cube([w, t, 12]);
  cube([t, w, 12]);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(doc.body_ids().size() >= 1);
    double vol = 0;
    for (const auto& id : doc.body_ids())
        if (const Body* b = doc.body(id)) vol += shape::volume(b->shape);
    // Two overlapping 40×4×12 boxes share a 4×4×12 corner.
    REQUIRE(vol == Approx(40 * 4 * 12 + 4 * 40 * 12 - 4 * 4 * 12).margin(1.0));
}

TEST_CASE("openscad cube customizer import", "[openscad][import]") {
    Document doc;
    const char* src = R"(
w = 20; // [10:2:50]
h = 10; // [5:1:30]
cube([w, w, h]);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(doc.graph().variables().contains("w"));
    REQUIRE(doc.graph().variables().contains("h"));
    REQUIRE(doc.body_ids().size() >= 1);
    const Body* b = doc.body(doc.body_ids()[0]);
    REQUIRE(b);
    REQUIRE(shape::volume(b->shape) == Approx(20 * 20 * 10).margin(1.0));
}

TEST_CASE("openscad if/for native blocks", "[openscad][controlflow]") {
    Document doc;
    const char* src = R"(
n = 3; // [1:1:8]
lid = 1; // [0, 1]
union() {
  cube([20, 20, 4]);
  if (lid) translate([0, 0, 4]) cube([20, 20, 2]);
  for (i = [0:n-1]) translate([i * 6, 22, 0]) cube([4, 4, 4]);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    bool saw_if = false, saw_for = false;
    for (const auto& f : doc.graph().timeline()) {
        if (f.type == FeatureType::IfBlock) saw_if = true;
        if (f.type == FeatureType::ForBlock) saw_for = true;
    }
    REQUIRE(saw_if);
    REQUIRE(saw_for);
    doc.graph().variables().set("lid", "0");
    doc.graph().variables().set("n", "5");
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
}

TEST_CASE("minkowski sphere rounding lowers", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
minkowski() {
  cube([10, 10, 10]);
  sphere(r = 2);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.minkowski.seen >= 1);
    REQUIRE(r.minkowski.lowered >= 1);
    bool hit = false;
    for (const auto& t : r.minkowski.tiers)
        if (t == "sphere_round") hit = true;
    REQUIRE(hit);
}

TEST_CASE("minkowski commute and n-ary fold", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
minkowski() {
  sphere(1);
  cube([8, 8, 8]);
}
minkowski() {
  cube([4, 4, 4]);
  sphere(0.5);
  sphere(0.5);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.minkowski.seen >= 2);
    REQUIRE(r.minkowski.lowered >= 1);
}

TEST_CASE("minkowski fake-shell difference lowers without UAF", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
difference() {
  minkowski() {
    cube([24, 16, 10]);
    sphere(r = 1.5);
  }
  cube([24, 16, 10]);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.minkowski.seen >= 1);
    REQUIRE(r.minkowski.lowered >= 1);
    bool hit = false;
    for (const auto& t : r.minkowski.tiers)
        if (t == "fake_shell") hit = true;
    REQUIRE(hit);
    REQUIRE(r.ok);
}

TEST_CASE("minkowski diagnostic on exotic pair", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
minkowski() {
  difference() {
    cube([20, 20, 20], center = true);
    cube([10, 10, 30], center = true);
  }
  polyhedron(points = [[0,0,0],[4,0,0],[0,4,0],[1,1,5]],
             faces = [[0,1,2],[0,1,3],[0,2,3],[1,2,3]]);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.minkowski.seen >= 1);
    REQUIRE(r.minkowski.diagnostic >= 1);
}

TEST_CASE("openscad module flatten", "[openscad][import]") {
    Document doc;
    const char* src = R"(
module peg(s = 4) { cube([s, s, s]); }
peg(6);
peg();
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
}

TEST_CASE("2d linear_extrude twist", "[openscad][geom]") {
    Document doc;
    const char* src = R"(
linear_extrude(height = 20, twist = 45, scale = 0.6)
  square([8, 8], center = true);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
}
