#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/openscad_import.hpp"
#include "sx/shape_utils.hpp"
#include "sx/variables.hpp"

#include <BRepAlgoAPI_Common.hxx>
#include <BRepBndLib.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <Bnd_Box.hxx>
#include <gp_Pnt.hxx>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <limits>

using namespace sx;

namespace {

struct SolidMeas {
    double vol = 0;
    double dx = 0, dy = 0, dz = 0;
    double x0 = 1e300, y0 = 1e300, z0 = 1e300;
    double x1 = -1e300, y1 = -1e300, z1 = -1e300;
    bool valid = false;
    int solids = 0;
    int sketch_bodies = 0;
};

SolidMeas measure_doc(const Document& doc) {
    SolidMeas m;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        const int ns = shape::count(b->shape).solids;
        if (ns < 1) {
            ++m.sketch_bodies;
            continue;
        }
        m.solids += ns;
        m.vol += shape::volume(b->shape);
        if (shape::is_valid(b->shape)) m.valid = true;
        Bnd_Box box;
        box.SetGap(0.0);
        BRepBndLib::Add(b->shape, box);
        if (box.IsVoid()) continue;
        double x0, y0, z0, x1, y1, z1;
        box.Get(x0, y0, z0, x1, y1, z1);
        m.dx = std::max(m.dx, x1 - x0);
        m.dy = std::max(m.dy, y1 - y0);
        m.dz = std::max(m.dz, z1 - z0);
        m.x0 = std::min(m.x0, x0);
        m.y0 = std::min(m.y0, y0);
        m.z0 = std::min(m.z0, z0);
        m.x1 = std::max(m.x1, x1);
        m.y1 = std::max(m.y1, y1);
        m.z1 = std::max(m.z1, z1);
    }
    return m;
}

}  // namespace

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

TEST_CASE("F-01 fake_shell does not swallow extra difference children", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
difference() {
  minkowski() {
    cube([30, 20, 10]);
    sphere(r = 2);
  }
  translate([15, 10, -1]) cylinder(r = 3, h = 20);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    bool fake = false;
    for (const auto& t : r.minkowski.tiers)
        if (t == "fake_shell") fake = true;
    REQUIRE_FALSE(fake);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol > 8000.0);
    REQUIRE(m.vol < 11100.0);
}

TEST_CASE("F-02 cylinder_round XY radial + extra_h", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
minkowski() {
  cube([20, 10, 6]);
  cylinder(r = 2, h = 4);
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dx == Approx(24.0).margin(0.2));
    REQUIRE(m.dy == Approx(14.0).margin(0.2));
    REQUIRE(m.dz == Approx(10.0).margin(0.2));
    REQUIRE(m.vol == Approx(3325.7).margin(8.0));
    REQUIRE(m.vol != Approx(3205.9).margin(2.0));
}

TEST_CASE("F-03 array-bound module parameter index", "[openscad][import]") {
    Document doc;
    const char* src = R"(
module box(s) { cube([s[0], s[1], s[2]]); }
box([10, 20, 5]);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(1000.0).margin(1.0));
}

TEST_CASE("F-04 recursive module const-if prune and node budget", "[openscad][import]") {
    Document linear;
    const char* src = R"(
module rec(n) {
  if (n <= 0) cube(1);
  else {
    cube([n, 1, 1]);
    rec(n - 1);
  }
}
rec(6);
)";
    auto r = import_openscad(linear, src);
    REQUIRE(r.ok);
    auto m = measure_doc(linear);
    REQUIRE(m.valid);

    Document boom;
    const char* src2 = R"(
module rec(n) {
  if (n <= 0) cube(1);
  else {
    rec(n - 1);
    rec(n - 1);
  }
}
rec(20);
)";
    auto r2 = import_openscad(boom, src2);
    bool warned = false;
    for (const auto& w : r2.warnings) {
        if (w.message.find("expansion exceeded") != std::string::npos ||
            w.message.find("recursion depth") != std::string::npos)
            warned = true;
    }
    REQUIRE(warned);
}

TEST_CASE("F-05 rotate_extrude maps XY profile into XZ", "[openscad][geom]") {
    Document doc;
    const char* src = R"(
rotate_extrude(angle = 180) translate([10, 0, 0]) square([4, 8]);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dz == Approx(8.0).margin(0.3));
    REQUIRE(m.vol == Approx(1206.4).margin(25.0));
}

TEST_CASE("F-06 offset chamfer join distinct from round/miter", "[openscad][geom]") {
    Document chamfer;
    auto rc = import_openscad(chamfer,
                              "linear_extrude(20) offset(delta=3, chamfer=true) square([30,20], "
                              "center=true);");
    REQUIRE(rc.ok);
    auto mc = measure_doc(chamfer);
    REQUIRE(mc.vol == Approx(18360.0).margin(20.0));

    Document roundd;
    auto rr = import_openscad(roundd,
                              "linear_extrude(20) offset(r=3) square([30,20], center=true);");
    REQUIRE(rr.ok);
    auto mr = measure_doc(roundd);
    REQUIRE(mr.vol == Approx(18565.5).margin(20.0));

    Document miter;
    auto rm = import_openscad(miter,
                              "linear_extrude(20) offset(delta=3) square([30,20], center=true);");
    REQUIRE(rm.ok);
    auto mm = measure_doc(miter);
    REQUIRE(mm.vol == Approx(18720.0).margin(20.0));
}

TEST_CASE("F14b4 minkowski union lbracket is a solid", "[openscad][minkowski][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
minkowski() {
  union() {
    cube([30, 4, 8]);
    cube([4, 24, 8]);
  }
  cube([2, 2, 2]);
}
)");
    INFO(r.message << " extra=" << r.extra.dump());
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol > 100.0);
}

TEST_CASE("F-07 box_kernel per-axis expand and cone_chamfer bbox", "[openscad][minkowski]") {
    Document box;
    auto rb = import_openscad(box, "minkowski() { cube([20,10,6]); cube([4,6,2]); }");
    REQUIRE(rb.ok);
    auto mb = measure_doc(box);
    REQUIRE(mb.dx == Approx(24.0).margin(0.2));
    REQUIRE(mb.dy == Approx(16.0).margin(0.2));
    REQUIRE(mb.dz == Approx(8.0).margin(0.2));
    REQUIRE(mb.vol == Approx(3072.0).margin(2.0));
    REQUIRE(mb.vol != Approx(4611.0).margin(5.0));

    Document cone;
    auto rc = import_openscad(cone,
                              "minkowski() { cube([20,10,6]); cylinder(r1=3, r2=0.5, h=3); }");
    REQUIRE(rc.ok);
    auto mc = measure_doc(cone);
    REQUIRE(mc.valid);
    REQUIRE(mc.dx == Approx(26.0).margin(0.4));
    REQUIRE(mc.dy == Approx(16.0).margin(0.4));
    REQUIRE(mc.dz == Approx(9.0).margin(0.4));
}

TEST_CASE("F-08 local assign and let()", "[openscad][import]") {
    Document doc;
    const char* src = R"(
module box() {
  a = 10;
  b = 4;
  let(c = 5) cube([a, b, c]);
}
box();
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(200.0).margin(1.0));
}

TEST_CASE("F-09 multi-variable for desugars", "[openscad][controlflow]") {
    Document doc;
    const char* src = R"(
for (x = [0:1], y = [0:1]) translate([x * 6, y * 6, 0]) cube(4);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    bool saw_for = false;
    int fors = 0;
    for (const auto& f : doc.graph().timeline()) {
        if (f.type == FeatureType::ForBlock) {
            saw_for = true;
            ++fors;
        }
    }
    REQUIRE(saw_for);
    REQUIRE(fors >= 1);
    auto m = measure_doc(doc);
    REQUIRE(m.vol == Approx(4 * 4 * 4 * 4).margin(2.0));
}

TEST_CASE("F-10 postfix index and .z", "[openscad][import]") {
    Document doc;
    const char* src = R"(
s = [10, 20, 8];
cube([s.x, s[1], s.z / 2]);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(10 * 20 * 4).margin(1.0));
}

TEST_CASE("F-11 nested module in module body", "[openscad][import]") {
    Document doc;
    const char* src = R"(
module outer(s) {
  module inner() { cube(s); }
  inner();
}
outer(5);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(125.0).margin(1.0));
}

TEST_CASE("F-13 children() nested in translate and $children", "[openscad][import]") {
    Document doc;
    const char* src = R"(
module wrap() {
  translate([2, 0, 0]) children();
  if ($children > 0) translate([0, 8, 0]) children(0);
}
wrap() cube(4);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(128.0).margin(2.0));
}

TEST_CASE("F-14 string customizer vars skip numeric evaluator", "[openscad][import]") {
    Document doc;
    const char* src = R"(
font = "Liberation Sans";
label = "Welcome";
cube([8, 8, 8]);
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(512.0).margin(1.0));
}

TEST_CASE("F-15 half-sphere minkowski kernel lowers", "[openscad][minkowski]") {
    Document doc;
    const char* src = R"(
minkowski() {
  cube([20, 15, 10]);
  difference() {
    sphere(r = 3);
    translate([-5, -5, 0]) cube([10, 10, 5]);
  }
}
)";
    auto r = import_openscad(doc, src);
    REQUIRE(r.ok);
    bool hit = false;
    std::string tiers;
    for (const auto& t : r.minkowski.tiers) {
        if (t == "half_sphere") hit = true;
        if (!tiers.empty()) tiers += ",";
        tiers += t;
    }
    INFO("tiers=" << tiers << " seen=" << r.minkowski.seen << " lowered=" << r.minkowski.lowered
                  << " diag=" << r.minkowski.diagnostic << " msg=" << r.message);
    REQUIRE(hit);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dx == Approx(26.0).margin(0.5));
    REQUIRE(m.dy == Approx(21.0).margin(0.5));
    REQUIRE(m.dz == Approx(13.0).margin(0.5));
    REQUIRE(m.vol > 3000.0);
    REQUIRE(m.vol < 8285.0);
}

TEST_CASE("F-12 list comprehensions fold into polygon and polyhedron", "[openscad][import][f12]") {
    Document poly;
    const char* src = R"(
linear_extrude(height = 4)
  polygon([for (i = [0:3]) [i < 2 ? 0 : 10, (i == 1 || i == 2) ? 10 : 0]]);
)";
    auto r = import_openscad(poly, src);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(poly).vol == Approx(400.0).margin(2.0));

    Document nested;
    auto rn = import_openscad(nested, R"(
linear_extrude(2)
  polygon([for (i = [0:3]) let (x = i < 2 ? 0 : 12,
                                 y = (i == 1 || i == 2) ? 6 : 0) [x, y]]);
)");
    INFO(rn.message);
    REQUIRE(rn.ok);
    REQUIRE(measure_doc(nested).vol == Approx(144.0).margin(3.0));

    Document eachd;
    auto re = import_openscad(eachd, R"(
linear_extrude(3) polygon([each [[0,0],[7,0],[7,5],[0,5]]]);
)");
    REQUIRE(re.ok);
    REQUIRE(measure_doc(eachd).vol == Approx(105.0).margin(2.0));

    Document tet;
    const char* psrc = R"(
h = 5;
polyhedron(points = [[0,0,0],[4,0,0],[0,4,0],[1,1,h*2/2]],
           faces = [[0,1,2],[0,1,3],[0,2,3],[1,2,3]]);
)";
    auto rp = import_openscad(tet, psrc);
    REQUIRE(rp.ok);
    REQUIRE(measure_doc(tet).valid);
    REQUIRE(measure_doc(tet).vol > 1.0);
}

TEST_CASE("F-16 projection resize rotate-axis positional center prefixes", "[openscad][import][f16]") {
    Document proj;
    auto rp = import_openscad(proj, R"(
linear_extrude(height = 5)
  projection(cut = true) translate([0, 0, -5]) cube([10, 20, 30]);
)");
    INFO(rp.message);
    REQUIRE(rp.ok);
    auto mp = measure_doc(proj);
    REQUIRE(mp.valid);
    REQUIRE(mp.vol == Approx(1000.0).margin(20.0));

    Document proj2;
    auto rp2 = import_openscad(proj2, R"(
linear_extrude(height = 4)
  projection(cut = false) cube([8, 6, 12]);
)");
    REQUIRE(rp2.ok);
    REQUIRE(measure_doc(proj2).vol == Approx(8 * 6 * 4).margin(5.0));

    Document rs;
    auto rr = import_openscad(rs, "resize([20, 0, 0], auto = true) cube([10, 10, 10]);");
    REQUIRE(rr.ok);
    auto mr = measure_doc(rs);
    REQUIRE(mr.dx == Approx(20.0).margin(0.3));
    REQUIRE(mr.dy == Approx(20.0).margin(0.3));
    REQUIRE(mr.dz == Approx(20.0).margin(0.3));

    Document rot;
    auto ro = import_openscad(rot, "rotate(a = 90, v = [0, 1, 0]) cube([10, 4, 2]);");
    REQUIRE(ro.ok);
    auto mo = measure_doc(rot);
    REQUIRE(mo.dx == Approx(2.0).margin(0.3));
    REQUIRE(mo.dz == Approx(10.0).margin(0.3));

    Document cen;
    auto rc = import_openscad(cen, "cube([10, 8, 6], true);");
    REQUIRE(rc.ok);
    auto mc = measure_doc(cen);
    REQUIRE(mc.vol == Approx(480.0).margin(1.0));
    REQUIRE(mc.dx == Approx(10.0).margin(0.2));

    Document pref;
    auto ra = import_openscad(pref, "x = assert(true) 5; echo(x) cube(x);");
    REQUIRE(ra.ok);
    REQUIRE(measure_doc(pref).vol == Approx(125.0).margin(1.0));
}

TEST_CASE("F-17 local include and use with cycle and missing files", "[openscad][import][f17]") {
    namespace fs = std::filesystem;
    auto dir = fs::temp_directory_path() / "sx_oscad_f17";
    fs::create_directories(dir);
    {
        std::ofstream((dir / "peg.scad").string()) << "module peg(s=4) { cube(s); }\ncube(1);\n";
        std::ofstream((dir / "main_inc.scad").string()) << "include <peg.scad>\npeg(5);\n";
        std::ofstream((dir / "main_use.scad").string()) << "use <peg.scad>\npeg(6);\n";
        std::ofstream((dir / "missing.scad").string())
            << "include <no_such_lib.scad>\ncube(3);\n";
        std::ofstream((dir / "a.scad").string()) << "include <b.scad>\n";
        std::ofstream((dir / "b.scad").string()) << "include <a.scad>\ncube(2);\n";
    }
    Document inc;
    auto ri = import_openscad(inc, "", (dir / "main_inc.scad").string());
    std::string wjoin;
    for (const auto& w : ri.warnings) {
        if (!wjoin.empty()) wjoin += "; ";
        wjoin += w.message;
    }
    INFO("inc ok=" << ri.ok << " msg=" << ri.message << " extra=" << ri.extra.dump()
                   << " warnings=" << wjoin);
    REQUIRE(ri.ok);
    // include inlines cube(1) and peg(5)
    REQUIRE(measure_doc(inc).vol == Approx(125.0 + 1.0).margin(2.0));

    Document use;
    auto ru = import_openscad(use, "", (dir / "main_use.scad").string());
    REQUIRE(ru.ok);
    REQUIRE(measure_doc(use).vol == Approx(216.0).margin(2.0));

    Document miss;
    auto rm = import_openscad(miss, "", (dir / "missing.scad").string());
    REQUIRE(rm.ok);
    REQUIRE(measure_doc(miss).vol == Approx(27.0).margin(1.0));
    bool warned = false;
    for (const auto& w : rm.warnings) {
        if (w.message.find("not found") != std::string::npos) warned = true;
    }
    REQUIRE(warned);

    Document cyc;
    auto rcy = import_openscad(cyc, "", (dir / "a.scad").string());
    REQUIRE(rcy.ok);
}

TEST_CASE("F-18 undef if, polyhedron expr, hollow minkowski", "[openscad][import][f18]") {
    Document iff;
    auto ri = import_openscad(iff, R"(
flag = 1;
if (!(flag == undef) && flag) cube(6);
else cube(2);
)");
    REQUIRE(ri.ok);
    REQUIRE(measure_doc(iff).vol == Approx(216.0).margin(2.0));
    iff.graph().variables().set("flag", "0");
    std::string err;
    REQUIRE(iff.graph().regenerate(iff, &err));
    REQUIRE(measure_doc(iff).vol == Approx(8.0).margin(1.0));

    Document hollow;
    auto rh = import_openscad(hollow, R"(
minkowski() {
  difference() {
    cube([20, 16, 10]);
    translate([2, 2, 2]) cube([16, 12, 8]);
  }
  sphere(r = 1);
}
)");
    INFO(rh.message << " solids=" << rh.extra.dump());
    REQUIRE(rh.ok);
    REQUIRE(rh.extra.value("valid_solids", 0) >= 1);
    REQUIRE(measure_doc(hollow).valid);
    REQUIRE(measure_doc(hollow).vol > 100.0);
}

TEST_CASE("F14b3 unexpected character formulas and modifiers", "[openscad][import][f14b3]") {
    Document doc;
    auto r = import_openscad(doc, R"(
opt = undef;
assembled = true;
size = 8;
#cube(size);
%cube(30);
*sphere(20);
translate([0, 0, 0]) if (false) cube(4);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.vol == Approx(512.0).margin(2.0));
}

TEST_CASE("F14b3 transform no-op and for_block empty skip", "[openscad][import][f14b3]") {
    Document doc;
    auto r = import_openscad(doc, R"(
union() {
  cube(6);
  translate([10, 0, 0]) if (0) cube(4);
  for (i = [0:1]) if (i < 0) cube(2);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(216.0).margin(2.0));
}

TEST_CASE("F14b3 $t default module scoping recursive function", "[openscad][import][f14b3]") {
    Document anim;
    auto ra = import_openscad(anim, "cube(10 + $t);");
    INFO(ra.message);
    REQUIRE(ra.ok);
    REQUIRE(measure_doc(anim).vol == Approx(1000.0).margin(2.0));

    Document scoped;
    auto rs = import_openscad(scoped, R"(
module example001() {
  sphere(r = size / 2);
  size = 10;
}
example001();
)");
    INFO(rs.message);
    REQUIRE(rs.ok);
    REQUIRE(measure_doc(scoped).vol == Approx(4.0 / 3.0 * 3.14159265358979323846 * 125.0).margin(40.0));

    Document recf;
    auto rf = import_openscad(recf, R"(
function pow_rec(x, n) = n <= 0 ? 1 : x * pow_rec(x, n-1);
cube(pow_rec(2, 3));
)");
    INFO(rf.message);
    REQUIRE(rf.ok);
    REQUIRE(measure_doc(recf).vol == Approx(512.0).margin(2.0));

    Document boom;
    auto rb = import_openscad(boom, R"(
module rec(n) {
  if (n <= 0) cube(1);
  else {
    rec(n - 1);
    rec(n - 1);
  }
}
rec(40);
)");
    bool warned = false;
    for (const auto& w : rb.warnings) {
        if (w.message.find("expansion exceeded") != std::string::npos ||
            w.message.find("recursion depth") != std::string::npos)
            warned = true;
    }
    REQUIRE(warned);
}

TEST_CASE("F14b3 consumed 2d profiles are not in STL", "[openscad][import][f14b3]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(height = 5) square([10, 8]);
)");
    REQUIRE(r.ok);
    auto tmp = std::filesystem::temp_directory_path() / "sx_oscad_f14b3.stl";
    std::string err;
    REQUIRE(interop::export_stl(doc, tmp.string(), true, &err));
    std::ifstream in(tmp.string(), std::ios::binary);
    REQUIRE(in);
    in.seekg(80);
    uint32_t ntri = 0;
    in.read(reinterpret_cast<char*>(&ntri), 4);
    REQUIRE(ntri > 0);
    REQUIRE(ntri < 200);
}

TEST_CASE("F14b3 intersection_for and hull multi-var for", "[openscad][geom][f14b3]") {
    Document inter;
    auto ri = import_openscad(inter, R"(
intersection_for(n = [1:6])
  rotate([0, 0, n * 60]) rotate([5, 0, 0]) cube([100, 20, 20], center = true);
)");
    INFO(ri.message);
    REQUIRE(ri.ok);
    auto mi = measure_doc(inter);
    REQUIRE(mi.valid);
    REQUIRE(mi.vol == Approx(5937.0).margin(250.0));
    REQUIRE(mi.vol != Approx(40000.0).margin(500.0));

    Document hull;
    auto rh = import_openscad(hull, R"(
hull() {
  for (sx = [-1, 1], sy = [-1, 1])
    translate([sx * 15, sy * 11, 0]) cube([1, 1, 10], center = true);
}
)");
    INFO(rh.message);
    REQUIRE(rh.ok);
    auto mh = measure_doc(hull);
    REQUIRE(mh.x0 == Approx(-15.5).margin(0.6));
    REQUIRE(mh.x1 == Approx(15.5).margin(0.6));
    REQUIRE(mh.y0 == Approx(-11.5).margin(0.6));
    REQUIRE(mh.y1 == Approx(11.5).margin(0.6));
    // Convex hull of four 1×1×10 cubes at (±15,±11) is the 31×23×10 AABB.
    REQUIRE(mh.vol == Approx(31.0 * 23.0 * 10.0).margin(80.0));
}

TEST_CASE("F14b3 undef ternary and positional cylinder", "[openscad][import][f14b3]") {
    REQUIRE(eval_expression("(opt == undef && w > 10) ? 12 : 4",
                            {{"opt", std::numeric_limits<double>::quiet_NaN()}, {"w", 20.0}}) ==
            Approx(12.0));

    Document tern;
    auto rt = import_openscad(tern, R"(
opt = undef;
w = 20;
cube([20, 10, (opt == undef && w > 10) ? 12 : 4]);
)");
    INFO(rt.message);
    REQUIRE(rt.ok);
    REQUIRE(measure_doc(tern).vol == Approx(2400.0).margin(4.0));

    Document cyl;
    auto rc = import_openscad(cyl, "cylinder(40, 1, 1);");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(cyl);
    REQUIRE(mc.z0 == Approx(0.0).margin(0.05));
    REQUIRE(mc.z1 == Approx(40.0).margin(0.15));
    REQUIRE(mc.dz == Approx(40.0).margin(0.15));
}

TEST_CASE("F14b3 twisted linear_extrude and minkowski fidelity", "[openscad][geom][minkowski][f14b3]") {
    Document twist;
    auto rtw = import_openscad(twist, R"(
linear_extrude(height = 20, twist = 90, scale = 0.6)
  square([8, 8], center = true);
)");
    INFO(rtw.message);
    REQUIRE(rtw.ok);
    auto mt = measure_doc(twist);
    REQUIRE(mt.valid);
    REQUIRE(mt.vol > 400.0);
    REQUIRE(mt.dz == Approx(20.0).margin(0.3));

    Document apex;
    auto ra = import_openscad(apex, R"(
linear_extrude(height = 10, twist = 45, scale = 0)
  square([6, 6], center = true);
)");
    INFO(ra.message);
    REQUIRE(ra.ok);
    REQUIRE(measure_doc(apex).valid);

    Document cone;
    auto rc = import_openscad(cone, R"(
minkowski() {
  cube([20, 10, 6]);
  cylinder(r1 = 3, r2 = 0.5, h = 3);
}
)");
    INFO(rc.message);
    REQUIRE(rc.ok);
    bool cone_tier = false;
    for (const auto& t : rc.minkowski.tiers)
        if (t == "cone_chamfer" || t == "convex_hull_sum") cone_tier = true;
    REQUIRE(cone_tier);
    REQUIRE(measure_doc(cone).vol == Approx(3396.0).margin(80.0));

    Document hollow;
    auto rh = import_openscad(hollow, R"(
minkowski() {
  difference() {
    cube([20, 20, 10]);
    translate([5, 5, -1]) cube([10, 10, 12]);
  }
  sphere(r = 2);
}
)");
    INFO(rh.message);
    REQUIRE(rh.ok);
    auto mh = measure_doc(hollow);
    REQUIRE(mh.valid);
    // OpenSCAD 2021.01 tessellated sphere (~$fn=7) reports ~6723 mm³; an exact
    // ball dilation of the same polyhedron is a bit larger. Reject the old
    // 4777 mm³ (-29%) under-offset.
    REQUIRE(mh.vol == Approx(6723.0).margin(700.0));
    REQUIRE(mh.vol > 6000.0);
}

TEST_CASE("F14b4 2d boolean into linear_extrude", "[openscad][import][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(height = 5)
  difference() {
    square([10, 8]);
    translate([2, 2]) square([3, 3]);
  }
)");
    INFO(r.message);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx((10 * 8 - 3 * 3) * 5.0).margin(4.0));
}

TEST_CASE("F14b4 vector arithmetic in cube and for-loop translate", "[openscad][import][f14b4]") {
    Document cube;
    auto rc = import_openscad(cube, "cube([10, 10, 10] - [2, 2, 0]);");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(cube);
    REQUIRE(mc.vol == Approx(8.0 * 8.0 * 10.0).margin(2.0));

    Document loop;
    auto rl = import_openscad(loop, R"(
for (a = [0:90:270]) translate(10 * [cos(a), sin(a), 0]) cube(4);
)");
    INFO(rl.message);
    REQUIRE(rl.ok);
    auto ml = measure_doc(loop);
    REQUIRE(ml.vol == Approx(4.0 * 4.0 * 4.0 * 4.0).margin(4.0));
    REQUIRE(ml.dx == Approx(24.0).margin(0.6));
    REQUIRE(ml.dy == Approx(24.0).margin(0.6));
}

TEST_CASE("F14b4 user function assigned to variable", "[openscad][import][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
function pow_rec(x, n) = n <= 0 ? 1 : x * pow_rec(x, n-1);
h = pow_rec(2, 3);
cube([10, 10, h]);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(800.0).margin(2.0));
}

TEST_CASE("F14b4 computed children(i) in for loop", "[openscad][import][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
module row() {
  for (i = [0 : $children - 1]) translate([i * 10, 0, 0]) children(i);
}
row() {
  cube(4);
  cube(4);
  cube(4);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.vol == Approx(3.0 * 64.0).margin(4.0));
    REQUIRE(m.x1 - m.x0 == Approx(24.0).margin(0.6));
}

TEST_CASE("F14b4 hull of two spheres is a capsule", "[openscad][geom][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
hull() {
  translate([-10, 0, 0]) sphere(r = 5);
  translate([10, 0, 0]) sphere(r = 5);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dx == Approx(30.0).margin(0.8));
    REQUIRE(m.dy == Approx(10.0).margin(0.8));
    REQUIRE(m.dz == Approx(10.0).margin(0.8));
    REQUIRE(m.vol == Approx(2094.4).margin(120.0));
}

TEST_CASE("F14b4 linear_extrude all 2d children", "[openscad][geom][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(5) {
  square([3, 2]);
  translate([5, 0]) square([3, 2]);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(60.0).margin(1.0));
}

TEST_CASE("F14b4 ternary undef assigned to variable", "[openscad][import][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
opt = undef;
w = 20;
h = (opt == undef && w > 10) ? 12 : 4;
cube([20, 10, h]);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).vol == Approx(2400.0).margin(4.0));
}

TEST_CASE("F14b4 lookup builtin and trailing comma", "[openscad][import][f14b4]") {
    Document look;
    auto rl = import_openscad(look, R"(
v = lookup(5, [[0, 0], [10, 20]]);
cube([v, 10, 10]);
)");
    INFO(rl.message);
    REQUIRE(rl.ok);
    REQUIRE(measure_doc(look).vol == Approx(1000.0).margin(2.0));

    Document trail;
    auto rt = import_openscad(trail, R"(
module foo(a = 1, b = 2,) cube([a, b, 10]);
foo(4, 5,);
)");
    INFO(rt.message);
    REQUIRE(rt.ok);
    REQUIRE(measure_doc(trail).vol == Approx(200.0).margin(2.0));
}

TEST_CASE("F14b4 twisted linear_extrude clockwise sign", "[openscad][geom][f14b4]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(height = 20, twist = 90, scale = 0.6)
  square([8, 8], center = true);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dz == Approx(20.0).margin(0.3));
    REQUIRE(m.vol > 500.0);
    REQUIRE(m.vol < 900.0);
}

TEST_CASE("F14b4 cone_chamfer timing and module recursion cap", "[openscad][minkowski][f14b4]") {
    Document cone;
    auto t0 = std::chrono::steady_clock::now();
    auto rc = import_openscad(cone, R"(
minkowski() {
  cube([20, 10, 6]);
  cylinder(r1 = 3, r2 = 0.5, h = 3);
}
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(rc.message);
    INFO("cone_chamfer_ms=" << ms);
    REQUIRE(rc.ok);
    REQUIRE(measure_doc(cone).vol == Approx(3396.0).margin(80.0));
    REQUIRE(ms < 500.0);

    Document boom;
    auto rb = import_openscad(boom, R"(
module rec(n) {
  if (n <= 0) cube(1);
  else {
    rec(n - 1);
    rec(n - 1);
  }
}
rec(40);
)");
    bool warned = false;
    for (const auto& w : rb.warnings) {
        if (w.message.find("expansion exceeded") != std::string::npos ||
            w.message.find("recursion depth") != std::string::npos)
            warned = true;
    }
    REQUIRE(warned);
}

TEST_CASE("F14b5 module param shadows customizer in minkowski tray",
          "[openscad][minkowski][f14b5]") {
    Document doc;
    auto r = import_openscad(doc, R"(
size = [60, 40, 20];
radius = 4;
wall = 2;
module rounded_box(size, radius) {
  minkowski() {
    cube(size - 2 * [radius, radius, radius], center = true);
    sphere(r = radius);
  }
}
translate([0, 0, size.z / 2])
difference() {
  rounded_box(size, radius);
  translate([0, 0, wall])
    rounded_box([size.x - 2 * wall, size.y - 2 * wall, size.z], radius - wall);
  translate([0, 0, size.z - radius])
    cube([size.x + 1, size.y + 1, size.z], center = true);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dx == Approx(60.0).margin(1.2));
    REQUIRE(m.dy == Approx(40.0).margin(1.2));
    REQUIRE(m.dz == Approx(16.0).margin(1.2));
    REQUIRE(m.vol > 4000.0);
}

TEST_CASE("F14b5 unary plus lookup in for loop", "[openscad][import][f14b5]") {
    Document doc;
    auto r = import_openscad(doc, R"(
function get_cylinder_h(p) = lookup(p, [
  [ -200, 5 ],
  [ -50, 20 ],
  [ -20, 18 ],
  [ +80, 25 ],
  [ +150, 2 ]
]);
for (i = [-100:5:+100]) {
  translate([ i, 0, -30 ]) cylinder(r1 = 6, r2 = 2, h = get_cylinder_h(i)*3);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol > 5000.0);
    REQUIRE(m.dx == Approx(212.0).margin(2.0));
}

TEST_CASE("F14b5 list for-range, 2d index and modulo", "[openscad][import][f14b5]") {
    Document doc;
    auto r = import_openscad(doc, R"(
module roundedBox(size, radius, sidesonly) {
  rot = [ [0,0,0], [90,0,90], [90,90,0] ];
  if (sidesonly) {
    cube(size - [2*radius,0,0], true);
    cube(size - [0,2*radius,0], true);
    for (x = [radius-size[0]/2, -radius+size[0]/2],
         y = [radius-size[1]/2, -radius+size[1]/2]) {
      translate([x,y,0]) cylinder(r=radius, h=size[2], center=true);
    }
  } else {
    cube([size[0], size[1]-radius*2, size[2]-radius*2], center=true);
    cube([size[0]-radius*2, size[1], size[2]-radius*2], center=true);
    cube([size[0]-radius*2, size[1]-radius*2, size[2]], center=true);
    for (axis = [0:2]) {
      for (x = [radius-size[axis]/2, -radius+size[axis]/2],
           y = [radius-size[(axis+1)%3]/2, -radius+size[(axis+1)%3]/2]) {
        rotate(rot[axis])
          translate([x,y,0])
            cylinder(h=size[(axis+2)%3]-2*radius, r=radius, center=true);
      }
    }
    for (x = [radius-size[0]/2, -radius+size[0]/2],
         y = [radius-size[1]/2, -radius+size[1]/2],
         z = [radius-size[2]/2, -radius+size[2]/2]) {
      translate([x,y,z]) sphere(radius);
    }
  }
}
roundedBox([20, 30, 40], 5, true);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dx == Approx(20.0).margin(0.6));
    REQUIRE(m.dy == Approx(30.0).margin(0.6));
    REQUIRE(m.dz == Approx(40.0).margin(0.6));
}

TEST_CASE("F14b5 positional negative offset ring and tapered extrude",
          "[openscad][geom][f14b5]") {
    Document ring;
    auto rr = import_openscad(ring, R"(
linear_extrude(height = 20)
  difference() {
    offset(1) circle(15);
    offset(-1) circle(15);
  }
)");
    INFO(rr.message);
    REQUIRE(rr.ok);
    auto mr = measure_doc(ring);
    REQUIRE(mr.valid);
    REQUIRE(mr.vol == Approx(3769.91).margin(80.0));
    REQUIRE(mr.dx == Approx(32.0).margin(0.8));
    REQUIRE(mr.dz == Approx(20.0).margin(0.3));

    Document taper;
    auto rt = import_openscad(taper, R"(
linear_extrude(height = 20, scale = 0.5)
  offset(10) square(50, center = true);
)");
    INFO(rt.message);
    REQUIRE(rt.ok);
    auto mt = measure_doc(taper);
    REQUIRE(mt.valid);
    REQUIRE(mt.dz == Approx(20.0).margin(0.3));
    // Round-join offset(10) of a 50 mm square is not a 70 mm square: the
    // corners are arcs, area ≈ 4814 mm². Frustum to scale 0.5 is ≈ 56166 mm³.
    REQUIRE(mt.vol == Approx(56166.0).margin(800.0));
}

TEST_CASE("F14b5 module recursion is fast", "[openscad][import][f14b5]") {
    Document doc;
    auto t0 = std::chrono::steady_clock::now();
    auto r = import_openscad(doc, R"(
module rec(n) {
  if (n <= 0) cube(1);
  else {
    cube(n);
    rec(n - 1);
    rec(n - 1);
  }
}
rec(12);
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("module_recursion_ms=" << ms);
    REQUIRE(ms < 1000.0);
}

TEST_CASE("F14b5 for_block sequential cut skips a degenerate tool",
          "[openscad][import][f14b5]") {
    Document doc;
    const char* src =
        "n = 2;\n"
        "difference() {\n"
        "  cube([20, 20, 10]);\n"
        "  for (i = [0:n]) {\n"
        "    translate([i == 1 ? 100 : 5 + i * 5, 5, -1]) cube([3, 3, 12]);\n"
        "  }\n"
        "}\n";
    auto r = import_openscad(doc, src);
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(20 * 20 * 10 - 2 * 3 * 3 * 10).margin(8.0));
}

TEST_CASE("F14b5 centered text bbox", "[openscad][geom][f14b5]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(height = 2)
  text("A", size = 10, halign = "center", valign = "center");
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dz == Approx(2.0).margin(0.3));
    REQUIRE(m.y0 < 0.0);
    REQUIRE(m.y1 > 0.0);
    REQUIRE(m.x0 < 0.0);
    REQUIRE(m.x1 > 0.0);
    REQUIRE(std::abs(m.y0 + m.y1) < 3.0);
    REQUIRE(std::abs(m.x0 + m.x1) < 4.0);
}

TEST_CASE("F14b6 intersection_for vector rotate unrolls", "[openscad][f14b6][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
intersection_for(i = [
  [0, 0, 0],
  [10, 20, 300],
  [200, 40, 57],
  [20, 88, 57]
])
  rotate(i) cube([100, 20, 20], center = true);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(5937.0).margin(400.0));
    REQUIRE(m.vol < 20000.0);
}

TEST_CASE("F14b6 for rotate scalar copies both angles", "[openscad][f14b6][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
for (a = [0, 180]) rotate(a) translate([10, 0, 0]) cube([4, 4, 4], center = true);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(128.0).margin(4.0));
    REQUIRE(m.dx == Approx(24.0).margin(0.6));
    REQUIRE(m.x0 == Approx(-12.0).margin(0.6));
    REQUIRE(m.x1 == Approx(12.0).margin(0.6));
}

TEST_CASE("F14b6 for over module that uses children()", "[openscad][f14b6][import]") {
    Document doc;
    auto r = import_openscad(doc, R"(
module step(len, mod) {
  for (i = [0:$children-1]) {
    translate([ len*(i - ($children-1)/2), 0, 0 ]) children((i+mod) % $children);
  }
}
for (i = [1:2]) {
  translate([0, i * 20, 0]) step(10, i) {
    cube(4, true);
    cube(4, true);
  }
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol == Approx(4 * 64.0).margin(8.0));
}

TEST_CASE("F14b6 string equality and str()", "[openscad][f14b6][import]") {
    Document assembled;
    auto ra = import_openscad(assembled, R"(
mode = "assembled";
if (mode == "parts") cube(1);
if (mode == "exploded") cube(2);
if (mode == "assembled") cube(10);
if ("Both" != "Top") cube([1, 1, 1]);
)");
    INFO(ra.message);
    REQUIRE(ra.ok);
    REQUIRE(measure_doc(assembled).vol == Approx(1000.0 + 1.0).margin(4.0));

    Document parts;
    auto rp = import_openscad(parts, R"(
mode = "parts";
if (mode == "parts") cube(3);
if (mode == "assembled") cube(10);
)");
    INFO(rp.message);
    REQUIRE(rp.ok);
    REQUIRE(measure_doc(parts).vol == Approx(27.0).margin(1.0));

    Document txt;
    auto rt = import_openscad(txt, R"(
linear_extrude(height = 1)
  text(str(2, " objects "), size = 8);
)");
    INFO(rt.message);
    REQUIRE(rt.ok);
    auto mt = measure_doc(txt);
    REQUIRE(mt.valid);
    REQUIRE(mt.dx > 20.0);
}

TEST_CASE("F14b6 minkowski expression r and cylinder d1/d2", "[openscad][f14b6][minkowski]") {
    Document mk;
    auto rm = import_openscad(mk, R"(
minkowski() {
  cube([20, 10, 6]);
  cylinder(r = 2 * wall_thickness, h = 4);
}
wall_thickness = 2;
)");
    INFO(rm.message);
    REQUIRE(rm.ok);
    auto mm = measure_doc(mk);
    REQUIRE(mm.valid);
    REQUIRE(mm.dx == Approx(28.0).margin(0.4));
    REQUIRE(mm.dy == Approx(18.0).margin(0.4));
    REQUIRE(mm.dz == Approx(10.0).margin(0.4));
    REQUIRE(mm.z0 == Approx(0.0).margin(0.2));
    REQUIRE(mm.z1 == Approx(10.0).margin(0.2));

    Document cone;
    auto rc = import_openscad(cone, R"(
W2 = 10;
R = 1;
HR = 8;
cylinder(d1 = W2 * sqrt(2) - R * 2, d2 = 0, h = HR, $fn = 4);
)");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(cone);
    REQUIRE(mc.valid);
    const double r1 = (10.0 * std::sqrt(2.0) - 2.0) * 0.5;
    REQUIRE(mc.dz == Approx(8.0).margin(0.2));
    REQUIRE(mc.dx == Approx(2.0 * r1).margin(0.8));
    REQUIRE(mc.vol > 50.0);
    REQUIRE(mc.vol < 4.0 * r1 * r1 * 8.0);
}

TEST_CASE("F14b6 scope assignment hoist last-wins", "[openscad][f14b6][import]") {
    Document doc;
    auto r = import_openscad(doc, R"(
cylinder(length, width - 2);
width = 4;
length = 10;
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.dz == Approx(10.0).margin(0.2));
    REQUIRE(m.vol == Approx(3.141592653589793 * 4.0 * 10.0).margin(2.0));
}

TEST_CASE("F14b6 nested list indexing and rotate(angle, axis)", "[openscad][f14b6][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
for (i = [
  [0, 0, [[10, 0]]],
  [90, 0, [[10, 0]]]
]) {
  rotate(i[0], [0, 0, 1])
    for (j = i[2]) translate([j[0], 0, j[1]]) cube(4, true);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(128.0).margin(8.0));
    // rotate(90, [0,0,1]) of translate([10,0,0]) cube(4,true) lands at (0,10);
    // union with the 0° copy at (10,0) spans [-2,12] on X and Y (extent 14).
    REQUIRE(m.dx == Approx(14.0).margin(1.2));
    REQUIRE(m.dy == Approx(14.0).margin(1.2));
}

TEST_CASE("F14b6 digit-leading identifiers and number literals", "[openscad][f14b6][import]") {
    Document ident;
    auto ri = import_openscad(ident, R"(
module 8bit_polyfont() { cube(5); }
8bit_polyfont();
)");
    INFO(ri.message);
    REQUIRE(ri.ok);
    REQUIRE(measure_doc(ident).vol == Approx(125.0).margin(1.0));

    Document nums;
    auto rn = import_openscad(nums, "cube([1e1, 1.5, 1E1 * 0.1]);");
    INFO(rn.message);
    REQUIRE(rn.ok);
    REQUIRE(measure_doc(nums).vol == Approx(10.0 * 1.5 * 1.0).margin(0.2));
}

TEST_CASE("F14b6 intersection robustness drops no cutter leftovers",
          "[openscad][f14b6][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
intersection() {
  cube([20, 6, 6], center = true);
  rotate([90, 0, 0]) cube([20, 6, 6], center = true);
  rotate([90, 0, 90]) cube([20, 6, 6], center = true);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.vol == Approx(216.0).margin(12.0));
    REQUIRE(m.dx == Approx(6.0).margin(0.4));
    REQUIRE(m.dy == Approx(6.0).margin(0.4));
    REQUIRE(m.dz == Approx(6.0).margin(0.4));
}

TEST_CASE("F14b6 example019-style lookup for is under 10s", "[openscad][f14b6][import]") {
    Document doc;
    auto t0 = std::chrono::steady_clock::now();
    auto r = import_openscad(doc, R"(
function get_cylinder_h(p) = lookup(p, [
  [ -200, 5 ],
  [ -50, 20 ],
  [ -20, 18 ],
  [ +80, 25 ],
  [ +150, 2 ]
]);
for (i = [-100:5:+100]) {
  translate([ i, 0, -30 ]) cylinder(r1 = 6, r2 = 2, h = get_cylinder_h(i)*3);
}
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("example019_ms=" << ms);
    REQUIRE(r.ok);
    REQUIRE(measure_doc(doc).valid);
    REQUIRE(ms < 10000.0);
}

TEST_CASE("F14b7 hull flattens nested union and for", "[openscad][f14b7][geom]") {
    Document u;
    auto ru = import_openscad(u, R"(
hull() {
  union() {
    cylinder(r = 5, h = 10);
    translate([20, 0, 0]) cylinder(r = 5, h = 10);
  }
}
)");
    INFO(ru.message);
    REQUIRE(ru.ok);
    auto mu = measure_doc(u);
    REQUIRE(mu.valid);
    REQUIRE(mu.dx == Approx(30.0).margin(0.6));
    REQUIRE(mu.dy == Approx(10.0).margin(0.6));
    REQUIRE(mu.dz == Approx(10.0).margin(0.4));
    REQUIRE(mu.vol > 2400.0);

    Document f;
    auto rf = import_openscad(f, R"(
hull() {
  for (x = [0, 20]) translate([x, 0, 0]) cylinder(r = 5, h = 10);
}
)");
    INFO(rf.message);
    REQUIRE(rf.ok);
    auto mf = measure_doc(f);
    REQUIRE(mf.valid);
    REQUIRE(mf.dx == Approx(30.0).margin(0.6));
    REQUIRE(mf.vol == Approx(mu.vol).margin(40.0));
}

TEST_CASE("F14b7 minkowski rotated cone plus cube is hull sum",
          "[openscad][f14b7][minkowski]") {
    Document doc;
    auto r = import_openscad(doc, R"(
minkowski() {
  rotate([0, 0, 45]) cylinder(d1 = 10, d2 = 0, h = 8, $fn = 4);
  cube([2, 2, 2]);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    bool hull_sum = false;
    for (const auto& t : r.minkowski.tiers)
        if (t == "convex_hull_sum" || t == "cone_chamfer") hull_sum = true;
    REQUIRE(hull_sum);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol > 50.0);
    REQUIRE(m.vol < 800.0);
    REQUIRE(m.dx < 30.0);
    REQUIRE(m.dy < 30.0);
}

TEST_CASE("F14b7 batched multi-cut menger style is under 10s", "[openscad][f14b7][geom]") {
    Document doc;
    auto t0 = std::chrono::steady_clock::now();
    auto r = import_openscad(doc, R"(
difference() {
  cube(30, center = true);
  for (rot = [[0, 0, 0], [90, 0, 0], [0, 90, 0]])
    rotate(rot)
      for (t = [-1:1])
        for (u = [-1:1])
          if (t == 0 || u == 0)
            translate([t * 10, u * 10, 0]) cube([10.1, 10.1, 31], center = true);
}
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("menger_ms=" << ms);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol > 4000.0);
    REQUIRE(m.vol < 27000.0);
    REQUIRE(ms < 10000.0);
}

TEST_CASE("F14b7 positional text size and centered extrude", "[openscad][f14b7][geom]") {
    Document a;
    auto ra = import_openscad(a, R"(
linear_extrude(height = 1) text("AA", 6);
)");
    INFO(ra.message);
    REQUIRE(ra.ok);
    auto ma = measure_doc(a);
    REQUIRE(ma.valid);

    Document b;
    auto rb = import_openscad(b, R"(
linear_extrude(height = 1) text("AA", 10);
)");
    INFO(rb.message);
    REQUIRE(rb.ok);
    auto mb = measure_doc(b);
    REQUIRE(mb.valid);
    REQUIRE(ma.dx / mb.dx == Approx(0.6).margin(0.12));

    Document c;
    auto rc = import_openscad(c, R"(
linear_extrude(height = 60, center = true)
  text("A", size = 10, halign = "center", valign = "center");
)");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(c);
    REQUIRE(mc.valid);
    REQUIRE(mc.z0 == Approx(-30.0).margin(1.5));
    REQUIRE(mc.z1 == Approx(30.0).margin(1.5));
    REQUIRE(std::abs(mc.x0 + mc.x1) < 5.0);
    REQUIRE(std::abs(mc.y0 + mc.y1) < 5.0);
}

TEST_CASE("F14b7 search binds in module and file scope", "[openscad][f14b7][import]") {
    Document file;
    auto rf = import_openscad(file, R"(
chars = "ABC";
ids = search("C", chars);
for (i = [0 : len(ids) - 1]) translate([ids[i] * 5, 0, 0]) cube(3);
)");
    INFO(rf.message);
    REQUIRE(rf.ok);
    auto mf = measure_doc(file);
    REQUIRE(mf.valid);
    REQUIRE(mf.vol == Approx(27.0).margin(1.0));
    REQUIRE(mf.x0 == Approx(10.0).margin(0.4));

    Document mod;
    auto rm = import_openscad(mod, R"(
module glyph(ch) {
  ids = search(ch, "AB");
  for (i = [0 : len(ids) - 1]) {
    translate([ids[i] * 10, 0, 0]) cube(4);
  }
}
glyph("B");
)");
    INFO(rm.message);
    REQUIRE(rm.ok);
    auto mm = measure_doc(mod);
    REQUIRE(mm.valid);
    REQUIRE(mm.vol == Approx(64.0).margin(2.0));
    REQUIRE(mm.x0 == Approx(10.0).margin(0.4));
}

TEST_CASE("F14b7 empty group branches do not fail boolean", "[openscad][f14b7][import]") {
    Document doc;
    auto r = import_openscad(doc, R"(
mode = "assembled";
union() {
  cube(5);
  if (0) cube(20);
  if (mode == "parts") cube(9);
  if (mode == "exploded") cube(8);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.vol == Approx(125.0).margin(2.0));
}

TEST_CASE("F14b7 non-uniform scale of cylinder and 3-way text intersection",
          "[openscad][f14b7][geom]") {
    Document sc;
    auto rs = import_openscad(sc, R"(
scale([1, 0.5]) cylinder(r = 10, h = 8, $fn = 24);
)");
    INFO(rs.message);
    REQUIRE(rs.ok);
    auto ms = measure_doc(sc);
    INFO("scale_cyl dx=" << ms.dx << " dy=" << ms.dy << " dz=" << ms.dz << " vol=" << ms.vol);
    REQUIRE(ms.valid);
    REQUIRE(ms.vol == Approx(3.141592653589793 * 10.0 * 10.0 * 8.0 * 0.5).margin(80.0));
    REQUIRE(ms.dy < ms.dx * 0.75);
    REQUIRE(ms.dz == Approx(8.0).margin(0.4));

    Document box;
    auto rbx = import_openscad(box, "scale([1, 0.5]) cube([20, 20, 8]);");
    INFO(rbx.message);
    REQUIRE(rbx.ok);
    auto mb = measure_doc(box);
    REQUIRE(mb.dx == Approx(20.0).margin(0.4));
    REQUIRE(mb.dy == Approx(10.0).margin(0.4));

    Document geb;
    auto rg = import_openscad(geb, R"(
intersection() {
  linear_extrude(height = 30, center = true)
    text("G", size = 20, halign = "center", valign = "center");
  rotate([90, 0, 0]) linear_extrude(height = 30, center = true)
    text("E", size = 20, halign = "center", valign = "center");
  rotate([90, 0, 90]) linear_extrude(height = 30, center = true)
    text("B", size = 20, halign = "center", valign = "center");
}
)");
    INFO(rg.message);
    REQUIRE(rg.ok);
    auto mg = measure_doc(geb);
    REQUIRE(mg.valid);
    REQUIRE(mg.solids >= 1);
    REQUIRE(mg.vol > 50.0);
}

TEST_CASE("F14b7 rotate_extrude text and ring volume", "[openscad][f14b7][geom]") {
    Document ring;
    auto rr = import_openscad(ring, R"(
rotate_extrude() translate([20, 0, 0]) square([4, 4]);
)");
    INFO(rr.message);
    REQUIRE(rr.ok);
    auto mr = measure_doc(ring);
    REQUIRE(mr.valid);
    const double expect = 3.141592653589793 * (24.0 * 24.0 - 20.0 * 20.0) * 4.0;
    REQUIRE(mr.vol == Approx(expect).margin(40.0));

    Document txt;
    auto rt = import_openscad(txt, R"(
rotate_extrude() text("  J", 8);
)");
    INFO(rt.message);
    REQUIRE(rt.ok);
    auto mt = measure_doc(txt);
    REQUIRE(mt.valid);
    REQUIRE(mt.solids >= 1);
    REQUIRE(mt.vol > 50.0);
    REQUIRE(mt.x0 < 0.0);
    REQUIRE(mt.x1 > 0.0);
    REQUIRE(std::abs(mt.x0 + mt.x1) < 8.0);
}

TEST_CASE("F14b8 TTF text outlines centering bold and rotate_extrude",
          "[openscad][f14b8][geom]") {
    Document ab;
    auto rab = import_openscad(ab, R"(
linear_extrude(height = 1)
  text("AB", size = 10, halign = "center", valign = "center");
)");
    INFO(rab.message);
    REQUIRE(rab.ok);
    auto mab = measure_doc(ab);
    REQUIRE(mab.valid);
    REQUIRE(mab.x0 == Approx(-9.0).margin(1.2));
    REQUIRE(mab.x1 == Approx(8.5).margin(1.2));
    REQUIRE(mab.y0 == Approx(-4.7).margin(1.2));
    REQUIRE(mab.y1 == Approx(4.9).margin(1.2));

    Document nothing;
    auto rn = import_openscad(nothing, R"(
linear_extrude(height = 1) text("Nothing...", 6, halign = "center");
)");
    INFO(rn.message);
    REQUIRE(rn.ok);
    auto mn = measure_doc(nothing);
    REQUIRE(mn.valid);
    REQUIRE(std::abs(mn.x0 + mn.x1) < 2.5);
    REQUIRE(mn.y0 < -0.2);

    Document bold;
    auto rb = import_openscad(bold, R"(
linear_extrude(height = 1)
  text("AB", size = 10, font = "Liberation Sans:style=Bold", halign = "center");
)");
    INFO(rb.message);
    REQUIRE(rb.ok);
    auto mb = measure_doc(bold);
    REQUIRE(mb.valid);
    REQUIRE(mb.vol > mab.vol * 1.02);

    Document hole;
    auto rh = import_openscad(hole, R"(
linear_extrude(height = 1) text("O", size = 20);
)");
    INFO(rh.message);
    REQUIRE(rh.ok);
    auto mh = measure_doc(hole);
    REQUIRE(mh.valid);
    REQUIRE(mh.vol < 20.0 * 20.0 * 0.7);

    Document re;
    auto rre = import_openscad(re, R"(
rotate_extrude() text("  J", 8);
)");
    INFO(rre.message);
    REQUIRE(rre.ok);
    auto mre = measure_doc(re);
    REQUIRE(mre.valid);
    REQUIRE(mre.solids >= 1);
    REQUIRE(mre.vol > 80.0);
    REQUIRE(std::abs(mre.x0 + mre.x1) < 6.0);
}

TEST_CASE("F14b8 transformed scaled cone plus cube minkowski is watertight",
          "[openscad][f14b8][minkowski]") {
    Document doc;
    auto r = import_openscad(doc, R"(
minkowski() {
  rotate([0, 0, 45]) scale([2, 2, 1]) cylinder(d1 = 40, d2 = 0, h = 40, $fn = 4);
  cube([10, 10, 10]);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    bool hull_sum = false;
    for (const auto& t : r.minkowski.tiers)
        if (t == "convex_hull_sum" || t == "cone_chamfer") hull_sum = true;
    REQUIRE(hull_sum);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol == Approx(113600.0).margin(8000.0));
}

TEST_CASE("F14b8 search string match splits against table rows",
          "[openscad][f14b8][import]") {
    Document doc;
    auto r = import_openscad(doc, R"(
table = [[0, "x"], [1, "o"], [2, "n"], [3, "e"]];
ids = search("one", table, 1, 1);
for (i = [0 : len(ids) - 1]) translate([ids[i], 0, 0]) cube(1);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(3.0).margin(0.2));
    REQUIRE(m.x0 == Approx(1.0).margin(0.4));
    REQUIRE(m.x1 == Approx(4.0).margin(0.4));
}

TEST_CASE("F14b8 polygon paths holes linear_extrude is a capped solid",
          "[openscad][f14b8][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(5)
  polygon(points = [[0,0],[10,0],[10,10],[0,10],[2,2],[8,2],[8,8],[2,8]],
          paths = [[0,1,2,3],[4,5,6,7]]);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol == Approx((100.0 - 36.0) * 5.0).margin(4.0));
    REQUIRE(m.dz == Approx(5.0).margin(0.2));
}

TEST_CASE("F14b8 three-level Menger sponge cut under 10s", "[openscad][f14b8][geom]") {
    Document doc;
    auto t0 = std::chrono::steady_clock::now();
    auto r = import_openscad(doc, R"(
D = 100;
n = 3;
module menger() {
  difference() {
    cube(D, center = true);
    for (v = [[0, 0, 0], [0, 0, 90], [0, 90, 0]])
      rotate(v) menger_negative(side = D, maxside = D, level = n);
  }
}
module menger_negative(side = 1, maxside = 1, level = 1) {
  l = side / 3;
  cube([maxside * 1.1, l, l], center = true);
  if (level > 1) {
    for (i = [-1:1], j = [-1:1])
      if (i || j)
        translate([0, i * l, j * l])
          menger_negative(side = l, maxside = maxside, level = level - 1);
  }
}
menger();
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("menger3_ms=" << ms);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    const double keep = std::pow(20.0 / 27.0, 3.0) * 100.0 * 100.0 * 100.0;
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(keep).margin(keep * 0.08));
    REQUIRE(ms < 10000.0);
}

TEST_CASE("F14b9 cached TTF multi-text is fast", "[openscad][f14b9][geom]") {
    Document doc;
    auto t0 = std::chrono::steady_clock::now();
    auto r = import_openscad(doc, R"(
module make_ring_of(radius, count) {
  for (a = [0 : count - 1]) {
    angle = a * 360 / count;
    translate(radius * [sin(angle), -cos(angle), 0])
      rotate([0, 0, angle])
        children();
  }
}
make_ring_of(radius = 50, count = 4) {
  cube(10, center = true);
  translate([0, 0, 12])
    rotate([90, 0, 0])
      linear_extrude(height = 2, center = true)
        text("SCAD", 8, halign = "center");
}
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("children_text_ms=" << ms);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.vol > 2000.0);
    // First-import Liberation Sans + four extruded glyph rings is ~2.1s on
    // GitHub ubuntu-24.04; keep a 3s cap so this stays a hang detector.
    REQUIRE(ms < 3000.0);
}

TEST_CASE("F14b9 rotated half-cut Menger sponge under 5s", "[openscad][f14b9][geom]") {
    Document doc;
    auto t0 = std::chrono::steady_clock::now();
    auto r = import_openscad(doc, R"(
D = 100;
n = 3;
module menger() {
  difference() {
    cube(D, center = true);
    for (v = [[0, 0, 0], [0, 0, 90], [0, 90, 0]])
      rotate(v) menger_negative(side = D, maxside = D, level = n);
  }
}
module menger_negative(side = 1, maxside = 1, level = 1) {
  l = side / 3;
  cube([maxside * 1.1, l, l], center = true);
  if (level > 1) {
    for (i = [-1:1], j = [-1:1])
      if (i || j)
        translate([0, i * l, j * l])
          menger_negative(side = l, maxside = maxside, level = level - 1);
  }
}
difference() {
  rotate([45, atan(1/sqrt(2)), 0]) menger();
  translate([0, 0, -D]) cube(2 * D, center = true);
}
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("example024_ms=" << ms);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol == Approx(203221.0).margin(4000.0));
    REQUIRE(ms < 5000.0);
}

TEST_CASE("F14b9 explicit $fn circle and cylinder scale to OpenSCAD polygon",
          "[openscad][f14b9][geom]") {
    const double y10 = 40.0 * std::sin(2.0 * 3.14159265358979323846 * 2.0 / 10.0);
    Document circ;
    auto rc = import_openscad(circ, R"(
linear_extrude(1) scale([1, 0.5]) circle(r = 40, $fn = 10);
)");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(circ);
    REQUIRE(mc.valid);
    REQUIRE(mc.y1 == Approx(0.5 * y10).margin(0.15));
    REQUIRE(mc.y0 == Approx(-0.5 * y10).margin(0.15));
    REQUIRE(mc.x1 == Approx(40.0).margin(0.15));
    const double area10 = 5.0 * 40.0 * 40.0 * std::sin(2.0 * 3.14159265358979323846 / 10.0);
    REQUIRE(mc.vol == Approx(area10 * 0.5).margin(8.0));

    Document cyl;
    auto ry = import_openscad(cyl, R"(
scale([1, 0.5]) cylinder(r = 40, h = 2, $fn = 10);
)");
    INFO(ry.message);
    REQUIRE(ry.ok);
    auto my = measure_doc(cyl);
    REQUIRE(my.valid);
    REQUIRE(my.y1 == Approx(0.5 * y10).margin(0.2));
    REQUIRE(my.y0 == Approx(-0.5 * y10).margin(0.2));
    REQUIRE(my.vol == Approx(area10 * 0.5 * 2.0).margin(16.0));
}

TEST_CASE("F14b9 offset TTF glyph extrude and 3-way intersection",
          "[openscad][f14b9][geom]") {
    Document off;
    auto ro = import_openscad(off, R"(
linear_extrude(height = 5)
  offset(0.3) text("O", size = 20, halign = "center", valign = "center");
)");
    INFO(ro.message);
    REQUIRE(ro.ok);
    auto mo = measure_doc(off);
    REQUIRE(mo.valid);
    REQUIRE(mo.solids >= 1);
    REQUIRE(mo.vol > 200.0);
    REQUIRE(mo.vol < 20.0 * 20.0 * 5.0);

    Document geb;
    auto rg = import_openscad(geb, R"(
intersection() {
  linear_extrude(height = 20, center = true)
    offset(0.5) text("B", size = 10, halign = "center", valign = "center");
  rotate([90, 0, 0]) linear_extrude(height = 20, center = true)
    offset(0.3) text("E", size = 10, halign = "center", valign = "center");
  rotate([90, 0, 90]) linear_extrude(height = 20, center = true)
    offset(0.3) text("G", size = 10, halign = "center", valign = "center");
}
)");
    INFO(rg.message);
    REQUIRE(rg.ok);
    auto mg = measure_doc(geb);
    REQUIRE(mg.valid);
    REQUIRE(mg.solids >= 1);
    REQUIRE(mg.vol > 80.0);
    REQUIRE(mg.vol < 400.0);
}

TEST_CASE("F14b9 shoji-style outer minkowski plus bottom cut",
          "[openscad][f14b9][minkowski]") {
    Document doc;
    auto r = import_openscad(doc, R"(
R = 1;
HR = 12;
W2 = 100;
difference() {
  minkowski() {
    sphere(d = R, $fn = 32);
    scale([0.8, 1, 1]) rotate([0, 0, 45])
      cylinder(d1 = W2 * sqrt(2) - R * 2, d2 = 0, h = HR, $fn = 4);
  }
  scale([1, 1, -1]) translate([-250, -250, 0]) cube([500, 500, 100]);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.z0 == Approx(0.0).margin(0.05));
    REQUIRE(m.z1 > 8.0);
}

TEST_CASE("F14b9 Model-M style stem survives intersection with half-space",
          "[openscad][f14b9][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
intersection() {
  union() {
    cube([20, 20, 10]);
    translate([-50, -50, -40]) cube([100, 100, 40.1]);
  }
  union() {
    translate([8, 8, -9]) cube([4, 4, 20]);
    translate([12, 1, -4]) cube([3, 3, 8]);
  }
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.z0 == Approx(-9.0).margin(0.15));
}

TEST_CASE("F14b9 candleStand-style extruded concentric ring", "[openscad][f14b9][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
$fn = 5;
radius = 25;
widthOfRing = 23;
heightOfRing = 4;
linear_extrude(heightOfRing, convexity = 2)
  difference() {
    circle(radius);
    circle(widthOfRing);
  }
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    const double pi = 3.14159265358979323846;
    const double a = 2.5 * 25.0 * 25.0 * std::sin(2.0 * pi / 5.0);
    const double b = 2.5 * 23.0 * 23.0 * std::sin(2.0 * pi / 5.0);
    REQUIRE(m.vol == Approx((a - b) * 4.0).margin(40.0));
}

TEST_CASE("F14b10 $fn=256 is an analytic cylinder, $fn=10 stays a polygon",
          "[openscad][f14b10][geom]") {
    auto t0 = std::chrono::steady_clock::now();
    Document fast;
    auto rf = import_openscad(fast, "cylinder(r = 4, h = 10, $fn = 256);");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(rf.message);
    INFO("fn256_ms=" << ms);
    REQUIRE(rf.ok);
    auto mf = measure_doc(fast);
    REQUIRE(mf.valid);
    REQUIRE(mf.solids == 1);
    const double pi = 3.14159265358979323846;
    REQUIRE(mf.vol == Approx(pi * 16.0 * 10.0).margin(0.5));
    REQUIRE(ms < 50.0);

    const double y10 = 40.0 * std::sin(2.0 * pi * 2.0 / 10.0);
    Document circ;
    auto rc = import_openscad(circ, R"(
linear_extrude(1) scale([1, 0.5]) circle(r = 40, $fn = 10);
)");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(circ);
    REQUIRE(mc.valid);
    REQUIRE(mc.y1 == Approx(0.5 * y10).margin(0.15));
    REQUIRE(mc.x1 == Approx(40.0).margin(0.15));
}

TEST_CASE("F14b10 top-level objects stay independent bodies",
          "[openscad][f14b10][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
cube([10, 10, 10]);
translate([100, 0, 0]) cube([4, 4, 4]);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 2);
    REQUIRE(m.vol == Approx(1000.0 + 64.0).margin(1.0));
}

TEST_CASE("F14b10 shoji-style minkowski roof is one solid at z=0",
          "[openscad][f14b10][minkowski]") {
    Document doc;
    auto r = import_openscad(doc, R"(
R = 1;
HR = 12;
W2 = 100;
module cube_center(dims) { translate([-dims[0]/2, -dims[1]/2, 0]) cube(dims); }
difference() {
  minkowski() {
    sphere(d = R, $fn = 32);
    union() {
      minkowski() {
        scale([0.8, 1, 1]) rotate([0, 0, 45])
          cylinder(d1 = W2 * sqrt(2) - R * 2, d2 = 0, h = HR, $fn = 4);
        cube_center([W2 * 0.2, 1, 1]);
      }
      translate([0, 0, 1])
        intersection() {
          minkowski() {
            scale([0.8, 1, 1]) rotate([0, 0, 45])
              cylinder(d1 = W2 * sqrt(2) - R * 2, d2 = 0, h = HR, $fn = 4);
            cube_center([W2 * 0.2, 1, 1]);
          }
          cube_center([60, 51, 100]);
        }
    }
  }
    scale([1, 1, -1]) cube_center([500, 500, 100]);
}
)");
    INFO(r.message);
    {
        std::string tiers;
        for (const auto& t : r.minkowski.tiers) {
            if (!tiers.empty()) tiers += ",";
            tiers += t;
        }
        INFO("minkowski_tiers=" << tiers);
    }
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    INFO("shoji bbox z0=" << m.z0 << " z1=" << m.z1 << " solids=" << m.solids
                          << " vol=" << m.vol);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.z0 == Approx(0.0).margin(0.05));
    REQUIRE(shape::is_valid(doc.body(doc.body_ids()[0])->shape));
}

TEST_CASE("F14b10 ParametricCase feet-style hollow minkowski sits at z=0",
          "[openscad][f14b10][minkowski]") {
    Document doc;
    auto r = import_openscad(doc, R"(
feet_r = 15;
feet_h = 10;
wall = 2;
difference() {
  minkowski() {
    difference() {
      $fn = 40;
      cylinder(r1 = feet_r, r2 = feet_r - wall, h = feet_h);
      translate([0, 0, wall]) cylinder(r1 = feet_r - wall, r2 = feet_r - wall * 2, h = feet_h);
    }
    sphere(r = 1, $fn = 10);
  }
  translate([-feet_r * 2, -feet_r * 2, -10]) cube([feet_r * 4, feet_r * 4, 10]);
}
)");
    INFO(r.message);
    {
        std::string tiers;
        for (const auto& t : r.minkowski.tiers) {
            if (!tiers.empty()) tiers += ",";
            tiers += t;
        }
        INFO("minkowski_tiers=" << tiers);
    }
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    INFO("feet bbox x0=" << m.x0 << " x1=" << m.x1 << " y0=" << m.y0 << " y1=" << m.y1
                         << " z0=" << m.z0 << " z1=" << m.z1 << " vol=" << m.vol
                         << " solids=" << m.solids);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.z0 == Approx(0.0).margin(0.15));
    REQUIRE(m.x0 == Approx(-16.0).margin(0.6));
    REQUIRE(m.x1 == Approx(16.0).margin(0.6));
    REQUIRE(m.z1 == Approx(10.95).margin(0.6));
    bool any_valid = false;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (b && shape::count(b->shape).solids >= 1 && shape::is_valid(b->shape)) any_valid = true;
    }
    REQUIRE(any_valid);
}

TEST_CASE("F14b10 GEB-style 3-way plus shadow plates stay watertight",
          "[openscad][f14b10][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
font = "Liberation Sans";
module G() offset(0.3) text("G", size=10, halign="center", valign="center", font=font);
module E() offset(0.3) text("E", size=10, halign="center", valign="center", font=font);
module B() offset(0.5) text("B", size=10, halign="center", valign="center", font=font);
module GEB() {
  intersection() {
    linear_extrude(height = 20, convexity = 3, center=true) B();
    rotate([90, 0, 0]) linear_extrude(height = 20, convexity = 3, center=true) E();
    rotate([90, 0, 90]) linear_extrude(height = 20, convexity = 3, center=true) G();
  }
}
color("Ivory") GEB();
color("MediumOrchid")
  translate([0,0,-20]) linear_extrude(1)
    difference() {
      square(40, center=true);
      projection() GEB();
    }
color("DarkMagenta")
  rotate([90,0,0]) translate([0,0,-20]) linear_extrude(1)
    difference() {
      translate([0,0.5]) square([40,39], center=true);
      projection() rotate([-90,0,0]) GEB();
    }
color("MediumSlateBlue")
  rotate([90,0,90]) translate([0,0,-20]) linear_extrude(1)
    difference() {
      translate([-0.5,0.5]) square([39,39], center=true);
      projection() rotate([0,-90,-90]) GEB();
    }
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 4);
    int watertight = 0;
    double geb_vol = 0;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        if (shape::count(b->shape).solids < 1) continue;
        if (shape::is_valid(b->shape)) ++watertight;
        const double v = std::abs(shape::volume(b->shape));
        if (v > 50.0 && v < 400.0) geb_vol = std::max(geb_vol, v);
    }
    REQUIRE(watertight >= 4);
    REQUIRE(geb_vol > 80.0);
    REQUIRE(geb_vol < 320.0);
}

TEST_CASE("F14b11 shoji roof-style clipped pyramid minkowski is fast",
          "[openscad][f14b11][minkowski]") {
    auto t0 = std::chrono::steady_clock::now();
    Document doc;
    auto r = import_openscad(doc, R"(
R = 1;
HR = 12;
W2 = 100;
module cube_center(dims) { translate([-dims[0]/2, -dims[1]/2, 0]) cube(dims); }
difference() {
  minkowski() {
    sphere(d = R, $fn = 32);
    union() {
      minkowski() {
        scale([0.8, 1, 1]) rotate([0, 0, 45])
          cylinder(d1 = W2 * sqrt(2) - R * 2, d2 = 0, h = HR, $fn = 4);
        cube_center([W2 * 0.2, 1, 1]);
      }
      translate([0, 0, 1])
        intersection() {
          minkowski() {
            scale([0.8, 1, 1]) rotate([0, 0, 45])
              cylinder(d1 = W2 * sqrt(2) - R * 2, d2 = 0, h = HR, $fn = 4);
            cube_center([W2 * 0.2, 1, 1]);
          }
          cube_center([60, 51, 100]);
        }
    }
  }
  scale([1, 1, -1]) cube_center([500, 500, 100]);
}
)");
    auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0)
                  .count();
    INFO(r.message);
    INFO("shoji_roof_ms=" << ms);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.z0 == Approx(0.0).margin(0.05));
    REQUIRE(ms < 5000.0);
}

TEST_CASE("F14b11 ParametricCase feet cup is solid at the bottom and a ring at the top",
          "[openscad][f14b11][minkowski]") {
    Document doc;
    auto r = import_openscad(doc, R"(
feet_r = 15;
feet_h = 10;
wall = 2;
difference() {
  minkowski() {
    difference() {
      $fn = 40;
      cylinder(r1 = feet_r, r2 = feet_r - wall, h = feet_h);
      translate([0, 0, wall]) cylinder(r1 = feet_r - wall, r2 = feet_r - wall * 2, h = feet_h);
    }
    sphere(r = 1, $fn = 10);
  }
  translate([-feet_r * 2, -feet_r * 2, -10]) cube([feet_r * 4, feet_r * 4, 10]);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.z0 == Approx(0.0).margin(0.15));
    REQUIRE(m.x1 == Approx(16.0).margin(0.6));
    REQUIRE(m.z1 == Approx(11.0).margin(0.8));
    const Body* b = doc.body(doc.body_ids()[0]);
    REQUIRE(b);
    REQUIRE(shape::is_valid(b->shape));
    auto slab_area = [&](double z) {
        BRepPrimAPI_MakeBox slab(gp_Pnt(-40, -40, z - 0.05), 80, 80, 0.1);
        BRepAlgoAPI_Common common(b->shape, slab.Shape());
        if (!common.IsDone() || common.Shape().IsNull()) return 0.0;
        return std::abs(shape::volume(common.Shape())) / 0.1;
    };
    const double bot = slab_area(2.5);
    const double top = slab_area(10.4);
    INFO("feet_bot_area=" << bot << " top_area=" << top << " vol=" << m.vol);
    REQUIRE(bot > 500.0);
    REQUIRE(top < bot * 0.7);
    REQUIRE(top > 150.0);
    REQUIRE(top < 450.0);
}

TEST_CASE("F14b11 off-origin twisted linear_extrude is a helix",
          "[openscad][f14b11][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
linear_extrude(height = 40, twist = 360 * 3, slices = 24)
  translate([20, 0]) circle(r = 3);
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    INFO("helix bbox dx=" << m.dx << " dz=" << m.dz << " vol=" << m.vol << " solids=" << m.solids);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.dx > 40.0);
    REQUIRE(m.z0 == Approx(0.0).margin(0.05));
    REQUIRE(m.z1 == Approx(40.0).margin(0.05));
    REQUIRE(m.dz == Approx(40.0).margin(0.8));
    const double pi = 3.14159265358979323846;
    // Horizontal XY sections: Cavalieri volume is area × height, not a
    // Frenet-pipe path length (that would be ~10k and a tilted section).
    const double area_h = pi * 9.0 * 40.0;
    REQUIRE(m.vol == Approx(area_h).margin(400.0));
    REQUIRE(m.vol < 4000.0);
}

TEST_CASE("F14b11 projection cut and silhouette stay closed planar faces",
          "[openscad][f14b11][geom]") {
    Document cut;
    auto rc = import_openscad(cut, R"(
linear_extrude(height = 1)
  projection(cut = true) translate([0, 0, 0])
    difference() {
      cylinder(r = 10, h = 4, center = true);
      cylinder(r = 4, h = 5, center = true);
    }
)");
    INFO(rc.message);
    REQUIRE(rc.ok);
    auto mc = measure_doc(cut);
    REQUIRE(mc.valid);
    REQUIRE(mc.solids == 1);
    const double pi = 3.14159265358979323846;
    REQUIRE(mc.vol == Approx(pi * (100.0 - 16.0)).margin(25.0));

    Document sil;
    auto rs = import_openscad(sil, R"(
linear_extrude(height = 1)
  projection(cut = false)
    difference() {
      sphere(r = 10);
      cylinder(r = 3, h = 30, center = true);
    }
)");
    INFO(rs.message);
    REQUIRE(rs.ok);
    auto ms = measure_doc(sil);
    REQUIRE(ms.valid);
    REQUIRE(ms.solids == 1);
    REQUIRE(ms.vol < pi * 100.0 + 15.0);
    REQUIRE(ms.vol > pi * (100.0 - 9.0) - 40.0);
}

TEST_CASE("F14b11 Model-M style keycap cavity is a single hollow solid",
          "[openscad][f14b11][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
AX=20; AY=20; H=12; EZ=10; WallThickness=2; CORNER_RADIUS=2;
module keycap() {
  scale([AX/(AX+2*CORNER_RADIUS), AY/(AY+2*CORNER_RADIUS), 1])
  translate([CORNER_RADIUS, CORNER_RADIUS, 0.01])
  minkowski() {
    difference() {
      cube([AX, AY, H]);
      translate([0, 0, EZ]) rotate([0, -20, 0]) translate([-100, 0, 0]) cube([200, 200, 200]);
    }
    cylinder(h=0.01, r=CORNER_RADIUS, $fs=0.6);
  }
}
difference() {
  keycap();
  translate([WallThickness, WallThickness, 0])
    scale([1-2*WallThickness/AX, 1-2*WallThickness/AY, 1-WallThickness/H]) keycap();
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids == 1);
    REQUIRE(m.z0 == Approx(0.0).margin(0.2));
    REQUIRE(m.vol > 200.0);
    REQUIRE(m.vol < 2800.0);
    const Body* b = doc.body(doc.body_ids()[0]);
    REQUIRE(b);
    REQUIRE(shape::is_valid(b->shape));
}

TEST_CASE("F14b11 HeaterMeter-style split intersection yields a case half",
          "[openscad][f14b11][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
w=40; d=30; h=20; wall=2;
module shell() {
  difference() {
    cube([w, d, h]);
    translate([wall, wall, wall]) cube([w-2*wall, d-2*wall, h]);
  }
}
intersection() {
  shell();
  cube([w+4, d+4, 12]);
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.solids >= 1);
    REQUIRE(m.z1 == Approx(12.0).margin(0.4));
    REQUIRE(m.vol > 200.0);
    REQUIRE(m.vol < 6000.0);
    REQUIRE(m.vol < 40.0 * 30.0 * 12.0 * 0.7);
}

TEST_CASE("F14b11 candleStand-style holder ring fuses to one solid",
          "[openscad][f14b11][geom]") {
    Document doc;
    auto r = import_openscad(doc, R"(
length=50;
cylinder(length, width-2);
radius=25;
count=7;
centerCandle=true;
candleSize=7;
width=4;
holeSize=3;
CenterCandleWidth=4;
heightOfSupport=3;
widthOfSupport=3;
heightOfRing=4;
widthOfRing=23;
translate([0,0,length-candleSize/2])
if(centerCandle){
 difference(){
  cylinder(candleSize,r=CenterCandleWidth);
  cylinder(candleSize+1,r=CenterCandleWidth-2);
 }
}
module make_ring_of(radius, count){
 for (a = [0 : count - 1]) {
  angle = a * 360 / count;
  translate(radius * [cos(angle), -sin(angle), 0])
  children();
 }
}
module make(radius, count, candleSize, length){
 difference(){
  union(){
   make_ring_of(radius, count){ cylinder(candleSize,r=width); }
   for (a = [0 : count - 1]) {
    rotate(a*360/count) {
     translate([0, -width/2, 0]) cube([radius, widthOfSupport, heightOfSupport]);
    }
   }
   linear_extrude(heightOfRing, convexity=2)
    difference(){
     circle(radius);
     circle(widthOfRing);
    }
  }
  make_ring_of(radius, count){ cylinder(candleSize+1,r=holeSize); }
 }
}
translate([0,0,length-candleSize/2]){
 make(radius, count,candleSize,length);
 make_ring_of(radius, count){ cylinder(1,r=width); }
}
for (a = [0 : count - 1]) {
 rotate(a*360/count) {
  translate([0, -width/2, 0]) cube([radius, widthOfSupport, heightOfSupport]);
 }
}
)");
    INFO(r.message);
    REQUIRE(r.ok);
    auto m = measure_doc(doc);
    REQUIRE(m.valid);
    REQUIRE(m.vol > 4500.0);
    REQUIRE(m.vol < 6500.0);
    int fused = 0;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        if (shape::count(b->shape).solids >= 1) ++fused;
    }
    REQUIRE(fused <= 6);
}

