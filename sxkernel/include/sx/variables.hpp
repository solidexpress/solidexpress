#pragma once
// Global variables / equations table: named expressions that feature params
// can reference (SolidWorks-style equations).
//
// Grammar lives in exact_value.hpp (one parser for variables, dims, and fields).

#include <nlohmann/json.hpp>

#include <functional>
#include <map>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace sx {

struct VariableMeta {
    std::string label;
    std::string description;
    std::string group;
    std::string unit;
    std::optional<double> min;
    std::optional<double> max;
    std::optional<double> step;
    std::vector<nlohmann::json> choices;
    bool exposed = true;
    bool read_only = false;

    bool has_ui() const {
        return !label.empty() || !description.empty() || !group.empty() || !unit.empty() ||
               min.has_value() || max.has_value() || step.has_value() || !choices.empty() ||
               !exposed || read_only;
    }
};

nlohmann::json variable_meta_to_json(const VariableMeta& m);
VariableMeta variable_meta_from_json(const nlohmann::json& j);

class VariableTable {
public:
    void set(const std::string& name, const std::string& expr);
    bool set_meta(const std::string& name, VariableMeta meta);
    bool remove(const std::string& name);
    bool contains(const std::string& name) const;
    // nullptr if missing
    const std::string* get(const std::string& name) const;
    const VariableMeta* meta(const std::string& name) const;
    VariableMeta* meta_mut(const std::string& name);
    const std::vector<std::pair<std::string, std::string>>& entries() const {
        return entries_;
    }

    // Resolve all variables. Throws std::runtime_error on parse error,
    // missing reference, or cycle.
    std::map<std::string, double> evaluate() const;
    std::map<std::string, double> evaluate_with(
        const std::function<double(const std::string&)>& extra) const;

    // True when `expr` references another variable or a dotted model param.
    bool expr_is_driven(const std::string& name) const;

    nlohmann::json to_json() const;
    static VariableTable from_json(const nlohmann::json& j);

private:
    // Insertion-ordered name -> expression.
    std::vector<std::pair<std::string, std::string>> entries_;
    std::map<std::string, VariableMeta> meta_;
};

std::vector<std::string> extract_identifiers(const std::string& expr);

// Evaluate a single expression against an already-resolved environment.
double eval_expression(const std::string& expr,
                       const std::map<std::string, double>& env);

// Read a numeric feature param. Accepted forms:
// - plain JSON number
// - string starting with '=' evaluated as an expression against `env`
// - typed number / unit / fraction / expression (parse_exact, length → mm)
double num_param(const nlohmann::json& params, const char* key, double def,
                 const std::map<std::string, double>& env);

// Number / bool / "=" formula string. Objects and other types yield `def`.
double json_number(const nlohmann::json& j, const std::map<std::string, double>& env,
                   double def = 0.0);

// Deep-copy `params`, replacing every string value that starts with '=' with
// its evaluated numeric result.
nlohmann::json resolve_params(nlohmann::json params,
                              const std::map<std::string, double>& env);

}  // namespace sx
