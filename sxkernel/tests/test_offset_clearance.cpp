#include <catch.hpp>

#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/features.hpp"
#include "sx/measure.hpp"
#include "sx/offset_clearance.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Dir.hxx>

using namespace sx;

static EntityId face_with_normal(const Document& doc, const EntityId& body, double nx, double ny,
                                 double nz) {
    const Body* b = doc.body(body);
    REQUIRE(b);
    auto it = b->subshape_ids.find(EntityKind::Face);
    REQUIRE(it != b->subshape_ids.end());
    for (const auto& fid : it->second) {
        TopoDS_Shape sh = doc.resolve(fid);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
        BRepAdaptor_Surface surf(TopoDS::Face(sh));
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = surf.Plane().Axis().Direction();
        if (TopoDS::Face(sh).Orientation() == TopAbs_REVERSED) n.Reverse();
        if (n.X() * nx + n.Y() * ny + n.Z() * nz > 0.85) return fid;
    }
    return {};
}

TEST_CASE("offset faces by named fit inward", "[rung13][offset]") {
    Document doc;
    auto body = doc.add_body(shape::make_box(10, 10, 10), "box");
    auto face = face_with_normal(doc, body, 1, 0, 0);
    REQUIRE(!face.is_null());
    OffsetClearanceRequest req;
    req.faces = {face};
    req.fit = "free";
    auto r = offset_faces_clearance(doc, req);
    REQUIRE(r.ok);
    CHECK(r.fit == "free");
    CHECK(r.distance_mm == Approx(kFitFreeMm));
    CHECK(r.unit == std::string(PrinterFitProfile::kFitsUnit));
    auto box = measure::bounding_box(doc, body);
    REQUIRE(box);
    CHECK(box->max[0] == Approx(10.0 - kFitFreeMm).margin(1e-6));
}

TEST_CASE("offset faces refuses unknown fit and unknown face", "[rung13][offset]") {
    Document doc;
    auto body = doc.add_body(shape::make_box(10, 10, 10), "box");
    auto face = face_with_normal(doc, body, 1, 0, 0);
    OffsetClearanceRequest bad_fit;
    bad_fit.faces = {face};
    bad_fit.fit = "running";
    auto r = offset_faces_clearance(doc, bad_fit);
    CHECK_FALSE(r.ok);
    CHECK(r.code == "fit.unknown");

    OffsetClearanceRequest bad_face;
    bad_face.faces = {EntityId::generate()};
    bad_face.fit = "slide";
    auto r2 = offset_faces_clearance(doc, bad_face);
    CHECK_FALSE(r2.ok);
    CHECK(r2.code == "face.unknown");
    REQUIRE_FALSE(r2.ids.empty());
}

TEST_CASE("offset_face DirectEdit stores fit and regenerates", "[rung13][offset][featops]") {
    Document doc;
    FeatureGraph graph;
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", 10.0}, {"b", 10.0}, {"c", 10.0}};
    auto box_fid = graph.add(std::move(box));
    std::string err;
    REQUIRE(graph.regenerate(doc, &err));
    EntityId body_id = graph.feature(box_fid)->output_body;
    auto face = face_with_normal(doc, body_id, 0, 0, 1);
    REQUIRE(!face.is_null());
    Feature off;
    off.type = FeatureType::DirectEdit;
    off.name = "Offset faces free";
    off.params = {{"target", box_fid.str()},
                  {"kind", "offset_face"},
                  {"face", face.str()},
                  {"fit", "free"},
                  {"inward", true}};
    graph.add(std::move(off));
    REQUIRE(graph.regenerate(doc, &err));
    auto box2 = measure::bounding_box(doc, body_id);
    REQUIRE(box2);
    CHECK(box2->max[2] == Approx(10.0 - kFitFreeMm).margin(1e-6));
}

TEST_CASE("offset refuses a destroy", "[rung13][offset]") {
    Document doc;
    auto body = doc.add_body(shape::make_box(4, 4, 4), "box");
    auto face = face_with_normal(doc, body, 1, 0, 0);
    OffsetClearanceRequest req;
    req.faces = {face};
    req.distance_mm = 10.0;
    req.inward = true;
    auto r = offset_faces_clearance(doc, req);
    CHECK_FALSE(r.ok);
    CHECK(r.code == "offset.destroyed");
}

TEST_CASE("print bed edges of a plate", "[rung13][print][chamfer]") {
    Document doc;
    doc.add_body(shape::make_box(20, 10, 4), "plate");
    auto edges = print_bed_edges(doc);
    REQUIRE(edges.size() >= 4);
}
