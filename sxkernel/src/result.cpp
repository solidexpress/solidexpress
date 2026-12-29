#include "sx/result.hpp"
#include "sx/solver.hpp"

namespace sx {

const char* to_string(ResultState s) {
    switch (s) {
        case ResultState::Okay:
            return "Okay";
        case ResultState::Inconsistent:
            return "Inconsistent";
        case ResultState::DidntConverge:
            return "Didn't converge";
        case ResultState::Redundant:
            return "Redundant";
        case ResultState::TooManyUnknowns:
            return "Too many unknowns";
    }
    return "Didn't converge";
}

static nlohmann::json ids_json(const std::vector<EntityId>& ids) {
    nlohmann::json a = nlohmann::json::array();
    for (const auto& id : ids) a.push_back(id.str());
    return a;
}

nlohmann::json OpResult::to_json() const {
    nlohmann::json j;
    j["state"] = to_string(state);
    j["ids"] = ids_json(ids);
    j["message"] = message;
    j["code"] = code;
    j["solver"] = solver;
    return j;
}

nlohmann::json SolveResult::to_json() const {
    nlohmann::json j = OpResult::to_json();
    const char* st = "failed";
    if (status == SolveStatus::Success) st = "success";
    else if (status == SolveStatus::Converged) st = "converged";
    j["status"] = st;
    j["dofs"] = dofs;
    j["residual"] = residual;
    j["conflicting"] = ids_json(conflicting);
    j["redundant"] = ids_json(redundant);
    return j;
}

}  // namespace sx
