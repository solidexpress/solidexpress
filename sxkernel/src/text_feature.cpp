#include "sx/text_feature.hpp"

#include <algorithm>

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

namespace sx {

double default_text_stroke_mm(double height_mm) {
    return std::max(0.4, 0.18 * height_mm);
}

static nlohmann::json request_params(const TextRequest& req) {
    nlohmann::json p;
    p["text"] = req.text;
    p["mode"] = req.mode.empty() ? "raise" : req.mode;
    if (!req.target.is_null()) p["target"] = req.target.str();
    if (!req.face.empty()) p["face"] = req.face;
    p["height"] = req.height_mm;
    p["depth"] = req.depth_mm;
    p["stroke_mm"] = req.stroke_mm;
    p["origin"] = req.origin;
    p["x_dir"] = req.x_dir;
    p["y_dir"] = req.y_dir;
    p["cylinder_radius"] = req.cylinder_radius;
    p["cylinder_axis"] = req.cylinder_axis;
    p["cylinder_origin"] = req.cylinder_origin;
    return p;
}

EntityId add_text_feature(Document& doc, const TextRequest& req) {
    Feature f;
    f.type = FeatureType::Text;
    f.name = "Text";
    f.params = request_params(req);
    return doc.graph().add(std::move(f));
}

void fill_text_result(const Document& doc, const Feature& f, TextResult* out) {
    if (!out) return;
    out->feature = f.id;
    out->min_stroke_mm = f.params.value("min_stroke_mm", 0.0);
    out->nozzle_mm = f.params.value("nozzle_mm", doc.active_fit_profile().nozzle_mm);
    out->printable_stroke = f.params.value("printable_stroke", true);
    out->ids.clear();
    const std::string mode = f.params.value("mode", "raise");
    EntityId target;
    if (f.params.contains("target") && f.params["target"].is_string()) {
        try {
            target = EntityId::from_string(f.params["target"].get<std::string>());
        } catch (...) {
        }
    }
    const Feature* tf = doc.graph().feature(target);
    if (tf && !tf->output_body.is_null()) target = tf->output_body;
    if (mode == "flush") {
        out->inlay = f.output_body;
        out->body = target;
        if (!out->inlay.is_null()) out->ids.push_back(out->inlay);
    } else {
        out->body = target;
    }
    if (!out->body.is_null()) out->ids.insert(out->ids.begin(), out->body);
    const Body* b = doc.body(mode == "flush" ? out->inlay : out->body);
    out->volume = b ? shape::volume(b->shape) : 0.0;
    out->ok = b != nullptr && out->volume > 0.0;
}

bool insert_text_feature(Document& doc, const TextRequest& req, TextResult* out, std::string* err) {
    TextResult local;
    TextResult& r = out ? *out : local;
    r = {};
    if (req.text.empty()) {
        r.code = "text.empty";
        r.message = "text is empty";
        if (err) *err = r.message;
        return false;
    }
    if (req.target.is_null() || (!doc.body(req.target) && !doc.graph().feature(req.target))) {
        r.code = "text.invalid_target";
        r.message = "invalid text target";
        if (!req.target.is_null()) r.ids.push_back(req.target);
        if (err) *err = r.message;
        return false;
    }
    const EntityId fid = add_text_feature(doc, req);
    std::string regen;
    if (!doc.graph().regenerate(doc, &regen)) {
        r.ok = false;
        r.feature = fid;
        r.code = doc.graph().last_result().code.empty() ? "text.failed" : doc.graph().last_result().code;
        r.message = regen.empty() ? doc.graph().last_result().message : regen;
        r.ids = doc.graph().last_result().ids;
        if (err) *err = r.message;
        doc.graph().remove(fid);
        std::string ignore;
        doc.graph().regenerate(doc, &ignore);
        return false;
    }
    const Feature* built = doc.graph().feature(fid);
    if (!built) {
        r.code = "text.failed";
        r.message = "text feature missing after rebuild";
        if (err) *err = r.message;
        return false;
    }
    fill_text_result(doc, *built, &r);
    r.ok = true;
    r.code.clear();
    return true;
}

nlohmann::json text_result_json(const TextResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["min_stroke_mm"] = r.min_stroke_mm;
    j["nozzle_mm"] = r.nozzle_mm;
    j["printable_stroke"] = r.printable_stroke;
    j["volume"] = r.volume;
    j["feature"] = r.feature.is_null() ? "" : r.feature.str();
    j["feature_id"] = j["feature"];
    j["body"] = r.body.is_null() ? "" : r.body.str();
    j["inlay"] = r.inlay.is_null() ? "" : r.inlay.str();
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

}  // namespace sx
