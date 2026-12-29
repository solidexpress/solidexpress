#include "sx/snap_tab.hpp"

#include <BRepAlgoAPI_Fuse.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include "features/ops.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

namespace sx {

EntityId add_snap_tab_feature(Document& doc, const SnapTabRequest& req) {
    Feature f;
    f.type = FeatureType::UserFeature;
    f.name = "Snap tab";
    f.params = {{"recipe", "snap_tab"},
                {"arm_length_mm", req.arm_length_mm},
                {"arm_width_mm", req.arm_width_mm},
                {"arm_thickness_mm", req.arm_thickness_mm},
                {"hook_depth_mm", req.hook_depth_mm},
                {"clearance_fit", req.clearance_fit},
                {"origin", req.origin},
                {"x_dir", req.x_dir},
                {"z_dir", req.z_dir}};
    if (!req.target.is_null()) f.params["target"] = req.target.str();
    return doc.graph().add(std::move(f));
}

bool insert_snap_tab(Document& doc, const SnapTabRequest& req, SnapTabResult* out, std::string* err) {
    SnapTabResult local;
    SnapTabResult& r = out ? *out : local;
    r = {};
    const EntityId fid = add_snap_tab_feature(doc, req);
    std::string regen;
    if (!doc.graph().regenerate(doc, &regen)) {
        r.code = "snap_tab.failed";
        r.message = regen.empty() ? "snap tab failed" : regen;
        r.feature = fid;
        if (err) *err = r.message;
        doc.graph().remove(fid);
        std::string ignore;
        doc.graph().regenerate(doc, &ignore);
        return false;
    }
    const Feature* built = doc.graph().feature(fid);
    if (!built) {
        r.code = "snap_tab.failed";
        r.message = "snap tab missing";
        if (err) *err = r.message;
        return false;
    }
    r.ok = true;
    r.feature = fid;
    r.body = built->output_body.is_null() ? req.target : built->output_body;
    if (r.body.is_null() && built->params.contains("target")) {
        try {
            r.body = EntityId::from_string(built->params["target"].get<std::string>());
        } catch (...) {
        }
    }
    const Body* b = doc.body(r.body);
    r.volume = b ? shape::volume(b->shape) : 0.0;
    r.clearance_mm = doc.active_fit_profile().fit_mm(req.clearance_fit);
    if (!r.body.is_null()) r.ids.push_back(r.body);
    r.ids.push_back(fid);
    return true;
}

nlohmann::json snap_tab_result_json(const SnapTabResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["feature"] = r.feature.is_null() ? "" : r.feature.str();
    j["feature_id"] = j["feature"];
    j["body"] = r.body.is_null() ? "" : r.body.str();
    j["volume"] = r.volume;
    j["clearance_mm"] = r.clearance_mm;
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

}  // namespace sx

namespace sx::feature_ops {

bool apply_snap_tab(ApplyCtx& ctx) {
    Document& doc = ctx.doc;
    Feature& f = ctx.feature;
    const auto& params = ctx.params;
    SnapTabRequest req;
    req.arm_length_mm = params.value("arm_length_mm", 16.0);
    req.arm_width_mm = params.value("arm_width_mm", 6.0);
    req.arm_thickness_mm = params.value("arm_thickness_mm", 1.5);
    req.hook_depth_mm = params.value("hook_depth_mm", 0.5);
    req.clearance_fit = params.value("clearance_fit", "slide");
    if (params.contains("origin") && params["origin"].is_array() && params["origin"].size() >= 3) {
        req.origin = {params["origin"][0].get<double>(), params["origin"][1].get<double>(),
                      params["origin"][2].get<double>()};
    }
    if (params.contains("x_dir") && params["x_dir"].is_array() && params["x_dir"].size() >= 3) {
        req.x_dir = {params["x_dir"][0].get<double>(), params["x_dir"][1].get<double>(),
                     params["x_dir"][2].get<double>()};
    }
    if (params.contains("z_dir") && params["z_dir"].is_array() && params["z_dir"].size() >= 3) {
        req.z_dir = {params["z_dir"][0].get<double>(), params["z_dir"][1].get<double>(),
                     params["z_dir"][2].get<double>()};
    }
    TopoDS_Shape solid = [&] {
        gp_Dir z(req.z_dir[0], req.z_dir[1], req.z_dir[2]);
        gp_Dir x(req.x_dir[0], req.x_dir[1], req.x_dir[2]);
        gp_Pnt o(req.origin[0], req.origin[1], req.origin[2]);
        shape::Placement p;
        p.origin = req.origin;
        p.z_dir = req.z_dir;
        p.x_dir = req.x_dir;
        TopoDS_Shape arm = shape::make_box(req.arm_length_mm, req.arm_width_mm, req.arm_thickness_mm, p);
        shape::Placement hp = p;
        hp.origin[0] += x.X() * (req.arm_length_mm - req.arm_thickness_mm) + z.X() * req.arm_thickness_mm;
        hp.origin[1] += x.Y() * (req.arm_length_mm - req.arm_thickness_mm) + z.Y() * req.arm_thickness_mm;
        hp.origin[2] += x.Z() * (req.arm_length_mm - req.arm_thickness_mm) + z.Z() * req.arm_thickness_mm;
        TopoDS_Shape hook =
            shape::make_box(req.arm_thickness_mm, req.arm_width_mm, req.hook_depth_mm, hp);
        BRepAlgoAPI_Fuse fuse(arm, hook);
        return (fuse.IsDone() && !fuse.Shape().IsNull()) ? fuse.Shape() : arm;
    }();
    if (solid.IsNull() || shape::volume(solid) <= 1e-12)
        return ctx.fail("snap tab solid failed");

    EntityId target = ctx.find_feature_body("target");
    if (!target.is_null() && doc.body(target)) {
        BRepAlgoAPI_Fuse fuse(doc.body(target)->shape, solid);
        if (!fuse.IsDone() || fuse.Shape().IsNull()) return ctx.fail("snap tab fuse failed");
        doc.replace_body_shape(target, fuse.Shape());
        return true;
    }
    if (f.output_body.is_null()) f.output_body = EntityId::generate();
    put_body(doc, f.output_body, solid, "Snap tab");
    return true;
}

}  // namespace sx::feature_ops
