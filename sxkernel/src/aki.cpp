#include "sx/aki.hpp"

#include "sx/simcore_link.hpp"

#include <BRepAdaptor_Surface.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopLoc_Location.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax3.hxx>
#include <gp_Pnt.hxx>
#include <gp_Quaternion.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <filesystem>
#include <stdexcept>
#include <utility>

#include "sx/document.hpp"
#include "sx/entity.hpp"
#include "sx/instances.hpp"
#include "sx/sxp.hpp"
#include "sx/tessellate.hpp"

namespace sx {
namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kCoincident = 1e-8;

struct ScBuf {
    SimcoreBuf b{};
    ~ScBuf() { simcore_buf_free(&b); }
    std::string str() const {
        if (!b.data || b.len == 0) return {};
        return std::string(reinterpret_cast<char*>(b.data), b.len);
    }
};

gp_Trsf frame_of(const MateConnector& c) {
    const gp_Pnt origin(c.origin[0], c.origin[1], c.origin[2]);
    const gp_Dir z(c.z_dir[0], c.z_dir[1], c.z_dir[2]);
    gp_Dir x(c.x_dir[0], c.x_dir[1], c.x_dir[2]);
    if (std::abs(x.Dot(z)) > 1.0 - 1e-9) {
        const gp_Dir ref = std::abs(z.Dot(gp_Dir(0, 0, 1))) < 0.9 ? gp_Dir(0, 0, 1)
                                                                  : gp_Dir(1, 0, 0);
        x = z.Crossed(ref);
    }
    gp_Trsf to_local;
    to_local.SetTransformation(gp_Ax3(origin, z, x));
    return to_local.Inverted();
}

double driven_from_driver(const Coupler& c, double driver_value) {
    switch (c.mode) {
        case CouplerMode::RotToTrans:
            // ratio is mm per revolution; driver is radians.
            return (driver_value / (2.0 * kPi)) * c.ratio;
        case CouplerMode::RotToRot:
        case CouplerMode::TransToTrans:
            return driver_value * c.ratio;
    }
    return driver_value * c.ratio;
}

double driver_from_driven(const Coupler& c, double driven_value) {
    if (std::abs(c.ratio) < 1e-18) return 0.0;
    switch (c.mode) {
        case CouplerMode::RotToTrans:
            return (driven_value / c.ratio) * (2.0 * kPi);
        case CouplerMode::RotToRot:
        case CouplerMode::TransToTrans:
            return driven_value / c.ratio;
    }
    return driven_value / c.ratio;
}

void pack_print_mesh(const PrintTriMesh& mesh, const gp_Trsf& tr,
                     std::vector<double>& verts, std::vector<uint32_t>& tris) {
    const uint32_t base = static_cast<uint32_t>(verts.size() / 3);
    const size_t n = mesh.positions.size() / 3;
    verts.reserve(verts.size() + n * 3);
    for (size_t i = 0; i < n; ++i) {
        gp_Pnt p(mesh.positions[3 * i], mesh.positions[3 * i + 1],
                 mesh.positions[3 * i + 2]);
        p.Transform(tr);
        verts.push_back(p.X());
        verts.push_back(p.Y());
        verts.push_back(p.Z());
    }
    tris.reserve(tris.size() + mesh.indices.size());
    for (uint32_t ix : mesh.indices) tris.push_back(base + ix);
}

bool instance_mesh(const Document& doc, const Instance& inst, double lin, double ang,
                   std::vector<double>& verts, std::vector<uint32_t>& tris) {
    PrintTriMesh m = tessellate_print(doc, inst.source_body, lin, ang);
    if (m.indices.size() < 3) return false;
    pack_print_mesh(m, transform_of(inst), verts, tris);
    return !tris.empty();
}

nlohmann::json body_json(const Document& doc, const Instance& inst, double lin,
                         double ang) {
    PrintTriMesh m = tessellate_print(doc, inst.source_body, lin, ang);
    nlohmann::json verts = nlohmann::json::array();
    const size_t n = m.positions.size() / 3;
    for (size_t i = 0; i < n; ++i) {
        verts.push_back(nlohmann::json::array({m.positions[3 * i], m.positions[3 * i + 1],
                                              m.positions[3 * i + 2]}));
    }
    nlohmann::json tris = nlohmann::json::array();
    for (size_t i = 0; i + 2 < m.indices.size(); i += 3) {
        tris.push_back(nlohmann::json::array(
            {m.indices[i], m.indices[i + 1], m.indices[i + 2]}));
    }
    gp_Trsf t = transform_of(inst);
    nlohmann::json rot = nlohmann::json::array();
    for (int r = 1; r <= 3; ++r) {
        rot.push_back(nlohmann::json::array({t.Value(r, 1), t.Value(r, 2), t.Value(r, 3)}));
    }
    return {{"id", inst.id.str()},
            {"vertices_mm", verts},
            {"triangles", tris},
            {"rotation", rot},
            {"translation_mm", nlohmann::json::array({t.Value(1, 4), t.Value(2, 4), t.Value(3, 4)})}};
}

PairClass classify_gap(double distance_mm, bool penetrating, double fit_tol) {
    if (penetrating) return PairClass::Clash;
    if (distance_mm <= kCoincident) return PairClass::Coincident;
    if (distance_mm <= fit_tol) return PairClass::Fit;
    return PairClass::Clear;
}

ClashPair pair_from_json(const nlohmann::json& p) {
    ClashPair out;
    if (p.contains("body_a")) out.a = EntityId::from_string(p["body_a"].get<std::string>());
    if (p.contains("body_b")) out.b = EntityId::from_string(p["body_b"].get<std::string>());
    out.distance_mm = p.value("distance_mm", 0.0);
    out.clash = p.value("clash", false);
    const std::string cls = p.value("class", "clear");
    if (cls == "clash") out.cls = PairClass::Clash;
    else if (cls == "coincident") out.cls = PairClass::Coincident;
    else if (cls == "fit") out.cls = PairClass::Fit;
    else out.cls = PairClass::Clear;
    if (p.contains("point_a_mm") && p["point_a_mm"].is_array() && p["point_a_mm"].size() == 3) {
        for (int i = 0; i < 3; ++i) out.point_a[i] = p["point_a_mm"][i].get<double>();
    }
    if (p.contains("point_b_mm") && p["point_b_mm"].is_array() && p["point_b_mm"].size() == 3) {
        for (int i = 0; i < 3; ++i) out.point_b[i] = p["point_b_mm"][i].get<double>();
    }
    return out;
}

}  // namespace

const char* to_string(CouplerMode m) {
    switch (m) {
        case CouplerMode::RotToTrans: return "rot_to_trans";
        case CouplerMode::RotToRot: return "rot_to_rot";
        case CouplerMode::TransToTrans: return "trans_to_trans";
    }
    return "rot_to_trans";
}

CouplerMode coupler_mode_from_string(const std::string& s) {
    if (s == "rot_to_trans") return CouplerMode::RotToTrans;
    if (s == "rot_to_rot") return CouplerMode::RotToRot;
    if (s == "trans_to_trans") return CouplerMode::TransToTrans;
    throw std::invalid_argument("unknown coupler mode: " + s);
}

const char* to_string(PairClass c) {
    switch (c) {
        case PairClass::Clash: return "clash";
        case PairClass::Coincident: return "coincident";
        case PairClass::Fit: return "fit";
        case PairClass::Clear: return "clear";
    }
    return "clear";
}

void to_json(nlohmann::json& j, const Coupler& c) {
    j = nlohmann::json{{"uuid", c.id.str()},
                       {"driver", c.driver.str()},
                       {"driven", c.driven.str()},
                       {"ratio", c.ratio},
                       {"mode", to_string(c.mode)},
                       {"name", c.name}};
}

void from_json(const nlohmann::json& j, Coupler& c) {
    if (j.contains("uuid")) c.id = EntityId::from_string(j["uuid"].get<std::string>());
    if (j.contains("driver")) c.driver = EntityId::from_string(j["driver"].get<std::string>());
    if (j.contains("driven")) c.driven = EntityId::from_string(j["driven"].get<std::string>());
    c.ratio = j.value("ratio", 1.0);
    c.mode = coupler_mode_from_string(j.value("mode", "rot_to_trans"));
    c.name = j.value("name", "");
}

void apply_couplers(Document& doc, const EntityId& changed) {
    for (const auto& c : doc.couplers()) {
        Joint* driver = doc.joint_mut(c.driver);
        Joint* driven = doc.joint_mut(c.driven);
        if (!driver || !driven) continue;
        if (!changed.is_null() && changed == c.driven) {
            driver->value = driver_from_driven(c, driven->value);
            if (driver->has_limits)
                driver->value = std::clamp(driver->value, driver->limit_min, driver->limit_max);
            driven->value = driven_from_driver(c, driver->value);
        } else {
            driven->value = driven_from_driver(c, driver->value);
        }
        if (driven->has_limits)
            driven->value = std::clamp(driven->value, driven->limit_min, driven->limit_max);
        if (driver->has_limits)
            driver->value = std::clamp(driver->value, driver->limit_min, driver->limit_max);
    }
}

bool solve_aki(Document& doc) {
    apply_couplers(doc);
    solve_joints(doc);
    return solve_mates(doc);
}

double as_built_joint_value(JointType type, const MateConnector& a_world,
                            const MateConnector& b_world) {
    const gp_Trsf rel = frame_of(a_world).Inverted() * frame_of(b_world);
    switch (type) {
        case JointType::Revolute:
        case JointType::Cylindrical:
        case JointType::Ball: {
            gp_Vec ax;
            double ang = 0.0;
            rel.GetRotation().GetVectorAndAngle(ax, ang);
            if (ax.Z() < 0.0) ang = -ang;
            return ang;
        }
        case JointType::Slider:
            return rel.TranslationPart().Z();
        case JointType::Planar:
        case JointType::PinSlot:
            return rel.TranslationPart().X();
    }
    return 0.0;
}

EntityId add_as_built_joint(Document& doc, JointType type, const MateConnector& a,
                            const MateConnector& b, const std::string& name) {
    const Instance* inst = doc.instance(b.instance);
    if (b.instance.is_null() || !inst) return {};
    Joint j;
    j.type = type;
    j.b = b;
    j.name = name;
    // Home pose: A's frame is the current world of B, so apply_joint(0)
    // reproduces T without sliding the part. Picked A supplies the axis if it
    // is already aligned as-built.
    const gp_Trsf T = transform_of(*inst);
    gp_Pnt origin(b.origin[0], b.origin[1], b.origin[2]);
    origin.Transform(T);
    gp_Vec z(b.z_dir[0], b.z_dir[1], b.z_dir[2]);
    z.Transform(T);
    if (z.Magnitude() < 1e-12) z = gp_Vec(0, 0, 1);
    gp_Vec x(b.x_dir[0], b.x_dir[1], b.x_dir[2]);
    x.Transform(T);
    if (x.Magnitude() < 1e-12) x = gp_Vec(1, 0, 0);
    j.a = a;
    j.a.origin = {origin.X(), origin.Y(), origin.Z()};
    j.a.z_dir = {z.X(), z.Y(), z.Z()};
    j.a.x_dir = {x.X(), x.Y(), x.Z()};
    j.value = 0.0;
    auto id = doc.add_joint(std::move(j));
    if (id.is_null()) return {};
    const Joint* stored = doc.joint(id);
    if (stored) apply_joint(doc, *stored, stored->value);
    return id;
}

std::optional<double> concentric_cylinder_gap(const Document& doc, const EntityId& inst_a,
                                              const EntityId& inst_b) {
    auto cyls_of = [&](const EntityId& inst) {
        std::vector<std::pair<MateAxis, double>> out;
        const Instance* i = doc.instance(inst);
        if (!i) return out;
        const Body* b = doc.body(i->source_body);
        if (!b) return out;
        auto it = b->subshape_ids.find(EntityKind::Face);
        if (it == b->subshape_ids.end()) return out;
        // Involute gears have hundreds of prism faces; this helper is for
        // pin/bore cylinders, not tooth flanks.
        if (it->second.size() > 48) return out;
        for (const auto& fid : it->second) {
            auto ax = mate_axis(doc, inst, fid);
            if (!ax) continue;
            TopoDS_Shape f = doc.resolve(fid);
            if (f.IsNull() || f.ShapeType() != TopAbs_FACE) continue;
            f = f.Moved(TopLoc_Location(transform_of(*i)));
            BRepAdaptor_Surface surf(TopoDS::Face(f));
            out.push_back({*ax, surf.Cylinder().Radius()});
        }
        return out;
    };
    auto a = cyls_of(inst_a);
    auto b = cyls_of(inst_b);
    std::optional<double> best;
    for (const auto& ca : a) {
        for (const auto& cb : b) {
            if (!ca.first.dir.IsParallel(cb.first.dir, 1e-6)) continue;
            gp_Vec v(ca.first.point, cb.first.point);
            gp_Vec radial = v - gp_Vec(ca.first.dir) * v.Dot(gp_Vec(ca.first.dir));
            if (radial.Magnitude() > 1e-6) continue;
            const double gap = std::abs(ca.second - cb.second);
            if (!best || gap < *best) best = gap;
        }
    }
    return best;
}

InterferenceReport instance_interference(const Document& doc, double ignore_smaller_than_mm,
                                         double fit_tolerance_mm) {
    InterferenceReport report;
    report.ignore_smaller_than_mm = ignore_smaller_than_mm;
    report.fit_tolerance_mm = fit_tolerance_mm;
    if (doc.instances().size() < 2) return report;

    nlohmann::json bodies = nlohmann::json::array();
    std::vector<const Instance*> sorted;
    for (const auto& inst : doc.instances()) sorted.push_back(&inst);
    std::sort(sorted.begin(), sorted.end(),
              [](const Instance* a, const Instance* b) { return a->id.str() < b->id.str(); });
    constexpr double kLin = 0.25;
    constexpr double kAng = 0.40;
    for (const Instance* inst : sorted) bodies.push_back(body_json(doc, *inst, kLin, kAng));

    nlohmann::json req = {{"schema_version", "1.0.0"},
                          {"study_type", "mesh_clearance"},
                          {"fit_tolerance_mm", fit_tolerance_mm},
                          {"ignore_smaller_than_mm", ignore_smaller_than_mm},
                          {"bodies", bodies}};
    ScBuf buf;
    const std::string payload = req.dump();
    const int rc = simcore_mesh_clearance_batch(payload.c_str(), nullptr, &buf.b);
    bool used_batch = false;
    if (rc == SIMCORE_OK) {
        try {
            auto j = nlohmann::json::parse(buf.str());
            nlohmann::json result = j.contains("result") ? j["result"] : j;
            if (result.contains("pairs") && result["pairs"].is_array()) {
                for (const auto& p : result["pairs"]) {
                    ClashPair pair = pair_from_json(p);
                    if (auto gap = concentric_cylinder_gap(doc, pair.a, pair.b)) {
                        pair.distance_mm = *gap;
                        pair.cls = classify_gap(pair.distance_mm, pair.clash, fit_tolerance_mm);
                        pair.clash = pair.cls == PairClass::Clash;
                    }
                    report.pairs.push_back(pair);
                }
                used_batch = !report.pairs.empty() || sorted.size() < 2;
            }
        } catch (...) {
        }
    }
    if (!used_batch) {
        for (size_t i = 0; i < sorted.size(); ++i) {
            for (size_t j = i + 1; j < sorted.size(); ++j) {
                std::vector<double> va, vb;
                std::vector<uint32_t> ta, tb;
                if (!instance_mesh(doc, *sorted[i], kLin, kAng, va, ta) ||
                    !instance_mesh(doc, *sorted[j], kLin, kAng, vb, tb))
                    continue;
                double dist = 0.0;
                int32_t clash = 0;
                if (simcore_mesh_clearance(va.data(), va.size() / 3, ta.data(), ta.size() / 3,
                                           vb.data(), vb.size() / 3, tb.data(), tb.size() / 3,
                                           &dist, &clash) != SIMCORE_OK)
                    continue;
                ClashPair pair;
                pair.a = sorted[i]->id;
                pair.b = sorted[j]->id;
                pair.distance_mm = dist;
                pair.clash = clash != 0;
                if (auto gap = concentric_cylinder_gap(doc, pair.a, pair.b))
                    pair.distance_mm = *gap;
                pair.cls = classify_gap(pair.distance_mm, pair.clash, fit_tolerance_mm);
                pair.clash = pair.cls == PairClass::Clash;
                report.pairs.push_back(pair);
            }
        }
    }
    std::sort(report.pairs.begin(), report.pairs.end(), [](const ClashPair& a, const ClashPair& b) {
        if (a.a.str() != b.a.str()) return a.a.str() < b.a.str();
        return a.b.str() < b.b.str();
    });
    return report;
}

std::optional<ClashPair> instance_clearance(const Document& doc, const EntityId& a,
                                            const EntityId& b) {
    auto report = instance_interference(doc, 0.0, 0.5);
    for (const auto& p : report.pairs) {
        if ((p.a == a && p.b == b) || (p.a == b && p.b == a)) return p;
    }
    const Instance* ia = doc.instance(a);
    const Instance* ib = doc.instance(b);
    if (!ia || !ib) return std::nullopt;
    if (auto gap = concentric_cylinder_gap(doc, a, b)) {
        ClashPair p;
        p.a = a;
        p.b = b;
        p.distance_mm = *gap;
        p.cls = classify_gap(*gap, false, 0.5);
        return p;
    }
    std::vector<double> va, vb;
    std::vector<uint32_t> ia_tris, ib_tris;
    if (!instance_mesh(doc, *ia, 0.02, 0.1, va, ia_tris) ||
        !instance_mesh(doc, *ib, 0.02, 0.1, vb, ib_tris))
        return std::nullopt;
    ScBuf dbuf;
    if (simcore_mesh_clearance_detail(va.data(), va.size() / 3, ia_tris.data(),
                                      ia_tris.size() / 3, vb.data(), vb.size() / 3,
                                      ib_tris.data(), ib_tris.size() / 3, nullptr,
                                      &dbuf.b) != SIMCORE_OK)
        return std::nullopt;
    try {
        auto j = nlohmann::json::parse(dbuf.str());
        nlohmann::json r = j.contains("result") ? j["result"] : j;
        ClashPair p;
        p.a = a;
        p.b = b;
        p.distance_mm = r.value("distance_mm", 0.0);
        p.clash = r.value("clash", false);
        p.cls = classify_gap(p.distance_mm, p.clash, 0.5);
        if (r.contains("point_a_mm") && r["point_a_mm"].is_array() && r["point_a_mm"].size() == 3)
            for (int i = 0; i < 3; ++i) p.point_a[i] = r["point_a_mm"][i].get<double>();
        if (r.contains("point_b_mm") && r["point_b_mm"].is_array() && r["point_b_mm"].size() == 3)
            for (int i = 0; i < 3; ++i) p.point_b[i] = r["point_b_mm"][i].get<double>();
        return p;
    } catch (...) {
        return std::nullopt;
    }
}

namespace {

bool pair_clashing(const Document& doc, const EntityId& moving) {
    auto report = instance_interference(doc, 0.0, 0.5);
    for (const auto& p : report.pairs) {
        if (p.cls != PairClass::Clash) continue;
        if (p.a == moving || p.b == moving) return true;
    }
    return false;
}

const char* coupled_kind(const Coupler& c) { return to_string(c.mode); }

}  // namespace

MotionStudy sweep_joint(const Document& doc, const EntityId& joint, double from, double to,
                        double precision) {
    MotionStudy study;
    study.joint = joint;
    study.from = from;
    study.to = to;
    const Joint* src = doc.joint(joint);
    if (!src) {
        study.message = "unknown joint";
        return study;
    }
    std::filesystem::path tmp =
        std::filesystem::temp_directory_path() / ("sx-aki-sweep-" + joint.str() + ".sxp");
    std::string err;
    if (!save_sxp(doc, tmp.string(), &err)) {
        study.message = err.empty() ? "sweep clone failed" : err;
        return study;
    }
    Document clone;
    if (!load_sxp(clone, tmp.string(), &err)) {
        std::filesystem::remove(tmp);
        study.message = err.empty() ? "sweep load failed" : err;
        return study;
    }
    std::filesystem::remove(tmp);

    const Joint* j0 = clone.joint(joint);
    if (!j0) {
        study.message = "joint missing on clone";
        return study;
    }
    const EntityId moving = j0->b.instance;
    const bool revolute = j0->type == JointType::Revolute || j0->type == JointType::Cylindrical ||
                          j0->type == JointType::Ball;
    const int steps = 24;
    double clear_p = from;
    double clash_p = to;
    bool saw_clear = false;
    bool saw_clash = false;
    for (int i = 0; i <= steps; ++i) {
        const double t = from + (to - from) * (static_cast<double>(i) / steps);
        clone.set_joint_value(joint, t);
        apply_couplers(clone, joint);
        solve_joints(clone);
        const bool hit = pair_clashing(clone, moving);
        if (!hit) {
            clear_p = t;
            saw_clear = true;
        } else {
            clash_p = t;
            saw_clash = true;
            if (saw_clear) break;
        }
    }
    if (!saw_clear || !saw_clash) {
        study.message = saw_clash ? "range starts in clash" : "no contact in range";
        return study;
    }

    clone.set_joint_value(joint, 0.0);
    apply_couplers(clone, joint);
    solve_joints(clone);
    const Instance* mi = clone.instance(moving);
    if (!mi) return study;
    std::vector<double> mv, fv;
    std::vector<uint32_t> mt, ft;
    instance_mesh(clone, *mi, 0.05, 0.15, mv, mt);
    for (const auto& inst : clone.instances()) {
        if (inst.id == moving) continue;
        instance_mesh(clone, inst, 0.05, 0.15, fv, ft);
    }
    if (mt.empty() || ft.empty()) {
        study.message = "empty tessellation";
        return study;
    }
    const Joint* posed = clone.joint(joint);
    const double ox = posed->a.origin[0], oy = posed->a.origin[1], oz = posed->a.origin[2];
    const double ax = posed->a.z_dir[0], ay = posed->a.z_dir[1], az = posed->a.z_dir[2];

    const Coupler* coupler = nullptr;
    for (const auto& c : clone.couplers()) {
        if (c.driver == joint || c.driven == joint) {
            coupler = &c;
            break;
        }
    }

    double contact = clash_p;
    double driven_at = 0.0;
    if (coupler) {
        double driver = 0.0, driven = 0.0;
        const double prec = revolute ? 0.01 : precision;
        if (simcore_bisect_coupled(mv.data(), mv.size() / 3, mt.data(), mt.size() / 3, fv.data(),
                                   fv.size() / 3, ft.data(), ft.size() / 3, coupled_kind(*coupler),
                                   ox, oy, oz, ax, ay, az, ox, oy, oz, ax, ay, az, coupler->ratio,
                                   revolute ? clear_p * 180.0 / kPi : clear_p,
                                   revolute ? clash_p * 180.0 / kPi : clash_p, prec, nullptr,
                                   &driver, &driven) == SIMCORE_OK) {
            contact = revolute ? driver * kPi / 180.0 : driver;
            driven_at = driven;
        }
    } else if (revolute) {
        double ang = 0.0;
        if (simcore_bisect_revolute(mv.data(), mv.size() / 3, mt.data(), mt.size() / 3, fv.data(),
                                    fv.size() / 3, ft.data(), ft.size() / 3, ox, oy, oz, ax, ay, az,
                                    clear_p * 180.0 / kPi, clash_p * 180.0 / kPi, 0.01,
                                    &ang) == SIMCORE_OK) {
            contact = ang * kPi / 180.0;
        }
    } else {
        double travel = 0.0;
        if (simcore_bisect_slider(mv.data(), mv.size() / 3, mt.data(), mt.size() / 3, fv.data(),
                                  fv.size() / 3, ft.data(), ft.size() / 3, ax, ay, az, clear_p,
                                  clash_p, precision, nullptr, &travel) == SIMCORE_OK) {
            contact = travel;
        }
    }

    ClashEvent ev;
    ev.parameter = contact;
    ev.driven_parameter = driven_at;
    clone.set_joint_value(joint, contact);
    apply_couplers(clone, joint);
    solve_joints(clone);
    auto report = instance_interference(clone, 0.0, 0.5);
    for (const auto& p : report.pairs) {
        if (p.a == moving || p.b == moving) {
            ev.pair = p;
            break;
        }
    }
    study.first_contact = ev;
    study.events.push_back(ev);
    study.message = "contact";
    return study;
}

nlohmann::json interference_json(const InterferenceReport& r) {
    nlohmann::json pairs = nlohmann::json::array();
    for (const auto& p : r.pairs) {
        pairs.push_back({{"a", p.a.str()},
                         {"b", p.b.str()},
                         {"class", to_string(p.cls)},
                         {"distance_mm", p.distance_mm},
                         {"clash", p.clash},
                         {"point_a", p.point_a},
                         {"point_b", p.point_b}});
    }
    return {{"pairs", pairs},
            {"fit_tolerance_mm", r.fit_tolerance_mm},
            {"ignore_smaller_than_mm", r.ignore_smaller_than_mm}};
}

nlohmann::json motion_study_json(const MotionStudy& s) {
    nlohmann::json j = {{"joint", s.joint.str()},
                        {"from", s.from},
                        {"to", s.to},
                        {"message", s.message}};
    if (s.first_contact) {
        j["first_contact"] = {{"parameter", s.first_contact->parameter},
                              {"driven_parameter", s.first_contact->driven_parameter},
                              {"class", to_string(s.first_contact->pair.cls)},
                              {"distance_mm", s.first_contact->pair.distance_mm}};
    }
    return j;
}

}  // namespace sx
