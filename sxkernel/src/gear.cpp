#include "sx/gear.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepGProp.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepTools.hxx>
#include <GProp_GProps.hxx>
#include <ShapeFix_Shape.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <vector>

#include "sx/document.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

namespace sx {
namespace {

constexpr double kPi = M_PI;

gp_Pnt rot2(const gp_Pnt& p, double a) {
    const double c = std::cos(a), s = std::sin(a);
    return {p.X() * c - p.Y() * s, p.X() * s + p.Y() * c, p.Z()};
}

void involute_pts(double rb, double t0, double t1, int n, std::vector<gp_Pnt>* out) {
    if (n < 2) n = 2;
    for (int i = 0; i < n; ++i) {
        const double t = t0 + (t1 - t0) * static_cast<double>(i) / static_cast<double>(n - 1);
        const double ct = std::cos(t), st = std::sin(t);
        out->push_back({rb * (ct + t * st), rb * (st - t * ct), 0.0});
    }
}

double involute_angle(double rb, double t) {
    const gp_Pnt p(rb * (std::cos(t) + t * std::sin(t)), rb * (std::sin(t) - t * std::cos(t)), 0);
    return std::atan2(p.Y(), p.X());
}

double resolved_backlash(const GearParams& p) {
    if (p.backlash_mm >= 0.0) return p.backlash_mm;
    const auto prof = default_fit_profile();
    const auto fc = parse_fit_class(p.clearance_fit);
    return prof.fit_mm(fc.value_or(FitClass::Free));
}

struct Radii {
    double rp = 0, rb = 0, ra = 0, rf = 0, outer = 0, bore = 0, backlash = 0;
};

Radii radii_of(const GearParams& p) {
    Radii r;
    r.rp = 0.5 * p.module_mm * static_cast<double>(p.teeth);
    r.rb = r.rp * std::cos(p.pressure_angle_deg * kPi / 180.0);
    r.backlash = resolved_backlash(p);
    if (p.internal) {
        r.ra = std::max(r.rp - p.module_mm, r.rb * 1.001);
        r.rf = r.rp + 1.25 * p.module_mm;
        r.outer = p.outer_radius_mm > r.rf + 0.5 ? p.outer_radius_mm : r.rf + 2.0 * p.module_mm;
    } else {
        r.ra = r.rp + p.module_mm;
        r.rf = std::max(0.4 * r.rp, r.rp - 1.25 * p.module_mm);
    }
    r.bore = std::max(0.0, 0.5 * p.bore_diameter_mm);
    return r;
}

double t_at_radius(double rb, double r) {
    if (r <= rb) return 0.0;
    const double x = r / rb;
    return std::sqrt(std::max(0.0, x * x - 1.0));
}

TopoDS_Wire wire_from_pts(const std::vector<gp_Pnt>& pts) {
    BRepBuilderAPI_MakePolygon poly;
    for (const auto& p : pts) poly.Add(p);
    poly.Close();
    return poly.Wire();
}

std::vector<gp_Pnt> external_outline(const GearParams& p, const Radii& r) {
    const double pa = p.pressure_angle_deg * kPi / 180.0;
    const double t_p = std::tan(pa);
    const double t_a = t_at_radius(r.rb, r.ra);
    const double t_f = t_at_radius(r.rb, std::max(r.rb, r.rf));
    const double s = (kPi * p.module_mm) * 0.5 - 0.5 * r.backlash;
    const double half = std::max(0.02, s / (2.0 * r.rp));
    const double inv_p = t_p - pa;
    const double pitch_ang = involute_angle(r.rb, t_p);
    const double shift = half + inv_p - pitch_ang;

    const int n_inv = 10;
    std::vector<gp_Pnt> tooth;
    if (r.rf + 1e-9 < r.rb) {
        const double a0 = involute_angle(r.rb, t_f) - shift;
        tooth.push_back(rot2({r.rf, 0, 0}, a0));
    }
    std::vector<gp_Pnt> inv;
    involute_pts(r.rb, t_f, t_a, n_inv, &inv);
    for (auto& q : inv) tooth.push_back(rot2(q, -shift));
    const gp_Pnt tip_r = tooth.back();
    const double a_tip_r = std::atan2(tip_r.Y(), tip_r.X());
    std::vector<gp_Pnt> left = tooth;
    for (auto& q : left) q = {q.X(), -q.Y(), 0.0};
    std::reverse(left.begin(), left.end());
    const double a_tip_l = std::atan2(left.front().Y(), left.front().X());
    std::vector<gp_Pnt> one;
    one.insert(one.end(), tooth.begin(), tooth.end());
    const int n_tip = 4;
    for (int i = 1; i < n_tip; ++i) {
        const double a = a_tip_r + (a_tip_l - a_tip_r) * static_cast<double>(i) / n_tip;
        one.push_back({r.ra * std::cos(a), r.ra * std::sin(a), 0.0});
    }
    one.insert(one.end(), left.begin(), left.end());

    std::vector<gp_Pnt> all;
    const double pitch = 2.0 * kPi / static_cast<double>(p.teeth);
    for (int k = 0; k < p.teeth; ++k) {
        const double a0 = static_cast<double>(k) * pitch;
        std::vector<gp_Pnt> tk;
        for (const auto& q : one) tk.push_back(rot2(q, a0));
        if (k > 0 && !all.empty() && r.rf > 0.2) {
            const gp_Pnt prev = all.back();
            const gp_Pnt nxt = tk.front();
            const double a1 = std::atan2(prev.Y(), prev.X());
            double a2 = std::atan2(nxt.Y(), nxt.X());
            if (a2 < a1) a2 += 2.0 * kPi;
            const int n_root = 3;
            for (int i = 1; i <= n_root; ++i) {
                const double a = a1 + (a2 - a1) * static_cast<double>(i) / (n_root + 1);
                all.push_back({r.rf * std::cos(a), r.rf * std::sin(a), 0.0});
            }
        }
        all.insert(all.end(), tk.begin(), tk.end());
    }
    return all;
}

std::vector<gp_Pnt> internal_hole_outline(const GearParams& p, const Radii& r) {
    // Hole boundary: inward tips at ra, roots at rf (into the rim).
    GearParams ext = p;
    ext.internal = false;
    ext.bore_diameter_mm = 0.0;
    Radii er = radii_of(ext);
    er.ra = r.rf;
    er.rf = r.ra;
    er.rp = r.rp;
    er.rb = r.rb;
    er.backlash = -r.backlash;
    GearParams cutter = ext;
    cutter.backlash_mm = std::max(0.0, -er.backlash);
    // Build an external outline then invert radii: use the same tooth math with
    // tip/root swapped via er.
    GearParams q = p;
    q.internal = false;
    q.backlash_mm = r.backlash;
    const double pa = p.pressure_angle_deg * kPi / 180.0;
    const double t_p = std::tan(pa);
    const double t_a = t_at_radius(r.rb, r.ra);
    const double t_f = t_at_radius(r.rb, r.rf);
    const double s = (kPi * p.module_mm) * 0.5 - 0.5 * r.backlash;
    const double half = std::max(0.02, s / (2.0 * r.rp));
    const double inv_p = t_p - pa;
    const double pitch_ang = involute_angle(r.rb, t_p);
    const double shift = half + inv_p - pitch_ang;
    std::vector<gp_Pnt> inv;
    involute_pts(r.rb, t_a, t_f, 12, &inv);
    std::vector<gp_Pnt> tooth;
    for (auto& qpt : inv) tooth.push_back(rot2(qpt, -shift));
    std::vector<gp_Pnt> left = tooth;
    for (auto& qpt : left) qpt = {qpt.X(), -qpt.Y(), 0.0};
    std::reverse(left.begin(), left.end());
    std::vector<gp_Pnt> one;
    const gp_Pnt tip_r = tooth.front();
    const gp_Pnt tip_l = left.back();
    const double a_tr = std::atan2(tip_r.Y(), tip_r.X());
    const double a_tl = std::atan2(tip_l.Y(), tip_l.X());
    const int n_tip = 4;
    for (int i = 0; i <= n_tip; ++i) {
        const double a = a_tl + (a_tr - a_tl) * static_cast<double>(i) / n_tip;
        one.push_back({r.ra * std::cos(a), r.ra * std::sin(a), 0.0});
    }
    one.insert(one.end(), tooth.begin(), tooth.end());
    one.insert(one.end(), left.begin(), left.end());
    std::vector<gp_Pnt> all;
    const double pitch = 2.0 * kPi / static_cast<double>(p.teeth);
    for (int k = 0; k < p.teeth; ++k) {
        const double a0 = static_cast<double>(k) * pitch;
        for (const auto& qpt : one) all.push_back(rot2(qpt, a0));
    }
    (void)cutter;
    (void)er;
    return all;
}

TopoDS_Face face_from_outline(const std::vector<gp_Pnt>& pts) {
    TopoDS_Wire w = wire_from_pts(pts);
    BRepBuilderAPI_MakeFace mk(gp_Pln(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1))), w);
    return mk.Face();
}

TopoDS_Shape fix_shape(const TopoDS_Shape& s) {
    if (s.IsNull()) return s;
    ShapeFix_Shape fx(s);
    fx.Perform();
    return fx.Shape().IsNull() ? s : fx.Shape();
}

TopoDS_Shape fuse_s(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    op.SetFuzzyValue(0.02);
    op.Build();
    return op.IsDone() ? fix_shape(op.Shape()) : TopoDS_Shape();
}

TopoDS_Shape cut_s(const TopoDS_Shape& a, const TopoDS_Shape& b) {
    if (a.IsNull() || b.IsNull()) return a;
    BRepAlgoAPI_Cut op(a, b);
    op.SetFuzzyValue(0.02);
    op.Build();
    return op.IsDone() ? fix_shape(op.Shape()) : TopoDS_Shape();
}

TopoDS_Wire outer_wire(const TopoDS_Face& f) { return BRepTools::OuterWire(f); }

TopoDS_Shape loft_helix(const TopoDS_Wire& base, double z0, double z1, double ang0, double ang1,
                        int nsec) {
    if (nsec < 2) nsec = 2;
    BRepOffsetAPI_ThruSections thru(Standard_True, Standard_False, 1.0e-3);
    thru.CheckCompatibility(Standard_False);
    for (int i = 0; i <= nsec; ++i) {
        const double t = static_cast<double>(i) / static_cast<double>(nsec);
        const double z = z0 + (z1 - z0) * t;
        const double ang = ang0 + (ang1 - ang0) * t;
        gp_Trsf rot, tr;
        rot.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), ang);
        tr.SetTranslation(gp_Vec(0, 0, z));
        TopoDS_Shape moved = BRepBuilderAPI_Transform(base, tr * rot, true).Shape();
        thru.AddWire(TopoDS::Wire(moved));
    }
    thru.Build();
    if (!thru.IsDone()) return {};
    return fix_shape(thru.Shape());
}

TopoDS_Shape prism_z(const TopoDS_Face& f, double h) {
    return BRepPrimAPI_MakePrism(f, gp_Vec(0, 0, h)).Shape();
}

TopoDS_Shape cut_bore(const TopoDS_Shape& solid, double bore_r, double h) {
    if (bore_r <= 0.05) return solid;
    gp_Ax2 ax(gp_Pnt(0, 0, -0.5), gp_Dir(0, 0, 1));
    TopoDS_Shape cyl = BRepPrimAPI_MakeCylinder(ax, bore_r, h + 1.0).Shape();
    return cut_s(solid, cyl);
}

}  // namespace

double gear_pitch_radius_mm(int teeth, double module_mm) {
    return 0.5 * module_mm * static_cast<double>(std::max(1, teeth));
}

double planetary_carrier_sun_ratio(int z_sun, int z_ring) {
    const double d = static_cast<double>(z_sun + z_ring);
    if (std::abs(d) < 1e-12) return 0.0;
    return static_cast<double>(z_sun) / d;
}

double planetary_planet_sun_ratio(int z_sun, int z_planet, int z_ring) {
    const double d = static_cast<double>(z_sun + z_ring) * static_cast<double>(std::max(1, z_planet));
    if (std::abs(d) < 1e-12) return 0.0;
    return -static_cast<double>(z_sun) * static_cast<double>(z_ring) / d;
}

bool validate_gear_params(const GearParams& p, std::string* code, std::string* err) {
    auto fail = [&](const char* c, const char* m) {
        if (code) *code = c;
        if (err) *err = m;
        return false;
    };
    if (p.teeth < 6) return fail("gear.invalid_params", "teeth must be >= 6");
    if (p.module_mm <= 0.05) return fail("gear.invalid_params", "module_mm must be positive");
    if (p.height_mm <= 0.05) return fail("gear.invalid_params", "height_mm must be positive");
    if (p.pressure_angle_deg <= 5.0 || p.pressure_angle_deg >= 40.0)
        return fail("gear.invalid_params", "pressure_angle_deg out of range");
    if (p.helix_angle_deg < 0.0 || p.helix_angle_deg >= 45.0)
        return fail("gear.invalid_params", "helix_angle_deg out of range");
    if (p.internal && p.outer_radius_mm < 0.0)
        return fail("gear.invalid_params", "outer_radius_mm invalid");
    return true;
}

bool validate_planetary_ratio(int z_sun, int z_planet, int z_ring, int num_planets,
                              std::string* code, std::string* err) {
    auto fail = [&](const char* c, const char* m) {
        if (code) *code = c;
        if (err) *err = m;
        return false;
    };
    if (z_sun < 6 || z_planet < 6 || z_ring < 12 || num_planets < 2)
        return fail("gear.invalid_params", "tooth counts or planet count invalid");
    if (z_ring != z_sun + 2 * z_planet)
        return fail("gear.invalid_ratio", "Z_ring must equal Z_sun + 2 * Z_planet");
    if ((z_sun + z_ring) % num_planets != 0)
        return fail("gear.invalid_ratio", "(Z_sun + Z_ring) must be divisible by num_planets");
    return true;
}

GearParams gear_params_from_json(const nlohmann::json& j) {
    GearParams p;
    if (!j.is_object()) return p;
    auto num = [&](const char* k, double* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<double>();
    };
    auto i32 = [&](const char* k, int* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<int>();
    };
    i32("teeth", &p.teeth);
    num("module_mm", &p.module_mm);
    num("module", &p.module_mm);
    num("pressure_angle_deg", &p.pressure_angle_deg);
    num("height_mm", &p.height_mm);
    num("height", &p.height_mm);
    num("bore_diameter_mm", &p.bore_diameter_mm);
    num("helix_angle_deg", &p.helix_angle_deg);
    num("backlash_mm", &p.backlash_mm);
    num("outer_radius_mm", &p.outer_radius_mm);
    if (j.contains("internal")) p.internal = j["internal"].is_boolean() ? j["internal"].get<bool>()
                                                                        : j["internal"].get<int>() != 0;
    if (j.contains("clearance_fit") && j["clearance_fit"].is_string())
        p.clearance_fit = j["clearance_fit"].get<std::string>();
    if (j.contains("fit") && j["fit"].is_string()) p.clearance_fit = j["fit"].get<std::string>();
    if (j.contains("name") && j["name"].is_string()) p.name = j["name"].get<std::string>();
    if (j.contains("kind") && j["kind"].is_string()) {
        const std::string k = j["kind"].get<std::string>();
        if (k == "herringbone" || k == "double_helical") {
            if (p.helix_angle_deg <= 0.0) p.helix_angle_deg = kGearHelixDeg;
        } else if (k == "internal") {
            p.internal = true;
        }
    }
    return p;
}

GearboxParams gearbox_params_from_json(const nlohmann::json& j) {
    GearboxParams p;
    if (!j.is_object()) return p;
    auto num = [&](const char* k, double* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<double>();
    };
    auto i32 = [&](const char* k, int* d) {
        if (j.contains(k) && j[k].is_number()) *d = j[k].get<int>();
    };
    i32("z_sun", &p.z_sun);
    i32("z_planet", &p.z_planet);
    i32("z_ring", &p.z_ring);
    i32("num_planets", &p.num_planets);
    i32("planets", &p.num_planets);
    num("module_mm", &p.module_mm);
    num("pressure_angle_deg", &p.pressure_angle_deg);
    num("helix_angle_deg", &p.helix_angle_deg);
    num("height_mm", &p.height_mm);
    num("backlash_mm", &p.backlash_mm);
    num("sun_bore_mm", &p.sun_bore_mm);
    num("planet_bore_mm", &p.planet_bore_mm);
    if (j.contains("carrier")) p.carrier = j["carrier"].is_boolean() ? j["carrier"].get<bool>()
                                                                     : j["carrier"].get<int>() != 0;
    if (j.contains("clearance_fit") && j["clearance_fit"].is_string())
        p.clearance_fit = j["clearance_fit"].get<std::string>();
    return p;
}

nlohmann::json gear_json(const GearResult& r) {
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.error},
            {"body", r.body.is_null() ? "" : r.body.str()},
            {"pitch_radius_mm", r.pitch_radius_mm},
            {"tip_radius_mm", r.tip_radius_mm},
            {"root_radius_mm", r.root_radius_mm},
            {"backlash_mm", r.backlash_mm},
            {"volume", r.volume},
            {"herringbone", r.herringbone},
            {"internal", r.internal},
            {"ids", nlohmann::json::array({r.body.is_null() ? "" : r.body.str()})}};
}

nlohmann::json gearbox_dims_json() {
    return {{"z_sun", kGearSunTeeth},
            {"z_planet", kGearPlanetTeeth},
            {"z_ring", kGearRingTeeth},
            {"num_planets", kGearPlanetCount},
            {"module_mm", kGearModuleMm},
            {"pressure_angle_deg", kGearPressureDeg},
            {"helix_angle_deg", kGearHelixDeg},
            {"height_mm", kGearHeightMm},
            {"carrier_sun_ratio", planetary_carrier_sun_ratio(kGearSunTeeth, kGearRingTeeth)},
            {"planet_sun_ratio",
             planetary_planet_sun_ratio(kGearSunTeeth, kGearPlanetTeeth, kGearRingTeeth)},
            {"clearance_fit", "free"},
            {"backlash_mm", kFitFreeMm}};
}

nlohmann::json gearbox_json(const GearboxResult& r) {
    nlohmann::json planets = nlohmann::json::array();
    for (const auto& id : r.planets) planets.push_back(id.str());
    nlohmann::json inst_p = nlohmann::json::array();
    for (const auto& id : r.inst_planets) inst_p.push_back(id.str());
    nlohmann::json jp = nlohmann::json::array();
    for (const auto& id : r.joint_planets) jp.push_back(id.str());
    nlohmann::json cp = nlohmann::json::array();
    for (const auto& id : r.coupler_planets) cp.push_back(id.str());
    nlohmann::json sweep = nlohmann::json::array();
    for (const auto& row : r.sweep) {
        sweep.push_back({{"parameter", row.parameter},
                         {"carrier_rad", row.carrier_rad},
                         {"sun_rad", row.sun_rad},
                         {"min_clearance_mm", row.min_clearance_mm},
                         {"clash", row.clash}});
    }
    nlohmann::json ids = nlohmann::json::array();
    if (!r.sun.is_null()) ids.push_back(r.sun.str());
    for (const auto& id : r.planets) ids.push_back(id.str());
    if (!r.ring.is_null()) ids.push_back(r.ring.str());
    if (!r.carrier.is_null()) ids.push_back(r.carrier.str());
    return {{"ok", r.ok},
            {"code", r.code},
            {"message", r.error},
            {"sun", r.sun.is_null() ? "" : r.sun.str()},
            {"ring", r.ring.is_null() ? "" : r.ring.str()},
            {"carrier", r.carrier.is_null() ? "" : r.carrier.str()},
            {"planets", planets},
            {"inst_sun", r.inst_sun.is_null() ? "" : r.inst_sun.str()},
            {"inst_ring", r.inst_ring.is_null() ? "" : r.inst_ring.str()},
            {"inst_carrier", r.inst_carrier.is_null() ? "" : r.inst_carrier.str()},
            {"inst_planets", inst_p},
            {"joint_sun", r.joint_sun.is_null() ? "" : r.joint_sun.str()},
            {"joint_carrier", r.joint_carrier.is_null() ? "" : r.joint_carrier.str()},
            {"joint_planets", jp},
            {"coupler_carrier", r.coupler_carrier.is_null() ? "" : r.coupler_carrier.str()},
            {"coupler_planets", cp},
            {"z_sun", r.z_sun},
            {"z_planet", r.z_planet},
            {"z_ring", r.z_ring},
            {"num_planets", r.num_planets},
            {"module_mm", r.module_mm},
            {"carrier_sun_ratio", r.carrier_sun_ratio},
            {"planet_sun_ratio", r.planet_sun_ratio},
            {"measured_ratio", r.measured_ratio},
            {"backlash_mm", r.backlash_mm},
            {"min_clearance_mm", r.min_clearance_mm},
            {"max_overhang_slope_deg", r.max_overhang_slope_deg},
            {"overhang_ok", r.overhang_ok},
            {"interference_ok", r.interference_ok},
            {"sweep", sweep},
            {"ids", ids}};
}

namespace {
thread_local TopoDS_Shape g_last_gear_solid;
}

bool make_gear_solid(const GearParams& p, GearResult* out, std::string* err) {
    if (out) *out = {};
    g_last_gear_solid = {};
    std::string code, msg;
    if (!validate_gear_params(p, &code, &msg)) {
        if (out) {
            out->code = code;
            out->error = msg;
        }
        if (err) *err = msg;
        return false;
    }
    const Radii r = radii_of(p);
    if (out) {
        out->pitch_radius_mm = r.rp;
        out->tip_radius_mm = r.ra;
        out->root_radius_mm = r.rf;
        out->backlash_mm = r.backlash;
        out->herringbone = p.helix_angle_deg > 0.5;
        out->internal = p.internal;
    }
    std::vector<gp_Pnt> outline =
        p.internal ? internal_hole_outline(p, r) : external_outline(p, r);
    if (outline.size() < 8) {
        if (err) *err = "gear outline failed";
        if (out) {
            out->code = "gear.invalid_params";
            out->error = "gear outline failed";
        }
        return false;
    }
    TopoDS_Face face = face_from_outline(outline);
    if (face.IsNull()) {
        if (err) *err = "gear face failed";
        if (out) {
            out->code = "gear.invalid_params";
            out->error = "gear face failed";
        }
        return false;
    }
    TopoDS_Shape solid;
    const double h = p.height_mm;
    const double helix = p.helix_angle_deg * kPi / 180.0;
    if (p.internal) {
        gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
        TopoDS_Shape rim = BRepPrimAPI_MakeCylinder(ax, r.outer, h).Shape();
        TopoDS_Shape hole;
        if (helix < 1e-6) {
            hole = prism_z(face, h);
        } else {
            TopoDS_Wire w = outer_wire(face);
            const double twist = (0.5 * h) * std::tan(helix) / std::max(1e-6, r.rp);
            hole = fuse_s(loft_helix(w, 0.0, 0.5 * h, 0.0, twist, 4),
                          loft_helix(w, 0.5 * h, h, twist, 0.0, 4));
            if (hole.IsNull()) hole = prism_z(face, h);
        }
        solid = cut_s(rim, hole);
    } else if (helix < 1e-6) {
        solid = prism_z(face, h);
    } else {
        TopoDS_Wire w = outer_wire(face);
        const double twist = (0.5 * h) * std::tan(helix) / std::max(1e-6, r.rp);
        solid = fuse_s(loft_helix(w, 0.0, 0.5 * h, 0.0, twist, 4),
                       loft_helix(w, 0.5 * h, h, twist, 0.0, 4));
        if (solid.IsNull()) solid = prism_z(face, h);
    }
    solid = cut_bore(solid, r.bore, h);
    if (solid.IsNull() || !shape::is_valid(solid)) {
        if (err) *err = "gear solid failed";
        if (out) {
            out->code = "gear.invalid_params";
            out->error = "gear solid failed";
        }
        return false;
    }
    g_last_gear_solid = solid;
    if (out) {
        out->volume = shape::volume(solid);
        out->ok = true;
    }
    return true;
}

TopoDS_Shape take_last_gear_solid() {
    TopoDS_Shape s = g_last_gear_solid;
    g_last_gear_solid = {};
    return s;
}

bool add_gear(Document& doc, const GearParams& p, GearResult* out, std::string* err) {
    GearResult local;
    GearResult* r = out ? out : &local;
    if (!make_gear_solid(p, r, err)) return false;
    TopoDS_Shape solid = take_last_gear_solid();
    if (solid.IsNull()) {
        if (err) *err = "gear solid missing";
        r->ok = false;
        r->code = "gear.invalid_params";
        r->error = "gear solid missing";
        return false;
    }
    r->body = doc.add_body(solid, p.name.empty() ? "gear" : p.name);
    r->ok = !r->body.is_null();
    if (!r->ok) {
        r->code = "gear.invalid_params";
        r->error = "add_body failed";
        if (err) *err = r->error;
    }
    return r->ok;
}

}  // namespace sx
