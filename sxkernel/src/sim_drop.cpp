#include "sx/sim_drop.hpp"

#include <algorithm>
#include <array>

#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/materials.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/tessellate.hpp"

namespace sx::sim {

DropPayload drop_payload(const Document& doc, const DropInput& in) {
    DropPayload out;
    out.height_mm = in.height_mm;
    out.note = "V-HACD/CoACD decomposition is a Stage B follow-up";
    StabilityInput sin;
    sin.bodies = in.bodies;
    sin.frame = in.frame;
    auto stab = analyze_stability(doc, sin);
    out.critical_accel_g = stab.critical_accel_g;

    auto bodies = in.bodies;
    if (bodies.empty()) bodies = doc.body_ids();
    const PrintSetup& ps = doc.print_setup();
    const double lin = std::max(0.05, ps.mesh_linear);
    const double ang = std::max(0.05, ps.mesh_angular);

    auto add = [&](const EntityId& bid, const Instance* inst) {
        const Body* b = doc.body(bid);
        if (!b) return;
        auto mp = measure::mass_properties(doc, bid);
        if (!mp) return;
        double dens = 1.0;
        if (auto m = materials::find(b->material)) dens = m->density_g_cm3;
        DropBody db;
        db.id = inst ? inst->id : bid;
        db.mass_g = mass_g_from_mm3(mp->volume, dens);
        db.com = vec3_from(mp->center_of_mass);
        const double scale = dens / 1000.0;
        for (int i = 0; i < 9; ++i)
            db.inertia[static_cast<size_t>(i)] = mp->inertia[static_cast<size_t>(i)] * scale;
        PrintTriMesh mesh = tessellate_print(doc, bid, lin, ang);
        db.vertices_mm = mesh.positions;
        if (inst) {
            const gp_Trsf t = transform_of(*inst);
            gp_Pnt c(db.com.x, db.com.y, db.com.z);
            c.Transform(t);
            db.com = {c.X(), c.Y(), c.Z()};
            for (size_t i = 0; i + 2 < db.vertices_mm.size(); i += 3) {
                gp_Pnt p(db.vertices_mm[i], db.vertices_mm[i + 1], db.vertices_mm[i + 2]);
                p.Transform(t);
                db.vertices_mm[i] = p.X();
                db.vertices_mm[i + 1] = p.Y();
                db.vertices_mm[i + 2] = p.Z();
            }
        }
        if (in.frame == Frame::Print) {
            auto rotp = [&](double x, double y, double z) {
                return std::array<double, 3>{ps.rot[0] * x + ps.rot[1] * y + ps.rot[2] * z,
                                             ps.rot[3] * x + ps.rot[4] * y + ps.rot[5] * z,
                                             ps.rot[6] * x + ps.rot[7] * y + ps.rot[8] * z};
            };
            auto c = rotp(db.com.x, db.com.y, db.com.z);
            db.com = {c[0], c[1], c[2]};
            for (size_t i = 0; i + 2 < db.vertices_mm.size(); i += 3) {
                auto p = rotp(db.vertices_mm[i], db.vertices_mm[i + 1], db.vertices_mm[i + 2]);
                db.vertices_mm[i] = p[0];
                db.vertices_mm[i + 1] = p[1];
                db.vertices_mm[i + 2] = p[2];
            }
        }
        out.parts.push_back(std::move(db));
    };

    if (doc.instances().empty()) {
        for (const auto& bid : bodies) add(bid, nullptr);
    } else {
        for (const auto& inst : doc.instances()) add(inst.source_body, &inst);
    }
    return out;
}

}  // namespace sx::sim
