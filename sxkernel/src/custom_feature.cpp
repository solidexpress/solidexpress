#include "sx/custom_feature.hpp"

#include <algorithm>
#include <cctype>
#include <functional>
#include <regex>
#include <set>
#include <sstream>

#include "sx/document.hpp"
#include "sx/exact_value.hpp"
#include "sx/features.hpp"

namespace sx {
namespace {

const std::regex kParamRef(R"(\$param\.([A-Za-z_][A-Za-z0-9_]*))");
const std::regex kInputRef(R"(\$input\.([A-Za-z_][A-Za-z0-9_]*))");
const std::regex kProfileRef(R"(\$profile\.([A-Za-z_][A-Za-z0-9_]*))");
const std::regex kIdRe(R"(^[a-z][a-z0-9_]*$)");

const std::set<std::string> kParamKinds = {"length", "angle", "count", "fit_class", "text", "bool"};
const std::set<std::string> kFitClass = {"press", "snug", "slide", "free"};
const std::set<std::string> kCategories = {
    "hinges",         "snap_fits",     "connectors", "fastener_pockets",
    "living_hinges",  "tool_catalog",  "general"};

CustomFeatureError fail(const std::string& code, const std::string& message,
                        const std::string& arg = "", const std::string& state = "") {
    CustomFeatureError e;
    e.ok = false;
    e.code = code;
    e.message = message;
    e.arg = arg;
    e.state = state;
    return e;
}

bool ident_ok(const std::string& s) {
    if (s.empty() || (!std::isalpha(static_cast<unsigned char>(s[0])) && s[0] != '_'))
        return false;
    for (char c : s) {
        if (!std::isalnum(static_cast<unsigned char>(c)) && c != '_') return false;
    }
    return true;
}

void collect_from_string(const std::string& s, std::vector<std::string>* params,
                         std::vector<std::string>* inputs) {
    std::smatch m;
    auto begin = s.cbegin();
    while (std::regex_search(begin, s.cend(), m, kParamRef)) {
        if (params) params->push_back(m[1].str());
        begin = m.suffix().first;
    }
    begin = s.cbegin();
    while (std::regex_search(begin, s.cend(), m, kInputRef)) {
        if (inputs) inputs->push_back(m[1].str());
        begin = m.suffix().first;
    }
}

std::string replace_all(std::string s, const std::regex& re,
                        const std::function<std::string(const std::string&)>& fn, bool* missing,
                        std::string* missing_name) {
    std::string out;
    std::smatch m;
    std::string::const_iterator begin = s.cbegin();
    while (std::regex_search(begin, s.cend(), m, re)) {
        out.append(begin, m[0].first);
        const std::string name = m[1].str();
        const std::string repl = fn(name);
        if (repl == "\x1e") {
            *missing = true;
            *missing_name = name;
            return s;
        }
        out += repl;
        begin = m[0].second;
    }
    out.append(begin, s.cend());
    return out;
}

}  // namespace

nlohmann::json sorted_json(const nlohmann::json& j) {
    if (j.is_object()) {
        std::vector<std::string> keys;
        keys.reserve(j.size());
        for (auto it = j.begin(); it != j.end(); ++it) keys.push_back(it.key());
        std::sort(keys.begin(), keys.end());
        nlohmann::json o = nlohmann::json::object();
        for (const auto& k : keys) o[k] = sorted_json(j.at(k));
        return o;
    }
    if (j.is_array()) {
        nlohmann::json a = nlohmann::json::array();
        for (const auto& x : j) a.push_back(sorted_json(x));
        return a;
    }
    return j;
}

std::string dump_custom_feature(const nlohmann::json& j) {
    return sorted_json(j).dump();
}

std::string dump_custom_feature(const CustomFeatureDef& def) {
    nlohmann::json j = def;
    return dump_custom_feature(j);
}

void collect_custom_refs(const nlohmann::json& node, std::vector<std::string>* params,
                         std::vector<std::string>* inputs) {
    if (node.is_string()) {
        collect_from_string(node.get<std::string>(), params, inputs);
        return;
    }
    if (node.is_array()) {
        for (const auto& x : node) collect_custom_refs(x, params, inputs);
        return;
    }
    if (node.is_object()) {
        for (auto it = node.begin(); it != node.end(); ++it) collect_custom_refs(it.value(), params, inputs);
    }
}

CustomFeatureError validate_custom_feature(const nlohmann::json& j) {
    if (!j.is_object()) return fail("feature.schema", "custom feature must be an object");
    const std::string schema = j.value("schema", "");
    if (schema != kCustomFeatureSchema)
        return fail("feature.schema", "expected schema sx_custom_feature_v1", "schema");
    const std::string id = j.value("id", "");
    if (!std::regex_match(id, kIdRe)) return fail("feature.schema", "id must be a slug", "id");
    if (j.value("name", "").empty()) return fail("feature.schema", "name required", "name");
    const std::string cat = j.value("category", "general");
    if (!kCategories.count(cat)) return fail("feature.schema", "unknown category", "category");

    std::set<std::string> param_names;
    if (j.contains("params") && !j["params"].is_array())
        return fail("feature.schema", "params must be an array", "params");
    for (const auto& p : j.value("params", nlohmann::json::array())) {
        if (!p.is_object()) return fail("feature.schema", "param must be an object", "params");
        const std::string n = p.value("name", "");
        if (!ident_ok(n)) return fail("feature.schema", "param name invalid", n);
        if (!param_names.insert(n).second) return fail("feature.schema", "duplicate param", n);
        const std::string kind = p.value("kind", "");
        if (!kParamKinds.count(kind)) return fail("param.invalid", "unknown param kind", n);
        const bool required = p.value("required", false);
        if (!required && !p.contains("default"))
            return fail("param.invalid", "param needs a default", n);
        if (kind == "fit_class") {
            const std::string d = p.value("default", "slide");
            if (!kFitClass.count(d)) return fail("param.invalid", "fit_class default", n);
        }
    }

    std::set<std::string> input_names;
    for (const auto& inp : j.value("inputs", nlohmann::json::array())) {
        if (!inp.is_object()) return fail("feature.schema", "input must be an object", "inputs");
        const std::string n = inp.value("name", "");
        if (!ident_ok(n)) return fail("feature.schema", "input name invalid", n);
        if (!input_names.insert(n).second) return fail("feature.schema", "duplicate input", n);
        const std::string kind = inp.value("kind", "selector");
        if (kind != "selector" && kind != "topo_ref")
            return fail("feature.schema", "input kind must be selector or topo_ref", n);
    }

    if (j.value("placeholder", false)) return {};

    if (!j.contains("steps") || !j["steps"].is_array() || j["steps"].empty())
        return fail("feature.schema", "steps required", "steps");
    std::vector<std::string> used_params;
    std::vector<std::string> used_inputs;
    int idx = 0;
    for (const auto& st : j["steps"]) {
        if (!st.is_object()) return fail("feature.schema", "step must be an object", "steps");
        if (st.value("cmd", "").empty()) {
            auto e = fail("feature.schema", "step cmd required", "cmd");
            e.failed_index = idx;
            return e;
        }
        collect_custom_refs(st.value("args", nlohmann::json::object()), &used_params, &used_inputs);
        ++idx;
    }
    for (const auto& n : used_params) {
        if (!param_names.count(n)) return fail("param.unknown", "unknown $param." + n, n);
    }
    for (const auto& n : used_inputs) {
        if (!input_names.count(n)) return fail("input.required", "unknown $input." + n, n);
    }
    for (const auto& p : j.value("params", nlohmann::json::array())) {
        if (p.value("required", false) && !p.contains("default")) {
            // presence checked at instantiate; schema is ok
        }
    }
    // Expression sanity: substitute defaults then parse remaining $profile / math.
    nlohmann::json defaults = nlohmann::json::object();
    for (const auto& p : j.value("params", nlohmann::json::array())) {
        if (p.contains("default")) defaults[p.value("name", "")] = p["default"];
    }
    nlohmann::json dummy_inputs = nlohmann::json::object();
    for (const auto& inp : j.value("inputs", nlohmann::json::array())) {
        dummy_inputs[inp.value("name", "")] = inp.value("query", "F:placeholder");
    }
    nlohmann::json profile = {{"press", 0.025}, {"snug", 0.1}, {"slide", 0.2}, {"free", 0.3},
                              {"clearance_slide", 0.2}};
    CustomFeatureError sub_err;
    auto resolved = substitute_custom_refs(j["steps"], defaults, dummy_inputs, profile, &sub_err);
    if (!sub_err.ok && sub_err.code == "expr.invalid") return sub_err;
    (void)resolved;
    return {};
}

void to_json(nlohmann::json& j, const CustomParamDef& p) {
    j = nlohmann::json{{"name", p.name}, {"kind", p.kind}, {"unit", p.unit},
                       {"required", p.required}, {"expression", p.expression}};
    if (!p.default_value.is_null()) j["default"] = p.default_value;
    if (!p.bind.empty()) j["bind"] = p.bind;
}

void from_json(const nlohmann::json& j, CustomParamDef& p) {
    p.name = j.value("name", "");
    p.kind = j.value("kind", "length");
    p.unit = j.value("unit", "");
    p.required = j.value("required", false);
    p.expression = j.value("expression", false);
    p.bind = j.value("bind", "");
    if (j.contains("default")) p.default_value = j["default"];
}

void to_json(nlohmann::json& j, const CustomInputDef& p) {
    j = nlohmann::json{{"name", p.name}, {"kind", p.kind}, {"query", p.query},
                       {"required", p.required}};
    if (!p.bind.empty()) j["bind"] = p.bind;
}

void from_json(const nlohmann::json& j, CustomInputDef& p) {
    p.name = j.value("name", "");
    p.kind = j.value("kind", "selector");
    p.query = j.value("query", "");
    p.required = j.value("required", true);
    p.bind = j.value("bind", "");
}

void to_json(nlohmann::json& j, const CustomStep& s) {
    j = nlohmann::json{{"cmd", s.cmd}, {"args", s.args}};
}

void from_json(const nlohmann::json& j, CustomStep& s) {
    s.cmd = j.value("cmd", "");
    s.args = j.value("args", nlohmann::json::object());
}

void to_json(nlohmann::json& j, const CustomFeatureDef& d) {
    j = nlohmann::json{
        {"schema", d.schema.empty() ? kCustomFeatureSchema : d.schema},
        {"id", d.id},
        {"name", d.name},
        {"category", d.category},
        {"version", d.version},
        {"description", d.description},
        {"tags", d.tags},
        {"params", d.params},
        {"inputs", d.inputs},
        {"steps", d.steps},
    };
    if (d.placeholder) j["placeholder"] = true;
}

void from_json(const nlohmann::json& j, CustomFeatureDef& d) {
    d.schema = j.value("schema", kCustomFeatureSchema);
    d.id = j.value("id", "");
    d.name = j.value("name", "");
    d.category = j.value("category", "general");
    d.version = j.value("version", "1");
    d.description = j.value("description", "");
    d.tags = j.value("tags", std::vector<std::string>{});
    d.params = j.value("params", std::vector<CustomParamDef>{});
    d.inputs = j.value("inputs", std::vector<CustomInputDef>{});
    d.steps = j.value("steps", std::vector<CustomStep>{});
    d.placeholder = j.value("placeholder", false);
}

CustomFeatureDef parse_custom_feature(const nlohmann::json& j, CustomFeatureError* err) {
    auto v = validate_custom_feature(j);
    if (err) *err = v;
    CustomFeatureDef d;
    if (!v.ok) return d;
    from_json(j, d);
    return d;
}

nlohmann::json substitute_custom_refs(const nlohmann::json& node, const nlohmann::json& params,
                                      const nlohmann::json& inputs, const nlohmann::json& profile,
                                      CustomFeatureError* err) {
    CustomFeatureError local;
    CustomFeatureError* e = err ? err : &local;
    if (node.is_string()) {
        std::string s = node.get<std::string>();
        bool missing = false;
        std::string missing_name;
        auto param_fn = [&](const std::string& name) -> std::string {
            if (!params.contains(name)) return "\x1e";
            const auto& v = params.at(name);
            if (v.is_string()) return v.get<std::string>();
            if (v.is_number_float()) {
                std::ostringstream os;
                os.precision(17);
                os << v.get<double>();
                return os.str();
            }
            if (v.is_number_integer()) return std::to_string(v.get<long long>());
            if (v.is_boolean()) return v.get<bool>() ? "true" : "false";
            return v.dump();
        };
        auto input_fn = [&](const std::string& name) -> std::string {
            if (!inputs.contains(name)) return "\x1e";
            const auto& v = inputs.at(name);
            if (v.is_string()) return v.get<std::string>();
            if (v.is_array() && !v.empty() && v[0].is_string()) return v[0].get<std::string>();
            return v.dump();
        };
        auto profile_fn = [&](const std::string& name) -> std::string {
            std::string key = name;
            if (key == "clearance_slide") key = "slide";
            if (!profile.contains(key)) return "\x1e";
            const auto& v = profile.at(key);
            if (v.is_number()) {
                std::ostringstream os;
                os.precision(17);
                os << v.get<double>();
                return os.str();
            }
            return v.dump();
        };
        s = replace_all(s, kParamRef, param_fn, &missing, &missing_name);
        if (missing) {
            *e = fail("param.unknown", "unknown $param." + missing_name, missing_name);
            return node;
        }
        s = replace_all(s, kInputRef, input_fn, &missing, &missing_name);
        if (missing) {
            *e = fail("input.required", "missing $input." + missing_name, missing_name);
            return node;
        }
        s = replace_all(s, kProfileRef, profile_fn, &missing, &missing_name);
        if (missing) {
            *e = fail("param.invalid", "unknown $profile." + missing_name, missing_name);
            return node;
        }
        if (s.find('$') != std::string::npos &&
            (s.find("$param.") != std::string::npos || s.find("$input.") != std::string::npos)) {
            *e = fail("expr.invalid", "unresolved reference in " + s, s);
            return node;
        }
        // Remaining math / units: try F2 scalar if it looks like an expression.
        if (!s.empty() && s.find_first_of("+-*/()") != std::string::npos) {
            auto parsed = parse_exact(s, {}, ExactKind::Scalar);
            if (!parsed.ok) {
                *e = fail("expr.invalid", parsed.error.empty() ? "bad expression" : parsed.error, s);
                return node;
            }
            return parsed.value;
        }
        return s;
    }
    if (node.is_array()) {
        nlohmann::json out = nlohmann::json::array();
        for (const auto& x : node) {
            out.push_back(substitute_custom_refs(x, params, inputs, profile, e));
            if (!e->ok) return node;
        }
        return out;
    }
    if (node.is_object()) {
        nlohmann::json out = nlohmann::json::object();
        for (auto it = node.begin(); it != node.end(); ++it) {
            out[it.key()] = substitute_custom_refs(it.value(), params, inputs, profile, e);
            if (!e->ok) return node;
        }
        return out;
    }
    return node;
}

EntityId add_custom_feature_marker(Document& doc, const nlohmann::json& recipe,
                                   const nlohmann::json& instance_params, std::string* err) {
    auto v = validate_custom_feature(recipe);
    if (!v.ok) {
        if (err) *err = v.message;
        return {};
    }
    Feature f;
    f.type = FeatureType::UserFeature;
    f.name = recipe.value("name", "custom");
    f.params = nlohmann::json{{"schema", kCustomFeatureSchema},
                              {"library_id", recipe.value("id", "")},
                              {"recipe", recipe},
                              {"instance_params", instance_params},
                              {"steps", recipe.value("steps", nlohmann::json::array())}};
    const EntityId id = doc.graph().add(std::move(f));
    std::string regen_err;
    if (!doc.graph().regenerate(doc, &regen_err)) {
        if (err) *err = regen_err;
        return {};
    }
    return id;
}

}  // namespace sx
