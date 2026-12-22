#include "sx/sketch.hpp"

#include <algorithm>
#include <cmath>
#include <set>
#include <string>
#include <vector>

namespace sx {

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

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kTwoPi = 2.0 * kPi;

}  // namespace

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

}  // namespace sx
