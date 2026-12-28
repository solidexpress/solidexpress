#include "sx/sketch.hpp"
#include "sx/exact_value.hpp"
#include "sx/variables.hpp"

#include <algorithm>
#include <cmath>
#include <exception>
#include <map>
#include <optional>
#include <string>
#include <vector>

namespace sx {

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
            if (c.type == ConstraintType::Angle) {
                auto parsed = parse_exact(e, env, ExactKind::Angle);
                if (!parsed.ok) throw std::runtime_error(parsed.error);
                if (parsed.unit == "rad")
                    c.value = parsed.value;
                else
                    c.value = parsed.value * 3.14159265358979323846 / 180.0;
            } else if (c.type == ConstraintType::Distance || c.type == ConstraintType::Radius ||
                       c.type == ConstraintType::Diameter) {
                auto parsed = parse_exact(e, env, ExactKind::Length);
                if (!parsed.ok) throw std::runtime_error(parsed.error);
                c.value = parsed.value;
            } else {
                c.value = eval_expression(e, env);
            }
        } catch (const std::exception& ex) {
            if (err) *err = std::string(c.name.empty() ? to_string(c.type) : c.name) +
                            ": " + ex.what();
            return false;
        }
    }
    return true;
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
