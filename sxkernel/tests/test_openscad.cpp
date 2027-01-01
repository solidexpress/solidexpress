#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/openscad_import.hpp"
#include "sx/shape_utils.hpp"

#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>

#include <algorithm>
#include <cmath>
#include <filesystem>
#include <fstream>

using namespace sx;

namespace {

struct SolidMeas {
    double vol = 0;
    double dx = 0, dy = 0, dz = 0;
    bool valid = false;
};

SolidMeas measure_doc(const Document& doc) {
    SolidMeas m;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        m.vol += shape::volume(b->shape);
        if (shape::is_valid(b->shape) && shape::count(b->shape).solids >= 1) m.valid = true;
        Bnd_Box box;
        box.SetGap(0.0);
        BRepBndLib::Add(b->shape, box);
        if (box.IsVoid()) continue;
        double x0, y0, z0, x1, y1, z1;
        box.Get(x0, y0, z0, x1, y1, z1);
        m.dx = std::max(m.dx, x1 - x0);
        m.dy = std::max(m.dy, y1 - y0);
        m.dz = std::max(m.dz, z1 - z0);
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
