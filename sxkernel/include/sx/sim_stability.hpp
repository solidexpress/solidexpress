#pragma once
// Gravity, COM, tip-over, rest poses. Kernel-only (no Godot types).

#include "sx/sim_types.hpp"

namespace sx {

class Document;

namespace sim {

StabilityReport analyze_stability(const Document& doc, const StabilityInput& in);

}  // namespace sim
}  // namespace sx
