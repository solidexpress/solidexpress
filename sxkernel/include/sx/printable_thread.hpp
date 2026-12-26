#pragma once
// Printable modeled threads: ISO 60° V and trapezoidal 30° (Tr), internal and
// external, truncated/flat crests, named PrinterFitProfile opening on the nut,
// 0.5 × 45° lead-in chamfers, optional bed flats.

#include <string>

#include <TopoDS_Shape.hxx>
#include <gp_Ax2.hxx>

#include "sx/thread_standards.hpp"

namespace sx {

class Document;

struct PrintableThreadParams {
    gp_Ax2 axis;
    double major_diameter_mm = 12.0;
    double pitch_mm = 3.0;
    double turns = 4.0;
    ThreadForm form = ThreadForm::Trapezoidal;
    bool internal = false;
    // Per-side radial opening added to the nut (internal) major. Named fit
    // from PrinterFitProfile is resolved by the caller.
    double fit_mm = 0.0;
    double nut_major_mm = 0.0;  // D4; 0 → major + 2*fit_mm
    double nut_minor_mm = 0.0;  // D1; 0 → major − P (H1 = 0.5 P)
    double chamfer_mm = 0.5;
    double chamfer_angle_deg = 45.0;
    bool bed_flats = false;
    double bed_flat_mm = 0.4;
    bool left_handed = false;
    // Prefer a true helix PipeShell; lathe rings are the fallback if the
    // helix self-intersects or MakePipeShell fails.
    bool helical = true;
};

PrintableThreadParams params_from_spec(const ThreadSpec& spec, const gp_Ax2& axis, double turns,
                                       bool internal, double fit_mm);

TopoDS_Shape printable_thread_cutter(const PrintableThreadParams& p);

// Cuts the thread (and optional chamfers / bed flats) into `target`.
bool cut_printable_thread(TopoDS_Shape& target, const PrintableThreadParams& p, std::string* err);

}  // namespace sx
