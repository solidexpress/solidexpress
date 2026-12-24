#pragma once
// Canonical kernel topology query: select_rule(seeds, rule, params).
// Results are stable TopoRefs, deduplicated and ordered by quantized key.

#include <optional>
#include <string>
#include <vector>

#include "sx/result.hpp"
#include "sx/topo_ref.hpp"

namespace sx {

class Document;

enum class SelectRule {
    TangentConnected,
    Loop,
    Chain,
    EqualRadius,
    EqualLength,
    ParallelFaces,
    SameSizeFillet,
    HoleFaces,
    BoundedFaces,
    ConnectedToEndFace,
};

const char* to_string(SelectRule r);
std::optional<SelectRule> select_rule_from_string(const std::string& s);

struct SelectRuleParams {
    double tolerance = 1e-4;  // mm, or radians for angles via callers
    bool coplanar = false;
    bool same_normal = false;
    double diameter = -1.0;  // mm; <0 means match seed
    double radius = -1.0;
};

struct SelectRuleResult {
    OpResult status;
    std::vector<TopoRef> refs;
};

SelectRuleResult select_rule(const Document& doc, const std::vector<TopoRef>& seeds,
                             SelectRule rule, const SelectRuleParams& params = {});

// Rules that can run on this seed set, in enum order.
std::vector<SelectRule> valid_select_rules(const Document& doc,
                                           const std::vector<TopoRef>& seeds);

}  // namespace sx
