#pragma once
// Closed-form checks: simcore beam / Lamé + fea.cpp oracle.

#include "sx/sim_types.hpp"

namespace sx {

class Document;

namespace sim {

QuickReport cantilever_check(double force_n, double length_mm, double e_mpa, double width_mm,
                             double thickness_mm, double nu = 0.3);
QuickReport hoop_check(double pressure_mpa, double radius_mm, double thickness_mm,
                       double yield_mpa = 0.0);
QuickReport beam_deflection_check(double force_n, double length_mm, double e_mpa, double i_mm4);

QuickReport cantilever_for_body(const Document& doc, const EntityId& body, double force_n);

}  // namespace sim
}  // namespace sx
