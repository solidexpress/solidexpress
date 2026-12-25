#include "sx/sketch_tools.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <optional>
#include <unordered_map>
#include <utility>
#include <vector>

namespace sx::sketch_tools {
namespace {

constexpr double k_eps = 1e-6;
constexpr double k_pi = 3.14159265358979323846;
constexpr double k_two_pi = 2.0 * k_pi;
// Perpendicular distance to the line. Overflow past an end is allowed so a
// drifted strip can still be Power Trimmed at the original (18, ±10) click;
// not if that end already sits on a curve (that would collapse it to the
// next hit, the Ø33).
constexpr double k_trim_on_line_mm = 3.0;
constexpr double k_trim_overflow_mm = 25.0;

struct Vec2 {
    double x = 0, y = 0;
};

double dot(Vec2 a, Vec2 b) { return a.x * b.x + a.y * b.y; }
double cross(Vec2 a, Vec2 b) { return a.x * b.y - a.y * b.x; }
double hypot2(Vec2 v) { return std::hypot(v.x, v.y); }

Vec2 sub(Vec2 a, Vec2 b) { return {a.x - b.x, a.y - b.y}; }
Vec2 add(Vec2 a, Vec2 b) { return {a.x + b.x, a.y + b.y}; }
Vec2 mul(Vec2 a, double s) { return {a.x * s, a.y * s}; }

Vec2 unit(Vec2 v) {
    double len = hypot2(v);
    if (len < 1e-15) return {0, 0};
    return {v.x / len, v.y / len};
}

Vec2 line_end(const Sketch& s, const SketchEntity& e, PointRole role) {
    auto p = s.point_pos({e.id, role});
    return {(*p)[0], (*p)[1]};
}

void set_line_end(Sketch& s, const SketchEntity& e, PointRole role, Vec2 p) {
    if (role == PointRole::Start) {
        s.param_mut(e.params[0]) = p.x;
        s.param_mut(e.params[1]) = p.y;
    } else {
        s.param_mut(e.params[2]) = p.x;
        s.param_mut(e.params[3]) = p.y;
    }
}

// Line-line: parameter t on segment A in (0,1) if segments properly intersect.
std::optional<double> line_line_intersect_t(Vec2 a0, Vec2 a1, Vec2 b0, Vec2 b1) {
    Vec2 da = sub(a1, a0);
    Vec2 db = sub(b1, b0);
    double den = cross(da, db);
    if (std::abs(den) < 1e-15) return std::nullopt;  // parallel / degenerate
    Vec2 ab = sub(b0, a0);
    double t = cross(ab, db) / den;
    double u = cross(ab, da) / den;
    if (t <= k_eps || t >= 1.0 - k_eps || u <= k_eps || u >= 1.0 - k_eps)
        return std::nullopt;
    return t;
}

// Line-circle: parameters t in (0,1) where the segment meets the circle.
std::vector<double> line_circle_intersect_t(Vec2 a0, Vec2 a1, Vec2 c, double r) {
    std::vector<double> out;
    if (r <= 0) return out;
    Vec2 d = sub(a1, a0);
    Vec2 f = sub(a0, c);
    double A = dot(d, d);
    if (A < 1e-30) return out;
    double B = 2.0 * dot(f, d);
    double C = dot(f, f) - r * r;
    double disc = B * B - 4.0 * A * C;
    if (disc < -k_eps) return out;
    if (disc < 0) disc = 0;
    double sqrt_d = std::sqrt(disc);
    for (double sign : {-1.0, 1.0}) {
        double t = (-B + sign * sqrt_d) / (2.0 * A);
        if (t > k_eps && t < 1.0 - k_eps) out.push_back(t);
    }
    // Deduplicate near-tangent double root.
    if (out.size() == 2 && std::abs(out[0] - out[1]) < k_eps) out.pop_back();
    return out;
}

// Circle-circle: angles on circle A for proper intersection points.
std::vector<double> circle_circle_intersect_angles(Vec2 ca, double ra, Vec2 cb,
                                                   double rb) {
    std::vector<double> out;
    if (ra <= 0 || rb <= 0) return out;
    Vec2 d = sub(cb, ca);
    double dist = hypot2(d);
    if (dist < 1e-15) return out;  // coincident centers
    if (dist > ra + rb + k_eps || dist < std::abs(ra - rb) - k_eps) return out;

    double a = (ra * ra - rb * rb + dist * dist) / (2.0 * dist);
    double h2 = ra * ra - a * a;
    if (h2 < -k_eps) return out;
    if (h2 < 0) h2 = 0;
    double h = std::sqrt(h2);
    Vec2 p = add(ca, mul(d, a / dist));
    Vec2 perp = {-d.y / dist * h, d.x / dist * h};

    auto push_ang = [&](Vec2 pt) {
        double ang = std::atan2(pt.y - ca.y, pt.x - ca.x);
        out.push_back(ang);
    };
    if (h < k_eps) {
        push_ang(p);  // tangent
    } else {
        push_ang(add(p, perp));
        push_ang(sub(p, perp));
    }
    return out;
}

void unique_sorted(std::vector<double>& v) {
    std::sort(v.begin(), v.end());
    auto last = v.begin();
    for (auto it = v.begin(); it != v.end(); ++it) {
        if (last == v.begin() || std::abs(*it - *(last - 1)) > k_eps) {
            *last++ = *it;
        }
    }
    v.erase(last, v.end());
}

double normalize_angle(double a) {
    while (a < 0) a += k_two_pi;
    while (a >= k_two_pi) a -= k_two_pi;
    return a;
}

// Inclusive CCW sweep from sa to ea (empty span means a full turn).
bool angle_on_ccw(double ang, double sa, double ea) {
    double from = normalize_angle(ang - sa);
    double span = normalize_angle(ea - sa);
    if (span < k_eps) span = k_two_pi;
    return from <= span + k_eps;
}

struct EllipseAxes {
    double cx = 0, cy = 0, rx = 0, ry = 0, ang = 0;
};

std::optional<EllipseAxes> axes_of(const Sketch& s, const SketchEntity& e) {
    auto ax = s.ellipse_axes(e.id);
    if (!ax) return std::nullopt;
    return EllipseAxes{(*ax)[0], (*ax)[1], (*ax)[2], (*ax)[3], (*ax)[4]};
}

Vec2 ellipse_xy(const EllipseAxes& a, double t) {
    const double ca = std::cos(a.ang), sa = std::sin(a.ang);
    const double u = a.rx * std::cos(t), v = a.ry * std::sin(t);
    return {a.cx + u * ca - v * sa, a.cy + u * sa + v * ca};
}

double ellipse_param(const EllipseAxes& a, Vec2 p) {
    const double ca = std::cos(a.ang), sa = std::sin(a.ang);
    const double dx = p.x - a.cx, dy = p.y - a.cy;
    const double xl = dx * ca + dy * sa;
    const double yl = -dx * sa + dy * ca;
    return std::atan2(yl / a.ry, xl / a.rx);
}

bool point_on_ellipse(const EllipseAxes& a, Vec2 p) {
    if (a.rx < k_eps || a.ry < k_eps) return false;
    Vec2 q = ellipse_xy(a, ellipse_param(a, p));
    return hypot2(sub(p, q)) < 0.05;
}

// Line vs ellipse: parameters t on segment A. inclusive includes the ends.
std::vector<double> line_ellipse_intersect_t(Vec2 a0, Vec2 a1, const EllipseAxes& el,
                                             bool inclusive) {
    std::vector<double> out;
    if (el.rx < k_eps || el.ry < k_eps) return out;
    const double ca = std::cos(el.ang), sa = std::sin(el.ang);
    auto to_local = [&](Vec2 p) {
        double dx = p.x - el.cx, dy = p.y - el.cy;
        return Vec2{dx * ca + dy * sa, -dx * sa + dy * ca};
    };
    Vec2 p0 = to_local(a0);
    Vec2 d = sub(to_local(a1), p0);
    const double rx2 = el.rx * el.rx, ry2 = el.ry * el.ry;
    const double A = (d.x * d.x) / rx2 + (d.y * d.y) / ry2;
    const double B = 2.0 * (p0.x * d.x / rx2 + p0.y * d.y / ry2);
    const double C = (p0.x * p0.x) / rx2 + (p0.y * p0.y) / ry2 - 1.0;
    if (A < 1e-30) return out;
    double disc = B * B - 4.0 * A * C;
    if (disc < -k_eps) return out;
    if (disc < 0) disc = 0;
    const double sqrt_d = std::sqrt(disc);
    const double lo = inclusive ? -k_eps : k_eps;
    const double hi = inclusive ? 1.0 + k_eps : 1.0 - k_eps;
    for (double sign : {-1.0, 1.0}) {
        double t = (-B + sign * sqrt_d) / (2.0 * A);
        if (t > lo && t < hi) out.push_back(std::clamp(t, 0.0, 1.0));
    }
    if (out.size() == 2 && std::abs(out[0] - out[1]) < k_eps) out.pop_back();
    return out;
}

Vec2 ellipse_tangent(const EllipseAxes& a, double t) {
    const double ca = std::cos(a.ang), sa = std::sin(a.ang);
    const double du = -a.rx * std::sin(t), dv = a.ry * std::cos(t);
    return {du * ca - dv * sa, du * sa + dv * ca};
}

// Ellipse vs circle: ellipse parameters t at the hits. Newton on sign changes
// of |p(t) − c|² − r², sampled around the turn.
std::vector<double> ellipse_circle_intersect_params(const EllipseAxes& el, Vec2 c,
                                                    double r) {
    std::vector<double> out;
    if (r <= k_eps || el.rx < k_eps || el.ry < k_eps) return out;
    auto f = [&](double t) {
        Vec2 p = ellipse_xy(el, t);
        double dx = p.x - c.x, dy = p.y - c.y;
        return dx * dx + dy * dy - r * r;
    };
    auto df = [&](double t) {
        Vec2 p = ellipse_xy(el, t);
        Vec2 d = ellipse_tangent(el, t);
        return 2.0 * ((p.x - c.x) * d.x + (p.y - c.y) * d.y);
    };
    const int n = 72;
    double prev_t = 0.0;
    double prev_f = f(0.0);
    auto push_root = [&](double t) {
        t = normalize_angle(t);
        for (double a : out) {
            double d = std::abs(t - a);
            if (d < 1e-3 || std::abs(d - k_two_pi) < 1e-3) return;
        }
        if (std::abs(f(t)) > 1e-3 * std::max(1.0, r * r)) return;
        out.push_back(t);
    };
    if (std::abs(prev_f) < 1e-9) push_root(0.0);
    for (int i = 1; i <= n; ++i) {
        double t = k_two_pi * static_cast<double>(i) / n;
        double fv = f(t);
        if (fv * prev_f < 0.0 || std::abs(fv) < 1e-9) {
            double x = 0.5 * (prev_t + t);
            for (int k = 0; k < 16; ++k) {
                double d = df(x);
                if (std::abs(d) < 1e-18) break;
                x -= f(x) / d;
            }
            push_root(x);
        }
        prev_t = t;
        prev_f = fv;
    }
    return out;
}

// Solid cutters first. Construction fills in only while fewer than two solid
// hits exist: a real crossing is unchanged, and a construction-only corner
// can still trim.
void merge_construction_hits(std::vector<double>& solid, std::vector<double>& construction) {
    unique_sorted(solid);
    if (solid.size() >= 2) return;
    unique_sorted(construction);
    solid.insert(solid.end(), construction.begin(), construction.end());
    unique_sorted(solid);
}

struct LineHit {
    double t = 0;
    EntityId cutter;
    bool curve = false;
};

bool is_trim_curve(SketchEntityType t) {
    return t == SketchEntityType::Circle || t == SketchEntityType::Arc
        || t == SketchEntityType::Ellipse || t == SketchEntityType::EllipticalArc;
}

bool point_on_trim_curve(const Sketch& s, Vec2 p, double tol = 0.5) {
    for (const SketchEntity& e : s.entities()) {
        if (e.construction || !is_trim_curve(e.type)) continue;
        if (e.type == SketchEntityType::Circle || e.type == SketchEntityType::Arc) {
            Vec2 c = {s.param(e.params[0]), s.param(e.params[1])};
            double r = s.param(e.params[2]);
            if (std::abs(hypot2(sub(p, c)) - r) <= tol) return true;
        } else {
            auto ax = axes_of(s, e);
            if (ax && hypot2(sub(p, ellipse_xy(*ax, ellipse_param(*ax, p)))) <= tol)
                return true;
        }
    }
    return false;
}

bool click_hits_trim_line(const Sketch& s, Vec2 a0, Vec2 a1, double px, double py) {
    Vec2 d = sub(a1, a0);
    double len2 = dot(d, d);
    if (len2 < 1e-30) return false;
    double t_raw = dot(sub({px, py}, a0), d) / len2;
    Vec2 on_inf = add(a0, mul(d, t_raw));
    if (hypot2(sub({px, py}, on_inf)) > k_trim_on_line_mm) return false;
    double t_pick = std::clamp(t_raw, 0.0, 1.0);
    Vec2 on_seg = add(a0, mul(d, t_pick));
    double along = hypot2(sub({px, py}, on_seg));
    if (along <= k_trim_on_line_mm) return true;
    if (along > k_trim_overflow_mm) return false;
    Vec2 endp = t_raw < 0.5 ? a0 : a1;
    return !point_on_trim_curve(s, endp);
}

void unique_sorted_hits(std::vector<LineHit>& v) {
    std::sort(v.begin(), v.end(),
              [](const LineHit& a, const LineHit& b) { return a.t < b.t; });
    std::vector<LineHit> out;
    out.reserve(v.size());
    for (const auto& h : v) {
        if (out.empty() || std::abs(h.t - out.back().t) > k_eps) {
            out.push_back(h);
        } else if (h.curve && !out.back().curve) {
            out.back() = h;
        }
    }
    v = std::move(out);
}

void merge_hit_lists(std::vector<LineHit>& solid, std::vector<LineHit>& construction) {
    unique_sorted_hits(solid);
    if (solid.size() >= 2) return;
    unique_sorted_hits(construction);
    solid.insert(solid.end(), construction.begin(), construction.end());
    unique_sorted_hits(solid);
}

void append_line_hits(std::vector<LineHit>& dest, const std::vector<double>& ts,
                      EntityId cutter, bool curve) {
    for (double t : ts) dest.push_back(LineHit{t, cutter, curve});
}

bool constraint_refs_endpoint(const SketchConstraint& c, EntityId line, PointRole role) {
    for (const auto& r : c.refs) {
        if (r.entity == line && r.role == role) return true;
    }
    return false;
}

bool line_has_constraint(const Sketch& s, EntityId id, ConstraintType type) {
    for (const auto& c : s.constraints()) {
        if (c.type != type) continue;
        for (const auto& r : c.refs) {
            if (r.entity == id && r.role == PointRole::Self) return true;
        }
    }
    return false;
}

// SolidWorks / FreeCAD trim: the moved vertex drops relations that bound the
// old location, then sits on the cutter. A mirrored copy keeps Horizontal /
// Vertical so dropping one Symmetric does not free its y (or x).
void rebind_trimmed_end(Sketch& s, EntityId line, PointRole role, const LineHit& hit) {
    if (!hit.curve) return;
    std::vector<EntityId> drop;
    std::vector<EntityId> siblings;
    const bool line_h = line_has_constraint(s, line, ConstraintType::Horizontal);
    const bool line_v = line_has_constraint(s, line, ConstraintType::Vertical);
    for (const auto& c : s.constraints()) {
        if (!constraint_refs_endpoint(c, line, role)) continue;
        if (c.type != ConstraintType::Symmetric && c.type != ConstraintType::Coincident
            && c.type != ConstraintType::PointOnLine)
            continue;
        drop.push_back(c.id);
        if (c.type != ConstraintType::Symmetric) continue;
        for (const auto& r : c.refs) {
            if (r.entity != line && (r.role == PointRole::Start || r.role == PointRole::End))
                siblings.push_back(r.entity);
        }
    }
    for (const auto& cid : drop) s.remove_constraint(cid);
    s.add_constraint(ConstraintType::Coincident,
                     {{line, role}, {hit.cutter, PointRole::Self}});
    for (const auto& sib : siblings) {
        if (!s.entity(sib)) continue;
        if (line_h && !line_has_constraint(s, sib, ConstraintType::Horizontal))
            s.add_constraint(ConstraintType::Horizontal, {{sib, PointRole::Self}});
        if (line_v && !line_has_constraint(s, sib, ConstraintType::Vertical))
            s.add_constraint(ConstraintType::Vertical, {{sib, PointRole::Self}});
    }
}

bool collect_line_intersections(const Sketch& s, const SketchEntity& line,
                                EntityId self_id, std::vector<LineHit>& ts) {
    Vec2 a0 = line_end(s, line, PointRole::Start);
    Vec2 a1 = line_end(s, line, PointRole::End);
    std::vector<LineHit> solid;
    std::vector<LineHit> construction;
    for (const SketchEntity& other : s.entities()) {
        if (other.id == self_id) continue;
        std::vector<double> hits;
        if (other.type == SketchEntityType::Line) {
            Vec2 b0 = line_end(s, other, PointRole::Start);
            Vec2 b1 = line_end(s, other, PointRole::End);
            if (auto t = line_line_intersect_t(a0, a1, b0, b1)) hits.push_back(*t);
        } else if (other.type == SketchEntityType::Circle) {
            Vec2 c = {s.param(other.params[0]), s.param(other.params[1])};
            double r = s.param(other.params[2]);
            hits = line_circle_intersect_t(a0, a1, c, r);
        } else if (other.type == SketchEntityType::Arc && other.params.size() >= 9) {
            Vec2 c = {s.param(other.params[0]), s.param(other.params[1])};
            double r = s.param(other.params[2]);
            Vec2 ps = {s.param(other.params[5]), s.param(other.params[6])};
            Vec2 pe = {s.param(other.params[7]), s.param(other.params[8])};
            double sa = std::atan2(ps.y - c.y, ps.x - c.x);
            double ea = std::atan2(pe.y - c.y, pe.x - c.x);
            Vec2 d = sub(a1, a0);
            double len2 = dot(d, d);
            auto push_if_on_line = [&](Vec2 p) {
                if (len2 < 1e-30) return;
                double t = dot(sub(p, a0), d) / len2;
                if (t <= k_eps || t >= 1.0 - k_eps) return;
                Vec2 proj = add(a0, mul(d, t));
                if (hypot2(sub(proj, p)) > 1e-3) return;
                hits.push_back(t);
            };
            for (double t : line_circle_intersect_t(a0, a1, c, r)) {
                Vec2 p = add(a0, mul(d, t));
                double ang = std::atan2(p.y - c.y, p.x - c.x);
                if (angle_on_ccw(ang, sa, ea)) hits.push_back(t);
            }
            push_if_on_line(ps);
            push_if_on_line(pe);
        } else if (other.type == SketchEntityType::Ellipse ||
                   other.type == SketchEntityType::EllipticalArc) {
            auto ax = axes_of(s, other);
            if (!ax) continue;
            Vec2 d = sub(a1, a0);
            double len2 = dot(d, d);
            auto push_if_on_line = [&](Vec2 p) {
                if (len2 < 1e-30) return;
                double t = dot(sub(p, a0), d) / len2;
                if (t <= k_eps || t >= 1.0 - k_eps) return;
                Vec2 proj = add(a0, mul(d, t));
                if (hypot2(sub(proj, p)) > 1e-3) return;
                hits.push_back(t);
            };
            auto on_span = [&](double t_ell) {
                if (other.type != SketchEntityType::EllipticalArc || other.params.size() < 7)
                    return true;
                return angle_on_ccw(t_ell, s.param(other.params[5]), s.param(other.params[6]));
            };
            for (double t : line_ellipse_intersect_t(a0, a1, *ax, false)) {
                Vec2 p = add(a0, mul(d, t));
                if (on_span(ellipse_param(*ax, p))) hits.push_back(t);
            }
            if (other.type == SketchEntityType::EllipticalArc && other.params.size() >= 11) {
                push_if_on_line({s.param(other.params[7]), s.param(other.params[8])});
                push_if_on_line({s.param(other.params[9]), s.param(other.params[10])});
            }
        } else {
            continue;
        }
        auto& dest = other.construction ? construction : solid;
        append_line_hits(dest, hits, other.id, is_trim_curve(other.type));
    }
    merge_hit_lists(solid, construction);
    ts = std::move(solid);
    return !ts.empty();
}

bool collect_circle_intersections(const Sketch& s, const SketchEntity& circ,
                                  EntityId self_id, std::vector<double>& angs) {
    Vec2 c = {s.param(circ.params[0]), s.param(circ.params[1])};
    double r = s.param(circ.params[2]);
    std::vector<double> solid;
    std::vector<double> construction;
    for (const SketchEntity& other : s.entities()) {
        if (other.id == self_id) continue;
        std::vector<double> hits;
        if (other.type == SketchEntityType::Line) {
            Vec2 a0 = line_end(s, other, PointRole::Start);
            Vec2 a1 = line_end(s, other, PointRole::End);
            for (double t : line_circle_intersect_t(a0, a1, c, r)) {
                Vec2 p = add(a0, mul(sub(a1, a0), t));
                hits.push_back(std::atan2(p.y - c.y, p.x - c.x));
            }
        } else if (other.type == SketchEntityType::Circle) {
            Vec2 oc = {s.param(other.params[0]), s.param(other.params[1])};
            double or_ = s.param(other.params[2]);
            hits = circle_circle_intersect_angles(c, r, oc, or_);
        } else if (other.type == SketchEntityType::Ellipse ||
                   other.type == SketchEntityType::EllipticalArc) {
            auto ax = axes_of(s, other);
            if (ax) {
                auto on_span = [&](double t_ell) {
                    if (other.type != SketchEntityType::EllipticalArc ||
                        other.params.size() < 7)
                        return true;
                    return angle_on_ccw(t_ell, s.param(other.params[5]),
                                        s.param(other.params[6]));
                };
                for (double t : ellipse_circle_intersect_params(*ax, c, r)) {
                    if (!on_span(t)) continue;
                    Vec2 p = ellipse_xy(*ax, t);
                    hits.push_back(std::atan2(p.y - c.y, p.x - c.x));
                }
            }
        }
        auto& dest = other.construction ? construction : solid;
        dest.insert(dest.end(), hits.begin(), hits.end());
    }
    for (double& a : solid) a = normalize_angle(a);
    for (double& a : construction) a = normalize_angle(a);
    merge_construction_hits(solid, construction);
    angs = std::move(solid);
    return angs.size() >= 2;
}

bool trim_line(Sketch& s, EntityId id, double px, double py) {
    const SketchEntity* e = s.entity(id);
    if (!e || e->type != SketchEntityType::Line) return false;

    Vec2 a0 = line_end(s, *e, PointRole::Start);
    Vec2 a1 = line_end(s, *e, PointRole::End);
    Vec2 d = sub(a1, a0);
    double len2 = dot(d, d);
    if (len2 < 1e-30) return false;

    std::vector<LineHit> hits;
    if (!collect_line_intersections(s, *e, id, hits)) return false;

    double t_raw = dot(sub({px, py}, a0), d) / len2;
    if (!click_hits_trim_line(s, a0, a1, px, py)) return false;
    double t_pick = std::clamp(t_raw, 0.0, 1.0);

    // Sub-segments: [0, t0], [t0, t1], ..., [tn-1, 1]. Find one containing pick.
    double lo = 0.0;
    double hi = hits[0].t;
    size_t seg = 0;  // 0 = first end, hits.size() = last end, else interior
    for (size_t i = 0; i <= hits.size(); ++i) {
        lo = (i == 0) ? 0.0 : hits[i - 1].t;
        hi = (i == hits.size()) ? 1.0 : hits[i].t;
        if (t_pick >= lo - k_eps && t_pick <= hi + k_eps) {
            seg = i;
            break;
        }
    }

    auto at_t = [&](double t) { return add(a0, mul(d, t)); };

    if (seg == 0) {
        set_line_end(s, *e, PointRole::Start, at_t(hits[0].t));
        rebind_trimmed_end(s, id, PointRole::Start, hits[0]);
        return true;
    }
    if (seg == hits.size()) {
        set_line_end(s, *e, PointRole::End, at_t(hits.back().t));
        rebind_trimmed_end(s, id, PointRole::End, hits.back());
        return true;
    }

    // Interior: replace with two lines [0, lo] and [hi, 1].
    Vec2 p_lo = at_t(lo);
    Vec2 p_hi = at_t(hi);
    const LineHit lo_hit = hits[seg - 1];
    const LineHit hi_hit = hits[seg];
    const bool was_h = line_has_constraint(s, id, ConstraintType::Horizontal);
    const bool was_v = line_has_constraint(s, id, ConstraintType::Vertical);
    const bool was_construction = e->construction;
    struct EndBind {
        ConstraintType type = ConstraintType::Coincident;
        std::vector<PointRef> others;
        double value = 0.0;
        bool driving = true;
    };
    std::vector<EndBind> start_binds;
    std::vector<EndBind> end_binds;
    for (const auto& c : s.constraints()) {
        if (c.type != ConstraintType::Coincident &&
            c.type != ConstraintType::PointOnLine)
            continue;
        const bool on_start = constraint_refs_endpoint(c, id, PointRole::Start);
        const bool on_end = constraint_refs_endpoint(c, id, PointRole::End);
        if (!on_start && !on_end) continue;
        EndBind b{c.type, {}, c.value, c.driving};
        for (const auto& r : c.refs) {
            if (r.entity != id) b.others.push_back(r);
        }
        if (on_start) start_binds.push_back(b);
        if (on_end) end_binds.push_back(b);
    }
    s.remove_entity(id);
    EntityId left = s.add_line(a0.x, a0.y, p_lo.x, p_lo.y);
    EntityId right = s.add_line(p_hi.x, p_hi.y, a1.x, a1.y);
    if (was_construction) {
        s.set_construction(left, true);
        s.set_construction(right, true);
    }
    // Vertical on both remnants: walk 6 A7 stem must stay Vertical so the
    // 80 height dim cannot rotate R60. Do not copy Horizontal — film handle
    // overflow stubs through the C pad became extra closed chords (n=6).
    if (was_v) {
        s.add_constraint(ConstraintType::Vertical, {{left, PointRole::Self}});
        s.add_constraint(ConstraintType::Vertical, {{right, PointRole::Self}});
    }
    auto rebind_end = [&](EntityId line, PointRole role, const std::vector<EndBind>& binds) {
        for (const auto& b : binds) {
            std::vector<PointRef> refs = {{line, role}};
            refs.insert(refs.end(), b.others.begin(), b.others.end());
            s.add_constraint(b.type, std::move(refs), b.value, b.driving);
        }
    };
    rebind_end(left, PointRole::Start, start_binds);
    rebind_end(right, PointRole::End, end_binds);
    if (lo_hit.curve)
        s.add_constraint(ConstraintType::Coincident,
                         {{left, PointRole::End}, {lo_hit.cutter, PointRole::Self}});
    if (hi_hit.curve)
        s.add_constraint(ConstraintType::Coincident,
                         {{right, PointRole::Start}, {hi_hit.cutter, PointRole::Self}});
    return true;
}

bool trim_circle(Sketch& s, EntityId id, double px, double py) {
    const SketchEntity* e = s.entity(id);
    if (!e || e->type != SketchEntityType::Circle) return false;

    Vec2 c = {s.param(e->params[0]), s.param(e->params[1])};
    double r = s.param(e->params[2]);
    if (r <= 0) return false;

    std::vector<double> angs;
    if (!collect_circle_intersections(s, *e, id, angs)) return false;

    double pick_ang = normalize_angle(std::atan2(py - c.y, px - c.x));

    // Find consecutive intersection pair (wrapping) whose CCW arc contains pick.
    size_t n = angs.size();
    size_t i_start = 0;  // remaining arc ends at angs[i_start]; starts at next
    bool found = false;
    for (size_t i = 0; i < n; ++i) {
        double a0 = angs[i];
        double a1 = angs[(i + 1) % n];
        double span = (i + 1 < n) ? (a1 - a0) : (a1 + k_two_pi - a0);
        double from_a0 = (pick_ang >= a0) ? (pick_ang - a0) : (pick_ang + k_two_pi - a0);
        if (from_a0 <= span + k_eps) {
            // Remove [a0, a1]; keep from a1 CCW to a0.
            i_start = i;
            found = true;
            break;
        }
    }
    if (!found) return false;

    double rem_start = angs[(i_start + 1) % n];
    double rem_end = angs[i_start];
    // add_arc expects end CCW from start; if rem_end <= rem_start, bump by 2π.
    if (rem_end <= rem_start + k_eps) rem_end += k_two_pi;

    s.remove_entity(id);
    s.add_arc(c.x, c.y, r, rem_start, rem_end);
    return true;
}

bool line_through_ellipse_centre(Vec2 a0, Vec2 a1, const EllipseAxes& ax) {
    Vec2 d = sub(a1, a0);
    double len2 = dot(d, d);
    if (len2 < 1e-20) return false;
    Vec2 c = {ax.cx, ax.cy};
    Vec2 f = sub(c, a0);
    double t = dot(f, d) / len2;
    Vec2 on = add(a0, mul(d, t));
    return hypot2(sub(c, on)) < 1.0;
}

bool collect_ellipse_intersections(const Sketch& s, const SketchEntity& ell,
                                   EntityId self_id, std::vector<double>& angs) {
    auto ax = axes_of(s, ell);
    if (!ax) return false;
    std::vector<double> solid;
    std::vector<double> construction;
    auto push_hit = [&](Vec2 p, bool constr, double tol = 0.05) {
        Vec2 q = ellipse_xy(*ax, ellipse_param(*ax, p));
        if (hypot2(sub(p, q)) > tol) return;
        (constr ? construction : solid).push_back(normalize_angle(ellipse_param(*ax, p)));
    };
    for (const SketchEntity& other : s.entities()) {
        if (other.id == self_id) continue;
        const bool constr = other.construction;
        if (other.type == SketchEntityType::Line) {
            Vec2 a0 = line_end(s, other, PointRole::Start);
            Vec2 a1 = line_end(s, other, PointRole::End);
            // Axis CLs through the ellipse centre (H and 17°) split the
            // ellipse into semicircles. Mouth trim then kept a ~185° leftover
            // and n=0 pad (film_spanner after origin pin; TRACE sa=4.40 ea=7.63).
            if (constr && line_through_ellipse_centre(a0, a1, *ax)) continue;
            Vec2 d = sub(a1, a0);
            for (double t : line_ellipse_intersect_t(a0, a1, *ax, true)) {
                push_hit(add(a0, mul(d, t)), constr);
            }
            // Solved jaw tips sit 0.05–3 mm off the curve; still mouth cutters.
            push_hit(a0, constr, k_trim_on_line_mm);
            push_hit(a1, constr, k_trim_on_line_mm);
        } else if (other.type == SketchEntityType::Circle) {
            Vec2 c = {s.param(other.params[0]), s.param(other.params[1])};
            double r = s.param(other.params[2]);
            for (double t : ellipse_circle_intersect_params(*ax, c, r)) {
                push_hit(ellipse_xy(*ax, t), constr);
            }
        } else if (other.type == SketchEntityType::Arc && other.params.size() >= 9) {
            Vec2 c = {s.param(other.params[0]), s.param(other.params[1])};
            double r = s.param(other.params[2]);
            Vec2 ps = {s.param(other.params[5]), s.param(other.params[6])};
            Vec2 pe = {s.param(other.params[7]), s.param(other.params[8])};
            double sa = std::atan2(ps.y - c.y, ps.x - c.x);
            double ea = std::atan2(pe.y - c.y, pe.x - c.x);
            for (double t : ellipse_circle_intersect_params(*ax, c, r)) {
                Vec2 p = ellipse_xy(*ax, t);
                double ang = std::atan2(p.y - c.y, p.x - c.x);
                if (angle_on_ccw(ang, sa, ea)) push_hit(p, constr);
            }
            push_hit(ps, constr);
            push_hit(pe, constr);
        }
    }
    for (double& a : solid) a = normalize_angle(a);
    for (double& a : construction) a = normalize_angle(a);
    merge_construction_hits(solid, construction);
    angs = std::move(solid);
    unique_sorted(angs);
    return angs.size() >= 2;
}

// Point-on-curve (Self), centre, and minor-axis roles still mean the same
// thing on the remaining elliptical arc. Major Start/End on a full ellipse
// are axis vertices; on an arc they are the trim ends — leave those on the
// old id so remove_entity drops them instead of pinning the mouth.
bool curve_role_survives_ellipse_trim(PointRole role) {
    return role == PointRole::Self || role == PointRole::Center
        || role == PointRole::MinorStart || role == PointRole::MinorEnd;
}

void remap_surviving_curve_refs(Sketch& s, EntityId from, EntityId to) {
    std::vector<EntityId> ids;
    for (const auto& c : s.constraints()) {
        for (const auto& r : c.refs) {
            if (r.entity == from && curve_role_survives_ellipse_trim(r.role)) {
                ids.push_back(c.id);
                break;
            }
        }
    }
    for (const auto& cid : ids) {
        SketchConstraint* c = s.constraint_mut(cid);
        if (!c) continue;
        for (auto& r : c->refs) {
            if (r.entity == from && curve_role_survives_ellipse_trim(r.role))
                r.entity = to;
        }
    }
}

bool trim_ellipse(Sketch& s, EntityId id, double px, double py) {
    const SketchEntity* e = s.entity(id);
    if (!e || e->type != SketchEntityType::Ellipse) return false;
    auto ax = axes_of(s, *e);
    if (!ax) return false;
    // Interior of the pad is not a curve pick. ellipse_param(0,0) or
    // (18, ±10) mapped to the long remaining sector and left a ~21 mm²
    // west crumb (walk 7 A18 confirm-r19; film walk7-full-a18/012-A10).
    Vec2 pick{px, py};
    Vec2 on = ellipse_xy(*ax, ellipse_param(*ax, pick));
    if (hypot2(sub(pick, on)) > k_trim_on_line_mm) return false;
    const bool construction = e->construction;
    const bool external = e->external;
    const std::string projected_from = e->projected_from;

    std::vector<double> angs;
    if (!collect_ellipse_intersections(s, *e, id, angs)) return false;

    double pick_ang = normalize_angle(ellipse_param(*ax, {px, py}));

    size_t n = angs.size();
    size_t i_start = 0;
    bool found = false;
    for (size_t i = 0; i < n; ++i) {
        double a0 = angs[i];
        double a1 = angs[(i + 1) % n];
        double span = (i + 1 < n) ? (a1 - a0) : (a1 + k_two_pi - a0);
        double from_a0 = (pick_ang >= a0) ? (pick_ang - a0) : (pick_ang + k_two_pi - a0);
        if (from_a0 <= span + k_eps) {
            i_start = i;
            found = true;
            break;
        }
    }
    if (!found) return false;

    double rem_start = angs[(i_start + 1) % n];
    double rem_end = angs[i_start];
    if (rem_end <= rem_start + k_eps) rem_end += k_two_pi;

    EntityId nid = s.add_elliptical_arc(ax->cx, ax->cy, ax->rx, ax->ry, ax->ang,
                                        rem_start, rem_end);
    if (nid.is_null()) return false;
    remap_surviving_curve_refs(s, id, nid);
    s.set_construction(nid, construction);
    s.set_external(nid, external, projected_from);
    s.remove_entity(id);
    return true;
}

}  // namespace

std::string fillet_corner(Sketch& s, const std::string& line_a_id,
                          const std::string& line_b_id, double radius) {
    if (radius <= 0) return "";

    EntityId id_a = EntityId::from_string(line_a_id);
    EntityId id_b = EntityId::from_string(line_b_id);
    const SketchEntity* ea = s.entity(id_a);
    const SketchEntity* eb = s.entity(id_b);
    if (!ea || !eb || ea->type != SketchEntityType::Line ||
        eb->type != SketchEntityType::Line)
        return "";

    Vec2 a0 = line_end(s, *ea, PointRole::Start);
    Vec2 a1 = line_end(s, *ea, PointRole::End);
    Vec2 b0 = line_end(s, *eb, PointRole::Start);
    Vec2 b1 = line_end(s, *eb, PointRole::End);

    // Find shared (or nearly shared) corner and which end of each line it is.
    PointRole role_a = PointRole::Self;
    PointRole role_b = PointRole::Self;
    Vec2 corner{};
    auto try_pair = [&](PointRole ra, Vec2 pa, PointRole rb, Vec2 pb) {
        if (hypot2(sub(pa, pb)) > k_eps) return false;
        role_a = ra;
        role_b = rb;
        corner = mul(add(pa, pb), 0.5);
        return true;
    };
    if (!try_pair(PointRole::Start, a0, PointRole::Start, b0) &&
        !try_pair(PointRole::Start, a0, PointRole::End, b1) &&
        !try_pair(PointRole::End, a1, PointRole::Start, b0) &&
        !try_pair(PointRole::End, a1, PointRole::End, b1))
        return "";

    Vec2 other_a = (role_a == PointRole::Start) ? a1 : a0;
    Vec2 other_b = (role_b == PointRole::Start) ? b1 : b0;
    // Unit directions from the corner along each remaining segment.
    Vec2 ua = unit(sub(other_a, corner));
    Vec2 ub = unit(sub(other_b, corner));
    double len_a = hypot2(sub(other_a, corner));
    double len_b = hypot2(sub(other_b, corner));
    if (hypot2(ua) < 0.5 || hypot2(ub) < 0.5) return "";

    double cos_a = std::clamp(dot(ua, ub), -1.0, 1.0);
    double alpha = std::acos(cos_a);
    // Parallel / anti-parallel / degenerate wedge — no unique fillet.
    if (alpha < k_eps || alpha > k_pi - k_eps) return "";

    // Trim distance along each arm: r / tan(α/2).
    double half = alpha * 0.5;
    double trim = radius / std::tan(half);
    if (trim > len_a + k_eps || trim > len_b + k_eps) return "";

    Vec2 trim_a = add(corner, mul(ua, trim));
    Vec2 trim_b = add(corner, mul(ub, trim));

    // Center lies along the angle bisector at distance r / sin(α/2).
    Vec2 bis = unit(add(ua, ub));
    if (hypot2(bis) < 0.5) return "";
    Vec2 center = add(corner, mul(bis, radius / std::sin(half)));

    double ang_a = std::atan2(trim_a.y - center.y, trim_a.x - center.x);
    double ang_b = std::atan2(trim_b.y - center.y, trim_b.x - center.x);
    // Fillet central angle is π − α (< π). Prefer the CCW sweep matching that.
    double expected = k_pi - alpha;
    double ccw = ang_b - ang_a;
    while (ccw < 0) ccw += 2.0 * k_pi;
    while (ccw >= 2.0 * k_pi) ccw -= 2.0 * k_pi;
    double start_ang = ang_a;
    double end_ang = ang_b;
    PointRole arc_start_role_line = role_a;
    PointRole arc_end_role_line = role_b;
    EntityId line_for_start = id_a;
    EntityId line_for_end = id_b;
    if (std::abs(ccw - expected) > std::abs((2.0 * k_pi - ccw) - expected)) {
        start_ang = ang_b;
        end_ang = ang_a;
        arc_start_role_line = role_b;
        arc_end_role_line = role_a;
        line_for_start = id_b;
        line_for_end = id_a;
    }
    // Normalize so end is CCW from start (possibly end < start in (-π, π] form).
    while (end_ang < start_ang) end_ang += 2.0 * k_pi;

    set_line_end(s, *ea, role_a, trim_a);
    set_line_end(s, *eb, role_b, trim_b);

    EntityId arc = s.add_arc(center.x, center.y, radius, start_ang, end_ang);

    s.add_constraint(ConstraintType::Coincident,
                     {{arc, PointRole::Start}, {line_for_start, arc_start_role_line}});
    s.add_constraint(ConstraintType::Coincident,
                     {{arc, PointRole::End}, {line_for_end, arc_end_role_line}});

    return arc.str();
}

namespace {

using Offsetter = bool (*)(Sketch&, const SketchEntity&, EntityId, double,
                           std::vector<std::string>&);

bool offset_line(Sketch& s, const SketchEntity& e, EntityId id, double distance,
                 std::vector<std::string>& out) {
    double x1 = s.param(e.params[0]);
    double y1 = s.param(e.params[1]);
    double x2 = s.param(e.params[2]);
    double y2 = s.param(e.params[3]);
    Vec2 dir = {x2 - x1, y2 - y1};
    double len = hypot2(dir);
    if (len < 1e-15) return false;
    // Left normal of the direction vector.
    Vec2 n = {-dir.y / len, dir.x / len};
    Vec2 o = mul(n, distance);
    EntityId nid = s.add_line(x1 + o.x, y1 + o.y, x2 + o.x, y2 + o.y);
    s.add_constraint(ConstraintType::Parallel,
                     {{nid, PointRole::Self}, {id, PointRole::Self}});
    // Both ends, otherwise Parallel + one P2LDistance lets the copy slide
    // along the source and open the offset chain at the corners.
    s.add_constraint(ConstraintType::Distance,
                     {{nid, PointRole::Start}, {id, PointRole::Self}}, std::abs(distance), true);
    s.add_constraint(ConstraintType::Distance,
                     {{nid, PointRole::End}, {id, PointRole::Self}}, std::abs(distance), true);
    out.push_back(nid.str());
    return true;
}

bool offset_circle(Sketch& s, const SketchEntity& e, EntityId id, double distance,
                   std::vector<std::string>& out) {
    double cx = s.param(e.params[0]);
    double cy = s.param(e.params[1]);
    double r = s.param(e.params[2]);
    double nr = r + distance;
    if (nr <= k_eps) return false;
    EntityId nid = s.add_circle(cx, cy, nr);
    s.add_constraint(ConstraintType::Concentric,
                     {{nid, PointRole::Center}, {id, PointRole::Center}});
    // Radial Δ relation: copy.r − source.r = distance (associative).
    s.add_constraint(ConstraintType::Distance,
                     {{nid, PointRole::Self}, {id, PointRole::Self}}, distance, true);
    s.add_constraint(ConstraintType::Diameter, {{nid, PointRole::Self}}, nr * 2.0, false);
    out.push_back(nid.str());
    return true;
}

bool offset_arc(Sketch& s, const SketchEntity& e, EntityId id, double distance,
                std::vector<std::string>& out) {
    if (e.params.size() < 5) return false;
    double cx = s.param(e.params[0]);
    double cy = s.param(e.params[1]);
    double r = s.param(e.params[2]);
    double sa = s.param(e.params[3]);
    double ea = s.param(e.params[4]);
    double nr = r + distance;
    if (nr <= k_eps) return false;
    EntityId nid = s.add_arc(cx, cy, nr, sa, ea);
    s.add_constraint(ConstraintType::Concentric,
                     {{nid, PointRole::Center}, {id, PointRole::Center}});
    s.add_constraint(ConstraintType::Distance,
                     {{nid, PointRole::Self}, {id, PointRole::Self}}, distance, true);
    s.add_constraint(ConstraintType::Radius, {{nid, PointRole::Self}}, nr, false);
    out.push_back(nid.str());
    return true;
}

// Parallel curve of an elliptical arc is not an ellipse. Sample the offset
// along the left normal of the CCW tangent (same sign as offset_line) and
// keep it as a spline so Offset of a Convert'd C-head still closes.
bool offset_elliptical_arc(Sketch& s, const SketchEntity& e, EntityId /*id*/,
                           double distance, std::vector<std::string>& out) {
    auto ax = axes_of(s, e);
    if (!ax || e.params.size() < 7) return false;
    double sa = s.param(e.params[5]);
    double ea = s.param(e.params[6]);
    double span = ea - sa;
    while (span < 0.0) span += k_two_pi;
    if (span < k_eps) span = k_two_pi;
    const double min_r = std::min(ax->rx, ax->ry);
    if (distance < 0.0 && min_r + distance <= k_eps) return false;
    const int n = std::max(12, static_cast<int>(std::ceil(span / (k_two_pi / 32.0))));
    std::vector<std::array<double, 2>> fits;
    fits.reserve(static_cast<size_t>(n + 1));
    for (int i = 0; i <= n; ++i) {
        const double t = sa + span * static_cast<double>(i) / static_cast<double>(n);
        Vec2 p = ellipse_xy(*ax, t);
        Vec2 tan = ellipse_tangent(*ax, t);
        const double len = hypot2(tan);
        if (len < 1e-15) continue;
        Vec2 nrm = {-tan.y / len, tan.x / len};
        Vec2 q = add(p, mul(nrm, distance));
        fits.push_back({q.x, q.y});
    }
    if (fits.size() < 2) return false;
    EntityId nid = s.add_spline(fits);
    if (nid.is_null()) return false;
    out.push_back(nid.str());
    return true;
}

const std::unordered_map<SketchEntityType, Offsetter> kOffsetters = {
    {SketchEntityType::Line, offset_line},
    {SketchEntityType::Circle, offset_circle},
    {SketchEntityType::Arc, offset_arc},
    {SketchEntityType::EllipticalArc, offset_elliptical_arc},
};

bool near_uv(Vec2 a, Vec2 b) { return hypot2(sub(a, b)) <= 0.05; }

struct ChainEnd {
    EntityId id;
    PointRole role;
    Vec2 p;
};

std::vector<ChainEnd> chain_ends(const Sketch& s, EntityId id) {
    const SketchEntity* e = s.entity(id);
    if (!e) return {};
    if (e->type != SketchEntityType::Line && e->type != SketchEntityType::Arc
        && e->type != SketchEntityType::EllipticalArc && e->type != SketchEntityType::Spline)
        return {};
    auto a = s.point_pos({id, PointRole::Start});
    auto b = s.point_pos({id, PointRole::End});
    if (!a || !b) return {};
    return {{id, PointRole::Start, {(*a)[0], (*a)[1]}},
            {id, PointRole::End, {(*b)[0], (*b)[1]}}};
}

// Copies of a connected source chain inherit Coincident at the corners so
// PlaneGCS cannot slide the parallels apart after Offset.
void weld_offset_copies(Sketch& s, const std::vector<std::pair<EntityId, EntityId>>& pairs) {
    for (size_t i = 0; i < pairs.size(); ++i) {
        auto src_i = chain_ends(s, pairs[i].first);
        auto copy_i = chain_ends(s, pairs[i].second);
        if (src_i.size() != 2 || copy_i.size() != 2) continue;
        for (size_t j = i + 1; j < pairs.size(); ++j) {
            auto src_j = chain_ends(s, pairs[j].first);
            auto copy_j = chain_ends(s, pairs[j].second);
            if (src_j.size() != 2 || copy_j.size() != 2) continue;
            for (int a = 0; a < 2; ++a) {
                for (int b = 0; b < 2; ++b) {
                    if (!near_uv(src_i[static_cast<size_t>(a)].p,
                                 src_j[static_cast<size_t>(b)].p))
                        continue;
                    s.add_constraint(ConstraintType::Coincident,
                                     {{copy_i[static_cast<size_t>(a)].id,
                                       copy_i[static_cast<size_t>(a)].role},
                                      {copy_j[static_cast<size_t>(b)].id,
                                       copy_j[static_cast<size_t>(b)].role}});
                }
            }
        }
    }
}

}  // namespace

std::vector<std::string> offset_entities(Sketch& s,
                                         const std::vector<std::string>& entity_ids,
                                         double distance) {
    std::vector<std::string> out;
    if (std::abs(distance) <= k_eps) return out;
    out.reserve(entity_ids.size());
    std::vector<std::pair<EntityId, EntityId>> copies;

    for (const std::string& sid : entity_ids) {
        EntityId id = EntityId::from_string(sid);
        const SketchEntity* e = s.entity(id);
        if (!e) continue;
        const auto it = kOffsetters.find(e->type);
        if (it == kOffsetters.end()) continue;
        const size_t before = out.size();
        it->second(s, *e, id, distance, out);
        if (out.size() > before)
            copies.push_back({id, EntityId::from_string(out.back())});
    }
    weld_offset_copies(s, copies);
    return out;
}

bool trim_entity(Sketch& s, const std::string& entity_id, double px, double py) {
    EntityId id = EntityId::from_string(entity_id);
    const SketchEntity* e = s.entity(id);
    if (!e) return false;
    if (e->type == SketchEntityType::Line) return trim_line(s, id, px, py);
    if (e->type == SketchEntityType::Circle) return trim_circle(s, id, px, py);
    if (e->type == SketchEntityType::Ellipse) return trim_ellipse(s, id, px, py);
    return false;
}

namespace {

// Line A unrestricted vs segment B (u in [0,1]): return t on A if they meet.
std::optional<double> line_seg_intersect_t(Vec2 a0, Vec2 a1, Vec2 b0, Vec2 b1) {
    Vec2 da = sub(a1, a0);
    Vec2 db = sub(b1, b0);
    double den = cross(da, db);
    if (std::abs(den) < 1e-15) return std::nullopt;
    Vec2 ab = sub(b0, a0);
    double t = cross(ab, db) / den;
    double u = cross(ab, da) / den;
    if (u < -k_eps || u > 1.0 + k_eps) return std::nullopt;
    return t;
}

// Line A unrestricted vs full circle: all real t values.
std::vector<double> line_circle_intersect_t_all(Vec2 a0, Vec2 a1, Vec2 c,
                                                double r) {
    std::vector<double> out;
    if (r <= 0) return out;
    Vec2 d = sub(a1, a0);
    Vec2 f = sub(a0, c);
    double A = dot(d, d);
    if (A < 1e-30) return out;
    double B = 2.0 * dot(f, d);
    double C = dot(f, f) - r * r;
    double disc = B * B - 4.0 * A * C;
    if (disc < -k_eps) return out;
    if (disc < 0) disc = 0;
    double sqrt_d = std::sqrt(disc);
    for (double sign : {-1.0, 1.0}) {
        out.push_back((-B + sign * sqrt_d) / (2.0 * A));
    }
    if (out.size() == 2 && std::abs(out[0] - out[1]) < k_eps) out.pop_back();
    return out;
}

bool collect_extend_hits(const Sketch& s, const SketchEntity& line,
                         EntityId self_id, std::vector<double>& ts) {
    Vec2 a0 = line_end(s, line, PointRole::Start);
    Vec2 a1 = line_end(s, line, PointRole::End);
    for (const SketchEntity& other : s.entities()) {
        if (other.id == self_id || other.construction) continue;
        if (other.type == SketchEntityType::Line) {
            Vec2 b0 = line_end(s, other, PointRole::Start);
            Vec2 b1 = line_end(s, other, PointRole::End);
            if (auto t = line_seg_intersect_t(a0, a1, b0, b1)) ts.push_back(*t);
        } else if (other.type == SketchEntityType::Circle) {
            Vec2 c = {s.param(other.params[0]), s.param(other.params[1])};
            double r = s.param(other.params[2]);
            auto hits = line_circle_intersect_t_all(a0, a1, c, r);
            ts.insert(ts.end(), hits.begin(), hits.end());
        }
    }
    unique_sorted(ts);
    return !ts.empty();
}

}  // namespace

bool extend_entity(Sketch& s, const std::string& entity_id, double px,
                   double py) {
    EntityId id = EntityId::from_string(entity_id);
    const SketchEntity* e = s.entity(id);
    if (!e || e->type != SketchEntityType::Line) return false;

    Vec2 a0 = line_end(s, *e, PointRole::Start);
    Vec2 a1 = line_end(s, *e, PointRole::End);
    Vec2 d = sub(a1, a0);
    double len2 = dot(d, d);
    if (len2 < 1e-30) return false;

    // Nearest endpoint to the pick.
    double d0 = hypot2(sub({px, py}, a0));
    double d1 = hypot2(sub({px, py}, a1));
    bool extend_start = d0 <= d1;

    std::vector<double> ts;
    if (!collect_extend_hits(s, *e, id, ts)) return false;

    std::optional<double> best;
    if (extend_start) {
        // Forward from start is t < 0; nearest is the largest t < 0.
        for (double t : ts) {
            if (t < -k_eps && (!best || t > *best)) best = t;
        }
        if (!best) return false;
        set_line_end(s, *e, PointRole::Start, add(a0, mul(d, *best)));
    } else {
        // Forward from end is t > 1; nearest is the smallest t > 1.
        for (double t : ts) {
            if (t > 1.0 + k_eps && (!best || t < *best)) best = t;
        }
        if (!best) return false;
        set_line_end(s, *e, PointRole::End, add(a0, mul(d, *best)));
    }
    return true;
}

std::vector<std::string> pattern_entities(Sketch& s,
                                          const std::vector<std::string>& entity_ids,
                                          double dx, double dy, int count) {
    std::vector<std::string> out;
    if (count < 2) return out;
    if (std::hypot(dx, dy) < 1e-15) return out;

    out.reserve(entity_ids.size() * static_cast<size_t>(count - 1));

    for (const std::string& sid : entity_ids) {
        EntityId id = EntityId::from_string(sid);
        const SketchEntity* e = s.entity(id);
        if (!e) continue;

        const bool constr = e->construction;
        const SketchEntityType typ = e->type;

        // Snapshot geometry before creating copies (params stay valid).
        double p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0;
        if (typ == SketchEntityType::Line) {
            p0 = s.param(e->params[0]);
            p1 = s.param(e->params[1]);
            p2 = s.param(e->params[2]);
            p3 = s.param(e->params[3]);
        } else if (typ == SketchEntityType::Circle) {
            p0 = s.param(e->params[0]);
            p1 = s.param(e->params[1]);
            p2 = s.param(e->params[2]);
        } else if (typ == SketchEntityType::Arc) {
            p0 = s.param(e->params[0]);
            p1 = s.param(e->params[1]);
            p2 = s.param(e->params[2]);
            p3 = s.param(e->params[3]);
            p4 = s.param(e->params[4]);
        } else if (typ == SketchEntityType::Ellipse) {
            auto ax = s.ellipse_axes(id);
            if (!ax) continue;
            p0 = (*ax)[0];
            p1 = (*ax)[1];
            p2 = (*ax)[2];
            p3 = (*ax)[3];
            p4 = (*ax)[4];
        } else if (typ == SketchEntityType::Spline) {
            // Copies below from fit points.
        } else {
            continue;
        }

        EntityId prev = id;
        for (int i = 1; i < count; ++i) {
            double ox = dx * i;
            double oy = dy * i;
            EntityId nid;
            if (typ == SketchEntityType::Line) {
                nid = s.add_line(p0 + ox, p1 + oy, p2 + ox, p3 + oy);
                s.add_constraint(ConstraintType::Parallel,
                                 {{nid, PointRole::Self}, {id, PointRole::Self}});
                s.add_constraint(ConstraintType::Distance,
                                 {{nid, PointRole::Start}, {prev, PointRole::Start}},
                                 std::hypot(dx, dy), true);
            } else if (typ == SketchEntityType::Circle) {
                nid = s.add_circle(p0 + ox, p1 + oy, p2);
                s.add_constraint(ConstraintType::Equal,
                                 {{nid, PointRole::Self}, {id, PointRole::Self}});
                s.add_constraint(ConstraintType::Distance,
                                 {{nid, PointRole::Center}, {prev, PointRole::Center}},
                                 std::hypot(dx, dy), true);
            } else if (typ == SketchEntityType::Ellipse) {
                nid = s.add_ellipse(p0 + ox, p1 + oy, p2, p3, p4);
                s.add_constraint(ConstraintType::Distance,
                                 {{nid, PointRole::Center}, {prev, PointRole::Center}},
                                 std::hypot(dx, dy), true);
            } else if (typ == SketchEntityType::Spline) {
                auto fits = s.spline_fit_points(id);
                for (auto& fp : fits) {
                    fp[0] += ox;
                    fp[1] += oy;
                }
                nid = s.add_spline(fits);
                s.add_constraint(ConstraintType::Distance,
                                 {{nid, PointRole::Start}, {prev, PointRole::Start}},
                                 std::hypot(dx, dy), true);
            } else {
                nid = s.add_arc(p0 + ox, p1 + oy, p2, p3, p4);
                s.add_constraint(ConstraintType::Equal,
                                 {{nid, PointRole::Self}, {id, PointRole::Self}});
            }
            if (constr) s.set_construction(nid, true);
            out.push_back(nid.str());
            prev = nid;
        }
    }
    return out;
}

namespace {

Vec2 rot_about(Vec2 p, Vec2 o, double ca, double sa) {
    double dx = p.x - o.x;
    double dy = p.y - o.y;
    return {o.x + dx * ca - dy * sa, o.y + dx * sa + dy * ca};
}

// Snapshot before add_* — entity pointers dangle after copies.
struct PatternSeed {
    EntityId id;
    SketchEntityType type = SketchEntityType::Circle;
    bool construction = false;
    double x = 0, y = 0, r = 0;
    double sa = 0, ea = 0;
    double rx = 0, ry = 0, ang = 0;
    double x0 = 0, y0 = 0, x1 = 0, y1 = 0;
    std::vector<std::array<double, 2>> fits;
};

Vec2 seed_ref(const PatternSeed& seed) {
    if (seed.type == SketchEntityType::Line) return {seed.x0, seed.y0};
    if (seed.type == SketchEntityType::Spline && !seed.fits.empty())
        return {seed.fits.front()[0], seed.fits.front()[1]};
    return {seed.x, seed.y};
}

PointRole seed_ref_role(SketchEntityType t) {
    if (t == SketchEntityType::Line || t == SketchEntityType::Spline)
        return PointRole::Start;
    if (t == SketchEntityType::Point) return PointRole::Self;
    return PointRole::Center;
}

void attach_pattern_ray(Sketch& s, EntityId copy, PointRole copy_role, Vec2 origin,
                        Vec2 tip, EntityId layout, EntityId seed_ray, double ang) {
    EntityId ray = s.add_line(origin.x, origin.y, tip.x, tip.y);
    s.set_construction(ray, true);
    s.add_constraint(ConstraintType::Coincident,
                     {{ray, PointRole::Start}, {layout, PointRole::Center}});
    s.add_constraint(ConstraintType::Coincident, {{ray, PointRole::End}, {copy, copy_role}});
    s.add_constraint(ConstraintType::Equal, {{ray, PointRole::Self}, {seed_ray, PointRole::Self}});
    s.add_constraint(ConstraintType::Angle,
                     {{seed_ray, PointRole::Self}, {ray, PointRole::Self}}, ang, true);
}

bool copy_pattern_seed(Sketch& s, const PatternSeed& seed, Vec2 origin, double ca, double sa,
                       EntityId layout, EntityId seed_ray, std::vector<std::string>& out) {
    const double ang = std::atan2(sa, ca);
    EntityId copy;
    Vec2 tip;
    PointRole role = seed_ref_role(seed.type);
    switch (seed.type) {
        case SketchEntityType::Circle: {
            Vec2 c = rot_about({seed.x, seed.y}, origin, ca, sa);
            copy = s.add_circle(c.x, c.y, seed.r);
            s.add_constraint(ConstraintType::Equal,
                             {{copy, PointRole::Self}, {seed.id, PointRole::Self}});
            tip = c;
            break;
        }
        case SketchEntityType::Arc: {
            Vec2 c = rot_about({seed.x, seed.y}, origin, ca, sa);
            copy = s.add_arc(c.x, c.y, seed.r, seed.sa + ang, seed.ea + ang);
            s.add_constraint(ConstraintType::Equal,
                             {{copy, PointRole::Self}, {seed.id, PointRole::Self}});
            tip = c;
            break;
        }
        case SketchEntityType::Ellipse: {
            Vec2 c = rot_about({seed.x, seed.y}, origin, ca, sa);
            copy = s.add_ellipse(c.x, c.y, seed.rx, seed.ry, seed.ang + ang);
            tip = c;
            break;
        }
        case SketchEntityType::EllipticalArc: {
            Vec2 c = rot_about({seed.x, seed.y}, origin, ca, sa);
            copy = s.add_elliptical_arc(c.x, c.y, seed.rx, seed.ry, seed.ang + ang, seed.sa,
                                        seed.ea);
            tip = c;
            break;
        }
        case SketchEntityType::Line: {
            Vec2 a = rot_about({seed.x0, seed.y0}, origin, ca, sa);
            Vec2 b = rot_about({seed.x1, seed.y1}, origin, ca, sa);
            copy = s.add_line(a.x, a.y, b.x, b.y);
            tip = a;
            break;
        }
        case SketchEntityType::Point: {
            Vec2 p = rot_about({seed.x, seed.y}, origin, ca, sa);
            copy = s.add_point(p.x, p.y);
            tip = p;
            break;
        }
        case SketchEntityType::Spline: {
            auto fits = seed.fits;
            for (auto& fp : fits) {
                Vec2 r = rot_about({fp[0], fp[1]}, origin, ca, sa);
                fp[0] = r.x;
                fp[1] = r.y;
            }
            copy = s.add_spline(fits);
            tip = fits.empty() ? origin : Vec2{fits.front()[0], fits.front()[1]};
            break;
        }
        default:
            return false;
    }
    if (copy.is_null()) return false;
    if (seed.construction) s.set_construction(copy, true);
    attach_pattern_ray(s, copy, role, origin, tip, layout, seed_ray, ang);
    out.push_back(copy.str());
    return true;
}

bool snapshot_pattern_seed(Sketch& s, const SketchEntity& e, PatternSeed& seed) {
    seed.id = e.id;
    seed.type = e.type;
    seed.construction = e.construction;
    switch (e.type) {
        case SketchEntityType::Circle:
            seed.x = s.param(e.params[0]);
            seed.y = s.param(e.params[1]);
            seed.r = s.param(e.params[2]);
            return true;
        case SketchEntityType::Arc:
            seed.x = s.param(e.params[0]);
            seed.y = s.param(e.params[1]);
            seed.r = s.param(e.params[2]);
            seed.sa = s.param(e.params[3]);
            seed.ea = s.param(e.params[4]);
            return true;
        case SketchEntityType::Ellipse:
        case SketchEntityType::EllipticalArc: {
            auto ax = s.ellipse_axes(e.id);
            if (!ax) return false;
            seed.x = (*ax)[0];
            seed.y = (*ax)[1];
            seed.rx = (*ax)[2];
            seed.ry = (*ax)[3];
            seed.ang = (*ax)[4];
            if (e.type == SketchEntityType::EllipticalArc && e.params.size() >= 7) {
                seed.sa = s.param(e.params[5]);
                seed.ea = s.param(e.params[6]);
            }
            return true;
        }
        case SketchEntityType::Line:
            seed.x0 = s.param(e.params[0]);
            seed.y0 = s.param(e.params[1]);
            seed.x1 = s.param(e.params[2]);
            seed.y1 = s.param(e.params[3]);
            return true;
        case SketchEntityType::Point:
            seed.x = s.param(e.params[0]);
            seed.y = s.param(e.params[1]);
            return true;
        case SketchEntityType::Spline:
            seed.fits = s.spline_fit_points(e.id);
            return seed.fits.size() >= 2;
        default:
            return false;
    }
}

}  // namespace

std::vector<std::string> circular_pattern_entities(
    Sketch& s, const std::vector<std::string>& entity_ids, double cx, double cy,
    int count, double total_angle) {
    std::vector<std::string> out;
    if (count < 2 || std::abs(total_angle) <= k_eps || entity_ids.empty()) {
        return out;
    }

    std::vector<PatternSeed> seeds;
    seeds.reserve(entity_ids.size());
    for (const std::string& sid : entity_ids) {
        EntityId id = EntityId::from_string(sid);
        const SketchEntity* e = s.entity(id);
        if (!e) continue;
        PatternSeed seed;
        if (!snapshot_pattern_seed(s, *e, seed)) continue;
        seeds.push_back(std::move(seed));
    }
    if (seeds.empty()) return out;

    Vec2 origin{cx, cy};
    Vec2 first_ref = seed_ref(seeds.front());
    double pitch = hypot2(sub(first_ref, origin));
    if (pitch <= k_eps) return out;

    EntityId layout = s.add_circle(cx, cy, pitch);
    s.set_construction(layout, true);
    s.add_constraint(ConstraintType::Fix, {{layout, PointRole::Center}});

    const double step = total_angle / static_cast<double>(count);
    for (const PatternSeed& seed : seeds) {
        Vec2 ref = seed_ref(seed);
        EntityId this_ray = s.add_line(cx, cy, ref.x, ref.y);
        s.set_construction(this_ray, true);
        s.add_constraint(ConstraintType::Coincident,
                         {{this_ray, PointRole::Start}, {layout, PointRole::Center}});
        s.add_constraint(ConstraintType::Coincident,
                         {{this_ray, PointRole::End}, {seed.id, seed_ref_role(seed.type)}});
        for (int i = 1; i < count; ++i) {
            double ang = step * static_cast<double>(i);
            copy_pattern_seed(s, seed, origin, std::cos(ang), std::sin(ang), layout, this_ray,
                              out);
        }
    }
    return out;
}

namespace {

Vec2 reflect_pt(Vec2 p, Vec2 a0, Vec2 ad, Vec2 an) {
    Vec2 d = sub(p, a0);
    Vec2 along = mul(ad, dot(d, ad));
    Vec2 across = mul(an, dot(d, an));
    return add(a0, sub(along, across));
}

}  // namespace

std::vector<std::string> mirror_entities(Sketch& s,
                                         const std::vector<std::string>& entity_ids,
                                         const std::string& axis_id) {
    std::vector<std::string> out;
    EntityId axis = EntityId::from_string(axis_id);
    const SketchEntity* ax = s.entity(axis);
    if (!ax || ax->type != SketchEntityType::Line) return out;
    auto a0p = s.point_pos({axis, PointRole::Start});
    auto a1p = s.point_pos({axis, PointRole::End});
    if (!a0p || !a1p) return out;
    Vec2 a0{(*a0p)[0], (*a0p)[1]};
    Vec2 a1{(*a1p)[0], (*a1p)[1]};
    Vec2 ad = unit(sub(a1, a0));
    if (hypot2(ad) < 1e-15) return out;
    Vec2 an{-ad.y, ad.x};
    auto refl = [&](double x, double y) { return reflect_pt({x, y}, a0, ad, an); };
    auto dist_to_axis = [&](double x, double y) {
        return std::abs(dot(sub({x, y}, a0), an));
    };
    // A circle/ellipse whose centre already sits on the axis mirrors onto
    // itself (or, for a rotated ellipse, onto a second overlapping copy).
    // Walk 7 A17 selected the C with the handle; the extra −17° arc was
    // the 1390 mm² island and stole handle xmin to 23.929.

    for (const std::string& sid : entity_ids) {
        if (sid == axis_id) continue;
        EntityId id = EntityId::from_string(sid);
        const SketchEntity* e = s.entity(id);
        if (!e) continue;
        if (e->type == SketchEntityType::Circle && e->params.size() >= 2
            && dist_to_axis(s.param(e->params[0]), s.param(e->params[1])) < 0.05)
            continue;
        if ((e->type == SketchEntityType::Ellipse
             || e->type == SketchEntityType::EllipticalArc)) {
            auto axv = s.ellipse_axes(id);
            if (axv && dist_to_axis((*axv)[0], (*axv)[1]) < 0.05) continue;
        }
        EntityId copy;
        switch (e->type) {
            case SketchEntityType::Line: {
                Vec2 st = refl(s.param(e->params[0]), s.param(e->params[1]));
                Vec2 en = refl(s.param(e->params[2]), s.param(e->params[3]));
                copy = s.add_line(st.x, st.y, en.x, en.y);
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::Start}, {copy, PointRole::Start},
                                  {axis, PointRole::Self}});
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::End}, {copy, PointRole::End},
                                  {axis, PointRole::Self}});
                // Copy orientation so a later trim can drop one Symmetric
                // without freeing the copy's y (or x). Redundant until then.
                if (line_has_constraint(s, id, ConstraintType::Horizontal))
                    s.add_constraint(ConstraintType::Horizontal, {{copy, PointRole::Self}});
                if (line_has_constraint(s, id, ConstraintType::Vertical))
                    s.add_constraint(ConstraintType::Vertical, {{copy, PointRole::Self}});
                break;
            }
            case SketchEntityType::Circle: {
                Vec2 c = refl(s.param(e->params[0]), s.param(e->params[1]));
                copy = s.add_circle(c.x, c.y, s.param(e->params[2]));
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::Center}, {copy, PointRole::Center},
                                  {axis, PointRole::Self}});
                s.add_constraint(ConstraintType::Equal,
                                 {{copy, PointRole::Self}, {id, PointRole::Self}});
                break;
            }
            case SketchEntityType::Point: {
                Vec2 p = refl(s.param(e->params[0]), s.param(e->params[1]));
                copy = s.add_point(p.x, p.y);
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::Self}, {copy, PointRole::Self},
                                  {axis, PointRole::Self}});
                break;
            }
            case SketchEntityType::Arc: {
                Vec2 c = refl(s.param(e->params[0]), s.param(e->params[1]));
                const double r = s.param(e->params[2]);
                Vec2 st = refl(s.param(e->params[5]), s.param(e->params[6]));
                Vec2 en = refl(s.param(e->params[7]), s.param(e->params[8]));
                // Mirror reverses orientation: CCW from reflected end to start.
                const double sa = std::atan2(en.y - c.y, en.x - c.x);
                const double ea = std::atan2(st.y - c.y, st.x - c.x);
                copy = s.add_arc(c.x, c.y, r, sa, ea);
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::Center}, {copy, PointRole::Center},
                                  {axis, PointRole::Self}});
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::Start}, {copy, PointRole::End},
                                  {axis, PointRole::Self}});
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::End}, {copy, PointRole::Start},
                                  {axis, PointRole::Self}});
                break;
            }
            case SketchEntityType::Ellipse: {
                auto axv = s.ellipse_axes(id);
                if (!axv) continue;
                Vec2 c = refl((*axv)[0], (*axv)[1]);
                Vec2 maj{(*axv)[0] + (*axv)[2] * std::cos((*axv)[4]),
                         (*axv)[1] + (*axv)[2] * std::sin((*axv)[4])};
                Vec2 majr = refl(maj.x, maj.y);
                const double ang = std::atan2(majr.y - c.y, majr.x - c.x);
                copy = s.add_ellipse(c.x, c.y, (*axv)[2], (*axv)[3], ang);
                s.add_constraint(ConstraintType::Symmetric,
                                 {{id, PointRole::Center}, {copy, PointRole::Center},
                                  {axis, PointRole::Self}});
                break;
            }
            case SketchEntityType::EllipticalArc: {
                auto axv = s.ellipse_axes(id);
                if (!axv || e->params.size() < 11) continue;
                Vec2 c = refl((*axv)[0], (*axv)[1]);
                Vec2 st = refl(s.param(e->params[7]), s.param(e->params[8]));
                Vec2 en = refl(s.param(e->params[9]), s.param(e->params[10]));
                Vec2 maj{(*axv)[0] + (*axv)[2] * std::cos((*axv)[4]),
                         (*axv)[1] + (*axv)[2] * std::sin((*axv)[4])};
                Vec2 majr = refl(maj.x, maj.y);
                const double ang = std::atan2(majr.y - c.y, majr.x - c.x);
                const double sa = std::atan2(en.y - c.y, en.x - c.x) - ang;
                const double ea = std::atan2(st.y - c.y, st.x - c.x) - ang;
                copy = s.add_elliptical_arc(c.x, c.y, (*axv)[2], (*axv)[3], ang, sa, ea);
                break;
            }
            case SketchEntityType::Spline: {
                auto fits = s.spline_fit_points(id);
                for (auto& fp : fits) {
                    Vec2 r = refl(fp[0], fp[1]);
                    fp[0] = r.x;
                    fp[1] = r.y;
                }
                std::reverse(fits.begin(), fits.end());
                copy = s.add_spline(fits);
                if (fits.size() >= 2) {
                    s.add_constraint(ConstraintType::Symmetric,
                                     {{id, PointRole::Start}, {copy, PointRole::End},
                                      {axis, PointRole::Self}});
                    s.add_constraint(ConstraintType::Symmetric,
                                     {{id, PointRole::End}, {copy, PointRole::Start},
                                      {axis, PointRole::Self}});
                }
                break;
            }
            default:
                continue;
        }
        if (e->construction) s.set_construction(copy, true);
        out.push_back(copy.str());
    }
    return out;
}

}  // namespace sx::sketch_tools
