#include "sx/sketch.hpp"
#include "sx/variables.hpp"

#include <BRepBuilderAPI_MakeEdge.hxx>
#include <Geom_BSplineCurve.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <GeomAPI_ProjectPointOnCurve.hxx>
#include <NCollection_Array1.hxx>
#include <NCollection_HArray1.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopoDS_Edge.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <optional>
#include <set>
#include <string>
#include <vector>

namespace sx {

namespace {

gp_Pnt plane_to3d(const SketchPlane& pl, double u, double v) {
    return gp_Pnt(pl.origin[0] + u * pl.x_dir[0] + v * pl.y_dir[0],
                  pl.origin[1] + u * pl.x_dir[1] + v * pl.y_dir[1],
                  pl.origin[2] + u * pl.x_dir[2] + v * pl.y_dir[2]);
}

Handle(Geom_BSplineCurve) interpolate_fits(
    const SketchPlane& pl, const std::vector<std::array<double, 2>>& fits,
    const std::optional<std::array<double, 2>>& start_t = std::nullopt,
    const std::optional<std::array<double, 2>>& end_t = std::nullopt) {
    if (fits.size() < 2) return {};
    const int n = static_cast<int>(fits.size());
    Handle(TColgp_HArray1OfPnt) arr = new TColgp_HArray1OfPnt(1, n);
    for (int i = 0; i < n; ++i)
        arr->SetValue(i + 1, plane_to3d(pl, fits[static_cast<size_t>(i)][0],
                                        fits[static_cast<size_t>(i)][1]));
    GeomAPI_Interpolate interp(arr, false, 1.0e-7);
    if (start_t || end_t) {
        NCollection_Array1<gp_Vec> tans(1, n);
        Handle(NCollection_HArray1<bool>) flags = new NCollection_HArray1<bool>(1, n);
        for (int i = 1; i <= n; ++i) {
            tans.SetValue(i, gp_Vec(0, 0, 0));
            flags->SetValue(i, false);
        }
        auto to_vec = [&](const std::array<double, 2>& uv) {
            const gp_Pnt a = plane_to3d(pl, 0, 0);
            const gp_Pnt b = plane_to3d(pl, uv[0], uv[1]);
            return gp_Vec(a, b);
        };
        if (start_t && std::hypot((*start_t)[0], (*start_t)[1]) > 1e-6) {
            tans.SetValue(1, to_vec(*start_t));
            flags->SetValue(1, true);
        }
        if (end_t && std::hypot((*end_t)[0], (*end_t)[1]) > 1e-6) {
            tans.SetValue(n, to_vec(*end_t));
            flags->SetValue(n, true);
        }
        interp.Load(tans, flags, false);
    }
    interp.Perform();
    if (!interp.IsDone()) return {};
    return interp.Curve();
}

constexpr double kPi = 3.14159265358979323846;
constexpr double kTwoPi = 2.0 * kPi;
// Far enough to catch a 2π branch swap, tight enough to keep float noise.
constexpr double kArcAngleTol = 1e-2;

double wrap_signed_angle(double d) {
    d = std::fmod(d, kTwoPi);
    if (d > kPi) d -= kTwoPi;
    if (d <= -kPi) d += kTwoPi;
    return d;
}

double ccw_sweep(double from, double to) {
    double s = to - from;
    while (s <= 0.0) s += kTwoPi;
    while (s > kTwoPi) s -= kTwoPi;
    return s;
}

// True when start_angle/end_angle do not name the stored endpoints. Writes
// the CCW sweep of those endpoints (end = start + sweep, sweep in (0, 2π]).
bool arc_angles_from_endpoints(double cx, double cy, double sa, double ea,
                               double sx, double sy, double ex, double ey,
                               double& sa_out, double& ea_out) {
    const double sa_pt = std::atan2(sy - cy, sx - cx);
    const double ea_pt = std::atan2(ey - cy, ex - cx);
    if (std::abs(wrap_signed_angle(sa - sa_pt)) <= kArcAngleTol &&
        std::abs(wrap_signed_angle(ea - ea_pt)) <= kArcAngleTol)
        return false;
    double sweep = ccw_sweep(sa_pt, ea_pt);
    if (sweep < 1e-9) sweep = kTwoPi;
    sa_out = sa_pt;
    ea_out = sa_pt + sweep;
    return true;
}

}  // namespace

const char* to_string(ConstraintType t) {
    switch (t) {
        case ConstraintType::Coincident: return "coincident";
        case ConstraintType::Horizontal: return "horizontal";
        case ConstraintType::Vertical: return "vertical";
        case ConstraintType::Parallel: return "parallel";
        case ConstraintType::Perpendicular: return "perpendicular";
        case ConstraintType::PointOnLine: return "point_on_line";
        case ConstraintType::Tangent: return "tangent";
        case ConstraintType::Equal: return "equal";
        case ConstraintType::Distance: return "distance";
        case ConstraintType::Radius: return "radius";
        case ConstraintType::Angle: return "angle";
        case ConstraintType::Midpoint: return "midpoint";
        case ConstraintType::Symmetric: return "symmetric";
        case ConstraintType::Fix: return "fix";
        case ConstraintType::Diameter: return "diameter";
        case ConstraintType::Concentric: return "concentric";
        case ConstraintType::Collinear: return "collinear";
    }
    return "unknown";
}

std::optional<ConstraintType> constraint_type_from_string(const std::string& s) {
    using CT = ConstraintType;
    for (CT ct : {CT::Coincident, CT::Horizontal, CT::Vertical, CT::Parallel,
                  CT::Perpendicular, CT::PointOnLine, CT::Tangent, CT::Equal,
                  CT::Distance, CT::Radius, CT::Angle, CT::Midpoint, CT::Symmetric,
                  CT::Fix, CT::Diameter, CT::Concentric, CT::Collinear}) {
        if (s == to_string(ct)) return ct;
    }
    return std::nullopt;
}

std::array<double, 3> SketchPlane::normal() const {
    return {x_dir[1] * y_dir[2] - x_dir[2] * y_dir[1],
            x_dir[2] * y_dir[0] - x_dir[0] * y_dir[2],
            x_dir[0] * y_dir[1] - x_dir[1] * y_dir[0]};
}

Sketch::Sketch(std::string name, SketchPlane plane)
    : id_(EntityId::generate()), name_(std::move(name)), plane_(plane) {}

void Sketch::set_plane(SketchPlane plane) {
    plane_ = std::move(plane);
    revision_++;
}

size_t Sketch::push_params(std::initializer_list<double> values) {
    size_t first = params_.size();
    for (double v : values) params_.push_back(v);
    return first;
}

EntityId Sketch::add_point(double x, double y) {
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::Point;
    size_t base = push_params({x, y});
    e.params = {base, base + 1};
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

EntityId Sketch::add_line(double x1, double y1, double x2, double y2) {
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::Line;
    size_t base = push_params({x1, y1, x2, y2});
    e.params = {base, base + 1, base + 2, base + 3};
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

EntityId Sketch::add_circle(double cx, double cy, double r) {
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::Circle;
    size_t base = push_params({cx, cy, r});
    e.params = {base, base + 1, base + 2};
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

EntityId Sketch::add_arc(double cx, double cy, double r, double start_angle,
                         double end_angle) {
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::Arc;
    double sx = cx + r * std::cos(start_angle), sy = cy + r * std::sin(start_angle);
    double ex = cx + r * std::cos(end_angle), ey = cy + r * std::sin(end_angle);
    size_t base = push_params({cx, cy, r, start_angle, end_angle, sx, sy, ex, ey});
    e.params.resize(9);
    for (size_t i = 0; i < 9; ++i) e.params[i] = base + i;
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

EntityId Sketch::add_ellipse(double cx, double cy, double rx, double ry, double angle) {
    if (rx < 0.0) rx = -rx;
    if (ry < 0.0) ry = -ry;
    if (rx < 1e-9 || ry < 1e-9) return {};
    if (rx < ry) {
        std::swap(rx, ry);
        angle += kPi * 0.5;
    }
    const double c = std::sqrt(std::max(0.0, rx * rx - ry * ry));
    const double f1x = cx + c * std::cos(angle);
    const double f1y = cy + c * std::sin(angle);
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::Ellipse;
    size_t base = push_params({cx, cy, f1x, f1y, ry});
    e.params = {base, base + 1, base + 2, base + 3, base + 4};
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

EntityId Sketch::add_elliptical_arc(double cx, double cy, double rx, double ry, double angle,
                                    double start_angle, double end_angle) {
    if (rx < 0.0) rx = -rx;
    if (ry < 0.0) ry = -ry;
    if (rx < 1e-9 || ry < 1e-9) return {};
    if (rx < ry) {
        std::swap(rx, ry);
        angle += kPi * 0.5;
        start_angle -= kPi * 0.5;
        end_angle -= kPi * 0.5;
    }
    const double c = std::sqrt(std::max(0.0, rx * rx - ry * ry));
    const double ca = std::cos(angle), sa = std::sin(angle);
    const double f1x = cx + c * ca;
    const double f1y = cy + c * sa;
    auto at = [&](double t) {
        const double u = rx * std::cos(t), v = ry * std::sin(t);
        return std::array<double, 2>{cx + u * ca - v * sa, cy + u * sa + v * ca};
    };
    const auto ps = at(start_angle);
    const auto pe = at(end_angle);
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::EllipticalArc;
    size_t base = push_params({cx, cy, f1x, f1y, ry, start_angle, end_angle,
                               ps[0], ps[1], pe[0], pe[1]});
    e.params.resize(11);
    for (size_t i = 0; i < 11; ++i) e.params[i] = base + i;
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

void Sketch::reconcile_arc_angles() {
    bool changed = false;
    for (const auto& e : entities_) {
        if (e.type != SketchEntityType::Arc || e.params.size() < 9) continue;
        const double cx = param(e.params[0]);
        const double cy = param(e.params[1]);
        const double sa = param(e.params[3]);
        const double ea = param(e.params[4]);
        double sa_fix = sa, ea_fix = ea;
        if (!arc_angles_from_endpoints(cx, cy, sa, ea, param(e.params[5]), param(e.params[6]),
                                       param(e.params[7]), param(e.params[8]), sa_fix, ea_fix))
            continue;
        param_mut(e.params[3]) = sa_fix;
        param_mut(e.params[4]) = ea_fix;
        changed = true;
    }
    if (changed) ++revision_;
}

EntityId Sketch::add_spline(const std::vector<std::array<double, 2>>& fit_points) {
    if (fit_points.size() < 2) return {};
    SketchEntity e;
    e.id = EntityId::generate();
    e.type = SketchEntityType::Spline;
    // Layout: [n, x0, y0, x1, y1, ...]
    std::vector<double> vals;
    vals.push_back(static_cast<double>(fit_points.size()));
    for (const auto& pt : fit_points) {
        vals.push_back(pt[0]);
        vals.push_back(pt[1]);
    }
    size_t base = params_.size();
    for (double v : vals) params_.push_back(v);
    e.params.resize(vals.size());
    for (size_t i = 0; i < vals.size(); ++i) e.params[i] = base + i;
    entities_.push_back(e);
    ++revision_;
    return e.id;
}

bool Sketch::remove_entity(const EntityId& id) {
    auto it = std::find_if(entities_.begin(), entities_.end(),
                           [&](const SketchEntity& e) { return e.id == id; });
    if (it == entities_.end()) return false;
    entities_.erase(it);
    // Drop constraints referencing the removed entity. Parameters stay
    // allocated in the deque (addresses of live params must not move).
    constraints_.erase(
        std::remove_if(constraints_.begin(), constraints_.end(),
                       [&](const SketchConstraint& c) {
                           for (const auto& r : c.refs)
                               if (r.entity == id) return true;
                           return false;
                       }),
        constraints_.end());
    ++revision_;
    return true;
}

void Sketch::set_construction(const EntityId& id, bool construction) {
    for (auto& e : entities_)
        if (e.id == id) {
            e.construction = construction;
            ++revision_;
            return;
        }
}

bool Sketch::is_construction(const EntityId& id) const {
    const SketchEntity* e = entity(id);
    return e != nullptr && e->construction;
}

void Sketch::set_external(const EntityId& id, bool external, const std::string& projected_from) {
    for (auto& e : entities_)
        if (e.id == id) {
            e.external = external;
            e.projected_from = projected_from;
            ++revision_;
            return;
        }
}

bool Sketch::is_external(const EntityId& id) const {
    const SketchEntity* e = entity(id);
    return e != nullptr && e->external;
}

const SketchEntity* Sketch::entity(const EntityId& id) const {
    for (const auto& e : entities_)
        if (e.id == id) return &e;
    return nullptr;
}

SketchEntity* Sketch::entity_mut(const EntityId& id) {
    for (auto& e : entities_)
        if (e.id == id) return &e;
    return nullptr;
}

EntityId Sketch::add_constraint(ConstraintType type, std::vector<PointRef> refs,
                                double value, bool driving) {
    SketchConstraint c;
    c.id = EntityId::generate();
    c.type = type;
    c.refs = std::move(refs);
    c.value = value;
    c.driving = driving;
    // Snapshot geometry for Fix.
    if (type == ConstraintType::Fix && !c.refs.empty()) {
        const SketchEntity* e = entity(c.refs[0].entity);
        if (e) {
            if (e->type == SketchEntityType::Point) {
                c.locked = {params_[e->params[0]], params_[e->params[1]]};
            } else if (e->type == SketchEntityType::Line) {
                // Start/End pin one vertex so Horizontal can still flatten
                // a line that touches the origin (ui_tests quad). Self locks
                // both ends.
                if (c.refs[0].role == PointRole::Start) {
                    c.locked = {params_[e->params[0]], params_[e->params[1]]};
                } else if (c.refs[0].role == PointRole::End) {
                    c.locked = {params_[e->params[2]], params_[e->params[3]]};
                } else {
                    c.locked = {params_[e->params[0]], params_[e->params[1]],
                                params_[e->params[2]], params_[e->params[3]]};
                }
            } else if (e->type == SketchEntityType::Circle) {
                // role center locks the centre only. A full Fix also locks the
                // radius and makes a driving radius dimension redundant.
                if (c.refs[0].role == PointRole::Center)
                    c.locked = {params_[e->params[0]], params_[e->params[1]]};
                else
                    c.locked = {params_[e->params[0]], params_[e->params[1]], params_[e->params[2]]};
            } else if (e->type == SketchEntityType::Ellipse ||
                       e->type == SketchEntityType::EllipticalArc) {
                // Centre role (and Self) snapshot cx,cy so Fix is not a silent
                // no-op. Extra locked values freeze focus1 + radmin (projected).
                if (c.refs[0].role == PointRole::Center || c.refs[0].role == PointRole::Self) {
                    c.locked = {params_[e->params[0]], params_[e->params[1]]};
                    if (c.refs[0].role == PointRole::Self && e->params.size() >= 5) {
                        c.locked.push_back(params_[e->params[2]]);
                        c.locked.push_back(params_[e->params[3]]);
                        c.locked.push_back(params_[e->params[4]]);
                    }
                } else {
                    c.locked = {params_[e->params[0]], params_[e->params[1]]};
                }
            } else if (e->type == SketchEntityType::Spline) {
                c.locked.clear();
                for (size_t i = 1; i < e->params.size(); ++i)
                    c.locked.push_back(params_[e->params[i]]);
            }
        }
    }
    constraints_.push_back(c);
    ++revision_;
    return c.id;
}

bool Sketch::remove_constraint(const EntityId& id) {
    auto it = std::find_if(constraints_.begin(), constraints_.end(),
                           [&](const SketchConstraint& c) { return c.id == id; });
    if (it == constraints_.end()) return false;
    constraints_.erase(it);
    ++revision_;
    return true;
}

bool Sketch::set_constraint_value(const EntityId& id, double value) {
    for (auto& c : constraints_)
        if (c.id == id) {
            c.value = value;
            c.expr.clear();
            ++revision_;
            return true;
        }
    return false;
}

SketchConstraint* Sketch::constraint_mut(const EntityId& id) {
    for (auto& c : constraints_)
        if (c.id == id) return &c;
    return nullptr;
}

bool Sketch::set_constraint_expr(const EntityId& id, const std::string& expr) {
    for (auto& c : constraints_)
        if (c.id == id) {
            c.expr = expr;
            ++revision_;
            return true;
        }
    return false;
}

bool Sketch::set_constraint_driving(const EntityId& id, bool driving) {
    for (auto& c : constraints_)
        if (c.id == id) {
            c.driving = driving;
            ++revision_;
            return true;
        }
    return false;
}

bool Sketch::set_constraint_weak(const EntityId& id, bool weak) {
    for (auto& c : constraints_)
        if (c.id == id) {
            c.weak = weak;
            ++revision_;
            return true;
        }
    return false;
}

int Sketch::drop_weak_constraints() {
    const auto before = constraints_.size();
    std::erase_if(constraints_, [](const SketchConstraint& c) { return c.weak; });
    const int n = static_cast<int>(before - constraints_.size());
    if (n > 0) ++revision_;
    return n;
}

bool Sketch::resolve_expressions(const std::map<std::string, double>& env, std::string* err) {
    for (auto& c : constraints_) {
        if (c.expr.empty()) continue;
        std::string e = c.expr;
        if (!e.empty() && e[0] == '=') e = e.substr(1);
        try {
            c.value = eval_expression(e, env);
        } catch (const std::exception& ex) {
            if (err) *err = ex.what();
            return false;
        }
    }
    return true;
}

std::optional<std::array<double, 2>> Sketch::point_pos(const PointRef& ref) const {
    const SketchEntity* e = entity(ref.entity);
    if (!e) return std::nullopt;
    auto p = [&](size_t i) { return params_[e->params[i]]; };
    switch (e->type) {
        case SketchEntityType::Point:
            return std::array<double, 2>{p(0), p(1)};
        case SketchEntityType::Line:
            if (ref.role == PointRole::Start) return std::array<double, 2>{p(0), p(1)};
            if (ref.role == PointRole::End) return std::array<double, 2>{p(2), p(3)};
            return std::nullopt;
        case SketchEntityType::Circle:
            if (ref.role == PointRole::Center || ref.role == PointRole::Self)
                return std::array<double, 2>{p(0), p(1)};
            return std::nullopt;
        case SketchEntityType::Arc:
            if (ref.role == PointRole::Center) return std::array<double, 2>{p(0), p(1)};
            if (ref.role == PointRole::Start) return std::array<double, 2>{p(5), p(6)};
            if (ref.role == PointRole::End) return std::array<double, 2>{p(7), p(8)};
            return std::nullopt;
        case SketchEntityType::Spline: {
            auto fits = spline_fit_points(ref.entity);
            if (fits.empty()) return std::nullopt;
            if (ref.role == PointRole::End) return fits.back();
            return fits.front();  // Self / Start
        }
        case SketchEntityType::Ellipse: {
            auto ax = ellipse_axes(ref.entity);
            if (!ax) return std::nullopt;
            const double cx = (*ax)[0], cy = (*ax)[1], rx = (*ax)[2], ry = (*ax)[3], ang = (*ax)[4];
            const double ca = std::cos(ang), sa = std::sin(ang);
            if (ref.role == PointRole::Center || ref.role == PointRole::Self)
                return std::array<double, 2>{cx, cy};
            if (ref.role == PointRole::Start) return std::array<double, 2>{cx + rx * ca, cy + rx * sa};
            if (ref.role == PointRole::End) return std::array<double, 2>{cx - rx * ca, cy - rx * sa};
            if (ref.role == PointRole::MinorStart)
                return std::array<double, 2>{cx - ry * sa, cy + ry * ca};
            if (ref.role == PointRole::MinorEnd)
                return std::array<double, 2>{cx + ry * sa, cy - ry * ca};
            return std::nullopt;
        }
        case SketchEntityType::EllipticalArc: {
            if (e->params.size() < 11) return std::nullopt;
            if (ref.role == PointRole::Center || ref.role == PointRole::Self)
                return std::array<double, 2>{p(0), p(1)};
            if (ref.role == PointRole::Start) return std::array<double, 2>{p(7), p(8)};
            if (ref.role == PointRole::End) return std::array<double, 2>{p(9), p(10)};
            return std::nullopt;
        }
    }
    return std::nullopt;
}

std::vector<std::array<double, 2>> Sketch::spline_fit_points(const EntityId& id) const {
    std::vector<std::array<double, 2>> out;
    const SketchEntity* e = entity(id);
    if (!e || e->type != SketchEntityType::Spline || e->params.size() < 3) return out;
    int n = static_cast<int>(params_[e->params[0]]);
    if (n < 2 || e->params.size() < static_cast<size_t>(1 + 2 * n)) return out;
    for (int i = 0; i < n; ++i) {
        out.push_back({params_[e->params[1 + 2 * i]], params_[e->params[2 + 2 * i]]});
    }
    return out;
}

static Handle(Geom_BSplineCurve) interpolating_curve(const Sketch& sk, const EntityId& id) {
    return interpolate_fits(sk.plane(), sk.spline_fit_points(id),
                            sk.spline_end_tangent(id, true),
                            sk.spline_end_tangent(id, false));
}

TopoDS_Edge Sketch::spline_edge(const EntityId& id) const {
    Handle(Geom_BSplineCurve) c = interpolating_curve(*this, id);
    if (c.IsNull()) return {};
    BRepBuilderAPI_MakeEdge mk(c);
    return mk.IsDone() ? mk.Edge() : TopoDS_Edge{};
}

std::vector<std::array<double, 2>> Sketch::spline_samples(const EntityId& id, int n) const {
    std::vector<std::array<double, 2>> out;
    Handle(Geom_BSplineCurve) c = interpolating_curve(*this, id);
    if (c.IsNull() || n < 2) return spline_fit_points(id);
    const double u0 = c->FirstParameter();
    const double u1 = c->LastParameter();
    out.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const double t = u0 + (u1 - u0) * (static_cast<double>(i) / (n - 1));
        out.push_back(to_sketch_uv({c->Value(t).X(), c->Value(t).Y(), c->Value(t).Z()}));
    }
    return out;
}

Sketch::SplineGeom Sketch::spline_geom(const EntityId& id) const {
    SplineGeom g;
    Handle(Geom_BSplineCurve) c = interpolating_curve(*this, id);
    if (c.IsNull()) return g;
    g.degree = c->Degree();
    g.ok = true;
    for (int i = 1; i <= c->NbPoles(); ++i) {
        const gp_Pnt p = c->Pole(i);
        g.poles.push_back(to_sketch_uv({p.X(), p.Y(), p.Z()}));
    }
    for (int i = 1; i <= c->NbKnots(); ++i) {
        g.knots.push_back(c->Knot(i));
        g.multiplicities.push_back(c->Multiplicity(i));
    }
    return g;
}

std::vector<std::array<double, 2>> Sketch::interpolate_samples(
    const std::vector<std::array<double, 2>>& fit_points, int n) {
    SketchPlane pl;
    Handle(Geom_BSplineCurve) c = interpolate_fits(pl, fit_points);
    if (c.IsNull() || n < 2) return fit_points;
    const double u0 = c->FirstParameter();
    const double u1 = c->LastParameter();
    std::vector<std::array<double, 2>> out;
    out.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const double t = u0 + (u1 - u0) * (static_cast<double>(i) / (n - 1));
        const gp_Pnt p = c->Value(t);
        out.push_back({p.X(), p.Y()});
    }
    return out;
}

namespace {

constexpr int kTanStart = 1;
constexpr int kTanEnd = 2;
// Extra block after [n, x0, y0, ...]: flags, stx, sty, etx, ety
constexpr int kTanBlock = 5;

int spline_n(const Sketch& sk, const SketchEntity& e) {
    if (e.params.empty()) return 0;
    return static_cast<int>(sk.param(e.params[0]));
}

int tan_index(const SketchEntity& e, int n) { return 1 + 2 * n; }

bool has_tan_block(const SketchEntity& e, int n) {
    return static_cast<int>(e.params.size()) >= 1 + 2 * n + kTanBlock;
}

}  // namespace

bool Sketch::set_spline_fit_point(const EntityId& id, int index, double x, double y) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Spline) return false;
    const int n = spline_n(*this, *e);
    if (index < 0 || index >= n) return false;
    param_mut(e->params[static_cast<size_t>(1 + 2 * index)]) = x;
    param_mut(e->params[static_cast<size_t>(2 + 2 * index)]) = y;
    ++revision_;
    return true;
}

bool Sketch::set_spline_pole(const EntityId& id, int index, double x, double y) {
    Handle(Geom_BSplineCurve) oldc = interpolating_curve(*this, id);
    if (oldc.IsNull()) return false;
    if (index < 0 || index >= oldc->NbPoles()) return false;
    Handle(Geom_BSplineCurve) neu = new Geom_BSplineCurve(*oldc);
    neu->SetPole(index + 1, plane_to3d(plane_, x, y));
    auto fits = spline_fit_points(id);
    for (auto& fp : fits) {
        GeomAPI_ProjectPointOnCurve proj(plane_to3d(plane_, fp[0], fp[1]), oldc);
        if (proj.NbPoints() < 1) continue;
        const gp_Pnt q = neu->Value(proj.LowerDistanceParameter());
        fp = to_sketch_uv({q.X(), q.Y(), q.Z()});
    }
    SketchEntity* e = entity_mut(id);
    if (!e) return false;
    const int n = spline_n(*this, *e);
    const int m = std::min(n, static_cast<int>(fits.size()));
    for (int i = 0; i < m; ++i) {
        param_mut(e->params[static_cast<size_t>(1 + 2 * i)]) = fits[static_cast<size_t>(i)][0];
        param_mut(e->params[static_cast<size_t>(2 + 2 * i)]) = fits[static_cast<size_t>(i)][1];
    }
    ++revision_;
    return true;
}

bool Sketch::set_spline_end_tangent(const EntityId& id, bool at_start, double tx, double ty,
                                    bool enabled) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Spline) return false;
    const int n = spline_n(*this, *e);
    if (n < 2) return false;
    if (!has_tan_block(*e, n)) {
        const size_t base = push_params({0.0, 0.0, 0.0, 0.0, 0.0});
        for (int i = 0; i < kTanBlock; ++i) e->params.push_back(base + static_cast<size_t>(i));
    }
    const int t0 = tan_index(*e, n);
    int flags = static_cast<int>(param(e->params[static_cast<size_t>(t0)]));
    const int bit = at_start ? kTanStart : kTanEnd;
    if (enabled)
        flags |= bit;
    else
        flags &= ~bit;
    param_mut(e->params[static_cast<size_t>(t0)]) = static_cast<double>(flags);
    const int ox = t0 + (at_start ? 1 : 3);
    const int oy = t0 + (at_start ? 2 : 4);
    param_mut(e->params[static_cast<size_t>(ox)]) = tx;
    param_mut(e->params[static_cast<size_t>(oy)]) = ty;
    ++revision_;
    return true;
}

std::optional<std::array<double, 2>> Sketch::spline_end_tangent(const EntityId& id,
                                                               bool at_start) const {
    const SketchEntity* e = entity(id);
    if (!e || e->type != SketchEntityType::Spline) return std::nullopt;
    const int n = spline_n(*this, *e);
    if (!has_tan_block(*e, n)) return std::nullopt;
    const int t0 = tan_index(*e, n);
    const int flags = static_cast<int>(param(e->params[static_cast<size_t>(t0)]));
    const int bit = at_start ? kTanStart : kTanEnd;
    if ((flags & bit) == 0) return std::nullopt;
    const int ox = t0 + (at_start ? 1 : 3);
    const int oy = t0 + (at_start ? 2 : 4);
    return std::array<double, 2>{param(e->params[static_cast<size_t>(ox)]),
                                 param(e->params[static_cast<size_t>(oy)])};
}

std::array<double, 2> Sketch::spline_end_derivative(const EntityId& id, bool at_start) const {
    Handle(Geom_BSplineCurve) c = interpolating_curve(*this, id);
    if (c.IsNull()) return {0, 0};
    const double u = at_start ? c->FirstParameter() : c->LastParameter();
    gp_Pnt p;
    gp_Vec v;
    c->D1(u, p, v);
    const auto a = to_sketch_uv({p.X(), p.Y(), p.Z()});
    const auto b = to_sketch_uv({p.X() + v.X(), p.Y() + v.Y(), p.Z() + v.Z()});
    return {b[0] - a[0], b[1] - a[1]};
}

std::vector<Sketch::CombTooth> Sketch::spline_comb(const EntityId& id, int n, double scale) const {
    std::vector<CombTooth> out;
    Handle(Geom_BSplineCurve) c = interpolating_curve(*this, id);
    if (c.IsNull() || n < 2) return out;
    const auto nn = plane_.normal();
    gp_Dir nd(nn[0], nn[1], nn[2]);
    const double u0 = c->FirstParameter();
    const double u1 = c->LastParameter();
    out.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const double t = u0 + (u1 - u0) * (static_cast<double>(i) / (n - 1));
        gp_Pnt p;
        gp_Vec d1, d2;
        c->D2(t, p, d1, d2);
        CombTooth tooth;
        tooth.at = to_sketch_uv({p.X(), p.Y(), p.Z()});
        const double mag = d1.Magnitude();
        if (mag < 1e-12) {
            tooth.tip = tooth.at;
            out.push_back(tooth);
            continue;
        }
        const double k = d1.Crossed(d2).Magnitude() / (mag * mag * mag);
        gp_Vec side = nd.Crossed(d1);
        if (side.Magnitude() < 1e-12) {
            tooth.tip = tooth.at;
            out.push_back(tooth);
            continue;
        }
        side.Normalize();
        const gp_Pnt tip = p.Translated(side * (k * scale));
        tooth.tip = to_sketch_uv({tip.X(), tip.Y(), tip.Z()});
        out.push_back(tooth);
    }
    return out;
}

void Sketch::sync_spline_line_tangents() {
    for (const auto& c : constraints_) {
        if (c.type != ConstraintType::Tangent || c.refs.size() < 2) continue;
        const SketchEntity* a = entity(c.refs[0].entity);
        const SketchEntity* b = entity(c.refs[1].entity);
        if (!a || !b) continue;
        const SketchEntity* sp = nullptr;
        const SketchEntity* ln = nullptr;
        bool at_start = false;
        if (a->type == SketchEntityType::Spline && b->type == SketchEntityType::Line) {
            sp = a;
            ln = b;
            at_start = c.refs[0].role == PointRole::Start;
        } else if (a->type == SketchEntityType::Line && b->type == SketchEntityType::Spline) {
            sp = b;
            ln = a;
            at_start = c.refs[1].role == PointRole::Start;
        } else {
            continue;
        }
        if (ln->params.size() < 4) continue;
        const double x1 = param(ln->params[0]), y1 = param(ln->params[1]);
        const double x2 = param(ln->params[2]), y2 = param(ln->params[3]);
        auto fits = spline_fit_points(sp->id);
        if (fits.size() < 2) continue;
        const auto& ep = at_start ? fits.front() : fits.back();
        double dx = x2 - x1, dy = y2 - y1;
        const double d1 = std::hypot(x1 - ep[0], y1 - ep[1]);
        const double d2 = std::hypot(x2 - ep[0], y2 - ep[1]);
        if (d2 + 1e-9 < d1) {
            dx = x1 - x2;
            dy = y1 - y2;
        }
        const double len = std::hypot(dx, dy);
        if (len < 1e-9) continue;
        auto cur = spline_end_tangent(sp->id, at_start);
        double mag = cur ? std::hypot((*cur)[0], (*cur)[1]) : 0.0;
        if (mag < 1e-6) {
            const auto der = spline_end_derivative(sp->id, at_start);
            mag = std::hypot(der[0], der[1]);
        }
        if (mag < 1e-6) mag = len;
        set_spline_end_tangent(sp->id, at_start, dx / len * mag, dy / len * mag, true);
    }
}

std::optional<std::array<double, 5>> Sketch::ellipse_axes(const EntityId& id) const {
    const SketchEntity* e = entity(id);
    if (!e || (e->type != SketchEntityType::Ellipse && e->type != SketchEntityType::EllipticalArc) ||
        e->params.size() < 5)
        return std::nullopt;
    const double cx = params_[e->params[0]];
    const double cy = params_[e->params[1]];
    const double f1x = params_[e->params[2]];
    const double f1y = params_[e->params[3]];
    const double b = std::abs(params_[e->params[4]]);
    const double dx = f1x - cx;
    const double dy = f1y - cy;
    const double c = std::hypot(dx, dy);
    const double a = std::sqrt(c * c + b * b);
    const double ang = (c < 1e-12) ? 0.0 : std::atan2(dy, dx);
    return std::array<double, 5>{cx, cy, a, b, ang};
}


TopoDS_Shape Sketch::profile_face(std::string* err) const {
    // All selectable solid regions (Selected Contours default = all). Nested
    // wires remain outer+holes; disjoint regions fuse as a compound of faces.
    // A dangling open chain does not erase contour_faces, but a whole-sketch
    // extrude still refuses it with the existing open-loop message.
    bool stray = false;
    std::string ignored;
    contour_faces_impl(&ignored, &stray);
    if (stray) {
        if (err) *err = "profile has an open loop";
        return {};
    }
    return profile_face_selected({}, err);
}

std::vector<TopoDS_Shape> Sketch::contour_faces(std::string* err) const {
    return contour_faces_impl(err, nullptr, false);
}

std::vector<TopoDS_Shape> Sketch::arrangement_faces(std::string* err) const {
    return contour_faces_impl(err, nullptr, true);
}

std::vector<TopoDS_Shape> Sketch::chained_faces(std::string* err) const {
    return contour_faces_impl(err, nullptr, false, false);
}

std::array<double, 2> Sketch::to_sketch_uv(const std::array<double, 3>& p) const {
    double dx = p[0] - plane_.origin[0];
    double dy = p[1] - plane_.origin[1];
    double dz = p[2] - plane_.origin[2];
    double u = dx * plane_.x_dir[0] + dy * plane_.x_dir[1] + dz * plane_.x_dir[2];
    double v = dx * plane_.y_dir[0] + dy * plane_.y_dir[1] + dz * plane_.y_dir[2];
    return {u, v};
}

EntityId Sketch::project_line_edge(const std::array<double, 3>& a,
                                   const std::array<double, 3>& b,
                                   const std::string& edge_id) {
    auto ua = to_sketch_uv(a), ub = to_sketch_uv(b);
    EntityId id = add_line(ua[0], ua[1], ub[0], ub[1]);
    set_external(id, true, edge_id);
    // Lock projected geometry.
    add_constraint(ConstraintType::Fix, {{id, PointRole::Self}}, 0.0, true);
    return id;
}

EntityId Sketch::project_circle_edge(const std::array<double, 3>& center, double radius,
                                     const std::string& edge_id) {
    auto uc = to_sketch_uv(center);
    EntityId id = add_circle(uc[0], uc[1], radius);
    set_external(id, true, edge_id);
    add_constraint(ConstraintType::Fix, {{id, PointRole::Self}}, 0.0, true);
    return id;
}

EntityId Sketch::project_arc_edge(const std::array<double, 3>& center, double radius,
                                  const std::array<double, 3>& a, const std::array<double, 3>& b,
                                  double span, const std::string& edge_id) {
    auto uc = to_sketch_uv(center);
    auto ua = to_sketch_uv(a);
    auto ub = to_sketch_uv(b);
    double sa = std::atan2(ua[1] - uc[1], ua[0] - uc[0]);
    double ea = std::atan2(ub[1] - uc[1], ub[0] - uc[0]);
    if (ea <= sa) ea += 2.0 * kPi;
    double sweep = ea - sa;
    const double want = std::abs(span);
    if (want > 1e-9 && std::abs(sweep - want) > 0.2 &&
        std::abs((2.0 * kPi - sweep) - want) < 0.2) {
        std::swap(sa, ea);
        if (ea <= sa) ea += 2.0 * kPi;
    }
    EntityId id = add_arc(uc[0], uc[1], radius, sa, ea);
    set_external(id, true, edge_id);
    add_constraint(ConstraintType::Fix, {{id, PointRole::Self}}, 0.0, true);
    return id;
}

EntityId Sketch::project_spline_edge(const std::vector<std::array<double, 2>>& fit_points,
                                     const std::string& edge_id) {
    EntityId id = add_spline(fit_points);
    if (id.is_null()) return {};
    set_external(id, true, edge_id);
    add_constraint(ConstraintType::Fix, {{id, PointRole::Self}}, 0.0, true);
    return id;
}

EntityId Sketch::project_ellipse_edge(double cx, double cy, double rx, double ry, double angle,
                                      const std::string& edge_id) {
    EntityId id = add_ellipse(cx, cy, rx, ry, angle);
    if (id.is_null()) return {};
    set_external(id, true, edge_id);
    add_constraint(ConstraintType::Fix, {{id, PointRole::Self}}, 0.0, true);
    return id;
}

EntityId Sketch::project_elliptical_arc_edge(double cx, double cy, double rx, double ry, double angle,
                                             double start_angle, double end_angle,
                                             const std::string& edge_id) {
    EntityId id = add_elliptical_arc(cx, cy, rx, ry, angle, start_angle, end_angle);
    if (id.is_null()) return {};
    set_external(id, true, edge_id);
    add_constraint(ConstraintType::Fix, {{id, PointRole::Self}}, 0.0, true);
    return id;
}

bool Sketch::update_projected_line(const EntityId& id, const std::array<double, 3>& a,
                                   const std::array<double, 3>& b) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Line || !e->external) return false;
    auto ua = to_sketch_uv(a), ub = to_sketch_uv(b);
    params_[e->params[0]] = ua[0];
    params_[e->params[1]] = ua[1];
    params_[e->params[2]] = ub[0];
    params_[e->params[3]] = ub[1];
    // Refresh Fix locked values.
    for (auto& c : constraints_) {
        if (c.type == ConstraintType::Fix && !c.refs.empty() && c.refs[0].entity == id)
            c.locked = {ua[0], ua[1], ub[0], ub[1]};
    }
    ++revision_;
    return true;
}

bool Sketch::update_projected_circle(const EntityId& id, const std::array<double, 3>& center,
                                     double radius) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Circle || !e->external) return false;
    auto uc = to_sketch_uv(center);
    params_[e->params[0]] = uc[0];
    params_[e->params[1]] = uc[1];
    params_[e->params[2]] = radius;
    for (auto& c : constraints_) {
        if (c.type == ConstraintType::Fix && !c.refs.empty() && c.refs[0].entity == id)
            c.locked = {uc[0], uc[1], radius};
    }
    ++revision_;
    return true;
}

bool Sketch::update_projected_arc(const EntityId& id, const std::array<double, 3>& center,
                                  double radius, const std::array<double, 3>& a,
                                  const std::array<double, 3>& b, double span) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Arc || !e->external || e->params.size() < 9)
        return false;
    auto uc = to_sketch_uv(center);
    auto ua = to_sketch_uv(a);
    auto ub = to_sketch_uv(b);
    double sa = std::atan2(ua[1] - uc[1], ua[0] - uc[0]);
    double ea = std::atan2(ub[1] - uc[1], ub[0] - uc[0]);
    if (ea <= sa) ea += 2.0 * kPi;
    double sweep = ea - sa;
    const double want = std::abs(span);
    if (want > 1e-9 && std::abs(sweep - want) > 0.2 &&
        std::abs((2.0 * kPi - sweep) - want) < 0.2) {
        std::swap(sa, ea);
        if (ea <= sa) ea += 2.0 * kPi;
    }
    params_[e->params[0]] = uc[0];
    params_[e->params[1]] = uc[1];
    params_[e->params[2]] = radius;
    params_[e->params[3]] = sa;
    params_[e->params[4]] = ea;
    params_[e->params[5]] = ua[0];
    params_[e->params[6]] = ua[1];
    params_[e->params[7]] = ub[0];
    params_[e->params[8]] = ub[1];
    ++revision_;
    return true;
}

bool Sketch::update_projected_ellipse(const EntityId& id, double cx, double cy, double rx, double ry,
                                      double angle) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Ellipse || !e->external || e->params.size() < 5)
        return false;
    if (rx < 0.0) rx = -rx;
    if (ry < 0.0) ry = -ry;
    if (rx < 1e-9 || ry < 1e-9) return false;
    if (rx < ry) {
        std::swap(rx, ry);
        angle += kPi * 0.5;
    }
    const double c = std::sqrt(std::max(0.0, rx * rx - ry * ry));
    params_[e->params[0]] = cx;
    params_[e->params[1]] = cy;
    params_[e->params[2]] = cx + c * std::cos(angle);
    params_[e->params[3]] = cy + c * std::sin(angle);
    params_[e->params[4]] = ry;
    ++revision_;
    return true;
}

bool Sketch::update_projected_elliptical_arc(const EntityId& id, double cx, double cy, double rx,
                                             double ry, double angle, double start_angle,
                                             double end_angle) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::EllipticalArc || !e->external || e->params.size() < 11)
        return false;
    if (rx < 0.0) rx = -rx;
    if (ry < 0.0) ry = -ry;
    if (rx < 1e-9 || ry < 1e-9) return false;
    if (rx < ry) {
        std::swap(rx, ry);
        angle += kPi * 0.5;
        start_angle -= kPi * 0.5;
        end_angle -= kPi * 0.5;
    }
    const double c = std::sqrt(std::max(0.0, rx * rx - ry * ry));
    const double ca = std::cos(angle), sa = std::sin(angle);
    auto at = [&](double t) {
        const double u = rx * std::cos(t), v = ry * std::sin(t);
        return std::array<double, 2>{cx + u * ca - v * sa, cy + u * sa + v * ca};
    };
    const auto ps = at(start_angle);
    const auto pe = at(end_angle);
    params_[e->params[0]] = cx;
    params_[e->params[1]] = cy;
    params_[e->params[2]] = cx + c * ca;
    params_[e->params[3]] = cy + c * sa;
    params_[e->params[4]] = ry;
    params_[e->params[5]] = start_angle;
    params_[e->params[6]] = end_angle;
    params_[e->params[7]] = ps[0];
    params_[e->params[8]] = ps[1];
    params_[e->params[9]] = pe[0];
    params_[e->params[10]] = pe[1];
    ++revision_;
    return true;
}

bool Sketch::update_projected_spline(const EntityId& id,
                                     const std::vector<std::array<double, 2>>& fit_points) {
    SketchEntity* e = entity_mut(id);
    if (!e || e->type != SketchEntityType::Spline || !e->external) return false;
    if (fit_points.size() < 2) return false;
    const int n = static_cast<int>(params_[e->params[0]]);
    if (n < 2 || static_cast<int>(fit_points.size()) != n) return false;
    if (e->params.size() < static_cast<size_t>(1 + 2 * n)) return false;
    for (int i = 0; i < n; ++i) {
        params_[e->params[static_cast<size_t>(1 + 2 * i)]] = fit_points[static_cast<size_t>(i)][0];
        params_[e->params[static_cast<size_t>(2 + 2 * i)]] = fit_points[static_cast<size_t>(i)][1];
    }
    ++revision_;
    return true;
}

int Sketch::mark_dangling_external(const std::vector<std::string>& live_edge_ids) {
    int n = 0;
    std::set<std::string> live(live_edge_ids.begin(), live_edge_ids.end());
    for (auto& e : entities_) {
        if (!e.external || e.projected_from.empty()) continue;
        if (live.count(e.projected_from)) continue;
        e.construction = true;  // dangling: keep but exclude from profile
        e.projected_from.clear();
        ++n;
        ++revision_;
    }
    return n;
}

std::vector<SketchIssue> Sketch::analyze(double gap_tol) const {
    std::vector<SketchIssue> issues;
    for (const auto& e : entities_) {
        if (e.construction || e.type != SketchEntityType::Line) continue;
        double dx = params_[e.params[2]] - params_[e.params[0]];
        double dy = params_[e.params[3]] - params_[e.params[1]];
        if (dx * dx + dy * dy < 1e-18) {
            issues.push_back({"zero_length", "zero-length line", {e.id}});
        }
    }
    // Endpoint degree for open-loop detection (non-construction lines/arcs/splines).
    struct EP {
        double x, y;
        EntityId id;
    };
    std::vector<EP> ends;
    auto add_end = [&](double x, double y, EntityId id) { ends.push_back({x, y, id}); };
    for (const auto& e : entities_) {
        if (e.construction) continue;
        if (e.type == SketchEntityType::Line) {
            add_end(params_[e.params[0]], params_[e.params[1]], e.id);
            add_end(params_[e.params[2]], params_[e.params[3]], e.id);
        } else if (e.type == SketchEntityType::Arc) {
            add_end(params_[e.params[5]], params_[e.params[6]], e.id);
            add_end(params_[e.params[7]], params_[e.params[8]], e.id);
        } else if (e.type == SketchEntityType::EllipticalArc && e.params.size() >= 11) {
            add_end(params_[e.params[7]], params_[e.params[8]], e.id);
            add_end(params_[e.params[9]], params_[e.params[10]], e.id);
        } else if (e.type == SketchEntityType::Spline) {
            auto fits = spline_fit_points(e.id);
            if (fits.size() >= 2) {
                add_end(fits.front()[0], fits.front()[1], e.id);
                add_end(fits.back()[0], fits.back()[1], e.id);
            }
        }
    }
    std::vector<bool> matched(ends.size(), false);
    for (size_t i = 0; i < ends.size(); ++i) {
        if (matched[i]) continue;
        int count = 1;
        for (size_t j = i + 1; j < ends.size(); ++j) {
            if (matched[j]) continue;
            double dx = ends[i].x - ends[j].x, dy = ends[i].y - ends[j].y;
            if (dx * dx + dy * dy <= gap_tol * gap_tol) {
                matched[j] = true;
                ++count;
            }
        }
        matched[i] = true;
        if (count == 1) {
            // Unmatched endpoint → open loop / gap.
            issues.push_back({"open_loop", "open profile endpoint", {ends[i].id}});
        }
    }
    return issues;
}

int Sketch::fully_define() {
    int added = 0;
    // H/V near-axis lines.
    constexpr double tol = 0.5;
    for (const auto& e : entities_) {
        if (e.construction || e.type != SketchEntityType::Line) continue;
        double dx = params_[e.params[2]] - params_[e.params[0]];
        double dy = params_[e.params[3]] - params_[e.params[1]];
        bool has_hv = false;
        for (const auto& c : constraints_) {
            if ((c.type == ConstraintType::Horizontal || c.type == ConstraintType::Vertical) &&
                !c.refs.empty() && c.refs[0].entity == e.id)
                has_hv = true;
        }
        if (has_hv) continue;
        if (std::abs(dy) <= tol && std::abs(dx) > tol) {
            add_constraint(ConstraintType::Horizontal, {{e.id, PointRole::Self}});
            ++added;
        } else if (std::abs(dx) <= tol && std::abs(dy) > tol) {
            add_constraint(ConstraintType::Vertical, {{e.id, PointRole::Self}});
            ++added;
        }
    }
    // Anchor nearest point/line endpoint to origin if nothing is fixed near origin.
    bool has_origin = false;
    for (const auto& c : constraints_) {
        if (c.type == ConstraintType::Fix) has_origin = true;
        if (c.type == ConstraintType::Coincident) {
            // Check if any ref is near origin via a dedicated origin point — skip heuristic.
        }
    }
    if (!has_origin) {
        // Create origin point + coincident to nearest endpoint, then Fix origin.
        EntityId origin = add_point(0, 0);
        set_construction(origin, true);
        add_constraint(ConstraintType::Fix, {{origin, PointRole::Self}});
        ++added;
        double best = 1e300;
        PointRef best_ref;
        bool found = false;
        for (const auto& e : entities_) {
            if (e.construction || e.id == origin) continue;
            if (e.type == SketchEntityType::Line) {
                for (auto role : {PointRole::Start, PointRole::End}) {
                    auto pos = point_pos({e.id, role});
                    if (!pos) continue;
                    double d = (*pos)[0] * (*pos)[0] + (*pos)[1] * (*pos)[1];
                    if (d < best) {
                        best = d;
                        best_ref = {e.id, role};
                        found = true;
                    }
                }
            }
        }
        if (found) {
            add_constraint(ConstraintType::Coincident,
                           {{origin, PointRole::Self}, best_ref});
            ++added;
        }
    }
    // Driving length dims on unconstrained line lengths.
    for (const auto& e : entities_) {
        if (e.construction || e.type != SketchEntityType::Line) continue;
        bool has_dist = false;
        for (const auto& c : constraints_) {
            if (c.type == ConstraintType::Distance && c.refs.size() >= 2 &&
                c.refs[0].entity == e.id && c.refs[1].entity == e.id)
                has_dist = true;
        }
        if (has_dist) continue;
        double dx = params_[e.params[2]] - params_[e.params[0]];
        double dy = params_[e.params[3]] - params_[e.params[1]];
        double len = std::sqrt(dx * dx + dy * dy);
        if (len < 1e-9) continue;
        add_constraint(ConstraintType::Distance,
                       {{e.id, PointRole::Start}, {e.id, PointRole::End}}, len, true);
        ++added;
    }
    // Driving radii on circles without radius/diameter.
    for (const auto& e : entities_) {
        if (e.construction || e.type != SketchEntityType::Circle) continue;
        bool has_r = false;
        for (const auto& c : constraints_) {
            if ((c.type == ConstraintType::Radius || c.type == ConstraintType::Diameter) &&
                !c.refs.empty() && c.refs[0].entity == e.id)
                has_r = true;
        }
        if (has_r) continue;
        add_constraint(ConstraintType::Radius, {{e.id, PointRole::Self}},
                       params_[e.params[2]], true);
        ++added;
    }
    return added;
}

}  // namespace sx
