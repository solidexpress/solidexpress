#include "sx_document.hpp"
#include "sx_document_internal.hpp"

#include "sx/entity.hpp"
#include "sx/result.hpp"
#include "sx/select_rule.hpp"
#include "sx/selector_grammar.hpp"
#include "sx/topo_ref.hpp"

using namespace godot;

namespace sx_godot {
namespace {

Dictionary ref_dict(const sx::TopoRef& r) {
    Dictionary d;
    d["id"] = to_gd(r.id.str());
    d["ref"] = to_gd(r.str());
    d["kind"] = to_gd(sx::to_string(r.kind));
    d["body"] = to_gd(r.body.str());
    return d;
}

Array refs_array(const std::vector<sx::TopoRef>& refs) {
    Array out;
    for (const auto& r : refs) out.push_back(ref_dict(r));
    return out;
}

PackedStringArray ref_ids(const std::vector<sx::TopoRef>& refs) {
    PackedStringArray out;
    for (const auto& r : refs) out.push_back(to_gd(r.id.str()));
    return out;
}

std::vector<sx::TopoRef> parse_seeds(const sx::Document& doc, const PackedStringArray& seeds) {
    std::vector<sx::TopoRef> out;
    for (int i = 0; i < seeds.size(); ++i) {
        auto r = sx::parse_topo_ref(doc, to_std(seeds[i]));
        if (r) out.push_back(*r);
    }
    return out;
}

sx::SelectRuleParams params_from(const Dictionary& params) {
    sx::SelectRuleParams p;
    if (params.has("tolerance")) p.tolerance = double(params["tolerance"]);
    if (params.has("coplanar")) p.coplanar = bool(params["coplanar"]);
    if (params.has("same_normal")) p.same_normal = bool(params["same_normal"]);
    if (params.has("diameter")) p.diameter = double(params["diameter"]);
    if (params.has("radius")) p.radius = double(params["radius"]);
    return p;
}

Dictionary result_dict(const sx::OpResult& st, const std::vector<sx::TopoRef>& refs,
                       const std::string& summary) {
    Dictionary d;
    d["ok"] = st.ok();
    d["state"] = to_gd(sx::to_string(st.state));
    d["message"] = to_gd(st.message);
    d["summary"] = to_gd(summary);
    d["refs"] = refs_array(refs);
    d["ids"] = ref_ids(refs);
    return d;
}

}  // namespace

PackedStringArray SxDocument::list_topo_refs() const {
    PackedStringArray out;
    for (const auto& r : sx::list_topo_refs(*doc_)) out.push_back(to_gd(r.str()));
    return out;
}

String SxDocument::encode_topo_ref(const String& id) const {
    auto r = sx::parse_topo_ref(*doc_, to_std(id));
    return r ? to_gd(r->str()) : String();
}

Dictionary SxDocument::resolve_topo_ref(const String& text) const {
    auto r = sx::parse_topo_ref(*doc_, to_std(text));
    return r ? ref_dict(*r) : Dictionary();
}

PackedStringArray SxDocument::valid_select_rules(const PackedStringArray& seeds) const {
    PackedStringArray out;
    auto parsed = parse_seeds(*doc_, seeds);
    for (auto rule : sx::valid_select_rules(*doc_, parsed))
        out.push_back(to_gd(sx::to_string(rule)));
    return out;
}

Dictionary SxDocument::select_rule(const PackedStringArray& seeds, const String& rule,
                                   const Dictionary& params) const {
    auto parsed = parse_seeds(*doc_, seeds);
    auto rr = sx::select_rule_from_string(to_std(rule));
    if (!rr) {
        Dictionary d;
        d["ok"] = false;
        d["state"] = "Inconsistent";
        d["message"] = "unknown select rule";
        d["summary"] = d["message"];
        d["refs"] = Array();
        d["ids"] = PackedStringArray();
        return d;
    }
    auto r = sx::select_rule(*doc_, parsed, *rr, params_from(params));
    return result_dict(r.status, r.refs, r.status.ok() ? sx::to_string(*rr) : r.status.message);
}

Dictionary SxDocument::eval_selector(const String& query) const {
    auto r = sx::eval_selector(*doc_, to_std(query));
    return result_dict(r.status, r.refs, r.summary);
}

}  // namespace sx_godot
