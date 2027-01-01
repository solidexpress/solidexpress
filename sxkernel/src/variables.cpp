#include "sx/variables.hpp"

#include "sx/exact_value.hpp"

#include <cctype>
#include <cmath>
#include <functional>
#include <set>
#include <stdexcept>

using nlohmann::json;

namespace sx {
namespace {

double eval_with_lookup(const std::string& expr,
                        const std::function<double(const std::string&)>& lookup) {
    return eval_exact_expr(expr, lookup, ExactKind::Scalar);
}

bool skip_resolve_key(const std::string& k) {
    return k == "then_steps" || k == "else_steps" || k == "steps" || k == "children";
}

void resolve_value(json& j, const std::map<std::string, double>& env) {
    if (j.is_object()) {
        for (auto it = j.begin(); it != j.end(); ++it) {
            if (skip_resolve_key(it.key())) continue;
            resolve_value(it.value(), env);
        }
    } else if (j.is_array()) {
        for (auto& v : j) resolve_value(v, env);
    } else if (j.is_string()) {
        const std::string& s = j.get_ref<const std::string&>();
        if (!s.empty() && s[0] == '=') {
            try {
                double v = eval_expression(s.substr(1), env);
                if (!std::isnan(v)) j = v;
            } catch (...) {
                // Leave the formula string; apply handlers use json_number defaults.
            }
        }
    }
}

std::string strip_eq(std::string e) {
    if (!e.empty() && e[0] == '=') e.erase(e.begin());
    return e;
}

}  // namespace

nlohmann::json variable_meta_to_json(const VariableMeta& m) {
    json j = json::object();
    if (!m.label.empty()) j["label"] = m.label;
    if (!m.description.empty()) j["description"] = m.description;
    if (!m.group.empty()) j["group"] = m.group;
    if (!m.unit.empty()) j["unit"] = m.unit;
    if (m.min) j["min"] = *m.min;
    if (m.max) j["max"] = *m.max;
    if (m.step) j["step"] = *m.step;
    if (!m.choices.empty()) j["choices"] = m.choices;
    if (!m.exposed) j["exposed"] = false;
    if (m.read_only) j["read_only"] = true;
    return j;
}

VariableMeta variable_meta_from_json(const json& j) {
    VariableMeta m;
    if (!j.is_object()) return m;
    m.label = j.value("label", "");
    m.description = j.value("description", "");
    m.group = j.value("group", "");
    m.unit = j.value("unit", "");
    if (j.contains("min") && j["min"].is_number()) m.min = j["min"].get<double>();
    if (j.contains("max") && j["max"].is_number()) m.max = j["max"].get<double>();
    if (j.contains("step") && j["step"].is_number()) m.step = j["step"].get<double>();
    if (j.contains("choices") && j["choices"].is_array()) {
        for (const auto& c : j["choices"]) m.choices.push_back(c);
    }
    m.exposed = j.value("exposed", true);
    m.read_only = j.value("read_only", false);
    return m;
}

void VariableTable::set(const std::string& name, const std::string& expr) {
    for (auto& e : entries_) {
        if (e.first == name) {
            e.second = expr;
            return;
        }
    }
    entries_.emplace_back(name, expr);
}

bool VariableTable::set_meta(const std::string& name, VariableMeta meta) {
    if (!contains(name)) return false;
    meta_[name] = std::move(meta);
    return true;
}

bool VariableTable::remove(const std::string& name) {
    for (auto it = entries_.begin(); it != entries_.end(); ++it) {
        if (it->first == name) {
            entries_.erase(it);
            meta_.erase(name);
            return true;
        }
    }
    return false;
}

bool VariableTable::contains(const std::string& name) const {
    return get(name) != nullptr;
}

const std::string* VariableTable::get(const std::string& name) const {
    for (const auto& e : entries_) {
        if (e.first == name) return &e.second;
    }
    return nullptr;
}

const VariableMeta* VariableTable::meta(const std::string& name) const {
    auto it = meta_.find(name);
    if (it == meta_.end()) return nullptr;
    return &it->second;
}

VariableMeta* VariableTable::meta_mut(const std::string& name) {
    auto it = meta_.find(name);
    if (it == meta_.end()) return nullptr;
    return &it->second;
}

std::vector<std::string> extract_identifiers(const std::string& expr) {
    std::vector<std::string> names;
    std::set<std::string> seen;
    try {
        eval_with_lookup(strip_eq(expr), [&](const std::string& n) -> double {
            if (seen.insert(n).second) names.push_back(n);
            return 1.0;
        });
    } catch (const std::exception&) {
        // Still return names seen before the parse error.
    }
    return names;
}

bool VariableTable::expr_is_driven(const std::string& name) const {
    const std::string* expr = get(name);
    if (!expr) return false;
    for (const auto& id : extract_identifiers(*expr)) {
        if (id == name) continue;
        if (contains(id) || id.find('.') != std::string::npos) return true;
    }
    return false;
}

std::map<std::string, double> VariableTable::evaluate_with(
    const std::function<double(const std::string&)>& extra) const {
    std::map<std::string, double> cache;
    std::set<std::string> visiting;

    std::function<double(const std::string&)> eval_var =
        [&](const std::string& name) -> double {
        if (auto it = cache.find(name); it != cache.end()) return it->second;
        if (visiting.count(name))
            throw std::runtime_error("cyclic variable dependency: " + name);
        const std::string* expr = get(name);
        if (!expr) {
            if (extra) return extra(name);
            throw std::runtime_error("unknown variable: " + name);
        }

        visiting.insert(name);
        double v = eval_with_lookup(strip_eq(*expr), eval_var);
        visiting.erase(name);
        cache[name] = v;
        return v;
    };

    for (const auto& e : entries_) eval_var(e.first);
    return cache;
}

std::map<std::string, double> VariableTable::evaluate() const {
    return evaluate_with({});
}

json VariableTable::to_json() const {
    json j = json::object();
    for (const auto& e : entries_) {
        auto it = meta_.find(e.first);
        if (it == meta_.end() || !it->second.has_ui()) {
            j[e.first] = e.second;
            continue;
        }
        json obj = variable_meta_to_json(it->second);
        obj["expr"] = e.second;
        j[e.first] = std::move(obj);
    }
    return j;
}

VariableTable VariableTable::from_json(const json& j) {
    VariableTable t;
    if (j.is_null()) return t;
    if (!j.is_object()) throw std::runtime_error("variables: expected object");
    for (auto it = j.begin(); it != j.end(); ++it) {
        if (it.value().is_string()) {
            t.set(it.key(), it.value().get<std::string>());
        } else if (it.value().is_object()) {
            const json& o = it.value();
            std::string expr;
            if (o.contains("expr") && o["expr"].is_string())
                expr = o["expr"].get<std::string>();
            else if (o.contains("value") && o["value"].is_number())
                expr = std::to_string(o["value"].get<double>());
            else
                throw std::runtime_error("variables: object needs expr");
            t.set(it.key(), expr);
            VariableMeta m = variable_meta_from_json(o);
            if (m.has_ui()) t.set_meta(it.key(), std::move(m));
        } else if (it.value().is_number()) {
            t.set(it.key(), std::to_string(it.value().get<double>()));
        } else {
            throw std::runtime_error("variables: expression must be string");
        }
    }
    return t;
}

double eval_expression(const std::string& expr,
                       const std::map<std::string, double>& env) {
    return eval_with_lookup(strip_eq(expr), [&](const std::string& name) -> double {
        auto it = env.find(name);
        if (it == env.end()) throw std::runtime_error("unknown variable: " + name);
        return it->second;
    });
}

double json_number(const json& j, const std::map<std::string, double>& env, double def) {
    if (j.is_number()) {
        double v = j.get<double>();
        return std::isnan(v) ? def : v;
    }
    if (j.is_boolean()) return j.get<bool>() ? 1.0 : 0.0;
    if (j.is_null()) return def;
    if (j.is_string()) {
        const std::string& s = j.get_ref<const std::string&>();
        if (s.empty()) return def;
        try {
            double v = (s[0] == '=') ? eval_expression(s.substr(1), env) : eval_expression(s, env);
            return std::isnan(v) ? def : v;
        } catch (...) {
            return def;
        }
    }
    return def;
}

double num_param(const json& params, const char* key, double def,
                 const std::map<std::string, double>& env) {
    if (!key || !params.is_object() || !params.contains(key)) return def;
    const json& v = params.at(key);
    if (v.is_number()) {
        double n = v.get<double>();
        return std::isnan(n) ? def : n;
    }
    if (v.is_string()) {
        const std::string& s = v.get_ref<const std::string&>();
        if (!s.empty() && s[0] == '=') {
            double n = eval_expression(s.substr(1), env);
            return std::isnan(n) ? def : n;
        }
        auto parsed = parse_exact(s, env, ExactKind::Length);
        if (parsed.ok) return std::isnan(parsed.value) ? def : parsed.value;
        throw std::runtime_error(std::string("param '") + key + "': " + parsed.error);
    }
    throw std::runtime_error(std::string("param '") + key + "' is not numeric");
}

json resolve_params(json params, const std::map<std::string, double>& env) {
    resolve_value(params, env);
    return params;
}

}  // namespace sx
