#pragma once
// Parameter sheet: user variables, auto-surfaced model parameters, schema,
// promote-to-variable, batch apply, and headless customize render.

#include <nlohmann/json.hpp>

#include <array>
#include <map>
#include <optional>
#include <string>
#include <vector>

#include "sx/result.hpp"
#include "sx/variables.hpp"

namespace sx {

class Document;
class FeatureGraph;
class Sketch;

struct ParameterRecord {
    std::string key;          // "w", "Extrude1.distance", "Sketch1.D1"
    std::string kind;         // "user" | "feature" | "constraint"
    std::string feature_id;
    std::string feature_name;
    std::string param;        // "distance", "D1", …
    std::string expr;
    double value = 0.0;
    bool driving = true;
    bool weak = false;
    bool exposed = true;
    bool read_only = false;
    VariableMeta meta;
};

// Fusion-style stem: Extrude1, Sketch1, Fillet1, LinearPattern1, …
std::string canonical_feature_stem(const FeatureGraph& g, size_t index);

std::vector<ParameterRecord> list_all_parameters(const FeatureGraph& g);

// Combined env: user vars + feature params + sketch dims, with cycle detection.
std::map<std::string, double> evaluate_all_parameters(const FeatureGraph& g);

nlohmann::json parameter_schema(const FeatureGraph& g, const Document* doc = nullptr);

struct PromoteResult {
    bool ok = false;
    std::string error;
    std::string variable;
    std::string bound_key;
};

PromoteResult promote_to_variable(FeatureGraph& g, const std::string& model_key,
                                  const std::string& user_name);

// Set a timeline or sketch-dim model parameter (inline sheet edit).
bool set_model_parameter(FeatureGraph& g, const std::string& model_key,
                         const std::string& expr, std::string* err = nullptr);

struct ParamBatchResult {
    bool ok = false;
    int exit_code = 0;  // 0 ok, 2 invalid input, 3 rebuild failure
    std::string error;
    std::vector<std::string> warnings;
    std::map<std::string, double> resolved;
    OpResult solver;
    nlohmann::json print_checks = nlohmann::json::object();
    std::array<double, 6> bbox_mm{0, 0, 0, 0, 0, 0};
    double volume_mm3 = 0.0;
    double mass_g = 0.0;
    nlohmann::json extra = nlohmann::json::object();
};

// Validate overrides against bounds/choices; apply atomically; optional regen.
ParamBatchResult apply_parameter_batch(Document& doc,
                                       const std::map<std::string, std::string>& overrides,
                                       bool regenerate);

nlohmann::json configurations_report(const Document& doc);

struct CustomizeRenderResult {
    int exit_code = 1;
    nlohmann::json json = nlohmann::json::object();
};

nlohmann::json emit_customize_schema(const Document& doc);
CustomizeRenderResult customize_render(Document& doc, const nlohmann::json& params,
                                       const std::string& out_path);

int run_customize_cli(int argc, char** argv);

// Resolve =expr dims, solve, and record Inconsistent/Redundant/Didn't converge
// on the graph. Fails the rebuild when a driving expression dim does not solve.
bool rebuild_sketch_with_diagnostics(Sketch& sketch, const std::map<std::string, double>& env,
                                     FeatureGraph& graph, std::string* err);

}  // namespace sx
