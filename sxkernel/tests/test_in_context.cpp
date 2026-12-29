#include <catch.hpp>

#include "test_temp.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <cmath>
#include <string>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/in_context.hpp"
#include "sx/measure.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/split_body.hpp"
#include "sx/sxp.hpp"
#include "sx/xref.hpp"

using namespace sx;
using Tmp = sx::test::TmpFile;

namespace {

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

}  // namespace

TEST_CASE("in-context lip tracks wall and fit", "[in_context]") {
    Document doc;
    Feature prim;
    prim.type = FeatureType::Primitive;
    prim.params = {{"kind", "box"}, {"a", 40.0}, {"b", 30.0}, {"c", 20.0}};
    const EntityId box_f = doc.graph().add(std::move(prim));
    REQUIRE(doc.graph().regenerate(doc));
    const EntityId box = doc.graph().feature(box_f)->output_body;

    Feature sh;
    sh.type = FeatureType::Shell;
    sh.params = {{"target", box_f.str()},
                 {"faces", top_faces(doc, *doc.body(box))},
                 {"thickness", 2.0}};
    doc.graph().add(std::move(sh));
    REQUIRE(doc.graph().regenerate(doc));
    const EntityId shelled = doc.graph().feature(box_f)->output_body;

    SplitRequest sr;
    sr.target = shelled;
    sr.plane_point = {20, 15, 10};
    sr.plane_normal = {0, 0, 1};
    SplitResult split;
    REQUIRE(insert_split_body(doc, sr, &split));
    REQUIRE(split.piece_ids.size() >= 1);
    const EntityId base = split.output_body;

    InContextLipRequest lip;
    lip.source_body = base;
    lip.fit = "slide";
    lip.mode = "live";
    InContextLipResult lr;
    REQUIRE(insert_in_context_lip(doc, lip, &lr));
    REQUIRE(lr.ok);
    CHECK(lr.clearance_mm == Approx(kFitSlideMm).margin(1e-9));
    CHECK(lr.measured_mm == Approx(kFitSlideMm).margin(0.01));
    auto iv = measure::interference_volume(doc, lr.body, base);
    REQUIRE(iv);
    CHECK(*iv == Approx(0.0).margin(1e-4));

    Feature* p = doc.graph().feature(box_f);
    p->params["a"] = 50.0;
    REQUIRE(doc.graph().regenerate(doc));
    auto st = in_context_status(doc, lr.feature);
    CHECK(st.measured_mm == Approx(kFitSlideMm).margin(0.01));

    p->params["a"] = 50.0;
    for (const auto& f : doc.graph().timeline()) {
        if (f.type != FeatureType::Shell) continue;
        nlohmann::json sp = f.params;
        sp["thickness"] = 3.0;
        doc.graph().set_params(f.id, sp);
    }
    REQUIRE(doc.graph().regenerate(doc));
    st = in_context_status(doc, lr.feature);
    CHECK(st.measured_mm == Approx(kFitSlideMm).margin(0.01));

    Feature* lipf = doc.graph().feature(lr.feature);
    REQUIRE(lipf);
    lipf->params["fit"] = "snug";
    REQUIRE(doc.graph().regenerate(doc));
    st = in_context_status(doc, lr.feature);
    CHECK(st.measured_mm == Approx(kFitSnugMm).margin(0.01));
    CHECK((st.fit == "snug" || lipf->params.value("fit", "") == "snug"));

    InContextLink back;
    back.source_body = lr.body;
    back.consumer_feature = box_f;
    std::string err;
    const EntityId cyc = add_in_context_link(doc, back, &err);
    CHECK(cyc.is_null());
    CHECK(err.find("cycle") != std::string::npos);

    Tmp tmp("in_context.sxp");
    REQUIRE(save_sxp(doc, tmp.path));
    Document loaded;
    REQUIRE(load_sxp(loaded, tmp.path));
    REQUIRE(loaded.graph().regenerate(loaded));
    CHECK_FALSE(loaded.in_context_links().empty());
    bool lip_found = false;
    for (const auto& f : loaded.graph().timeline()) {
        if (f.type == FeatureType::InContext && f.params.value("kind", "") == "lip") {
            lip_found = true;
            auto st2 = in_context_status(loaded, f.id);
            CHECK(st2.measured_mm == Approx(kFitSnugMm).margin(0.01));
        }
    }
    CHECK(lip_found);
}

TEST_CASE("in-context snapshot pad still waits for update", "[in_context][xref]") {
    Document doc;
    Feature prim;
    prim.type = FeatureType::Primitive;
    prim.params = {{"kind", "box"}, {"a", 40.0}, {"b", 30.0}, {"c", 20.0}};
    const EntityId pf = doc.graph().add(std::move(prim));
    REQUIRE(doc.graph().regenerate(doc));
    const EntityId src = doc.graph().feature(pf)->output_body;
    const EntityId ctx = capture_context(doc, src, "Neighbor");
    Feature pad;
    pad.type = FeatureType::InContext;
    pad.params = {{"context", ctx.str()}, {"a", 20.0}, {"b", 20.0}};
    const EntityId cf = doc.graph().add(std::move(pad));
    REQUIRE(doc.graph().regenerate(doc));
    const double v0 = shape::volume(doc.body(doc.graph().feature(cf)->output_body)->shape);
    Feature* p = doc.graph().feature(pf);
    p->params["c"] = 40.0;
    REQUIRE(doc.graph().regenerate(doc));
    CHECK(is_context_stale(doc, ctx));
    CHECK(shape::volume(doc.body(doc.graph().feature(cf)->output_body)->shape) ==
          Approx(v0).margin(1e-6));
}
