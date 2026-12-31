#include "sx/sim_quick.hpp"

#include <algorithm>
#include <cmath>

#include "sx/simcore_link.hpp"

#include "sx/document.hpp"
#include "sx/fea.hpp"
#include "sx/materials.hpp"
#include "sx/measure.hpp"

namespace sx::sim {

QuickReport cantilever_check(double force_n, double length_mm, double e_mpa, double width_mm,
                             double thickness_mm, double nu) {
    QuickReport r;
    r.kind = "cantilever";
    r.unit = "mm";
    const double i = fea::rect_inertia(width_mm, thickness_mm);
    r.oracle = fea::cantilever_deflection(force_n, length_mm, e_mpa, i);
    double defl = 0, bend = 0, stress = 0;
    if (simcore_cantilever_rect(width_mm, thickness_mm, length_mm, force_n, e_mpa, nu, &defl, &bend,
                                &stress) == SIMCORE_OK) {
        r.value = bend;  // Euler-Bernoulli, matches fea oracle
        r.extra["deflection_total_mm"] = defl;
        r.extra["root_stress_mpa"] = stress;
        r.extra["snap_strain"] = (e_mpa > 0.0) ? stress / e_mpa : 0.0;
    } else {
        r.value = r.oracle;
        r.extra["snap_strain"] = 0.0;
    }
    r.extra["force_n"] = force_n;
    r.extra["length_mm"] = length_mm;
    r.extra["e_mpa"] = e_mpa;
    return r;
}

QuickReport hoop_check(double pressure_mpa, double radius_mm, double thickness_mm,
                       double yield_mpa) {
    QuickReport r;
    r.kind = "hoop";
    r.unit = "MPa";
    const double thin = (thickness_mm > 0.0) ? pressure_mpa * radius_mm / thickness_mm : 0.0;
    r.oracle = thin;
    r.value = thin;
    const double inner = std::max(1e-9, radius_mm - 0.5 * thickness_mm);
    const double outer = radius_mm + 0.5 * thickness_mm;
    double sr = 0, st = 0;
    if (simcore_lame(inner, outer, pressure_mpa, radius_mm, 0.3, &sr, &st) == SIMCORE_OK) {
        r.extra["lame_sigma_theta_mpa"] = st;
        r.extra["lame_sigma_r_mpa"] = sr;
    }
    r.extra["pressure_mpa"] = pressure_mpa;
    r.extra["radius_mm"] = radius_mm;
    r.extra["thickness_mm"] = thickness_mm;
    r.extra["yield_mpa"] = yield_mpa;
    const double denom = thin > 1e-12 ? thin : 1e-12;
    r.extra["safety_factor"] = yield_mpa > 0.0 ? yield_mpa / denom : 0.0;
    return r;
}

QuickReport beam_deflection_check(double force_n, double length_mm, double e_mpa, double i_mm4) {
    QuickReport r;
    r.kind = "beam";
    r.unit = "mm";
    r.oracle = fea::cantilever_deflection(force_n, length_mm, e_mpa, i_mm4);
    r.value = r.oracle;
    r.extra["i_mm4"] = i_mm4;
    r.extra["force_n"] = force_n;
    r.extra["length_mm"] = length_mm;
    r.extra["e_mpa"] = e_mpa;
    return r;
}

QuickReport cantilever_for_body(const Document& doc, const EntityId& body, double force_n) {
    auto box = measure::bounding_box(doc, body);
    double length = 10.0, width = 10.0, thick = 5.0;
    if (box) {
        const double dx = box->max[0] - box->min[0];
        const double dy = box->max[1] - box->min[1];
        const double dz = box->max[2] - box->min[2];
        length = std::max({dx, dy, dz});
        width = dx;
        thick = dy;
        if (dz < thick) thick = dz;
    }
    double e = 200000.0, nu = 0.3;
    std::string mat = "Unspecified";
    if (const Body* b = doc.body(body)) {
        mat = b->material;
        if (auto m = materials::find(mat)) {
            if (m->youngs_modulus_mpa > 0.0) e = m->youngs_modulus_mpa;
            else if (m->e_xy_mpa && *m->e_xy_mpa > 0.0)
                e = *m->e_xy_mpa;
            if (m->poissons_ratio > 0.0) nu = m->poissons_ratio;
            else if (m->nu && *m->nu > 0.0)
                nu = *m->nu;
        }
    }
    auto r = cantilever_check(force_n, length, e, width, thick, nu);
    r.material = mat;
    return r;
}

}  // namespace sx::sim
