#pragma once
// Silent boolean / splitter fuzz is 1e-6 × model size (bbox diagonal).
// Absolute 0.05 mm (or inch, or metre) is wrong across unit systems.
// Retries above the silent cap must be reported as a warning.

#include <algorithm>
#include <cmath>
#include <vector>

#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>
#include <TopoDS_Shape.hxx>

namespace sx {

inline double shape_bbox_diag(const TopoDS_Shape& s) {
    if (s.IsNull()) return 0.0;
    Bnd_Box box;
    BRepBndLib::Add(s, box);
    if (box.IsVoid()) return 0.0;
    double x0, y0, z0, x1, y1, z1;
    box.Get(x0, y0, z0, x1, y1, z1);
    return std::hypot(x1 - x0, std::hypot(y1 - y0, z1 - z0));
}

inline double bounded_fuzzy(double model_size) {
    if (!std::isfinite(model_size) || model_size <= 0.0) return 1.0e-6;
    return 1.0e-6 * model_size;
}

inline double bounded_fuzzy(const TopoDS_Shape& s) { return bounded_fuzzy(shape_bbox_diag(s)); }

inline double bounded_fuzzy(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    return bounded_fuzzy(std::max(shape_bbox_diag(a), shape_bbox_diag(b)));
}

inline bool fuzzy_is_silent(double fuzzy, double model_size) {
    return fuzzy <= bounded_fuzzy(model_size) * (1.0 + 1.0e-12);
}

// 0, silent cap, then 1e-5 / 1e-4 / 1e-3 × size (those last three are warnings).
inline std::vector<double> fuzzy_ladder(double model_size) {
    const double size = (std::isfinite(model_size) && model_size > 0.0) ? model_size : 1.0;
    const double silent = bounded_fuzzy(size);
    std::vector<double> out{0.0};
    if (silent > 0.0) out.push_back(silent);
    for (double s : {1.0e-5, 1.0e-4, 1.0e-3}) {
        const double f = s * size;
        if (f > silent * 1.01) out.push_back(f);
    }
    return out;
}

inline std::vector<double> fuzzy_ladder(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    return fuzzy_ladder(std::max(shape_bbox_diag(a), shape_bbox_diag(b)));
}

}  // namespace sx
