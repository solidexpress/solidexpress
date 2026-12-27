#include <catch.hpp>

#include <cmath>
#include <string>

#include <BRepAlgoAPI_Cut.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/printable_thread.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"
#include "sx/thread_standards.hpp"

using namespace sx;

TEST_CASE("Tr12x3 table: d=12 P=3 D4=12.5 D1=9 ac=0.25", "[thread][tr12]") {
    auto t = find_thread("Tr12x3");
    REQUIRE(t);
    CHECK(t->form == ThreadForm::Trapezoidal);
    CHECK(t->major_diameter_mm == Approx(12.0));
    CHECK(t->pitch_mm == Approx(3.0));
    CHECK(t->nut_major_mm == Approx(12.5));
    CHECK(t->nut_minor_mm == Approx(9.0));
    CHECK(t->crest_clearance_mm == Approx(0.25));
    CHECK(t->minor_diameter_mm() == Approx(9.0));
    CHECK(t->thread_depth_mm() == Approx(1.5));
}

TEST_CASE("Tr12x3 bolt/nut pair: valid B-rep, zero clash, 0.25 radial, 5-run volume",
          "[thread][tr12][print]") {
    auto spec = find_thread("Tr12x3");
    REQUIRE(spec);
    const double turns = 3.0;
    double vol_bolt = 0.0;
    double vol_nut = 0.0;
    for (int run = 0; run < 5; ++run) {
        gp_Ax2 axis(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
        TopoDS_Shape bolt = shape::make_cylinder(6.0, 20.0);
        PrintableThreadParams ext = params_from_spec(*spec, axis, turns, false, 0.0);
        ext.chamfer_mm = 0.5;
        std::string err;
        REQUIRE(cut_printable_thread(bolt, ext, &err));
        REQUIRE(shape::is_valid(bolt));
        REQUIRE(shape::count(bolt).solids >= 1);
        const double vb = shape::volume(bolt);
        if (run == 0) vol_bolt = vb;
        CHECK(vb == Approx(vol_bolt).epsilon(1e-6));

        TopoDS_Shape nut = shape::make_cylinder(10.0, 20.0);
        TopoDS_Shape hole = shape::make_cylinder(6.25, 20.0);
        BRepAlgoAPI_Cut cut(nut, hole);
        REQUIRE(cut.IsDone());
        nut = cut.Shape();
        PrintableThreadParams inn = params_from_spec(*spec, axis, turns, true, 0.25);
        inn.nut_major_mm = 12.5;
        inn.nut_minor_mm = 9.0;
        inn.chamfer_mm = 0.5;
        REQUIRE(cut_printable_thread(nut, inn, &err));
        REQUIRE(shape::is_valid(nut));
        const double vn = shape::volume(nut);
        if (run == 0) vol_nut = vn;
        CHECK(vn == Approx(vol_nut).epsilon(1e-6));

        if (run == 0) {
            Document doc;
            doc.set_kind(Document::Kind::Assembly);
            auto nb = doc.add_body(nut, "nut");
            auto bb = doc.add_body(bolt, "bolt");
            auto ni = doc.add_instance(nb, {0, 0, 0}, {0, 0, 0, 1}, "nut");
            auto bi = doc.add_instance(bb, {0, 0, 0}, {0, 0, 0, 1}, "bolt");
            auto gap = concentric_cylinder_gap(doc, ni, bi);
            REQUIRE(gap);
            CHECK(*gap == Approx(0.25).margin(0.02));
            auto report = instance_interference(doc);
            for (const auto& p : report.pairs) {
                CHECK(p.cls != PairClass::Clash);
                CHECK_FALSE(p.clash);
            }
        }
    }
}

TEST_CASE("ISO 60 printable thread still cuts a cylinder", "[thread][iso]") {
    gp_Ax2 axis(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
    TopoDS_Shape cyl = shape::make_cylinder(5.0, 16.0);
    const double v0 = shape::volume(cyl);
    PrintableThreadParams p;
    p.axis = axis;
    p.major_diameter_mm = 10.0;
    p.pitch_mm = 1.5;
    p.turns = 3.0;
    p.form = ThreadForm::Iso60;
    p.chamfer_mm = 0.5;
    std::string err;
    REQUIRE(cut_printable_thread(cyl, p, &err));
    CHECK(shape::volume(cyl) < v0);
}

TEST_CASE("print checks list thread_flank exemption without hiding faces", "[print][thread_flank]") {
    Document doc;
    gp_Ax2 axis(gp_Pnt(0, 0, 0), gp_Dir(1, 0, 0));
    TopoDS_Shape bolt = shape::make_cylinder(6.0, 24.0, {{0, 0, 0}, {1, 0, 0}, {0, 1, 0}});
    auto spec = find_thread("Tr12x3");
    PrintableThreadParams tp = params_from_spec(*spec, axis, 3.0, false, 0.0);
    tp.bed_flats = true;
    std::string err;
    REQUIRE(cut_printable_thread(bolt, tp, &err));
    doc.add_body(bolt, "bolt");
    PrintSetup s = doc.print_setup();
    s.overhang_deg = 20.0;
    s.thread_flank_exemption = true;
    auto r = print_check_overhangs(doc, 20.0);
    CHECK_FALSE(r.exemptions.empty());
    CHECK(r.exemptions.front().id == "thread_flank");
    CHECK(r.exemptions.front().label == "thread flank");
    // Faces stay in the list even when classified.
    for (const auto& h : r.overhang_faces) {
        if (h.exemption == "thread flank") {
            CHECK(h.area_mm2 > 0.0);
        }
    }
}
