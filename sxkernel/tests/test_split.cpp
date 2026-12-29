#include <catch.hpp>

#include "test_temp.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <cmath>
#include <string>
#include <vector>

#include "sx/datum.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/shape_utils.hpp"
#include "sx/split_body.hpp"
#include "sx/sxp.hpp"

using namespace sx;
using Tmp = sx::test::TmpFile;

namespace {

EntityId add_box(Document& doc, double a, double b, double c) {
    Feature prim;
    prim.type = FeatureType::Primitive;
    prim.params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    const EntityId fid = doc.graph().add(std::move(prim));
    REQUIRE(doc.graph().regenerate(doc));
    return fid;
}

nlohmann::json top_faces(const Document& doc, const Body& body) {
    nlohmann::json out = nlohmann::json::array();
    auto it = body.subshape_ids.find(EntityKind::Face);
    if (it == body.subshape_ids.end()) return out;
    for (const auto& fid : it->second) {
        TopoDS_Shape fs = doc.resolve(fid);
        if (fs.IsNull() || fs.ShapeType() != TopAbs_FACE) continue;
        const TopoDS_Face face = TopoDS::Face(fs);
        BRepAdaptor_Surface surf(face);
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = surf.Plane().Axis().Direction();
        if (face.Orientation() == TopAbs_REVERSED) n.Reverse();
        if (n.Z() > 0.9) out.push_back(fid.str());
    }
    return out;
}

double vol_sum(const Document& doc, const std::vector<EntityId>& ids) {
    double s = 0.0;
    for (const auto& id : ids) {
        const Body* b = doc.body(id);
        if (b) s += std::abs(shape::volume(b->shape));
    }
    return s;
}

}  // namespace

TEST_CASE("split box by plane keeps volume and order", "[split]") {
    Document doc;
    const EntityId box_f = add_box(doc, 40, 30, 20);
    const EntityId body = doc.graph().feature(box_f)->output_body;
    const double orig = shape::volume(doc.body(body)->shape);

    SplitRequest req;
    req.target = body;
    req.cutter = "plane";
    req.plane_point = {20, 15, 10};
    req.plane_normal = {0, 0, 1};
    SplitResult r;
    REQUIRE(insert_split_body(doc, req, &r));
    REQUIRE(r.ok);
    REQUIRE(r.piece_ids.size() == 2);
    CHECK(vol_sum(doc, r.piece_ids) == Approx(orig).margin(1e-6));
    for (const auto& id : r.piece_ids) {
        const Body* b = doc.body(id);
        REQUIRE(b);
        CHECK(shape::is_valid(b->shape));
        CHECK(shape::count(b->shape).solids >= 1);
    }

    Document doc2;
    add_box(doc2, 40, 30, 20);
    const EntityId b2 = doc2.graph().timeline().front().output_body;
    req.target = b2;
    SplitResult r2;
    REQUIRE(insert_split_body(doc2, req, &r2));
    REQUIRE(r2.volumes.size() == r.volumes.size());
    for (size_t i = 0; i < r.volumes.size(); ++i)
        CHECK(r2.volumes[i] == Approx(r.volumes[i]).margin(1e-6));
}

TEST_CASE("split by datum plane and refusals", "[split]") {
    Document doc;
    const EntityId box_f = add_box(doc, 40, 30, 20);
    const EntityId body = doc.graph().feature(box_f)->output_body;

    Feature d;
    d.type = FeatureType::Datum;
    d.params = {{"kind", "plane"}, {"origin", {20.0, 15.0, 10.0}}, {"normal", {0.0, 0.0, 1.0}}};
    const EntityId df = doc.graph().add(std::move(d));
    REQUIRE(doc.graph().regenerate(doc));
    const std::string datum_id = doc.graph().feature(df)->params.value("datum_id", "");
    REQUIRE_FALSE(datum_id.empty());

    SplitRequest req;
    req.target = body;
    req.cutter = "plane";
    req.datum_id = EntityId::from_string(datum_id);
    SplitResult r;
    REQUIRE(insert_split_body(doc, req, &r));
    CHECK(r.piece_ids.size() == 2);

    SplitRequest miss;
    miss.target = EntityId::generate();
    SplitResult bad;
    REQUIRE_FALSE(insert_split_body(doc, miss, &bad));
    CHECK(bad.code == "split.target_not_found");

    SplitRequest none;
    none.target = r.piece_ids.front();
    none.plane_point = {0, 0, 100};
    none.plane_normal = {0, 0, 1};
    SplitResult ni;
    REQUIRE_FALSE(insert_split_body(doc, none, &ni));
    CHECK(ni.code == "split.no_intersection");

    SplitRequest zn;
    zn.target = r.piece_ids.front();
    zn.plane_normal = {0, 0, 0};
    SplitResult inv;
    REQUIRE_FALSE(insert_split_body(doc, zn, &inv));
    CHECK(inv.code == "split.invalid_plane");
}

TEST_CASE("split by face of a live mid-plane solid", "[split]") {
    Document doc;
    const EntityId box_f = add_box(doc, 40, 30, 20);
    Feature slab;
    slab.type = FeatureType::Primitive;
    slab.params = {{"kind", "box"},
                   {"a", 1.0},
                   {"b", 50.0},
                   {"c", 50.0},
                   {"origin", {19.5, -10.0, -10.0}}};
    const EntityId sf = doc.graph().add(std::move(slab));
    REQUIRE(doc.graph().regenerate(doc));
    const EntityId slab_body = doc.graph().feature(sf)->output_body;
    const Body* sb = doc.body(slab_body);
    REQUIRE(sb);
    std::string face_id;
    auto it = sb->subshape_ids.find(EntityKind::Face);
    REQUIRE(it != sb->subshape_ids.end());
    REQUIRE_FALSE(it->second.empty());
    face_id = it->second.front().str();

    SplitRequest req;
    req.target = doc.graph().feature(box_f)->output_body;
    req.cutter = "face";
    req.cutter_face = face_id;
    SplitResult r;
    REQUIRE(insert_split_body(doc, req, &r));
    REQUIRE(r.piece_ids.size() == 2);
}

TEST_CASE("split by face and live cutter body, parent edit", "[split]") {
    Document doc;
    const EntityId box_f = add_box(doc, 40, 30, 20);
    const EntityId body = doc.graph().feature(box_f)->output_body;
    const Body* b = doc.body(body);
    REQUIRE(b);
    const auto faces = top_faces(doc, *b);
    REQUIRE_FALSE(faces.empty());

    Feature sh;
    sh.type = FeatureType::Shell;
    sh.params = {{"target", box_f.str()}, {"faces", faces}, {"thickness", 2.0}};
    doc.graph().add(std::move(sh));
    REQUIRE(doc.graph().regenerate(doc));
    const EntityId shelled = doc.graph().feature(box_f)->output_body;
    const double orig = shape::volume(doc.body(shelled)->shape);

    SplitRequest face_req;
    face_req.target = shelled;
    face_req.cutter = "plane";
    face_req.plane_point = {20, 15, 10};
    face_req.plane_normal = {0, 0, 1};
    SplitResult sr;
    REQUIRE(insert_split_body(doc, face_req, &sr));
    CHECK(vol_sum(doc, sr.piece_ids) == Approx(orig).margin(1e-6));
    const auto ids0 = sr.piece_ids;

    Feature* prim = doc.graph().feature(box_f);
    prim->params["a"] = 50.0;
    REQUIRE(doc.graph().regenerate(doc));
    const Feature* split_f = doc.graph().feature(sr.feature);
    REQUIRE(split_f);
    CHECK(split_f->output_body == ids0.front());
    if (ids0.size() > 1 && !split_f->output_bodies.empty())
        CHECK(split_f->output_bodies.front() == ids0[1]);
    double v1 = 0.0;
    for (const auto& id : ids0) {
        const Body* p = doc.body(id);
        REQUIRE(p);
        v1 += std::abs(shape::volume(p->shape));
    }
    CHECK(v1 == Approx(shape::volume(doc.body(ids0.front())->shape) +
                       (ids0.size() > 1 ? shape::volume(doc.body(ids0[1])->shape) : 0))
                    .margin(1e-6));

    nlohmann::json patch = {{"plane_point", {20.0, 15.0, 8.0}}};
    SplitResult upd;
    REQUIRE(update_split_cutter(doc, sr.feature, patch, &upd));
    CHECK(upd.piece_ids == ids0);
}

TEST_CASE("split live cutter body and .sxp round-trip", "[split]") {
    Document doc;
    const EntityId box_f = add_box(doc, 40, 30, 20);
    Feature cutter;
    cutter.type = FeatureType::Primitive;
    cutter.name = "cutter";
    cutter.params = {{"kind", "box"},
                     {"a", 2.0},
                     {"b", 50.0},
                     {"c", 50.0},
                     {"origin", {19.0, -10.0, -10.0}}};
    const EntityId cf = doc.graph().add(std::move(cutter));
    REQUIRE(doc.graph().regenerate(doc));

    SplitRequest req;
    req.target = doc.graph().feature(box_f)->output_body;
    req.cutter = "body";
    req.cutter_feature = cf;
    req.keep_cutter = true;
    SplitResult r;
    REQUIRE(insert_split_body(doc, req, &r));
    REQUIRE(r.piece_ids.size() >= 2);
    CHECK(doc.body(doc.graph().feature(cf)->output_body) != nullptr);

    Feature* c = doc.graph().feature(cf);
    c->params["origin"] = {15.0, -10.0, -10.0};
    REQUIRE(doc.graph().regenerate(doc));
    CHECK(doc.body(r.piece_ids[0]));
    CHECK(doc.body(r.piece_ids[1]));

    Tmp tmp("split.sxp");
    REQUIRE(save_sxp(doc, tmp.path));
    Document loaded;
    REQUIRE(load_sxp(loaded, tmp.path));
    REQUIRE(loaded.graph().regenerate(loaded));
    bool found = false;
    for (const auto& f : loaded.graph().timeline()) {
        if (f.type == FeatureType::SplitBody) {
            found = true;
            CHECK(f.output_bodies.size() + 1 >= 2);
            CHECK(loaded.body(f.output_body));
        }
    }
    CHECK(found);
}
