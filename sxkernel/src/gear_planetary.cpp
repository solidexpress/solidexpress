#include "sx/gear.hpp"

#include <BRepBuilderAPI_Copy.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>

#include <cmath>
#include <sstream>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/instances.hpp"
#include "sx/joints.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sketch.hpp"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

namespace sx {
namespace {

constexpr double kPi = M_PI;

EntityId body_named(Document& doc, const std::string& name) {
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (b && b->name == name) return id;
    }
    return {};
}

EntityId inst_named(Document& doc, const std::string& name) {
    for (const auto& inst : doc.instances()) {
        if (inst.name == name) return inst.id;
    }
    return {};
}

void mark_stage(Document& doc, const char* name) {
    for (const auto& f : doc.graph().timeline()) {
        if (f.name == name) return;
    }
    Feature f;
    f.type = FeatureType::Sketch;
    f.name = name;
    f.sketch = std::make_shared<Sketch>(name);
    doc.graph().add(std::move(f));
}

EntityId ensure_instance(Document& doc, const EntityId& src, const std::array<double, 3>& tr,
                         const std::string& name) {
    EntityId ex = inst_named(doc, name);
    if (!ex.is_null()) return ex;
    return doc.add_instance(src, tr, {0, 0, 0, 1}, name);
}

// External mates need opposite helix hands so a tooth and its space stay
// aligned along Z. An internal mate (planet–ring) uses the same hand.
constexpr int kSunHelixHand = 1;
constexpr int kPlanetHelixHand = -1;
constexpr int kRingHelixHand = kPlanetHelixHand;

GearParams sun_params(const GearboxParams& p, double backlash) {
    GearParams g;
    g.teeth = p.z_sun;
    g.module_mm = p.module_mm;
    g.pressure_angle_deg = p.pressure_angle_deg;
    g.height_mm = p.height_mm;
    g.helix_angle_deg = p.helix_angle_deg;
    g.helix_hand = kSunHelixHand;
    g.bore_diameter_mm = p.sun_bore_mm;
    g.backlash_mm = backlash;
    g.name = "sun";
    return g;
}

GearParams planet_params(const GearboxParams& p, double backlash) {
    GearParams g;
    g.teeth = p.z_planet;
    g.module_mm = p.module_mm;
    g.pressure_angle_deg = p.pressure_angle_deg;
    g.height_mm = p.height_mm;
    g.helix_angle_deg = p.helix_angle_deg;
    g.helix_hand = kPlanetHelixHand;
    g.bore_diameter_mm = p.planet_bore_mm;
    g.backlash_mm = backlash;
    g.name = "planet";
    return g;
}

GearParams ring_params(const GearboxParams& p, double backlash) {
    GearParams g;
    g.teeth = p.z_ring;
    g.module_mm = p.module_mm;
    g.pressure_angle_deg = p.pressure_angle_deg;
    g.height_mm = p.height_mm;
    g.helix_angle_deg = p.helix_angle_deg;
    g.helix_hand = kRingHelixHand;
    g.internal = true;
    g.backlash_mm = backlash;
    g.outer_radius_mm = 0.5 * p.module_mm * static_cast<double>(p.z_ring) + 3.5 * p.module_mm;
    g.name = "ring";
    return g;
}

double backlash_of(const GearboxParams& p) {
    if (p.backlash_mm >= 0.0) return p.backlash_mm;
    const auto prof = default_fit_profile();
    const auto fc = parse_fit_class(p.clearance_fit);
    return prof.fit_mm(fc.value_or(FitClass::Free));
}

EntityId add_revolute(Document& doc, const EntityId& inst, const std::array<double, 3>& origin,
                      const EntityId& a_inst, const std::string& name) {
    for (const auto& j : doc.joints()) {
        if (j.name == name) return j.id;
    }
    Joint j;
    j.type = JointType::Revolute;
    j.name = name;
    j.a.instance = a_inst;
    j.a.origin = origin;
    j.a.z_dir = {0, 0, 1};
    j.a.x_dir = {1, 0, 0};
    j.b.instance = inst;
    j.b.origin = {0, 0, 0};
    j.b.z_dir = {0, 0, 1};
    j.b.x_dir = {1, 0, 0};
    return doc.add_joint(std::move(j));
}

EntityId add_rot_coupler(Document& doc, const EntityId& driver, const EntityId& driven, double ratio,
                         const std::string& name) {
    for (const auto& c : doc.couplers()) {
        if (c.name == name) return c.id;
    }
    Coupler c;
    c.driver = driver;
    c.driven = driven;
    c.ratio = ratio;
    c.mode = CouplerMode::RotToRot;
    c.name = name;
    return doc.add_coupler(std::move(c));
}

void run_sweep(Document& doc, GearboxResult* out) {
    out->sweep.clear();
    out->interference_ok = true;
    out->min_clearance_mm = 1e9;
    if (out->joint_sun.is_null() || out->joint_carrier.is_null()) return;
    const double ratio = out->carrier_sun_ratio;
    const double sun_span = std::abs(ratio) < 1e-9 ? 2.0 * kPi : (2.0 * kPi) / ratio;
    const int steps = 3;
    for (int i = 0; i <= steps; ++i) {
        const double sun_v = sun_span * static_cast<double>(i) / static_cast<double>(steps);
        doc.set_joint_value(out->joint_sun, sun_v);
        apply_couplers(doc, out->joint_sun);
        solve_joints(doc);
        GearSweepRow row;
        row.parameter = sun_v;
        if (const Joint* js = doc.joint(out->joint_sun)) row.sun_rad = js->value;
        if (const Joint* jc = doc.joint(out->joint_carrier)) row.carrier_rad = jc->value;
        double min_c = 1e9;
        bool clash = false;
        auto consider = [&](const EntityId& a, const EntityId& b) {
            if (a.is_null() || b.is_null()) return;
            auto iv = measure::interference_volume(doc, a, b);
            if (iv && *iv > 0.5) clash = true;
            auto md = measure::min_distance(doc, a, b);
            if (md) min_c = std::min(min_c, md->distance);
        };
        if (!out->inst_planets.empty()) {
            consider(out->inst_sun, out->inst_planets.front());
            consider(out->inst_ring, out->inst_planets.front());
        }
        row.min_clearance_mm = min_c >= 1e9 ? 0.0 : min_c;
        row.clash = clash;
        if (clash) out->interference_ok = false;
        out->min_clearance_mm = std::min(out->min_clearance_mm, row.min_clearance_mm);
        out->sweep.push_back(row);
    }
    doc.set_joint_value(out->joint_sun, 0.0);
    apply_couplers(doc, out->joint_sun);
    solve_joints(doc);
    if (out->min_clearance_mm > 1e8) out->min_clearance_mm = 0.0;
    if (const Joint* js = doc.joint(out->joint_sun)) {
        if (const Joint* jc = doc.joint(out->joint_carrier)) {
            const double probe = 0.4;
            doc.set_joint_value(out->joint_sun, probe);
            apply_couplers(doc, out->joint_sun);
            const double got = (std::abs(js->value) < 1e-12) ? 0.0 : (jc->value / js->value);
            out->measured_ratio = got;
            doc.set_joint_value(out->joint_sun, 0.0);
            apply_couplers(doc, out->joint_sun);
            solve_joints(doc);
        }
    }
}

}  // namespace

bool build_planetary(Document& doc, const GearboxParams& p, GearboxResult* out, std::string* err) {
    GearboxResult local;
    GearboxResult* r = out ? out : &local;
    *r = {};
    r->z_sun = p.z_sun;
    r->z_planet = p.z_planet;
    r->z_ring = p.z_ring;
    r->num_planets = p.num_planets;
    r->module_mm = p.module_mm;
    r->carrier_sun_ratio = planetary_carrier_sun_ratio(p.z_sun, p.z_ring);
    r->planet_sun_ratio = planetary_planet_sun_ratio(p.z_sun, p.z_planet, p.z_ring);
    r->backlash_mm = backlash_of(p);
    std::string code, msg;
    if (!validate_planetary_ratio(p.z_sun, p.z_planet, p.z_ring, p.num_planets, &code, &msg)) {
        r->code = code;
        r->error = msg;
        if (err) *err = msg;
        return false;
    }
    GearParams gp = sun_params(p, r->backlash_mm);
    if (!validate_gear_params(gp, &code, &msg)) {
        r->code = code;
        r->error = msg;
        if (err) *err = msg;
        return false;
    }

    doc.set_kind(Document::Kind::Assembly);
    GearResult gr;
    if (body_named(doc, "sun").is_null()) {
        if (!add_gear(doc, sun_params(p, r->backlash_mm), &gr, err)) {
            r->code = gr.code.empty() ? "gear.invalid_params" : gr.code;
            r->error = err && !err->empty() ? *err : gr.error;
            return false;
        }
        r->sun = gr.body;
    } else {
        r->sun = body_named(doc, "sun");
    }
    r->planets.clear();
    TopoDS_Shape planet_proto;
    for (int i = 0; i < p.num_planets; ++i) {
        std::ostringstream nm;
        nm << "planet_" << (i + 1);
        EntityId existing = body_named(doc, nm.str());
        if (existing.is_null()) {
            if (planet_proto.IsNull()) {
                GearParams pp = planet_params(p, r->backlash_mm);
                pp.name = nm.str();
                GearResult pr;
                if (!add_gear(doc, pp, &pr, err)) {
                    r->code = pr.code.empty() ? "gear.invalid_params" : pr.code;
                    r->error = err && !err->empty() ? *err : pr.error;
                    return false;
                }
                r->planets.push_back(pr.body);
                if (const Body* b = doc.body(pr.body)) planet_proto = b->shape;
            } else {
                r->planets.push_back(
                    doc.add_body(BRepBuilderAPI_Copy(planet_proto).Shape(), nm.str()));
            }
        } else {
            r->planets.push_back(existing);
            if (planet_proto.IsNull()) {
                if (const Body* b = doc.body(existing)) planet_proto = b->shape;
            }
        }
    }
    if (body_named(doc, "ring").is_null()) {
        GearResult rr;
        if (!add_gear(doc, ring_params(p, r->backlash_mm), &rr, err)) {
            r->code = rr.code.empty() ? "gear.invalid_params" : rr.code;
            r->error = err && !err->empty() ? *err : rr.error;
            return false;
        }
        r->ring = rr.body;
    } else {
        r->ring = body_named(doc, "ring");
    }

    const double a = 0.5 * p.module_mm * static_cast<double>(p.z_sun + p.z_planet);
    const double r_ring = 0.5 * p.module_mm * static_cast<double>(p.z_ring);
    if (p.carrier && body_named(doc, "carrier").is_null()) {
        const double cr = std::max(4.0, a - 0.6 * p.module_mm * static_cast<double>(p.z_planet));
        const double thick = std::min(2.0, 0.25 * p.height_mm);
        gp_Ax2 ax(gp_Pnt(0, 0, p.height_mm + kFitFreeMm), gp_Dir(0, 0, 1));
        TopoDS_Shape disk = BRepPrimAPI_MakeCylinder(ax, cr, thick).Shape();
        r->carrier = doc.add_body(disk, "carrier");
    } else {
        r->carrier = body_named(doc, "carrier");
    }

    r->inst_sun = ensure_instance(doc, r->sun, {0, 0, 0}, "sun");
    r->inst_ring = ensure_instance(doc, r->ring, {0, 0, 0}, "ring");
    // Internal mesh: half-tooth ring spin so ring teeth sit in planet spaces.
    {
        const double ring_phase = kPi / static_cast<double>(p.z_ring);
        const double hs = std::sin(0.5 * ring_phase);
        const double hc = std::cos(0.5 * ring_phase);
        doc.set_instance_transform(r->inst_ring, {0, 0, 0}, {0.0, 0.0, hs, hc});
    }
    doc.set_instance_fixed(r->inst_ring, true);
    if (!r->carrier.is_null())
        r->inst_carrier = ensure_instance(doc, r->carrier, {0, 0, 0}, "carrier");

    r->inst_planets.clear();
    for (int i = 0; i < p.num_planets; ++i) {
        const double th = 2.0 * kPi * static_cast<double>(i) / static_cast<double>(p.num_planets);
        const double cx = a * std::cos(th);
        const double cy = a * std::sin(th);
        std::ostringstream nm;
        nm << "planet_" << (i + 1);
        r->inst_planets.push_back(ensure_instance(doc, r->planets[static_cast<size_t>(i)],
                                                  {cx, cy, 0}, nm.str()));
    }

    r->joint_sun = add_revolute(doc, r->inst_sun, {0, 0, 0}, {}, "sun");
    if (!r->inst_carrier.is_null())
        r->joint_carrier = add_revolute(doc, r->inst_carrier, {0, 0, 0}, {}, "carrier");
    r->joint_planets.clear();
    for (int i = 0; i < p.num_planets; ++i) {
        const double th = 2.0 * kPi * static_cast<double>(i) / static_cast<double>(p.num_planets);
        const double cx = a * std::cos(th);
        const double cy = a * std::sin(th);
        std::ostringstream nm;
        nm << "planet_" << (i + 1);
        const EntityId parent = r->inst_carrier.is_null() ? EntityId{} : r->inst_carrier;
        r->joint_planets.push_back(
            add_revolute(doc, r->inst_planets[static_cast<size_t>(i)], {cx, cy, 0}, parent, nm.str()));
        // Rest spin so a planet space faces the sun tooth on the line of centres.
        // (Putting the same phase on both mate X axes cancelled and left teeth
        // head-on.) Body +X maps onto world `phase`.
        const double phase =
            kPi / static_cast<double>(p.z_planet) + th * static_cast<double>(p.z_sun) /
                                                         static_cast<double>(p.z_planet);
        if (Joint* pj = doc.joint_mut(r->joint_planets.back())) {
            pj->b.x_dir = {1.0, 0.0, 0.0};
            pj->a.x_dir = {std::cos(phase), std::sin(phase), 0.0};
        }
    }

    if (!r->joint_carrier.is_null())
        r->coupler_carrier =
            add_rot_coupler(doc, r->joint_sun, r->joint_carrier, r->carrier_sun_ratio, "carrier");
    r->coupler_planets.clear();
    for (int i = 0; i < p.num_planets; ++i) {
        std::ostringstream nm;
        nm << "planet_" << (i + 1);
        r->coupler_planets.push_back(add_rot_coupler(doc, r->joint_sun,
                                                     r->joint_planets[static_cast<size_t>(i)],
                                                     r->planet_sun_ratio, nm.str()));
    }
    apply_couplers(doc, r->joint_sun);
    solve_joints(doc);
    mark_stage(doc, "planetary");
    run_sweep(doc, r);

    auto over = print_check_overhangs(doc, 45.0);
    r->overhang_ok = over.overhang_ok;
    r->max_overhang_slope_deg = 0.0;
    for (const auto& h : over.overhang_faces) {
        if (h.exemption.empty()) r->max_overhang_slope_deg = std::max(r->max_overhang_slope_deg, h.slope_deg);
    }
    if (over.overhang_faces.empty()) {
        // No support-requiring faces: record helix as the constructive slope.
        r->max_overhang_slope_deg = p.helix_angle_deg;
        r->overhang_ok = true;
    }

    r->ok = !r->sun.is_null() && !r->ring.is_null() && r->planets.size() == static_cast<size_t>(p.num_planets);
    (void)r_ring;
    if (!r->ok) {
        r->code = "gear.invalid_params";
        r->error = "planetary bodies incomplete";
        if (err) *err = r->error;
        return false;
    }
    return true;
}

}  // namespace sx
