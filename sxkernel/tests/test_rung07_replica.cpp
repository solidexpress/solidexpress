// One-shot OCCT replica of the locked spanner profiles. Pins check_rung07 volumes.
#include <catch.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <sstream>
#include <string>
#include <vector>

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <GProp_GProps.hxx>
#include <Geom_Circle.hxx>
#include <Geom_Ellipse.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Elips.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch_tools.hpp"
#include "sx/solver.hpp"

using namespace sx;

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kDeg = 17.0 * kPi / 180.0;

std::array<double, 2> world(double xp, double yp) {
    return {xp * std::cos(kDeg) - yp * std::sin(kDeg),
            xp * std::sin(kDeg) + yp * std::cos(kDeg)};
}

double area_of(const TopoDS_Shape& s) {
    GProp_GProps props;
    BRepGProp::SurfaceProperties(s, props);
    return props.Mass();
}

double volume_of(const TopoDS_Shape& s) { return sx::shape::volume(s); }

TopoDS_Shape midplane_prism(const TopoDS_Shape& face, double thickness) {
    gp_Trsf t;
    t.SetTranslation(gp_Vec(0, 0, -thickness * 0.5));
    TopoDS_Shape profile = BRepBuilderAPI_Transform(face, t, true).Shape();
    return BRepPrimAPI_MakePrism(profile, gp_Vec(0, 0, thickness)).Shape();
}

TopoDS_Face hex_face(double cx, double cy, double af, double rot) {
    const double R = af / std::sqrt(3.0);
    BRepBuilderAPI_MakePolygon poly;
    for (int i = 0; i < 6; ++i) {
        const double a = rot + static_cast<double>(i) * kPi / 3.0;
        poly.Add(gp_Pnt(cx + R * std::cos(a), cy + R * std::sin(a), 0.0));
    }
    poly.Close();
    return BRepBuilderAPI_MakeFace(poly.Wire()).Face();
}

TopoDS_Face c_face() {
    const double xj = -25.0 * std::sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5));
    Sketch sk("SpannerC");
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5);
    auto o_hi = world(xj, 12.5);
    auto o_lo = world(xj, -12.5);
    auto i_hi = world(xj + 20.0, 12.5);
    auto i_lo = world(xj + 20.0, -12.5);
    sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    const double cx_local = (xj + 20.0) - std::sqrt(15.0 * 15.0 - 12.5 * 12.5);
    auto c15 = world(cx_local, 0.0);
    auto throat = world(cx_local + 15.0, 0.0);
    double sa = std::atan2(i_lo[1] - c15[1], i_lo[0] - c15[0]);
    double ea = std::atan2(i_hi[1] - c15[1], i_hi[0] - c15[0]);
    if (ea < sa) ea += 2.0 * kPi;
    double mid = std::atan2(throat[1] - c15[1], throat[0] - c15[0]);
    double from = mid - sa;
    while (from < 0) from += 2.0 * kPi;
    if (from > ea - sa + 1e-9) {
        std::swap(sa, ea);
        if (ea < sa) ea += 2.0 * kPi;
    }
    sk.add_arc(c15[0], c15[1], 15.0, sa, ea);
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
    std::string err;
    auto face = sk.profile_face(&err);
    INFO(err);
    REQUIRE_FALSE(face.IsNull());
    REQUIRE(face.ShapeType() == TopAbs_FACE);
    return TopoDS::Face(face);
}

TopoDS_Face ring_face() {
    gp_Circ circ(gp_Ax2(gp_Pnt(240.0, 0.0, 0.0), gp_Dir(0, 0, 1)), 16.5);
    TopoDS_Edge ce = BRepBuilderAPI_MakeEdge(circ);
    TopoDS_Wire cw = BRepBuilderAPI_MakeWire(ce);
    TopoDS_Face outer = BRepBuilderAPI_MakeFace(cw).Face();
    // Point-up hex: vertex at 90°. Second hex rotated 30°.
    TopoDS_Face h1 = hex_face(240.0, 0.0, 25.0, kPi * 0.5);
    TopoDS_Face h2 = hex_face(240.0, 0.0, 25.0, kPi * 0.5 + kPi / 6.0);
    TopoDS_Shape fused = BRepAlgoAPI_Fuse(h1, h2).Shape();
    TopoDS_Shape cut = BRepAlgoAPI_Cut(outer, fused).Shape();
    for (TopExp_Explorer ex(cut, TopAbs_FACE); ex.More(); ex.Next()) {
        TopoDS_Face f = TopoDS::Face(ex.Current());
        if (area_of(f) > 200.0) return f;
    }
    FAIL("ring face missing");
    return {};
}

TopoDS_Face handle_face() {
    // Hits: y = ±10 on the ellipse (+X) and on Ø33.
    auto at_local = [&](double t) {
        return world(25.0 * std::cos(t), 27.5 * std::sin(t));
    };
    auto find_y = [&](double ywant) {
        double best_t = 0.0;
        double best = 1e9;
        for (int i = 0; i <= 4000; ++i) {
            const double t = -kPi + 2.0 * kPi * i / 4000.0;
            auto p = at_local(t);
            if (p[0] <= 0.0) continue;
            const double d = std::abs(p[1] - ywant);
            if (d < best) {
                best = d;
                best_t = t;
            }
        }
        return best_t;
    };
    const double t_hi = find_y(10.0);
    const double t_lo = find_y(-10.0);
    auto p_hi = at_local(t_hi);
    auto p_lo = at_local(t_lo);
    const double circ_x = 240.0 - std::sqrt(16.5 * 16.5 - 10.0 * 10.0);
    gp_Pnt a(p_hi[0], p_hi[1], 0.0);
    gp_Pnt b(circ_x, 10.0, 0.0);
    gp_Pnt c(circ_x, -10.0, 0.0);
    gp_Pnt d(p_lo[0], p_lo[1], 0.0);

    gp_Elips el(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1),
                       gp_Dir(std::cos(kDeg + kPi * 0.5), std::sin(kDeg + kPi * 0.5), 0)),
                27.5, 25.0);
    Handle(Geom_Ellipse) ge = new Geom_Ellipse(el);
    Handle(Geom_TrimmedCurve) te = new Geom_TrimmedCurve(ge, t_lo, t_hi, true);
    // Local t is from the 17° minor axis; Geom_Ellipse param is from major.
    // Build the cap through t=0 (handle side) with a sampled wire instead.
    BRepBuilderAPI_MakeWire mk;
    mk.Add(BRepBuilderAPI_MakeEdge(a, b));
    const double sa = std::atan2(10.0, circ_x - 240.0);
    const double ea = std::atan2(-10.0, circ_x - 240.0);
    gp_Circ circ(gp_Ax2(gp_Pnt(240.0, 0.0, 0.0), gp_Dir(0, 0, 1)), 16.5);
    mk.Add(BRepBuilderAPI_MakeEdge(circ, sa, ea));
    mk.Add(BRepBuilderAPI_MakeEdge(c, d));
    const int N = 64;
    gp_Pnt prev = d;
    // Walk the ellipse from t_lo toward t_hi the long way through t=0.
    auto wrap = [](double t) {
        while (t < -kPi) t += 2.0 * kPi;
        while (t > kPi) t -= 2.0 * kPi;
        return t;
    };
    double t0 = wrap(t_lo);
    double t1 = wrap(t_hi);
    // CCW in local t through 0: t_lo is negative, t_hi positive, short path
    // through 0 is t_lo → 0 → t_hi.
    for (int i = 1; i <= N; ++i) {
        const double t = t0 + (t1 - t0) * i / static_cast<double>(N);
        auto p = at_local(t);
        gp_Pnt q(p[0], p[1], 0.0);
        mk.Add(BRepBuilderAPI_MakeEdge(prev, q));
        prev = q;
    }
    REQUIRE(mk.IsDone());
    BRepBuilderAPI_MakeFace face(mk.Wire());
    REQUIRE(face.IsDone());
    return face.Face();
}

}  // namespace

TEST_CASE("rung07 OCCT replica pins boss volume", "[rung07][replica]") {
    TopoDS_Face c = c_face();
    const double a_c = area_of(c);
    CHECK(a_c == Approx(1495.80).epsilon(0.01));

    TopoDS_Face ring = ring_face();
    const double a_ring = area_of(ring);
    CHECK(a_ring == Approx(275.172).epsilon(0.02));

    TopoDS_Face handle = handle_face();
    const double a_h = area_of(handle);
    CHECK(a_h == Approx(3999.25).epsilon(0.02));

    TopoDS_Shape heads = BRepAlgoAPI_Fuse(midplane_prism(c, 10.0), midplane_prism(ring, 10.0)).Shape();
    TopoDS_Shape boss = BRepAlgoAPI_Fuse(heads, midplane_prism(handle, 6.0)).Shape();
    const double v_boss = volume_of(boss);
    WARN("OCCT replica A_C=" << a_c << " A_ring=" << a_ring << " A_h=" << a_h
                             << " V_boss=" << v_boss);
    CHECK(v_boss == Approx(41705.0).epsilon(0.002));
}

TEST_CASE("rung07 one-sketch C+handle+ring contours meet for fuse", "[rung07][replica][contours]") {
    Sketch sk("Spanner");
    const double xj = -25.0 * std::sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5));
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5);
    auto o_hi = world(xj, 12.5);
    auto o_lo = world(xj, -12.5);
    auto i_hi = world(xj + 20.0, 12.5);
    auto i_lo = world(xj + 20.0, -12.5);
    sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    const double cx_local = (xj + 20.0) - std::sqrt(15.0 * 15.0 - 12.5 * 12.5);
    auto c15 = world(cx_local, 0.0);
    auto throat = world(cx_local + 15.0, 0.0);
    double sa = std::atan2(i_lo[1] - c15[1], i_lo[0] - c15[0]);
    double ea = std::atan2(i_hi[1] - c15[1], i_hi[0] - c15[0]);
    if (ea < sa) ea += 2.0 * kPi;
    double mid = std::atan2(throat[1] - c15[1], throat[0] - c15[0]);
    double from = mid - sa;
    while (from < 0) from += 2.0 * kPi;
    if (from > ea - sa + 1e-9) {
        std::swap(sa, ea);
        if (ea < sa) ea += 2.0 * kPi;
    }
    sk.add_arc(c15[0], c15[1], 15.0, sa, ea);
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));

    sk.add_circle(240.0, 0.0, 16.5);
    sk.add_line(22.944, 10.0, 226.876, 10.0);
    sk.add_line(23.929, -10.0, 226.876, -10.0);

    std::string err;
    auto faces = sk.contour_faces(&err);
    INFO(err);
    REQUIRE(faces.size() >= 3);
    std::vector<double> areas;
    for (const auto& f : faces) areas.push_back(area_of(f));
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO("n=" << faces.size() << " a0=" << areas[0] << " a1=" << areas[1] << " a2=" << areas[2]);
    REQUIRE(areas[0] == Approx(3999.25).margin(20.0));
    REQUIRE(areas[1] == Approx(1495.80).margin(20.0));
    REQUIRE(areas[2] == Approx(855.3).margin(20.0));
    REQUIRE(faces.size() == 3);
}

namespace {

void add_af_hex(Sketch& sk, double cx, double cy, double af, double rot) {
    const double R = af / std::sqrt(3.0);
    std::array<std::array<double, 2>, 6> p{};
    for (int i = 0; i < 6; ++i) {
        const double a = rot + static_cast<double>(i) * kPi / 3.0;
        p[static_cast<size_t>(i)] = {cx + R * std::cos(a), cy + R * std::sin(a)};
    }
    for (int i = 0; i < 6; ++i) {
        const auto& a = p[static_cast<size_t>(i)];
        const auto& b = p[static_cast<size_t>((i + 1) % 6)];
        sk.add_line(a[0], a[1], b[0], b[1]);
    }
}

sx::EntityId add_spanner_c_closed(Sketch& sk) {
    const double xj = -25.0 * std::sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5));
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5);
    auto o_hi = world(xj, 12.5);
    auto o_lo = world(xj, -12.5);
    auto i_hi = world(xj + 20.0, 12.5);
    auto i_lo = world(xj + 20.0, -12.5);
    sk.add_line(o_hi[0], o_hi[1], i_hi[0], i_hi[1]);
    sk.add_line(o_lo[0], o_lo[1], i_lo[0], i_lo[1]);
    const double cx_local = (xj + 20.0) - std::sqrt(15.0 * 15.0 - 12.5 * 12.5);
    auto c15 = world(cx_local, 0.0);
    auto throat = world(cx_local + 15.0, 0.0);
    double sa = std::atan2(i_lo[1] - c15[1], i_lo[0] - c15[0]);
    double ea = std::atan2(i_hi[1] - c15[1], i_hi[0] - c15[0]);
    if (ea < sa) ea += 2.0 * kPi;
    double mid = std::atan2(throat[1] - c15[1], throat[0] - c15[0]);
    double from = mid - sa;
    while (from < 0) from += 2.0 * kPi;
    if (from > ea - sa + 1e-9) {
        std::swap(sa, ea);
        if (ea < sa) ea += 2.0 * kPi;
    }
    sk.add_arc(c15[0], c15[1], 15.0, sa, ea);
    return ell;
}

void add_spanner_c(Sketch& sk) {
    auto ell = add_spanner_c_closed(sk);
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
}

double handle_xmin_of(const std::vector<Sketch::ContourOutline>& outlines) {
    double xmin = 99.0;
    for (const auto& o : outlines) {
        if (o.size[0] > 80.0) xmin = std::min(xmin, o.min[0]);
    }
    return xmin;
}

void trim_hex_inners(Sketch& sk, double cx, double cy) {
    std::vector<std::string> ids;
    for (const auto& e : sk.entities()) {
        if (e.construction || e.type != SketchEntityType::Line) continue;
        ids.push_back(e.id.str());
    }
    for (const auto& id : ids) {
        const SketchEntity* e = sk.entity(EntityId::from_string(id));
        if (!e || e->type != SketchEntityType::Line) continue;
        auto a = sk.point_pos({e->id, PointRole::Start});
        auto b = sk.point_pos({e->id, PointRole::End});
        if (!a || !b) continue;
        const double mx = 0.5 * ((*a)[0] + (*b)[0]);
        const double my = 0.5 * ((*a)[1] + (*b)[1]);
        if (std::abs(mx - cx) > 18.0 || std::abs(my - cy) > 18.0) continue;
        const double dist = std::hypot(mx - cx, my - cy);
        const double length = std::hypot((*a)[0] - (*b)[0], (*a)[1] - (*b)[1]);
        if (dist > 4.0 && dist <= 12.6 && length > 2.0)
            sketch_tools::trim_entity(sk, id, mx, my);
    }
}

}  // namespace

TEST_CASE("rung07 walk hexes punch a 12-point hole, three regions",
          "[rung07][replica][contours]") {
    Sketch sk("WalkSpanner");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    add_af_hex(sk, 240.0, 0.0, 25.0, 0.0);
    add_af_hex(sk, 240.0, 0.0, 25.0, kPi / 6.0);
    sk.add_line(22.944, 10.0, 226.876, 10.0);
    sk.add_line(23.929, -10.0, 226.876, -10.0);

    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::vector<double> areas;
    for (const auto& o : outlines) areas.push_back(std::abs(o.area));
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (double a : areas) dump << " " << a;
    INFO(dump.str());
    REQUIRE(outlines.size() == 3);
    CHECK(areas[0] == Approx(3999.25).margin(40.0));
    CHECK(areas[1] == Approx(1495.80).margin(40.0));
    CHECK(areas[2] == Approx(275.172).margin(20.0));
    CHECK(handle_xmin_of(outlines) <= 23.4);

    trim_hex_inners(sk, 240.0, 0.0);
    outlines = sk.contour_outlines(0.05, &err);
    areas.clear();
    dump.str("");
    dump.clear();
    dump << err << " after-trim n=" << outlines.size();
    for (const auto& o : outlines) {
        areas.push_back(std::abs(o.area));
        dump << " " << std::abs(o.area);
    }
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO(dump.str());
    REQUIRE(outlines.size() == 3);
    CHECK(areas[2] == Approx(275.172).margin(20.0));
    CHECK(handle_xmin_of(outlines) <= 23.4);
}

TEST_CASE("rung07 leftover hex stubs plus C and handle are three regions",
          "[rung07][replica][contours]") {
    Sketch sk("WalkFullLeftover");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    const double lines[][4] = {
        {252.500, 7.217, 240.000, 14.434},
        {240.000, 14.434, 227.500, 7.217},
        {227.500, 7.217, 227.500, 6.250},
        {227.500, -7.217, 240.000, -14.434},
        {240.000, -14.434, 252.500, -7.217},
        {252.500, -7.217, 252.500, 7.217},
        {254.434, 0.000, 252.500, 3.349},
        {249.151, 9.151, 247.217, 12.500},
        {247.217, 12.500, 243.349, 12.500},
        {236.651, 12.500, 232.783, 12.500},
        {232.783, 12.500, 230.849, 9.151},
        {227.500, 3.349, 225.566, 0.000},
        {225.566, 0.000, 227.500, -3.349},
        {230.849, -9.151, 232.783, -12.500},
        {232.783, -12.500, 236.651, -12.500},
        {243.349, -12.500, 247.217, -12.500},
        {247.217, -12.500, 249.151, -9.151},
        {252.500, -3.349, 254.434, 0.000},
    };
    for (const auto& ln : lines) sk.add_line(ln[0], ln[1], ln[2], ln[3]);
    sk.add_line(22.944, 10.0, 226.876, 10.0);
    sk.add_line(22.944, -10.0, 226.876, -10.0);
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::vector<double> areas;
    for (const auto& o : outlines) areas.push_back(std::abs(o.area));
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO(err << " n=" << outlines.size());
    REQUIRE(outlines.size() == 3);
    CHECK(areas[0] == Approx(3999.25).margin(40.0));
    CHECK(areas[1] == Approx(1495.80).margin(40.0));
    CHECK(areas[2] == Approx(275.172).margin(20.0));
}

TEST_CASE("rung07 Power Trim at (18,±10) does not punch the C pad",
          "[rung07][replica][trim]") {
    Sketch sk("A18Trim");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    auto hi = sk.add_line(22.944, 10.0, 226.876, 10.0);
    auto lo = sk.add_line(23.929, -10.0, 226.876, -10.0);
    auto c_area = [&]() {
        std::string err;
        auto outlines = sk.contour_outlines(0.05, &err);
        double best = 0.0;
        for (const auto& o : outlines) {
            const double a = std::abs(o.area);
            if (a > 1000.0 && a < 2000.0) best = a;
        }
        return best;
    };
    CHECK(c_area() == Approx(1495.80).margin(40.0));
    sketch_tools::trim_entity(sk, hi.str(), 18.0, 10.0);
    sketch_tools::trim_entity(sk, lo.str(), 18.0, -10.0);
    const SketchEntity* he = sk.entity(hi);
    REQUIRE(he != nullptr);
    CHECK(sk.param(he->params[0]) == Approx(22.944).margin(0.4));
    CHECK(sk.param(he->params[2]) == Approx(226.876).margin(0.4));
    std::vector<std::string> arcs;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::EllipticalArc || e.type == SketchEntityType::Ellipse)
            arcs.push_back(e.id.str());
    }
    for (const auto& id : arcs) {
        sketch_tools::trim_entity(sk, id, 18.0, 10.0);
        sketch_tools::trim_entity(sk, id, 18.0, -10.0);
    }
    CHECK(c_area() == Approx(1495.80).margin(40.0));
}

TEST_CASE("rung07 overflow strip trimmed at C keeps the pad",
          "[rung07][replica][trim][overflow]") {
    Sketch sk("OverflowTrimC");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    auto hi = sk.add_line(18.0, 10.0, 226.876, 10.0);
    auto lo = sk.add_line(18.0, -10.0, 226.876, -10.0);
    REQUIRE(sketch_tools::trim_entity(sk, hi.str(), 18.0, 10.0));
    REQUIRE(sketch_tools::trim_entity(sk, lo.str(), 18.0, -10.0));
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::vector<double> areas;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    int n_lines = 0;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Line && !e.construction) ++n_lines;
    }
    dump << " lines=" << n_lines;
    for (const auto& o : outlines) {
        areas.push_back(std::abs(o.area));
        dump << " " << std::abs(o.area);
    }
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO(dump.str());
    REQUIRE(outlines.size() >= 3);
    CHECK(areas[1] == Approx(1495.80).margin(40.0));
}

TEST_CASE("rung07 hexes plus overflow trim still keep the C pad",
          "[rung07][replica][trim][overflow]") {
    Sketch sk("OverflowHexTrimC");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    add_af_hex(sk, 240.0, 0.0, 25.0, 0.0);
    add_af_hex(sk, 240.0, 0.0, 25.0, kPi / 6.0);
    trim_hex_inners(sk, 240.0, 0.0);
    auto hi = sk.add_line(18.0, 10.0, 226.876, 10.0);
    auto lo = sk.add_line(18.0, -10.0, 226.876, -10.0);
    REQUIRE(sketch_tools::trim_entity(sk, hi.str(), 18.0, 10.0));
    REQUIRE(sketch_tools::trim_entity(sk, lo.str(), 18.0, -10.0));
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::vector<double> areas;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (const auto& o : outlines) {
        areas.push_back(std::abs(o.area));
        dump << " " << std::abs(o.area);
    }
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO(dump.str());
    REQUIRE(outlines.size() >= 3);
    bool has_c = false;
    for (double a : areas) {
        if (std::abs(a - 1495.80) <= 40.0) has_c = true;
    }
    CHECK(has_c);
}

TEST_CASE("rung07 handle xmin is the 17° ellipse seat, not a west chord",
          "[rung07][replica][contours][a18]") {
    Sketch sk("A18WestSeat");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    add_af_hex(sk, 240.0, 0.0, 25.0, 0.0);
    add_af_hex(sk, 240.0, 0.0, 25.0, kPi / 6.0);
    trim_hex_inners(sk, 240.0, 0.0);
    auto hi = sk.add_line(18.0, 10.0, 226.876, 10.0);
    auto lo = sk.add_line(18.0, -10.0, 226.876, -10.0);
    REQUIRE(sketch_tools::trim_entity(sk, hi.str(), 18.0, 10.0));
    REQUIRE(sketch_tools::trim_entity(sk, lo.str(), 18.0, -10.0));
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (const auto& o : outlines)
        dump << " a=" << std::abs(o.area) << " xmin=" << o.min[0] << " w=" << o.size[0];
    INFO(dump.str());
    CHECK(handle_xmin_of(outlines) <= 23.4);
    bool extra_lens = false;
    int n_c = 0;
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        if (a > 1300.0 && a < 1450.0) extra_lens = true;
        if (std::abs(a - 1495.80) <= 40.0) ++n_c;
    }
    CHECK_FALSE(extra_lens);
    CHECK(n_c >= 1);
}

TEST_CASE("rung07 leftover west cap does not steal the ellipse seat",
          "[rung07][replica][contours][a18][a21]") {
    Sketch sk("WestCap");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    sk.add_line(22.944, 10.0, 226.876, 10.0);
    sk.add_line(23.929, -10.0, 226.876, -10.0);
    sk.add_line(24.01, 10.0, 24.01, -10.0);
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::vector<double> areas;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (const auto& o : outlines) {
        areas.push_back(std::abs(o.area));
        dump << " " << std::abs(o.area) << "@xmin=" << o.min[0];
    }
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO(dump.str());
    CHECK(handle_xmin_of(outlines) <= 23.4);
    REQUIRE(outlines.size() == 3);
    CHECK(areas[0] == Approx(3999.25).margin(40.0));
    CHECK(areas[1] == Approx(1495.80).margin(40.0));
    CHECK(areas[2] == Approx(855.3).margin(40.0));
}

TEST_CASE("rung07 mirror of C+handle does not clone the elliptical arc",
          "[rung07][replica][mirror][a18][a21]") {
    Sketch sk("MirrorC");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    auto cl = sk.add_line(-40.0, 0.0, 80.0, 0.0);
    sk.set_construction(cl, true);
    auto hi = sk.add_line(22.944, 10.0, 226.876, 10.0);
    EntityId arc_id;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::EllipticalArc) arc_id = e.id;
    }
    REQUIRE_FALSE(arc_id.is_null());
    auto copies = sketch_tools::mirror_entities(sk, {arc_id.str(), hi.str()}, cl.str());
    REQUIRE(copies.size() == 1);
    int n_arc = 0;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::EllipticalArc) ++n_arc;
    }
    CHECK(n_arc == 1);
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    bool extra_lens = false;
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        if (a > 1300.0 && a < 1450.0) extra_lens = true;
    }
    CHECK_FALSE(extra_lens);
    CHECK(handle_xmin_of(outlines) <= 23.4);
}

TEST_CASE("rung07 walk A18 dumped C+handles still nest 1495",
          "[rung07][replica][trim][a18dump]") {
    Sketch sk("A18Dump");
    sk.add_line(-24.9498, 5.4426, -5.8237, 11.29);
    sk.add_line(-17.6402, -18.4647, 1.4856, -12.6176);
    sk.add_arc(-10.0983, -3.088, 15.0, -0.6884, 1.2818);
    sk.add_elliptical_arc(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5, 2.0427, 7.3821);
    sk.add_circle(240.0, 0.0, 16.5);
    sk.add_line(22.9437, 10.0, 226.8756, 10.0);
    sk.add_line(23.9322, -9.9893, 226.8756, -10.0);
    // Walk A18 construction-looking 8.367 chord and 12-point leftovers.
    sk.add_line(-30.3867, 8.367, -0.3867, 8.367);
    sk.add_line(254.4338, 0.0, 247.2169, 12.5);
    sk.add_line(247.2169, 12.5, 232.7831, 12.5);
    sk.add_line(232.7831, 12.5, 225.5662, 0.0);
    sk.add_line(225.5662, 0.0, 232.7831, -12.5);
    sk.add_line(232.7831, -12.5, 247.2169, -12.5);
    sk.add_line(247.2169, -12.5, 254.4338, 0.0);
    sk.add_line(252.5, 7.2169, 240.0, 14.4338);
    sk.add_line(227.5, 7.2169, 227.5, -7.2169);
    sk.add_line(240.0, -14.4338, 252.5, -7.2169);
    sk.add_line(252.5, -7.2169, 252.5, 7.2169);
    // Walk A18 leftover 12-point stubs (profile, not construction).
    sk.add_line(240.0, 14.4338, 236.6506, 12.5);
    sk.add_line(230.8494, 9.1506, 227.5, 7.2169);
    sk.add_line(227.5, -7.2169, 230.8494, -9.1506);
    sk.add_line(236.6506, -12.5, 240.0, -14.4338);
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::vector<double> areas;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (const auto& o : outlines) {
        areas.push_back(std::abs(o.area));
        dump << " a=" << std::abs(o.area) << " w=" << o.size[0] << " h=" << o.size[1]
             << " c=(" << (o.min[0] + o.size[0] * 0.5) << ","
             << (o.min[1] + o.size[1] * 0.5) << ")";
    }
    std::sort(areas.begin(), areas.end(), std::greater<double>());
    INFO(dump.str());
    bool has_c = false;
    for (double a : areas) {
        if (std::abs(a - 1495.80) <= 40.0) has_c = true;
    }
    CHECK(has_c);
    CHECK_FALSE((!areas.empty() && areas.back() > 10.0 && areas.back() < 40.0));
}

TEST_CASE("closed AF hex outline does not collapse the C pad to 21 mm2",
          "[rung07][replica][contours][hexc]") {
    // Walk A18: Power Trim lefts stay at (22.94, 10); the remaining C arc is
    // unchanged. Closing the Ø33 AF hex (6th side) nested a 21.1 mm² sliver
    // whose bbox is the C; that sliver hid the 1495 split pad (confirm-r19).
    Sketch sk("HexOutlineC");
    sk.add_line(-24.9498, 5.4426, -5.8237, 11.29);
    sk.add_line(-17.6402, -18.4647, 1.4856, -12.6176);
    sk.add_arc(-10.0983, -3.088, 15.0, -0.6884, 1.2818);
    sk.add_elliptical_arc(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5, 2.0427, 7.3821);
    sk.add_circle(240.0, 0.0, 16.5);
    sk.add_line(22.9437, 10.0, 226.8756, 10.0);
    sk.add_line(23.9322, -9.9893, 226.8756, -10.0);
    const double hex[][4] = {
        {254.4338, 0.0, 247.2169, 12.5},
        {247.2169, 12.5, 232.7831, 12.5},
        {232.7831, 12.5, 225.5662, 0.0},
        {225.5662, 0.0, 232.7831, -12.5},
        {232.7831, -12.5, 247.2169, -12.5},
        {247.2169, -12.5, 254.4338, 0.0},
    };
    for (const auto& ln : hex) sk.add_line(ln[0], ln[1], ln[2], ln[3]);
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    double c_area = 0.0;
    double crumb = 0.0;
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        dump << " a=" << a;
        if (a > 1000.0 && a < 2000.0) c_area = a;
        if (a > 10.0 && a < 40.0) crumb = a;
    }
    INFO(dump.str());
    CHECK(c_area == Approx(1495.80).margin(40.0));
    CHECK(crumb == 0.0);
}

TEST_CASE("rung07 interior pick does not Power Trim the C into a 21 mm2 crumb",
          "[rung07][replica][trim][interior]") {
    Sketch sk("InteriorC");
    auto ell = add_spanner_c_closed(sk);
    CHECK_FALSE(sketch_tools::trim_entity(sk, ell.str(), 0.0, 0.0));
    CHECK_FALSE(sketch_tools::trim_entity(sk, ell.str(), 18.0, 10.0));
    CHECK_FALSE(sketch_tools::trim_entity(sk, ell.str(), 18.0, -10.0));
    int n_ell = 0;
    int n_arc = 0;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Ellipse) ++n_ell;
        if (e.type == SketchEntityType::EllipticalArc) ++n_arc;
    }
    CHECK(n_ell == 1);
    CHECK(n_arc == 0);
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    double c_area = 0.0;
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        if (a > 1000.0 && a < 2000.0) c_area = a;
    }
    INFO(err << " n=" << outlines.size() << " c=" << c_area);
    CHECK(c_area == Approx(1495.80).margin(40.0));
    CHECK(c_area > 200.0);
}

TEST_CASE("handle overflow trim does not split the C pad into 589/427",
          "[rung07][replica][trim][overflow]") {
    // Film after-handle: n=5 areas 4000 / 589.7 / 585.4 / 427.1 / 275.2.
    // Untrimmed (18, ±10)→ring lines chord the open C. Power Trim at the
    // overflow click must leave one ~1495 pad (confirm-r18 / walk 7 A18).
    Sketch sk("OverflowC");
    add_spanner_c(sk);
    sk.add_circle(240.0, 0.0, 16.5);
    auto hi = sk.add_line(18.0, 10.0, 226.876, 10.0);
    auto lo = sk.add_line(18.0, -10.0, 226.876, -10.0);
    REQUIRE(sketch_tools::trim_entity(sk, hi.str(), 18.0, 10.0));
    REQUIRE(sketch_tools::trim_entity(sk, lo.str(), 18.0, -10.0));
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    double c_area = 0.0;
    int split_lobes = 0;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        dump << " a=" << a;
        if (a > 1000.0 && a < 2000.0) c_area = a;
        if (a > 400.0 && a < 700.0) ++split_lobes;
    }
    INFO(dump.str());
    CHECK(c_area == Approx(1495.80).margin(40.0));
    CHECK(split_lobes == 0);
}

TEST_CASE("axis construction CLs are not C-mouth cutters",
          "[rung07][replica][trim][origin][mouth]") {
    Sketch sk("AxisCLMouth");
    auto pin = sk.add_point(0.0, 0.0);
    sk.set_construction(pin, true);
    sk.add_constraint(ConstraintType::Fix, {{pin, PointRole::Self}});
    auto hcl = sk.add_line(-40, 0, 80, 0);
    sk.set_construction(hcl, true);
    auto cl17 = sk.add_line(-50 * std::cos(kDeg), -50 * std::sin(kDeg),
                            80 * std::cos(kDeg), 80 * std::sin(kDeg));
    sk.set_construction(cl17, true);
    auto ell = sk.add_ellipse(0.0, 0.0, 27.5, 25.0, kDeg + kPi * 0.5);
    sk.add_constraint(ConstraintType::Coincident,
                      {{ell, PointRole::Center}, {pin, PointRole::Self}});
    auto pick = world(-24.73, 4.0);
    CHECK_FALSE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
    int n_ell = 0;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Ellipse) ++n_ell;
    }
    CHECK(n_ell == 1);
}

TEST_CASE("origin-pinned film C mouth trim keeps the 1495 pad",
          "[rung07][replica][trim][origin][mouth]") {
    Sketch sk("PinnedMouth");
    auto pin = sk.add_point(0.0, 0.0);
    sk.set_construction(pin, true);
    sk.add_constraint(ConstraintType::Fix, {{pin, PointRole::Self}});
    auto hcl = sk.add_line(-40, 0, 80, 0);
    sk.set_construction(hcl, true);
    auto cl17 = sk.add_line(-50 * std::cos(kDeg), -50 * std::sin(kDeg),
                            80 * std::cos(kDeg), 80 * std::sin(kDeg));
    sk.set_construction(cl17, true);
    auto ell = add_spanner_c_closed(sk);
    sk.add_constraint(ConstraintType::Coincident,
                      {{ell, PointRole::Center}, {pin, PointRole::Self}});
    auto pick = world(-24.73, 4.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
    double sa = 0.0;
    double ea = 0.0;
    int n_arc = 0;
    for (const auto& e : sk.entities()) {
        if (e.type != SketchEntityType::EllipticalArc || e.params.size() < 7) continue;
        ++n_arc;
        sa = sk.param(e.params[5]);
        ea = sk.param(e.params[6]);
    }
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    double c_area = 0.0;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size() << " arc=" << n_arc << " sa=" << sa
         << " ea=" << ea;
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        dump << " a=" << a;
        if (a > 1000.0 && a < 2000.0) c_area = a;
    }
    INFO(dump.str());
    CHECK(n_arc == 1);
    CHECK(c_area == Approx(1495.80).margin(40.0));
}

TEST_CASE("origin-pinned C pad survives handle overflow trim after solve",
          "[rung07][replica][trim][overflow][origin]") {
    Sketch sk("PinnedOverflowC");
    auto pin = sk.add_point(0.0, 0.0);
    sk.set_construction(pin, true);
    sk.add_constraint(ConstraintType::Fix, {{pin, PointRole::Self}});
    auto ell = add_spanner_c_closed(sk);
    sk.add_constraint(ConstraintType::Coincident,
                      {{ell, PointRole::Center}, {pin, PointRole::Self}});
    auto solver = make_planegcs_backend();
    REQUIRE(solver->solve(sk).ok());
    auto pick = world(-25.0, 0.0);
    REQUIRE(sketch_tools::trim_entity(sk, ell.str(), pick[0], pick[1]));
    sk.add_circle(240.0, 0.0, 16.5);
    auto hi = sk.add_line(18.0, 10.0, 226.876, 10.0);
    auto lo = sk.add_line(18.0, -10.0, 226.876, -10.0);
    REQUIRE(sketch_tools::trim_entity(sk, hi.str(), 18.0, 10.0));
    REQUIRE(sketch_tools::trim_entity(sk, lo.str(), 18.0, -10.0));
    REQUIRE(solver->solve(sk).ok());
    std::string err;
    auto outlines = sk.contour_outlines(0.05, &err);
    double c_area = 0.0;
    std::ostringstream dump;
    dump << err << " n=" << outlines.size();
    for (const auto& o : outlines) {
        const double a = std::abs(o.area);
        dump << " a=" << a;
        if (a > 1000.0 && a < 2000.0) c_area = a;
    }
    INFO(dump.str());
    CHECK(c_area == Approx(1495.80).margin(40.0));
}

TEST_CASE("interior trim copies Vertical not Horizontal",
          "[rung07][trim][remnant]") {
    Sketch vert("VStem");
    auto stem = vert.add_line(30, 210, 30, 60);
    vert.add_constraint(ConstraintType::Vertical, {{stem, PointRole::Self}});
    vert.add_arc(30, 150, 20, -kPi / 2.0, kPi / 2.0);
    REQUIRE(sketch_tools::trim_entity(vert, stem.str(), 30.0, 150.0));
    int n_v = 0;
    int n_h = 0;
    for (const auto& c : vert.constraints()) {
        if (c.type == ConstraintType::Vertical) ++n_v;
        if (c.type == ConstraintType::Horizontal) ++n_h;
    }
    CHECK(n_v >= 2);
    CHECK(n_h == 0);

    Sketch horz("HHandle");
    auto hi = horz.add_line(18.0, 10.0, 226.876, 10.0);
    horz.add_constraint(ConstraintType::Horizontal, {{hi, PointRole::Self}});
    horz.add_circle(120.0, 10.0, 8.0);
    REQUIRE(sketch_tools::trim_entity(horz, hi.str(), 120.0, 10.0));
    int n_h2 = 0;
    int n_v2 = 0;
    int n_lines = 0;
    for (const auto& c : horz.constraints()) {
        if (c.type == ConstraintType::Horizontal) ++n_h2;
        if (c.type == ConstraintType::Vertical) ++n_v2;
    }
    for (const auto& e : horz.entities()) {
        if (e.type == SketchEntityType::Line && !e.construction) ++n_lines;
    }
    CHECK(n_lines == 2);
    CHECK(n_h2 == 0);
    CHECK(n_v2 == 0);
}
