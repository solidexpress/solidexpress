#pragma once
// Motion study over AKI. No second motion engine.

#include "sx/sim_types.hpp"

namespace sx {

class Document;

namespace sim {

struct MotionInput {
    EntityId joint;
    double from = 0.0;
    double to = 0.0;
    int steps = 24;
};

MotionReport run_motion(const Document& doc, const MotionInput& in);

}  // namespace sim
}  // namespace sx
