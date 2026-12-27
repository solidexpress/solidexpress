#pragma once
// Convex print-mesh payload for the Jolt drop preview. No decomposition.

#include "sx/sim_stability.hpp"
#include "sx/sim_types.hpp"

namespace sx {

class Document;

namespace sim {

DropPayload drop_payload(const Document& doc, const DropInput& in);

}  // namespace sim
}  // namespace sx
