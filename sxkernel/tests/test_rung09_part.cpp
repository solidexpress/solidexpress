// Rung 9 — Tutor2 part through the feature pipeline (box 90, R5×4, shell +Z 4,
// outer-band cut 2×20). Volumes pin tools/check_rung09.py.

#include <catch.hpp>

#include <cmath>
#include <string>
#include <vector>

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBndLib.hxx>
#include <BRepGProp.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"
#include "sx/sketch3d.hpp"
#include "sx/sketch_tools.hpp"

using namespace sx;
using namespace sx::sketch_tools;

namespace {

const double kPi = 3.14159265358979323846;
const double kSide = 120.0;
const double kH = 90.0;
const double kR = 5.0;
const double kWall = 4.0;
const double kOffset = 2.0;
const double kCut = 20.0;
const double kHalf = kSide / 2.0;

// Analytic base / fillet. Shell and lip come from this replica (OCCT 8.0.1).
const double kVolBase = 1296000.0;
const double kVolFillet = 1294068.582818;
const double kVolShell = 215358.0;
const double kVolFinal = 196753.0;

bool vol_ok(double got, double want, double frac) {
    return std::abs(got - want) <= std::abs(want) * frac;
}

gp_Pnt edge_mid(const TopoDS_Edge& edge) {
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    return props.CentreOfMass();
}

double edge_len(const TopoDS_Edge& edge) {
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    return props.Mass();
}

std::shared_ptr<Sketch> centred_rect() {
    auto sk = std::make_shared<Sketch>("t2_base");
    sk->add_line(-kHalf, -kHalf, kHalf, -kHalf);
    sk->add_line(kHalf, -kHalf, kHalf, kHalf);
    sk->add_line(kHalf, kHalf, -kHalf, kHalf);
    sk->add_line(-kHalf, kHalf, -kHalf, -kHalf);
    return sk;
}

void add_rounded_rect(Sketch& sk, double half, double r) {
    const double s = half - r;
    sk.add_line(-s, -half, s, -half);
    sk.add_arc(s, -s, r, -kPi / 2.0, 0.0);
    sk.add_line(half, -s, half, s);
    sk.add_arc(s, s, r, 0.0, kPi / 2.0);
    sk.add_line(s, half, -s, half);
    sk.add_arc(-s, s, r, kPi / 2.0, kPi);
    sk.add_line(-half, s, -half, -s);
    sk.add_arc(-s, -s, r, kPi, 1.5 * kPi);
}

std::shared_ptr<Sketch> lip_band() {
    SketchPlane pl;
    pl.origin = {0, 0, kH};
    pl.x_dir = {1, 0, 0};
    pl.y_dir = {0, 1, 0};
    auto sk = std::make_shared<Sketch>("t2_lip", pl);
    add_rounded_rect(*sk, kHalf, kR);
    add_rounded_rect(*sk, kHalf - kOffset, kR - kOffset);
    return sk;
}

nlohmann::json vertical_corners(const Document& doc, const Body& body) {
    nlohmann::json out = nlohmann::json::array();
    int n = 0;
    for (const auto& eid : body.subshape_ids.at(EntityKind::Edge)) {
        TopoDS_Shape sh = doc.resolve(eid);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_EDGE) continue;
        const TopoDS_Edge edge = TopoDS::Edge(sh);
        BRepAdaptor_Curve curve(edge);
        if (curve.GetType() != GeomAbs_Line) continue;
        gp_Vec v = curve.Line().Direction();
        if (std::abs(v.Z()) < 0.99) continue;
        if (std::abs(edge_len(edge) - kH) > 0.5) continue;
        const gp_Pnt mid = edge_mid(edge);
        if (std::abs(std::abs(mid.X()) - kHalf) < 0.5 && std::abs(std::abs(mid.Y()) - kHalf) < 0.5) {
            out.push_back(eid.str());
            ++n;
        }
    }
    REQUIRE(n == 4);
    return out;
}

std::string front_face_id(const Document& doc, const Body& body) {
    std::string best;
    double best_area = -1.0;
    for (const auto& fid : body.subshape_ids.at(EntityKind::Face)) {
        TopoDS_Shape fs = doc.resolve(fid);
        if (fs.IsNull() || fs.ShapeType() != TopAbs_FACE) continue;
        const TopoDS_Face face = TopoDS::Face(fs);
        BRepAdaptor_Surface surf(face);
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = surf.Plane().Axis().Direction();
        if (face.Orientation() == TopAbs_REVERSED) n.Reverse();
        if (n.Z() < 0.99) continue;
        GProp_GProps props;
        BRepGProp::SurfaceProperties(face, props);
        if (std::abs(props.CentreOfMass().Z() - kH) > 0.5) continue;
        const double a = props.Mass();
        if (a > best_area) {
            best_area = a;
            best = fid.str();
        }
    }
    return best;
}

void bbox_ok(const TopoDS_Shape& s) {
    Bnd_Box box;
    BRepBndLib::Add(s, box);
    double xmin, ymin, zmin, xmax, ymax, zmax;
    box.Get(xmin, ymin, zmin, xmax, ymax, zmax);
    CHECK(xmax - xmin == Approx(kSide).margin(0.2));
    CHECK(ymax - ymin == Approx(kSide).margin(0.2));
    CHECK(zmax - zmin == Approx(kH).margin(0.2));
    CHECK(xmin == Approx(-kHalf).margin(0.2));
    CHECK(ymin == Approx(-kHalf).margin(0.2));
    CHECK(zmin == Approx(0.0).margin(0.2));
}

}  // namespace

TEST_CASE("rung09 Tutor2 volumes through the feature pipeline", "[rung09][features]") {
    Document doc;
    FeatureGraph graph;

    Feature base_sk;
    base_sk.type = FeatureType::Sketch;
    base_sk.sketch = centred_rect();
    const auto base_sk_id = graph.add(std::move(base_sk));

    Feature base;
    base.type = FeatureType::Extrude;
    base.params = {{"sketch", base_sk_id.str()},
                   {"distance", kH},
                   {"op", "new"},
                   {"end", "blind"}};
    const auto base_id = graph.add(std::move(base));

    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    INFO(err);
    const Body* b0 = doc.body(graph.feature(base_id)->output_body);
    REQUIRE(b0 != nullptr);
    const double v0 = shape::volume(b0->shape);
    INFO("t2_base volume " << v0);
    REQUIRE(vol_ok(v0, kVolBase, 0.002));
    bbox_ok(b0->shape);

    Feature fil;
    fil.type = FeatureType::Fillet;
    fil.params = {{"target", base_id.str()},
                  {"radius", kR},
                  {"edges", vertical_corners(doc, *b0)}};
    graph.add(std::move(fil));
    REQUIRE(graph.regenerate(doc, &err));
    INFO(err);
    const Body* b1 = doc.body(graph.feature(base_id)->output_body);
    REQUIRE(b1 != nullptr);
    REQUIRE(shape::is_valid(b1->shape));
    const double v1 = shape::volume(b1->shape);
    INFO("t2_fillet volume " << v1);
    REQUIRE(vol_ok(v1, kVolFillet, 0.005));
    bbox_ok(b1->shape);

    const std::string front = front_face_id(doc, *b1);
    REQUIRE_FALSE(front.empty());
    Feature sh;
    sh.type = FeatureType::Shell;
    sh.params = {{"target", base_id.str()},
                 {"faces", nlohmann::json::array({front})},
                 {"thickness", kWall}};
    graph.add(std::move(sh));
    REQUIRE(graph.regenerate(doc, &err));
    INFO(err);
    const Body* b2 = doc.body(graph.feature(base_id)->output_body);
    REQUIRE(b2 != nullptr);
    REQUIRE(shape::is_valid(b2->shape));
    int solids = 0;
    for (TopExp_Explorer ex(b2->shape, TopAbs_SOLID); ex.More(); ex.Next()) ++solids;
    REQUIRE(solids == 1);
    const double v2 = shape::volume(b2->shape);
    INFO("t2_shell volume " << v2);
    REQUIRE(vol_ok(v2, kVolShell, 0.005));
    bbox_ok(b2->shape);

    Feature lip_sk;
    lip_sk.type = FeatureType::Sketch;
    lip_sk.sketch = lip_band();
    const auto lip_sk_id = graph.add(std::move(lip_sk));

    Feature cut;
    cut.type = FeatureType::Extrude;
    cut.params = {{"sketch", lip_sk_id.str()},
                  {"distance", -kCut},
                  {"op", "cut"},
                  {"end", "blind"},
                  {"target", base_id.str()}};
    graph.add(std::move(cut));
    REQUIRE(graph.regenerate(doc, &err));
    INFO(err);
    const Body* b3 = doc.body(graph.feature(base_id)->output_body);
    REQUIRE(b3 != nullptr);
    REQUIRE(shape::is_valid(b3->shape));
    const double v3 = shape::volume(b3->shape);
    INFO("t2_rim_cut volume " << v3);
    REQUIRE(vol_ok(v3, kVolFinal, 0.005));
    bbox_ok(b3->shape);
}

TEST_CASE("offset of a filleted-rectangle outer loop is a 2 mm frame",
          "[rung09][sketchtools]") {
    Sketch sk("rim");
    add_rounded_rect(sk, kHalf, kR);
    std::vector<std::string> ids;
    for (const auto& e : sk.entities()) {
        if (e.type == SketchEntityType::Line || e.type == SketchEntityType::Arc)
            ids.push_back(e.id.str());
    }
    REQUIRE(ids.size() == 8);
    // CCW loop: positive offset is left = inward (the lesson Reverse).
    auto off = offset_entities(sk, ids, kOffset);
    REQUIRE(off.size() == 8);
    bool found_inward = false;
    for (const auto& sid : off) {
        EntityId nid = EntityId::from_string(sid);
        const SketchEntity* ne = sk.entity(nid);
        if (!ne || ne->type != SketchEntityType::Line) continue;
        auto n0 = sk.point_pos({nid, PointRole::Start});
        auto n1 = sk.point_pos({nid, PointRole::End});
        if (!n0 || !n1) continue;
        if (std::abs((*n0)[1] - (*n1)[1]) < 0.2) {
            const double y = 0.5 * ((*n0)[1] + (*n1)[1]);
            if (std::abs(std::abs(y) - (kHalf - kOffset)) < 0.05) found_inward = true;
        }
        if (std::abs((*n0)[0] - (*n1)[0]) < 0.2) {
            const double x = 0.5 * ((*n0)[0] + (*n1)[0]);
            if (std::abs(std::abs(x) - (kHalf - kOffset)) < 0.05) found_inward = true;
        }
    }
    CHECK(found_inward);
}
