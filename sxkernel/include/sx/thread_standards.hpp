#pragma once
// ISO metric (coarse/fine) and UNC/UNF thread designation lookup.
// Converts strings like "M8x1.25" or "1/4-20 UNC" into numeric ThreadSpec
// parameters for the modeled Thread feature.

#include <optional>
#include <string>
#include <vector>

namespace sx {

enum class ThreadForm { Iso60, Trapezoidal };

struct ThreadSpec {
    std::string designation;   // "M8", "M8x1.0", "1/4-20 UNC", "Tr12x3"
    double major_diameter_mm;  // nominal major diameter in mm (bolt d)
    double pitch_mm;           // thread pitch in mm (for UNC/UNF: 25.4 / TPI)
    bool internal;             // caller sets; table entries default false
    ThreadForm form = ThreadForm::Iso60;
    double included_angle_deg = 60.0;
    double nut_major_mm = 0.0;  // D4 (0 → derived)
    double nut_minor_mm = 0.0;  // D1 (0 → derived)
    double crest_clearance_mm = 0.0;  // ac, radial

    // ISO 60° V-thread or trapezoidal helpers.
    double minor_diameter_mm() const;  // bolt/nut minor
    double thread_depth_mm() const;
};

// Case-insensitive lookup. Accepts "M8" (coarse default), "M8x1" / "M8x1.0"
// (fine), and imperial "1/4-20", "1/4-20 UNC", "#10-32 UNF" forms.
// Returns std::nullopt for unknown designations.
std::optional<ThreadSpec> find_thread(const std::string& designation);

// All table entries, for populating a UI dropdown.
const std::vector<ThreadSpec>& thread_table();

}  // namespace sx
