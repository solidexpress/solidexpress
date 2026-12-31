#include "sx/fastener_pockets.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <cmath>

#include "features/ops.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/print_profile.hpp"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

namespace sx {
namespace {

TopoDS_Shape fuse2(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    return (op.IsDone() && !op.Shape().IsNull()) ? op.Shape() : a;
}

TopoDS_Shape hex_prism(double af_mm, double height, const shape::Placement& p) {
    const double r = af_mm / std::sqrt(3.0);
    gp_Pnt o(p.origin[0], p.origin[1], p.origin[2]);
    gp_Dir z(p.z_dir[0], p.z_dir[1], p.z_dir[2]);
    gp_Dir x(p.x_dir[0], p.x_dir[1], p.x_dir[2]);
    gp_Dir y = z.Crossed(x);
    BRepBuilderAPI_MakePolygon poly;
    for (int i = 0; i < 6; ++i) {
        const double a = (M_PI / 6.0) + static_cast<double>(i) * (M_PI / 3.0);
        gp_Pnt q = o.Translated(gp_Vec(x) * (r * std::cos(a)) + gp_Vec(y) * (r * std::sin(a)));
        poly.Add(q);
    }
    poly.Close();
    BRepBuilderAPI_MakeFace face(poly.Wire());
    return BRepPrimAPI_MakePrism(face.Face(), gp_Vec(z) * height).Shape();
}

}  // namespace

InsertSpec insert_spec_for(const std::string& size) {
    InsertSpec s;
    s.size = size;
    if (size == "M4") {
        s.od_mm = 6.3;
        s.length_mm = 8.1;
        s.bolt_mm = 4.0;
    } else if (size == "M5") {
        s.od_mm = 8.0;
        s.length_mm = 9.5;
        s.bolt_mm = 5.0;
    } else {
        s.size = "M3";
        s.od_mm = 4.6;
        s.length_mm = 5.8;
        s.bolt_mm = 3.0;
    }
    return s;
}

NutSpec nut_spec_for(const std::string& size) {
    NutSpec s;
    s.size = size;
    if (size == "M4") {
        s.af_mm = 7.0;
        s.thickness_mm = 3.2;
        s.bolt_mm = 4.3;
    } else if (size == "M5") {
        s.af_mm = 8.0;
        s.thickness_mm = 4.0;
        s.bolt_mm = 5.3;
    } else {
        s.size = "M3";
        s.af_mm = 5.5;
        s.thickness_mm = 2.4;
        s.bolt_mm = 3.2;
    }
    return s;
}

TopoDS_Shape heat_set_cutter(const HeatSetRequest& req, const PrinterFitProfile& profile) {
    const InsertSpec spec = insert_spec_for(req.size);
    const double press = profile.fit_mm(req.clearance_fit);
    const double hole = profile.hole_compensation_mm;
    const double r_bot = 0.5 * spec.od_mm - press;
    const double r_top = r_bot + spec.length_mm * std::tan(spec.taper_deg * M_PI / 180.0);
    shape::Placement p;
    p.origin = req.origin;
    p.z_dir = req.z_dir;
    p.x_dir = req.x_dir;
    TopoDS_Shape cone = shape::make_cone(r_bot, r_top, spec.length_mm, p);
    const double bolt_r = 0.5 * spec.bolt_mm + hole + profile.fit_mm(FitClass::Slide);
    shape::Placement bp = p;
    bp.origin[0] -= req.z_dir[0] * 2.0;
    bp.origin[1] -= req.z_dir[1] * 2.0;
    bp.origin[2] -= req.z_dir[2] * 2.0;
    TopoDS_Shape bore = shape::make_cylinder(bolt_r, spec.length_mm + 8.0, bp);
    return fuse2(cone, bore);
}

TopoDS_Shape captive_nut_cutter(const CaptiveNutRequest& req, const PrinterFitProfile& profile) {
    const NutSpec spec = nut_spec_for(req.size);
    const double slide = profile.fit_mm(req.clearance_fit);
    const double hole = profile.hole_compensation_mm;
    shape::Placement p;
    p.origin = req.origin;
    p.z_dir = req.z_dir;
    p.x_dir = req.x_dir;
    TopoDS_Shape hex = hex_prism(spec.af_mm + 2.0 * slide, spec.thickness_mm + 2.0 * slide, p);
    const double bolt_r = 0.5 * spec.bolt_mm + hole + slide;
    shape::Placement bp = p;
    bp.origin[0] -= req.z_dir[0] * 4.0;
    bp.origin[1] -= req.z_dir[1] * 4.0;
    bp.origin[2] -= req.z_dir[2] * 4.0;
    TopoDS_Shape bore = shape::make_cylinder(bolt_r, spec.thickness_mm + 12.0, bp);
    gp_Dir z(req.z_dir[0], req.z_dir[1], req.z_dir[2]);
    gp_Dir sdir(req.slot_dir[0], req.slot_dir[1], req.slot_dir[2]);
    shape::Placement sp = p;
    const double slot_l = spec.af_mm + 8.0;
    sp.origin[0] += sdir.X() * 0.5;
    sp.origin[1] += sdir.Y() * 0.5;
    sp.origin[2] += sdir.Z() * 0.5;
    sp.z_dir = {sdir.X(), sdir.Y(), sdir.Z()};
    sp.x_dir = req.x_dir;
    TopoDS_Shape slot =
        shape::make_box(slot_l, spec.af_mm + 2.0 * slide, spec.thickness_mm + 2.0 * slide, sp);
    return fuse2(fuse2(hex, bore), slot);
}

bool cut_heat_set_insert(TopoDS_Shape& target, const HeatSetRequest& req,
                         const PrinterFitProfile& profile, std::string* err) {
    TopoDS_Shape cutter = heat_set_cutter(req, profile);
    BRepAlgoAPI_Cut op(target, cutter);
    if (!op.IsDone() || op.Shape().IsNull()) {
        if (err) *err = "heat-set cut failed";
        return false;
    }
    target = op.Shape();
    return true;
}

bool cut_captive_nut(TopoDS_Shape& target, const CaptiveNutRequest& req,
                     const PrinterFitProfile& profile, std::string* err) {
    TopoDS_Shape cutter = captive_nut_cutter(req, profile);
    BRepAlgoAPI_Cut op(target, cutter);
    if (!op.IsDone() || op.Shape().IsNull()) {
        if (err) *err = "captive-nut cut failed";
        return false;
    }
    target = op.Shape();
    return true;
}

namespace {

nlohmann::json vec_json(const std::array<double, 3>& a) { return nlohmann::json::array({a[0], a[1], a[2]}); }

EntityId add_pocket_feature(Document& doc, const char* recipe, const nlohmann::json& extra) {
    Feature f;
    f.type = FeatureType::UserFeature;
    f.name = recipe;
    f.params = extra;
    f.params["recipe"] = recipe;
    f.params["applied"] = true;
    return doc.graph().add(std::move(f));
}

}  // namespace

EntityId add_heat_set_feature(Document& doc, const HeatSetRequest& req) {
    nlohmann::json p = {{"size", req.size},
                        {"clearance_fit", req.clearance_fit},
                        {"origin", vec_json(req.origin)},
                        {"z_dir", vec_json(req.z_dir)},
                        {"x_dir", vec_json(req.x_dir)}};
    if (!req.target.is_null()) p["target"] = req.target.str();
    return add_pocket_feature(doc, "heat_set_insert", p);
}

EntityId add_captive_nut_feature(Document& doc, const CaptiveNutRequest& req) {
    nlohmann::json p = {{"size", req.size},
                        {"clearance_fit", req.clearance_fit},
                        {"origin", vec_json(req.origin)},
                        {"z_dir", vec_json(req.z_dir)},
                        {"x_dir", vec_json(req.x_dir)},
                        {"slot_dir", vec_json(req.slot_dir)}};
    if (!req.target.is_null()) p["target"] = req.target.str();
    return add_pocket_feature(doc, "captive_nut", p);
}

bool insert_heat_set(Document& doc, const HeatSetRequest& req, PocketResult* out, std::string* err) {
    PocketResult local;
    PocketResult& r = out ? *out : local;
    r = {};
    Body* b = doc.body_mut(req.target);
    if (!b) {
        r.code = "heat_set.failed";
        r.message = "missing target";
        if (err) *err = r.message;
        return false;
    }
    TopoDS_Shape solid = b->shape;
    if (!cut_heat_set_insert(solid, req, doc.active_fit_profile(), err)) {
        r.code = "heat_set.failed";
        r.message = err ? *err : "cut failed";
        return false;
    }
    doc.replace_body_shape(req.target, solid);
    r.feature = add_heat_set_feature(doc, req);
    r.body = req.target;
    r.ok = true;
    r.clearance_mm = doc.active_fit_profile().fit_mm(req.clearance_fit);
    r.ids.push_back(r.feature);
    r.ids.push_back(r.body);
    return true;
}

bool insert_captive_nut(Document& doc, const CaptiveNutRequest& req, PocketResult* out,
                        std::string* err) {
    PocketResult local;
    PocketResult& r = out ? *out : local;
    r = {};
    Body* b = doc.body_mut(req.target);
    if (!b) {
        r.code = "captive_nut.failed";
        r.message = "missing target";
        if (err) *err = r.message;
        return false;
    }
    TopoDS_Shape solid = b->shape;
    if (!cut_captive_nut(solid, req, doc.active_fit_profile(), err)) {
        r.code = "captive_nut.failed";
        r.message = err ? *err : "cut failed";
        return false;
    }
    doc.replace_body_shape(req.target, solid);
    r.feature = add_captive_nut_feature(doc, req);
    r.body = req.target;
    r.ok = true;
    r.clearance_mm = doc.active_fit_profile().fit_mm(req.clearance_fit);
    r.ids.push_back(r.feature);
    r.ids.push_back(r.body);
    return true;
}

nlohmann::json pocket_result_json(const PocketResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["feature"] = r.feature.is_null() ? "" : r.feature.str();
    j["body"] = r.body.is_null() ? "" : r.body.str();
    j["clearance_mm"] = r.clearance_mm;
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

}  // namespace sx

namespace sx::feature_ops {
namespace {

std::array<double, 3> arr3(const nlohmann::json& params, const char* key, std::array<double, 3> def) {
    if (params.contains(key) && params[key].is_array() && params[key].size() >= 3) {
        return {params[key][0].get<double>(), params[key][1].get<double>(),
                params[key][2].get<double>()};
    }
    return def;
}

}  // namespace

bool apply_heat_set_insert(ApplyCtx& ctx) {
    if (ctx.params.value("applied", false)) return true;
    HeatSetRequest req;
    req.size = ctx.params.value("size", "M3");
    req.clearance_fit = ctx.params.value("clearance_fit", "press");
    req.origin = arr3(ctx.params, "origin", req.origin);
    req.z_dir = arr3(ctx.params, "z_dir", req.z_dir);
    req.x_dir = arr3(ctx.params, "x_dir", req.x_dir);
    req.target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(req.target);
    if (!tb) return ctx.fail("heat-set needs a target body");
    TopoDS_Shape solid = tb->shape;
    std::string err;
    if (!cut_heat_set_insert(solid, req, ctx.doc.active_fit_profile(), &err))
        return ctx.fail(err.empty() ? "heat-set cut failed" : err);
    ctx.doc.replace_body_shape(req.target, solid);
    return true;
}

bool apply_captive_nut(ApplyCtx& ctx) {
    if (ctx.params.value("applied", false)) return true;
    CaptiveNutRequest req;
    req.size = ctx.params.value("size", "M3");
    req.clearance_fit = ctx.params.value("clearance_fit", "slide");
    req.origin = arr3(ctx.params, "origin", req.origin);
    req.z_dir = arr3(ctx.params, "z_dir", req.z_dir);
    req.x_dir = arr3(ctx.params, "x_dir", req.x_dir);
    req.slot_dir = arr3(ctx.params, "slot_dir", req.slot_dir);
    req.target = ctx.find_feature_body("target");
    const Body* tb = ctx.doc.body(req.target);
    if (!tb) return ctx.fail("captive nut needs a target body");
    TopoDS_Shape solid = tb->shape;
    std::string err;
    if (!cut_captive_nut(solid, req, ctx.doc.active_fit_profile(), &err))
        return ctx.fail(err.empty() ? "captive-nut cut failed" : err);
    ctx.doc.replace_body_shape(req.target, solid);
    return true;
}

}  // namespace sx::feature_ops
