#include "sx/in_context.hpp"

#include "features/ops.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepClass3d_SolidClassifier.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include <algorithm>
#include <cmath>
#include <functional>
#include <map>
#include <set>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/measure.hpp"
#include "sx/print_profile.hpp"
#include "sx/selector_grammar.hpp"
#include "sx/shape_utils.hpp"
#include "sx/topo_ref.hpp"
#include "sx/variables.hpp"
#include "sx/xref.hpp"

namespace sx {
namespace {

nlohmann::json ids_json(const std::vector<EntityId>& ids) {
    nlohmann::json a = nlohmann::json::array();
    for (const auto& id : ids) a.push_back(id.str());
    return a;
}

gp_Dir face_outward(const TopoDS_Face& face) {
    BRepAdaptor_Surface surf(face);
    gp_Dir dir(0, 0, 1);
    if (surf.GetType() == GeomAbs_Plane) {
        dir = surf.Plane().Axis().Direction();
        if (face.Orientation() == TopAbs_REVERSED) dir.Reverse();
        return dir;
    }
    const double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
    const double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
    gp_Pnt p;
    gp_Vec du, dv;
    surf.D1(u, v, p, du, dv);
    gp_Vec n = du.Crossed(dv);
    if (n.Magnitude() < 1e-12) return dir;
    dir = gp_Dir(n);
    if (face.Orientation() == TopAbs_REVERSED) dir.Reverse();
    return dir;
}

gp_Pnt face_sample(const TopoDS_Face& face) {
    BRepAdaptor_Surface surf(face);
    const double u = 0.5 * (surf.FirstUParameter() + surf.LastUParameter());
    const double v = 0.5 * (surf.FirstVParameter() + surf.LastVParameter());
    return surf.Value(u, v);
}

double resolve_clearance(const Document& doc, const std::string& fit,
                         const std::optional<double>& offset) {
    if (offset.has_value() && fit.empty()) return *offset;
    if (!fit.empty()) {
        auto fc = parse_fit_class(fit);
        if (fc) return doc.active_fit_profile().fit_mm(*fc);
    }
    if (offset.has_value()) return *offset;
    return doc.active_fit_profile().slide_mm;
}

}  // namespace

bool cavity_bounds(const Document& doc, const EntityId& body, std::array<double, 3>& mn,
                   std::array<double, 3>& mx) {
    auto bb = measure::bounding_box(doc, body);
    if (!bb) return false;
    mn = bb->min;
    mx = bb->max;
    const Body* b = doc.body(body);
    if (!b) return false;
    double wall_x = 0.0, wall_y = 0.0;
    auto it = b->subshape_ids.find(EntityKind::Face);
    if (it == b->subshape_ids.end()) return true;
    for (const auto& fid : it->second) {
        TopoDS_Shape sh = doc.resolve(fid);
        if (sh.IsNull() || sh.ShapeType() != TopAbs_FACE) continue;
        const TopoDS_Face face = TopoDS::Face(sh);
        BRepAdaptor_Surface surf(face);
        if (surf.GetType() != GeomAbs_Plane) continue;
        gp_Dir n = face_outward(face);
        gp_Pnt p = face_sample(face);
        if (std::abs(n.X()) > 0.9) {
            const double d = std::min(std::abs(p.X() - bb->min[0]), std::abs(p.X() - bb->max[0]));
            if (d > 0.05) wall_x = std::max(wall_x, d);
        }
        if (std::abs(n.Y()) > 0.9) {
            const double d = std::min(std::abs(p.Y() - bb->min[1]), std::abs(p.Y() - bb->max[1]));
            if (d > 0.05) wall_y = std::max(wall_y, d);
        }
    }
    mn[0] += wall_x;
    mx[0] -= wall_x;
    mn[1] += wall_y;
    mx[1] -= wall_y;
    if (mx[0] - mn[0] < 0.2 || mx[1] - mn[1] < 0.2) {
        mn = bb->min;
        mx = bb->max;
    }
    return true;
}

TopoDS_Shape make_lip_solid(const std::array<double, 3>& mn, const std::array<double, 3>& mx,
                            double fit, double height, double thickness, bool inward) {
    const double gap = inward ? std::abs(fit) : -std::abs(fit);
    const double x0 = mn[0] + gap;
    const double y0 = mn[1] + gap;
    const double x1 = mx[0] - gap;
    const double y1 = mx[1] - gap;
    const double dx = x1 - x0;
    const double dy = y1 - y0;
    if (dx < 2.0 * thickness + 0.2 || dy < 2.0 * thickness + 0.2) return {};
    const double z0 = mx[2] - height;
    shape::Placement pl;
    pl.origin = {x0, y0, z0};
    TopoDS_Shape outer = shape::make_box(dx, dy, height, pl);
    shape::Placement inner_pl;
    inner_pl.origin = {x0 + thickness, y0 + thickness, z0 - 0.05};
    TopoDS_Shape hole =
        shape::make_box(dx - 2.0 * thickness, dy - 2.0 * thickness, height + 0.1, inner_pl);
    BRepAlgoAPI_Cut cut(outer, hole);
    if (!cut.IsDone() || cut.Shape().IsNull()) return {};
    return cut.Shape();
}

EntityId body_of_feature(const Document& doc, const EntityId& fid) {
    const Feature* f = doc.graph().feature(fid);
    if (!f) return {};
    return f->output_body;
}

void add_param_ids(const nlohmann::json& p, const EntityId& self, std::vector<EntityId>& out) {
    static const char* keys[] = {"target", "source", "cutter_feature", "cutter_body",
                                 "cutter_id", "datum_id", "context", "link"};
    for (const char* k : keys) {
        if (!p.contains(k) || !p[k].is_string()) continue;
        try {
            EntityId id = EntityId::from_string(p[k].get<std::string>());
            if (!id.is_null() && id != self) out.push_back(id);
        } catch (...) {
        }
    }
}

std::vector<EntityId> sources_of(const Document& doc, const EntityId& body_or_feature) {
    std::vector<EntityId> out;
    auto consider = [&](const InContextLink& L) {
        if (L.consumer_body == body_or_feature || L.consumer_feature == body_or_feature)
            out.push_back(L.source_body);
        const Feature* cf = doc.graph().feature(L.consumer_feature);
        if (!cf) return;
        if (cf->output_body == body_or_feature ||
            std::find(cf->output_bodies.begin(), cf->output_bodies.end(), body_or_feature) !=
                cf->output_bodies.end())
            out.push_back(L.source_body);
    };
    for (const auto& L : doc.in_context_links()) consider(L);
    for (const auto& f : doc.graph().timeline()) {
        if (f.id == body_or_feature) add_param_ids(f.params, body_or_feature, out);
        const bool produced =
            f.output_body == body_or_feature ||
            std::find(f.output_bodies.begin(), f.output_bodies.end(), body_or_feature) !=
                f.output_bodies.end();
        if (produced) {
            if (f.id != body_or_feature) out.push_back(f.id);
            add_param_ids(f.params, body_or_feature, out);
        }
        if (f.type == FeatureType::InContext &&
            (f.id == body_or_feature || f.output_body == body_or_feature) &&
            f.params.contains("source") && f.params["source"].is_string()) {
            try {
                out.push_back(EntityId::from_string(f.params["source"].get<std::string>()));
            } catch (...) {
            }
        }
    }
    std::sort(out.begin(), out.end(),
              [](const EntityId& a, const EntityId& b) { return a.str() < b.str(); });
    out.erase(std::unique(out.begin(), out.end()), out.end());
    return out;
}

void to_json(nlohmann::json& j, const InContextLink& c) {
    j = nlohmann::json{{"id", c.id.str()},
                       {"source_body", c.source_body.str()},
                       {"consumer_feature", c.consumer_feature.str()},
                       {"consumer_body", c.consumer_body.str()},
                       {"source_ref", c.source_ref},
                       {"mode", c.mode},
                       {"fit", c.fit},
                       {"kind", c.kind}};
    if (c.offset_mm.has_value()) j["offset_mm"] = *c.offset_mm;
}

void from_json(const nlohmann::json& j, InContextLink& c) {
    if (j.contains("id")) c.id = EntityId::from_string(j.at("id").get<std::string>());
    if (j.contains("source_body"))
        c.source_body = EntityId::from_string(j.at("source_body").get<std::string>());
    if (j.contains("consumer_feature")) {
        const auto s = j.at("consumer_feature").get<std::string>();
        if (!s.empty()) c.consumer_feature = EntityId::from_string(s);
    }
    if (j.contains("consumer_body")) {
        const auto s = j.at("consumer_body").get<std::string>();
        if (!s.empty()) c.consumer_body = EntityId::from_string(s);
    }
    c.source_ref = j.value("source_ref", "");
    c.mode = j.value("mode", "live");
    c.fit = j.value("fit", "");
    c.kind = j.value("kind", "link");
    if (j.contains("offset_mm") && j["offset_mm"].is_number())
        c.offset_mm = j["offset_mm"].get<double>();
}

bool in_context_cycle(const Document& doc, const EntityId& source_body,
                      const EntityId& consumer_feature, std::vector<EntityId>* cycle) {
    std::set<std::string> seen;
    std::vector<EntityId> stack;
    std::function<bool(EntityId)> follow = [&](EntityId node) -> bool {
        if (node.is_null()) return false;
        const std::string key = node.str();
        if (seen.count(key)) return false;
        seen.insert(key);
        stack.push_back(node);
        if (node == consumer_feature || node == body_of_feature(doc, consumer_feature)) {
            if (cycle) *cycle = stack;
            return true;
        }
        for (const auto& src : sources_of(doc, node)) {
            if (follow(src)) return true;
        }
        // Also follow the feature that created this body.
        for (const auto& f : doc.graph().timeline()) {
            if (f.output_body == node ||
                std::find(f.output_bodies.begin(), f.output_bodies.end(), node) !=
                    f.output_bodies.end()) {
                for (const auto& src : sources_of(doc, f.id)) {
                    if (follow(src)) return true;
                }
            }
        }
        stack.pop_back();
        return false;
    };
    if (follow(source_body)) return true;
    return false;
}

EntityId add_in_context_link(Document& doc, InContextLink link, std::string* err) {
    std::vector<EntityId> cycle;
    if (in_context_cycle(doc, link.source_body, link.consumer_feature, &cycle) ||
        (!link.consumer_body.is_null() &&
         in_context_cycle(doc, link.source_body, link.consumer_body, &cycle))) {
        if (err) *err = "in-context dependency cycle";
        return {};
    }
    if (link.source_body.is_null() || !doc.body(link.source_body)) {
        if (err) *err = "source body not found";
        return {};
    }
    return doc.add_in_context_link(std::move(link));
}

static double measure_lip_gap(const Document& doc, const EntityId& lip, const EntityId& source) {
    auto d = measure::min_distance(doc, lip, source);
    return d ? d->distance : -1.0;
}

InContextStatus in_context_status(const Document& doc, const EntityId& id) {
    InContextStatus s;
    s.id = id;
    const InContextLink* L = doc.in_context_link(id);
    const Feature* f = doc.graph().feature(id);
    if (!L && f && f->params.contains("link") && f->params["link"].is_string()) {
        try {
            L = doc.in_context_link(EntityId::from_string(f->params["link"].get<std::string>()));
        } catch (...) {
        }
    }
    if (!L && f && f->type == FeatureType::InContext) {
        s.ok = true;
        s.consumer_feature = f->id;
        s.consumer_body = f->output_body;
        s.mode = f->params.value("mode", "snapshot");
        s.fit = f->params.value("fit", "");
        if (f->params.contains("source") && f->params["source"].is_string()) {
            try {
                s.source_body = EntityId::from_string(f->params["source"].get<std::string>());
            } catch (...) {
            }
        }
        if (f->params.contains("context") && f->params["context"].is_string()) {
            try {
                const auto ctx = EntityId::from_string(f->params["context"].get<std::string>());
                s.stale = is_context_stale(doc, ctx);
            } catch (...) {
            }
        }
        s.clearance_mm = f->params.value("clearance_mm", 0.0);
        s.measured_mm = f->params.value("measured_mm", 0.0);
        if (!s.consumer_body.is_null() && !s.source_body.is_null())
            s.measured_mm = measure_lip_gap(doc, s.consumer_body, s.source_body);
        s.ids = {s.source_body, s.consumer_feature, s.consumer_body};
        return s;
    }
    if (!L) {
        s.code = "in_context.missing";
        s.message = "no such in-context link";
        s.ids.push_back(id);
        return s;
    }
    s.ok = true;
    s.source_body = L->source_body;
    s.consumer_feature = L->consumer_feature;
    s.consumer_body = L->consumer_body;
    s.mode = L->mode;
    s.fit = L->fit;
    s.clearance_mm = resolve_clearance(doc, L->fit, L->offset_mm);
    if (!L->consumer_body.is_null() && !L->source_body.is_null())
        s.measured_mm = measure_lip_gap(doc, L->consumer_body, L->source_body);
    if (L->mode == "snapshot") {
        // Snapshot links are stale when the source volume moved since capture,
        // mirrored by the Wave 1.5 context table when a matching snapshot exists.
        s.stale = !doc.body(L->source_body);
        for (const auto& c : doc.contexts()) {
            if (c.source_body == L->source_body && c.consumer_feature == L->consumer_feature)
                s.stale = is_context_stale(doc, c.id);
        }
    } else {
        s.stale = !doc.body(L->source_body);
        if (!L->source_ref.empty()) {
            auto tr = parse_topo_ref(doc, L->source_ref);
            if (!tr) {
                SelectorResult sel = eval_selector(doc, L->source_ref);
                s.stale = s.stale || !sel.status.ok() || sel.refs.empty();
                for (const auto& r : sel.refs) s.resolved_refs.push_back(r.str());
            } else {
                s.resolved_refs.push_back(tr->str());
            }
        }
    }
    s.ids = {L->source_body, L->consumer_feature, L->consumer_body};
    return s;
}

bool update_in_context(Document& doc, const EntityId& id, std::string* err) {
    InContextLink* L = doc.in_context_link_mut(id);
    Feature* f = doc.graph().feature(id);
    EntityId ctx;
    if (f && f->params.contains("context") && f->params["context"].is_string()) {
        try {
            ctx = EntityId::from_string(f->params["context"].get<std::string>());
        } catch (...) {
        }
    }
    if (!ctx.is_null()) {
        if (!update_context(doc, ctx, err)) return false;
    }
    if (L && L->mode == "snapshot") {
        // Recapture fit/offset from the live profile; geometry rebuilds below.
        L->offset_mm = resolve_clearance(doc, L->fit, L->offset_mm);
    }
    std::string regen;
    if (!doc.graph().regenerate(doc, &regen)) {
        if (err) *err = regen;
        return false;
    }
    return true;
}

bool insert_in_context_lip(Document& doc, const InContextLipRequest& req, InContextLipResult* out,
                           std::string* err) {
    InContextLipResult local;
    InContextLipResult& r = out ? *out : local;
    r = {};
    if (req.source_body.is_null() || !doc.body(req.source_body)) {
        r.code = "in_context.source";
        r.message = "source body not found";
        if (!req.source_body.is_null()) r.ids.push_back(req.source_body);
        if (err) *err = r.message;
        return false;
    }
    InContextLink link;
    link.source_body = req.source_body;
    link.source_ref = req.source_ref;
    link.mode = req.mode.empty() ? "live" : req.mode;
    link.fit = req.fit;
    link.offset_mm = req.offset_mm;
    link.kind = "lip";
    const EntityId lid = doc.add_in_context_link(link);

    Feature f;
    f.type = FeatureType::InContext;
    f.name = "Lip";
    f.params = {{"kind", "lip"},
                {"source", req.source_body.str()},
                {"source_ref", req.source_ref},
                {"mode", link.mode},
                {"fit", req.fit},
                {"inward", req.inward},
                {"lip_height", req.lip_height_mm},
                {"lip_thickness", req.lip_thickness_mm},
                {"link", lid.str()}};
    if (req.offset_mm.has_value()) f.params["offset_mm"] = *req.offset_mm;
    const EntityId fid = doc.graph().add(std::move(f));
    if (InContextLink* live = doc.in_context_link_mut(lid)) live->consumer_feature = fid;

    std::string regen_err;
    if (!doc.graph().regenerate(doc, &regen_err)) {
        r.ok = false;
        r.code = doc.graph().last_result().code.empty() ? "in_context.failed"
                                                        : doc.graph().last_result().code;
        r.message = regen_err.empty() ? doc.graph().last_result().message : regen_err;
        r.ids = doc.graph().last_result().ids;
        if (r.code.empty()) r.code = "in_context.failed";
        if (err) *err = r.message;
        doc.graph().remove(fid);
        doc.remove_in_context_link(lid);
        std::string ignore;
        doc.graph().regenerate(doc, &ignore);
        return false;
    }
    const Feature* built = doc.graph().feature(fid);
    r.ok = true;
    r.feature = fid;
    r.link = lid;
    r.body = built ? built->output_body : EntityId{};
    r.clearance_mm = resolve_clearance(doc, req.fit, req.offset_mm);
    if (!r.body.is_null()) r.measured_mm = measure_lip_gap(doc, r.body, req.source_body);
    r.ids = {req.source_body, fid, r.body};
    if (InContextLink* live = doc.in_context_link_mut(lid)) live->consumer_body = r.body;
    return true;
}

nlohmann::json in_context_status_json(const InContextStatus& s) {
    return nlohmann::json{{"ok", s.ok},
                          {"code", s.code},
                          {"message", s.message},
                          {"id", s.id.is_null() ? "" : s.id.str()},
                          {"source", s.source_body.is_null() ? "" : s.source_body.str()},
                          {"consumer", s.consumer_feature.is_null() ? "" : s.consumer_feature.str()},
                          {"consumer_body", s.consumer_body.is_null() ? "" : s.consumer_body.str()},
                          {"mode", s.mode},
                          {"fit", s.fit},
                          {"stale", s.stale},
                          {"clearance_mm", s.clearance_mm},
                          {"measured_mm", s.measured_mm},
                          {"ids", ids_json(s.ids)},
                          {"resolved_refs", s.resolved_refs}};
}

nlohmann::json in_context_lip_json(const InContextLipResult& r) {
    return nlohmann::json{{"ok", r.ok},
                          {"code", r.code},
                          {"message", r.message},
                          {"ids", ids_json(r.ids)},
                          {"feature_id", r.feature.is_null() ? "" : r.feature.str()},
                          {"body", r.body.is_null() ? "" : r.body.str()},
                          {"link", r.link.is_null() ? "" : r.link.str()},
                          {"clearance_mm", r.clearance_mm},
                          {"measured_mm", r.measured_mm}};
}

}  // namespace sx

namespace sx::feature_ops {

bool apply_in_context_kind(ApplyCtx& ctx) {
    Document& doc = ctx.doc;
    Feature& f = ctx.feature;
    const auto& params = ctx.params;
    const std::string kind = params.value("kind", "pad");
    if (kind != "lip" && kind != "link") return false;

    if (kind == "link") return true;

    EntityId source;
    if (params.contains("source") && params["source"].is_string()) {
        try {
            source = EntityId::from_string(params["source"].get<std::string>());
        } catch (...) {
        }
    }
    if (source.is_null() || !doc.body(source)) {
        return ctx.fail("source body not found", ResultState::Inconsistent, {f.id},
                        "in_context.source");
    }
    std::vector<EntityId> cycle;
    if (in_context_cycle(doc, source, f.id, &cycle)) {
        return ctx.fail("in-context dependency cycle", ResultState::Inconsistent, cycle,
                        "in_context.cycle");
    }

    const std::string mode = params.value("mode", "live");
    const std::string fit = params.value("fit", "");
    std::optional<double> offset;
    if (params.contains("offset_mm") && params["offset_mm"].is_number())
        offset = params["offset_mm"].get<double>();
    const double clearance = [&]() {
        if (offset && fit.empty()) return *offset;
        if (!fit.empty()) {
            auto fc = parse_fit_class(fit);
            if (!fc)
                return -1.0;
            return doc.active_fit_profile().fit_mm(*fc);
        }
        if (offset) return *offset;
        return doc.active_fit_profile().slide_mm;
    }();
    if (clearance < 0.0) {
        return ctx.fail("unknown fit class", ResultState::Inconsistent, {f.id, source},
                        "fit.unknown");
    }

    std::array<double, 3> mn{}, mx{};
    const bool have_snap = params.contains("cavity_min") && params.contains("cavity_max") &&
                           mode == "snapshot";
    if (have_snap) {
        mn = params["cavity_min"].get<std::array<double, 3>>();
        mx = params["cavity_max"].get<std::array<double, 3>>();
    } else if (!cavity_bounds(doc, source, mn, mx)) {
        return ctx.fail("cannot measure source cavity", ResultState::DidntConverge, {f.id, source},
                        "in_context.failed");
    } else if (mode == "snapshot") {
        f.params["cavity_min"] = mn;
        f.params["cavity_max"] = mx;
    }

    const bool inward = params.value("inward", true);
    const double height = num_param(params, "lip_height", 4.0, ctx.env);
    const double thick = num_param(params, "lip_thickness", 1.2, ctx.env);
    TopoDS_Shape lip = make_lip_solid(mn, mx, clearance, height, thick, inward);
    if (lip.IsNull() || !shape::is_valid(lip) || shape::count(lip).solids < 1) {
        return ctx.fail("lip solid failed", ResultState::DidntConverge, {f.id, source},
                        "in_context.failed");
    }
    if (f.output_body.is_null()) f.output_body = EntityId::generate();
    put_body(doc, f.output_body, lip, f.name);
    f.params["clearance_mm"] = clearance;
    auto dist = measure::min_distance(doc, f.output_body, source);
    f.params["measured_mm"] = dist ? dist->distance : -1.0;
    return true;
}

}  // namespace sx::feature_ops
