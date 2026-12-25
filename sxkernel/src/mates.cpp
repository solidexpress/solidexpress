#include "sx/mates.hpp"

#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <GProp_GProps.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Lin.hxx>
#include <gp_Quaternion.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>
#include <algorithm>
#include <array>
#include <cmath>
#include <stdexcept>
#include <vector>

#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/print_profile.hpp"
#include "sx/log.hpp"

namespace sx {

const char* to_string(MateType t) {
    switch (t) {
        case MateType::Fixed: return "fixed";
        case MateType::PlaneCoincident: return "plane_coincident";
        case MateType::PlaneParallel: return "plane_parallel";
        case MateType::Concentric: return "concentric";
        case MateType::Tangent: return "tangent";
        case MateType::Fastened: return "fastened";
        case MateType::EdgeCoincident: return "edge_coincident";
        case MateType::Distance: return "distance";
        case MateType::Angle: return "angle";
    }
    return "unknown";
}

MateType mate_type_from_string(const std::string& s) {
    if (s == "fixed") return MateType::Fixed;
    if (s == "plane_coincident") return MateType::PlaneCoincident;
    if (s == "plane_parallel") return MateType::PlaneParallel;
    if (s == "concentric") return MateType::Concentric;
    if (s == "tangent") return MateType::Tangent;
    if (s == "fastened") return MateType::Fastened;
    if (s == "edge_coincident") return MateType::EdgeCoincident;
    if (s == "distance") return MateType::Distance;
    if (s == "angle") return MateType::Angle;
    throw std::invalid_argument("unknown mate type: " + s);
}

void to_json(nlohmann::json& j, const Mate& m) {
    j = nlohmann::json{
        {"uuid", m.id.str()},
        {"type", to_string(m.type)},
        {"instance_a", m.instance_a.is_null() ? "" : m.instance_a.str()},
        {"face_a", m.face_a.is_null() ? "" : m.face_a.str()},
        {"instance_b", m.instance_b.is_null() ? "" : m.instance_b.str()},
        {"face_b", m.face_b.is_null() ? "" : m.face_b.str()},
        {"offset", m.offset},
        {"fit", m.fit},
        {"flip", m.flip},
        {"limit_min", m.limit_min},
        {"limit_max", m.limit_max},
        {"has_limits", m.has_limits},
        {"name", m.name},
    };
}

static EntityId id_or_null(const std::string& s) {
    return s.empty() ? EntityId{} : EntityId::from_string(s);
}

void from_json(const nlohmann::json& j, Mate& m) {
    m.id = EntityId::from_string(j.at("uuid").get<std::string>());
    m.type = mate_type_from_string(j.at("type").get<std::string>());
    m.instance_a = id_or_null(j.value("instance_a", ""));
    m.face_a = id_or_null(j.value("face_a", ""));
    m.instance_b = id_or_null(j.value("instance_b", ""));
    m.face_b = id_or_null(j.value("face_b", ""));
    m.offset = j.value("offset", 0.0);
    m.fit = j.value("fit", "");
    m.flip = j.value("flip", false);
    m.limit_min = j.value("limit_min", 0.0);
    m.limit_max = j.value("limit_max", 0.0);
    m.has_limits = j.value("has_limits", false);
    m.name = j.value("name", "");
}

void to_json(nlohmann::json& j, const MateConnector& c) {
    j = nlohmann::json{
        {"uuid", c.id.str()},
        {"instance", c.instance.is_null() ? "" : c.instance.str()},
        {"face", c.face.is_null() ? "" : c.face.str()},
        {"origin", c.origin},
        {"z_dir", c.z_dir},
        {"x_dir", c.x_dir},
        {"name", c.name},
    };
}

void from_json(const nlohmann::json& j, MateConnector& c) {
    c.id = id_or_null(j.value("uuid", j.value("id", "")));
    c.instance = id_or_null(j.value("instance", ""));
    c.face = id_or_null(j.value("face", ""));
    if (j.contains("origin") && j["origin"].is_array() && j["origin"].size() == 3)
        for (int i = 0; i < 3; ++i) c.origin[i] = j["origin"][i].get<double>();
    if (j.contains("z_dir") && j["z_dir"].is_array() && j["z_dir"].size() == 3)
        for (int i = 0; i < 3; ++i) c.z_dir[i] = j["z_dir"][i].get<double>();
    if (j.contains("x_dir") && j["x_dir"].is_array() && j["x_dir"].size() == 3)
        for (int i = 0; i < 3; ++i) c.x_dir[i] = j["x_dir"][i].get<double>();
    c.name = j.value("name", "");
}

namespace {

// Face shape under the reference's placement. Null shape on failure.
TopoDS_Shape reference_face(const Document& doc, const EntityId& instance,
                            const EntityId& face) {
    TopoDS_Shape f = doc.resolve(face);
    if (f.IsNull() || f.ShapeType() != TopAbs_FACE) return {};
    if (instance.is_null()) return f;
    const Instance* inst = doc.instance(instance);
    if (!inst) return {};
    return f.Moved(TopLoc_Location(transform_of(*inst)));
}

}  // namespace

std::optional<MatePlane> mate_plane(const Document& doc, const EntityId& instance,
                                    const EntityId& face) {
    TopoDS_Shape f = reference_face(doc, instance, face);
    if (f.IsNull()) return std::nullopt;
    BRepAdaptor_Surface surf(TopoDS::Face(f));
    if (surf.GetType() != GeomAbs_Plane) return std::nullopt;
    gp_Pln pln = surf.Plane();
    gp_Dir n = pln.Axis().Direction();
    if (f.Orientation() == TopAbs_REVERSED) n.Reverse();
    return MatePlane{pln.Location(), n};
}

std::optional<MateAxis> mate_axis(const Document& doc, const EntityId& instance,
                                  const EntityId& face) {
    TopoDS_Shape f = reference_face(doc, instance, face);
    if (f.IsNull()) return std::nullopt;
    BRepAdaptor_Surface surf(TopoDS::Face(f));
    if (surf.GetType() != GeomAbs_Cylinder) return std::nullopt;
    gp_Ax1 ax = surf.Cylinder().Axis();
    return MateAxis{ax.Location(), ax.Direction()};
}

std::optional<MateAxis> mate_line(const Document& doc, const EntityId& instance,
                                  const EntityId& edge) {
    TopoDS_Shape s = doc.resolve(edge);
    if (s.IsNull() || s.ShapeType() != TopAbs_EDGE) return std::nullopt;
    if (!instance.is_null()) {
        const Instance* inst = doc.instance(instance);
        if (!inst) return std::nullopt;
        s = s.Moved(TopLoc_Location(transform_of(*inst)));
    }
    const TopoDS_Edge te = TopoDS::Edge(s);
    BRepAdaptor_Curve curve(te);
    if (curve.GetType() != GeomAbs_Line) return std::nullopt;
    gp_Lin ln = curve.Line();
    GProp_GProps props;
    BRepGProp::LinearProperties(te, props);
    return MateAxis{props.CentreOfMass(), ln.Direction()};
}

std::optional<MateConnector> implicit_connector(const Document& doc,
                                                const EntityId& instance,
                                                const EntityId& face) {
    TopoDS_Shape f = reference_face(doc, instance, face);
    if (f.IsNull() || f.ShapeType() != TopAbs_FACE) return std::nullopt;
    TopoDS_Face tf = TopoDS::Face(f);
    BRepAdaptor_Surface surf(tf);
    double umin = 0, umax = 0, vmin = 0, vmax = 0;
    BRepTools::UVBounds(tf, umin, umax, vmin, vmax);
    gp_Pnt mid = surf.Value(0.5 * (umin + umax), 0.5 * (vmin + vmax));

    MateConnector c;
    c.instance = instance;
    c.face = face;
    if (surf.GetType() == GeomAbs_Plane) {
        auto pl = mate_plane(doc, instance, face);
        if (!pl) return std::nullopt;
        gp_Dir z = pl->normal;
        gp_Dir xref = surf.Plane().XAxis().Direction();
        if (std::abs(xref.Dot(z)) > 0.95) xref = surf.Plane().YAxis().Direction();
        gp_Dir x = z.Crossed(xref.Crossed(z));
        c.origin = {mid.X(), mid.Y(), mid.Z()};
        c.z_dir = {z.X(), z.Y(), z.Z()};
        c.x_dir = {x.X(), x.Y(), x.Z()};
        c.name = "implicit plane";
        return c;
    }
    if (surf.GetType() == GeomAbs_Cylinder) {
        auto ax = mate_axis(doc, instance, face);
        if (!ax) return std::nullopt;
        gp_Vec v(ax->point, mid);
        gp_Vec axial = gp_Vec(ax->dir) * v.Dot(gp_Vec(ax->dir));
        gp_Pnt origin = ax->point.Translated(axial);
        gp_Dir z = ax->dir;
        gp_Vec radial(origin, mid);
        gp_Dir x = radial.Magnitude() > 1e-9 ? gp_Dir(radial) : gp_Dir(1, 0, 0);
        if (std::abs(x.Dot(z)) > 0.95) x = z.Crossed(gp_Dir(0, 1, 0));
        c.origin = {origin.X(), origin.Y(), origin.Z()};
        c.z_dir = {z.X(), z.Y(), z.Z()};
        c.x_dir = {x.X(), x.Y(), x.Z()};
        c.name = "implicit cylinder";
        return c;
    }
    return std::nullopt;
}

namespace {

// Rotation of `from` onto `to` about `about`, as a world-space gp_Trsf.
gp_Trsf rotation_about(const gp_Pnt& about, const gp_Dir& from, const gp_Dir& to) {
    gp_Trsf out;
    gp_Quaternion q{gp_Vec(from), gp_Vec(to)};
    gp_Trsf rot;
    rot.SetRotation(q);
    gp_Trsf to_origin, back;
    to_origin.SetTranslation(gp_Vec(about.XYZ().Reversed()));
    back.SetTranslation(gp_Vec(about.XYZ()));
    out = back * rot * to_origin;
    return out;
}

// Writes correction * current placement back onto the instance.
bool move_instance(Document& doc, const EntityId& instance_id, const gp_Trsf& correction) {
    const Instance* inst = doc.instance(instance_id);
    if (!inst) return false;
    gp_Trsf t = correction * transform_of(*inst);
    gp_Quaternion q = t.GetRotation();
    gp_XYZ tr = t.TranslationPart();
    return doc.set_instance_transform(instance_id, {tr.X(), tr.Y(), tr.Z()},
                                      {q.X(), q.Y(), q.Z(), q.W()});
}

}  // namespace

namespace {
double mate_linear_offset(const Document& doc, const Mate& m) {
    if (m.fit.empty()) return m.offset;
    auto f = parse_fit_class(m.fit);
    if (!f) return m.offset;
    return 2.0 * doc.active_fit_profile().fit_mm(*f);
}
}  // namespace

bool apply_mate(Document& doc, const Mate& m) {
    if (m.type == MateType::Fixed) return doc.instance(m.instance_b) != nullptr;
    if (m.instance_b.is_null() || !doc.instance(m.instance_b)) {
        log::error("mate " + m.name + ": instance_b must be a component instance");
        return false;
    }
    // Fix restraint: skip transforms (instance stays where it was placed).
    if (doc.instance(m.instance_b)->fixed) return true;
    switch (m.type) {
        case MateType::Distance:
        case MateType::PlaneCoincident: {
            auto a = mate_plane(doc, m.instance_a, m.face_a);
            auto b = mate_plane(doc, m.instance_b, m.face_b);
            if (!a || !b) {
                log::error("mate " + m.name + ": planar faces required");
                return false;
            }
            gp_Dir target = m.flip ? a->normal : a->normal.Reversed();
            gp_Trsf corr = rotation_about(b->point, b->normal, target);
            double gap = gp_Vec(a->point, b->point).Dot(gp_Vec(a->normal));
            double want = mate_linear_offset(doc, m);
            if (m.has_limits) {
                if (m.type == MateType::Distance && gap >= m.limit_min && gap <= m.limit_max)
                    want = gap;  // DOF inside the stop band
                else
                    want = std::clamp(want, m.limit_min, m.limit_max);
            }
            gp_Trsf shift;
            shift.SetTranslation(gp_Vec(a->normal) * (want - gap));
            return move_instance(doc, m.instance_b, shift * corr);
        }
        case MateType::Angle: {
            auto a = mate_plane(doc, m.instance_a, m.face_a);
            auto b = mate_plane(doc, m.instance_b, m.face_b);
            if (!a || !b) {
                log::error("mate " + m.name + ": planar faces required");
                return false;
            }
            gp_Vec na(a->normal);
            gp_Vec nb(b->normal);
            double current = std::atan2(na.Crossed(nb).Magnitude(), na.Dot(nb)) * 180.0 / M_PI;
            if (na.Dot(nb) < 0.0 && !m.flip) current = 180.0 - current;
            double want = m.offset;
            if (m.has_limits) want = std::clamp(want, m.limit_min, m.limit_max);
            gp_Vec axis = na.Crossed(nb);
            if (axis.Magnitude() < 1e-12) {
                axis = na.Crossed(gp_Vec(1, 0, 0));
                if (axis.Magnitude() < 1e-12) axis = na.Crossed(gp_Vec(0, 1, 0));
            }
            gp_Trsf spin;
            spin.SetRotation(gp_Ax1(b->point, gp_Dir(axis)),
                             (want - current) * M_PI / 180.0);
            return move_instance(doc, m.instance_b, spin);
        }
        case MateType::PlaneParallel: {
            // Align normals (orientation only); leave translation free — the
            // SolidWorks Parallel standard mate for planar faces.
            auto a = mate_plane(doc, m.instance_a, m.face_a);
            auto b = mate_plane(doc, m.instance_b, m.face_b);
            if (!a || !b) {
                log::error("mate " + m.name + ": planar faces required");
                return false;
            }
            gp_Dir target = a->normal;
            if (gp_Vec(b->normal).Dot(gp_Vec(target)) < 0.0) target.Reverse();
            if (m.flip) target.Reverse();
            gp_Trsf corr = rotation_about(b->point, b->normal, target);
            return move_instance(doc, m.instance_b, corr);
        }
        case MateType::Tangent: {
            auto pl_a = mate_plane(doc, m.instance_a, m.face_a);
            auto ax_b = mate_axis(doc, m.instance_b, m.face_b);
            auto pl_b = mate_plane(doc, m.instance_b, m.face_b);
            auto ax_a = mate_axis(doc, m.instance_a, m.face_a);
            const bool cyl_on_b = bool(ax_b) && bool(pl_a);
            const bool cyl_on_a = bool(ax_a) && bool(pl_b);
            if (!cyl_on_b && !cyl_on_a) {
                log::error("mate " + m.name + ": tangent needs a cylinder and a plane");
                return false;
            }
            auto radius_of = [&](const EntityId& inst, const EntityId& face) -> std::optional<double> {
                TopoDS_Shape f = reference_face(doc, inst, face);
                if (f.IsNull()) return std::nullopt;
                BRepAdaptor_Surface surf(TopoDS::Face(f));
                if (surf.GetType() != GeomAbs_Cylinder) return std::nullopt;
                return surf.Cylinder().Radius();
            };
            MatePlane pl = cyl_on_b ? *pl_a : *pl_b;
            MateAxis ax = cyl_on_b ? *ax_b : *ax_a;
            auto Ropt = radius_of(cyl_on_b ? m.instance_b : m.instance_a,
                                  cyl_on_b ? m.face_b : m.face_a);
            if (!Ropt) return false;
            const double R = *Ropt;
            gp_Vec n(pl.normal);
            gp_Vec axis(ax.dir);
            gp_Pnt rot_about = cyl_on_b ? ax.point : pl.point;
            gp_Dir rot_from = cyl_on_b ? ax.dir : pl.normal;
            gp_Dir rot_to = rot_from;
            if (cyl_on_b) {
                gp_Vec axis_in_plane = axis - n * axis.Dot(n);
                if (axis_in_plane.Magnitude() < 1e-9) {
                    axis_in_plane = gp_Vec(pl.normal).Crossed(gp_Vec(1, 0, 0));
                    if (axis_in_plane.Magnitude() < 1e-9)
                        axis_in_plane = gp_Vec(pl.normal).Crossed(gp_Vec(0, 1, 0));
                }
                rot_to = gp_Dir(axis_in_plane);
                if (axis.Dot(gp_Vec(rot_to)) < 0.0) rot_to.Reverse();
            } else {
                gp_Vec n_perp = n - gp_Vec(ax.dir) * n.Dot(gp_Vec(ax.dir));
                if (n_perp.Magnitude() < 1e-9) n_perp = gp_Vec(ax.dir).Crossed(gp_Vec(1, 0, 0));
                if (n_perp.Magnitude() < 1e-9) n_perp = gp_Vec(ax.dir).Crossed(gp_Vec(0, 1, 0));
                rot_to = gp_Dir(n_perp);
                if (n.Dot(gp_Vec(rot_to)) < 0.0) rot_to.Reverse();
            }
            gp_Trsf corr = rotation_about(rot_about, rot_from, rot_to);
            gp_Pnt axis_pt = ax.point.Transformed(corr);
            gp_Pnt plane_pt = pl.point.Transformed(cyl_on_b ? gp_Trsf() : corr);
            gp_Vec n_now = cyl_on_b ? n : gp_Vec(rot_to);
            double d = gp_Vec(plane_pt, axis_pt).Dot(n_now);
            double want = (m.flip ? -R : R) + mate_linear_offset(doc, m);
            gp_Trsf shift;
            shift.SetTranslation(n_now * (want - d));
            return move_instance(doc, m.instance_b, shift * corr);
        }
        case MateType::Concentric: {
            auto a = mate_axis(doc, m.instance_a, m.face_a);
            auto b = mate_axis(doc, m.instance_b, m.face_b);
            if (!a || !b) {
                log::error("mate " + m.name + ": cylindrical faces required");
                return false;
            }
            gp_Dir target = a->dir;
            if (m.flip) {
                if (gp_Vec(b->dir).Dot(gp_Vec(target)) > 0.0) target.Reverse();
            } else if (gp_Vec(b->dir).Dot(gp_Vec(target)) < 0.0) {
                target.Reverse();
            }
            gp_Trsf corr = rotation_about(b->point, b->dir, target);
            // After rotation b->point is unchanged; translate its radial
            // offset from axis A to zero (axial slide stays free).
            gp_Vec v(b->point, a->point);
            gp_Vec axial = gp_Vec(a->dir) * v.Dot(gp_Vec(a->dir));
            gp_Trsf shift;
            shift.SetTranslation(v - axial);
            return move_instance(doc, m.instance_b, shift * corr);
        }
        case MateType::EdgeCoincident: {
            auto a = mate_line(doc, m.instance_a, m.face_a);
            auto b = mate_line(doc, m.instance_b, m.face_b);
            if (!a || !b) {
                log::error("mate " + m.name + ": linear edges required");
                return false;
            }
            gp_Dir target = a->dir;
            if (m.flip) {
                if (gp_Vec(b->dir).Dot(gp_Vec(target)) > 0.0) target.Reverse();
            } else if (gp_Vec(b->dir).Dot(gp_Vec(target)) < 0.0) {
                target.Reverse();
            }
            gp_Trsf corr = rotation_about(b->point, b->dir, target);
            gp_Vec v(b->point, a->point);
            gp_Vec axial = gp_Vec(a->dir) * v.Dot(gp_Vec(a->dir));
            gp_Trsf shift;
            shift.SetTranslation(v - axial);
            return move_instance(doc, m.instance_b, shift * corr);
        }
        case MateType::Fastened: {
            auto a = implicit_connector(doc, m.instance_a, m.face_a);
            auto b = implicit_connector(doc, m.instance_b, m.face_b);
            if (!a || !b) {
                log::error("mate " + m.name + ": connectors require planar or cylindrical faces");
                return false;
            }
            gp_Pnt oa(a->origin[0], a->origin[1], a->origin[2]);
            gp_Pnt ob(b->origin[0], b->origin[1], b->origin[2]);
            gp_Dir za(a->z_dir[0], a->z_dir[1], a->z_dir[2]);
            gp_Dir zb(b->z_dir[0], b->z_dir[1], b->z_dir[2]);
            gp_Dir xa(a->x_dir[0], a->x_dir[1], a->x_dir[2]);
            gp_Dir xb(b->x_dir[0], b->x_dir[1], b->x_dir[2]);
            gp_Dir z_target = m.flip ? za : za.Reversed();
            gp_Trsf corr = rotation_about(ob, zb, z_target);
            gp_Vec xb_rot = gp_Vec(xb).Transformed(corr);
            gp_Vec xa_vec(xa);
            gp_Vec z_t(z_target);
            gp_Vec xb_in = xb_rot - z_t * xb_rot.Dot(z_t);
            gp_Vec xa_in = xa_vec - z_t * xa_vec.Dot(z_t);
            if (xb_in.Magnitude() > 1e-9 && xa_in.Magnitude() > 1e-9) {
                gp_Trsf spin = rotation_about(ob, gp_Dir(xb_in), gp_Dir(xa_in));
                corr = spin * corr;
            }
            gp_Pnt dest = oa.Translated(gp_Vec(za) * mate_linear_offset(doc, m));
            gp_Trsf shift;
            shift.SetTranslation(gp_Vec(ob, dest));
            return move_instance(doc, m.instance_b, shift * corr);
        }
        case MateType::Fixed:
            break;
    }
    return false;
}

bool solve_mates(Document& doc) {
    constexpr int kMaxPasses = 16;
    constexpr double kTol = 1e-9;

    for (int pass = 0; pass < kMaxPasses; ++pass) {
        std::vector<std::array<double, 3>> t0;
        std::vector<std::array<double, 4>> q0;
        t0.reserve(doc.instances().size());
        q0.reserve(doc.instances().size());
        for (const auto& inst : doc.instances()) {
            t0.push_back(inst.translation);
            q0.push_back(inst.rotation_quat);
        }

        bool ok = true;
        for (const auto& m : doc.mates()) ok = apply_mate(doc, m) && ok;
        if (!ok) return false;

        double moved = 0.0;
        const auto& now = doc.instances();
        for (size_t i = 0; i < now.size(); ++i) {
            double dt = 0.0;
            for (int k = 0; k < 3; ++k) {
                double d = now[i].translation[k] - t0[i][k];
                dt += d * d;
            }
            dt = std::sqrt(dt);
            double dq = 0.0;
            for (int k = 0; k < 4; ++k) {
                double d = now[i].rotation_quat[k] - q0[i][k];
                dq += d * d;
            }
            dq = std::sqrt(dq);
            moved = std::max(moved, std::max(dt, dq));
        }
        if (moved < kTol) return true;
    }
    return false;
}

}  // namespace sx
