#pragma once
// Named kernel result: what failed (ids) and why (state). Pure C++ + to_json.
// F3 diagnostics UI consumes this; this pass only produces the data.

#include <nlohmann/json.hpp>

#include <string>
#include <vector>

#include "sx/ids.hpp"

namespace sx {

enum class ResultState {
    Okay,
    Inconsistent,
    DidntConverge,
    Redundant,
    TooManyUnknowns,
};

const char* to_string(ResultState s);

struct OpResult {
    ResultState state = ResultState::Okay;
    std::vector<EntityId> ids;
    std::string message;
    std::string code;    // stable refusal token (split.no_intersection, …)
    std::string solver;  // "DogLeg" / "LevenbergMarquardt" for solves; else empty

    bool ok() const { return state == ResultState::Okay; }
    nlohmann::json to_json() const;
};

}  // namespace sx
