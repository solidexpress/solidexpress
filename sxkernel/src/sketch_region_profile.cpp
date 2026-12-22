#include "sx/sketch.hpp"
#include "sx/shape_utils.hpp"

#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <Geom_Circle.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>

#include <algorithm>
#include <cmath>
#include <sstream>
#include <string>
#include <vector>

namespace sx {

namespace {
constexpr double kPi = 3.14159265358979323846;
constexpr double kTwoPi = 2.0 * kPi;
}  // namespace

TopoDS_Shape Sketch::thin_profile_face(double thickness, bool midplane, bool flip_side,
                                       std::string* err) const {
    if (!(thickness > 0.0)) {
        if (err) *err = "thin thickness must be > 0";
        return {};
    }

    auto p = [&](const SketchEntity& e, size_t i) { return params_[e.params[i]]; };

    struct UVSeg {
        double x1, y1, x2, y2;
        bool arc = false;
        double cx = 0, cy = 0, r = 0, sa = 0, ea = 0;
        bool used = false;
    };
    std::vector<UVSeg> segs;
    for (const auto& e : entities_) {
        if (e.construction) continue;
        if (e.type == SketchEntityType::Line) {
            double x1 = p(e, 0), y1 = p(e, 1), x2 = p(e, 2), y2 = p(e, 3);
            if (std::hypot(x2 - x1, y2 - y1) < 1e-9) continue;
            segs.push_back({x1, y1, x2, y2, false, 0, 0, 0, 0, 0, false});
        } else if (e.type == SketchEntityType::Arc && e.params.size() >= 9) {
            segs.push_back({p(e, 5), p(e, 6), p(e, 7), p(e, 8), true, p(e, 0), p(e, 1),
                            p(e, 2), p(e, 3), p(e, 4), false});
        }
    }
    if (segs.empty()) {
        // Circles and arcs are closed (or curved) profiles, not a missing line
        // chain. Same sentence FeatureGraph reports for a closed contour.
        bool curve = false;
        bool line = false;
        for (const auto& e : entities_) {
            if (e.construction) continue;
            if (e.type == SketchEntityType::Line) line = true;
            else if (e.type == SketchEntityType::Circle || e.type == SketchEntityType::Arc
                     || e.type == SketchEntityType::Ellipse
                     || e.type == SketchEntityType::EllipticalArc)
                curve = true;
        }
        if (err) {
            if (curve && !line) {
                std::ostringstream os;
                os << "Thin wall is on (" << thickness << " mm) — set 0 for a solid";
                *err = os.str();
            } else {
                *err = "no usable open line chain for thin profile";
            }
        }
        return {};
    }

    constexpr double tol = 1e-6;
    auto near = [&](double ax, double ay, double bx, double by) {
        return std::hypot(ax - bx, ay - by) < tol;
    };

    // Greedy-chain line/arc segments into one open path.
    struct Link {
        UVSeg* s = nullptr;
        bool rev = false;
    };
    UVSeg* seed = &segs[0];
    seed->used = true;
    std::vector<Link> chain{{seed, false}};
    auto extend = [&](bool forward) {
        bool progressing = true;
        while (progressing) {
            progressing = false;
            const Link& tip = forward ? chain.back() : chain.front();
            const double cx = (!tip.rev) == forward ? tip.s->x2 : tip.s->x1;
            const double cy = (!tip.rev) == forward ? tip.s->y2 : tip.s->y1;
            for (auto& s : segs) {
                if (s.used) continue;
                bool rev = false;
                bool hit = false;
                if (near(s.x1, s.y1, cx, cy)) {
                    hit = true;
                    rev = !forward;
                } else if (near(s.x2, s.y2, cx, cy)) {
                    hit = true;
                    rev = forward;
                }
                if (!hit) continue;
                s.used = true;
                if (forward) chain.push_back({&s, rev});
                else chain.insert(chain.begin(), {&s, rev});
                progressing = true;
                break;
            }
        }
    };
    extend(true);
    extend(false);
    if (chain.size() < 1) {
        if (err) *err = "no usable open line chain for thin profile";
        return {};
    }

    const double dist = midplane ? (flip_side ? -thickness * 0.5 : thickness * 0.5)
                                 : (flip_side ? -thickness : thickness);
    const double dist_b = midplane ? -dist : 0.0;

    auto left_n = [](double x1, double y1, double x2, double y2) {
        double dx = x2 - x1, dy = y2 - y1, len = std::hypot(dx, dy);
        if (len < 1e-12) return std::array<double, 2>{0.0, 0.0};
        return std::array<double, 2>{-dy / len, dx / len};
    };
    auto shift = [&](double x, double y, double x2, double y2, double d) {
        auto nrm = left_n(x, y, x2, y2);
        return std::array<double, 2>{x + d * nrm[0], y + d * nrm[1]};
    };

    const auto n = plane_.normal();
    gp_Pln pln(gp_Pnt(plane_.origin[0], plane_.origin[1], plane_.origin[2]),
               gp_Dir(n[0], n[1], n[2]));
    gp_Dir xd(plane_.x_dir[0], plane_.x_dir[1], plane_.x_dir[2]);
    gp_Dir nd(n[0], n[1], n[2]);
    gp_Ax2 ax(gp_Pnt(plane_.origin[0], plane_.origin[1], plane_.origin[2]), nd, xd);
    auto to3d = [&](double u, double v) {
        gp_Pnt o = ax.Location();
        gp_XYZ x = ax.XDirection().XYZ(), y = ax.YDirection().XYZ();
        return gp_Pnt(o.XYZ() + x * u + y * v);
    };

    auto add_seg = [&](BRepBuilderAPI_MakeWire& wire, const Link& ln, double d, bool reverse_dir) {
        UVSeg& s = *ln.s;
        bool rev = ln.rev != reverse_dir;
        if (s.arc) {
            // Left of a CCW traveler points toward the centre, so +d shrinks r.
            const double nr = std::abs(s.r - (rev ? -d : d));
            if (nr < 1e-9) return;
            double sa = rev ? s.ea : s.sa;
            double ea = rev ? s.sa : s.ea;
            gp_Circ circ(gp_Ax2(to3d(s.cx, s.cy), nd, xd), nr);
            Handle(Geom_Circle) gc = new Geom_Circle(circ);
            if (ea < sa) ea += kTwoPi;
            Handle(Geom_TrimmedCurve) tr = new Geom_TrimmedCurve(gc, sa, ea);
            BRepBuilderAPI_MakeEdge mk(tr);
            if (mk.IsDone()) wire.Add(mk.Edge());
        } else {
            double x1 = s.x1, y1 = s.y1, x2 = s.x2, y2 = s.y2;
            if (rev) {
                std::swap(x1, x2);
                std::swap(y1, y2);
            }
            auto a = shift(x1, y1, x2, y2, d);
            auto b = shift(x2, y2, x1, y1, -d);
            // Endpoints share the same left normal along the line.
            b = shift(x2, y2, x2 + (x2 - x1), y2 + (y2 - y1), d);
            gp_Pnt pa = to3d(a[0], a[1]), pb = to3d(b[0], b[1]);
            if (pa.Distance(pb) > 1e-9) wire.Add(BRepBuilderAPI_MakeEdge(pa, pb).Edge());
        }
    };

    BRepBuilderAPI_MakeWire wire;
    for (const auto& ln : chain) add_seg(wire, ln, dist, false);
    // Caps and return path at dist_b (0 = original).
    auto end_uv = [&](const Link& ln, bool at_end, double d) {
        UVSeg& s = *ln.s;
        bool rev = ln.rev;
        double x1 = s.x1, y1 = s.y1, x2 = s.x2, y2 = s.y2;
        if (rev) {
            std::swap(x1, x2);
            std::swap(y1, y2);
        }
        if (s.arc) {
            const double nr = std::abs(s.r - (rev ? -d : d));
            double ang = at_end ? (rev ? s.sa : s.ea) : (rev ? s.ea : s.sa);
            return std::array<double, 2>{s.cx + nr * std::cos(ang), s.cy + nr * std::sin(ang)};
        }
        return at_end ? shift(x2, y2, x2 + (x2 - x1), y2 + (y2 - y1), d)
                      : shift(x1, y1, x2, y2, d);
    };
    auto a_end = end_uv(chain.back(), true, dist);
    auto b_end = end_uv(chain.back(), true, dist_b);
    auto a_st = end_uv(chain.front(), false, dist);
    auto b_st = end_uv(chain.front(), false, dist_b);
    {
        gp_Pnt pa = to3d(a_end[0], a_end[1]), pb = to3d(b_end[0], b_end[1]);
        if (pa.Distance(pb) > 1e-9) wire.Add(BRepBuilderAPI_MakeEdge(pa, pb).Edge());
    }
    for (size_t i = chain.size(); i-- > 0;) add_seg(wire, chain[i], dist_b, true);
    {
        gp_Pnt pa = to3d(b_st[0], b_st[1]), pb = to3d(a_st[0], a_st[1]);
        if (pa.Distance(pb) > 1e-9) wire.Add(BRepBuilderAPI_MakeEdge(pa, pb).Edge());
    }
    if (!wire.IsDone()) {
        if (err) *err = "thin wire construction failed";
        return {};
    }
    BRepBuilderAPI_MakeFace mk(pln, wire.Wire());
    if (!mk.IsDone()) {
        if (err) *err = "thin face construction failed";
        return {};
    }
    return mk.Face();
}

TopoDS_Shape Sketch::open_cut_profile_face(bool flip_side, double pad_extent,
                                           std::string* err) const {
    // Half-plane cut tool: walk the open line chain, then close with a far
    // offset on the cut side. Matches SW Flip Side to Cut (not Thin Feature).
    if (!(pad_extent > 0.0)) {
        if (err) *err = "open-cut pad extent must be > 0";
        return {};
    }
    auto p = [&](const SketchEntity& e, size_t i) { return params_[e.params[i]]; };

    struct UVSeg {
        double x1, y1, x2, y2;
        bool used = false;
    };
    std::vector<UVSeg> segs;
    for (const auto& e : entities_) {
        if (e.construction || e.type != SketchEntityType::Line) continue;
        double x1 = p(e, 0), y1 = p(e, 1), x2 = p(e, 2), y2 = p(e, 3);
        if (std::hypot(x2 - x1, y2 - y1) < 1e-9) continue;
        segs.push_back({x1, y1, x2, y2, false});
    }
    if (segs.empty()) {
        if (err) *err = "open-cut needs a non-construction line chain";
        return {};
    }

    constexpr double tol = 1e-6;
    auto near = [&](double ax, double ay, double bx, double by) {
        return std::hypot(ax - bx, ay - by) < tol;
    };
    UVSeg* seed = &segs[0];
    seed->used = true;
    std::vector<std::array<double, 2>> pts;
    pts.push_back({seed->x1, seed->y1});
    pts.push_back({seed->x2, seed->y2});
    auto extend = [&](bool forward) {
        bool progressing = true;
        while (progressing) {
            progressing = false;
            double cx = forward ? pts.back()[0] : pts.front()[0];
            double cy = forward ? pts.back()[1] : pts.front()[1];
            for (auto& s : segs) {
                if (s.used) continue;
                std::array<double, 2> nxt{};
                bool hit = false;
                if (near(s.x1, s.y1, cx, cy)) {
                    nxt = {s.x2, s.y2};
                    hit = true;
                } else if (near(s.x2, s.y2, cx, cy)) {
                    nxt = {s.x1, s.y1};
                    hit = true;
                }
                if (!hit) continue;
                s.used = true;
                if (forward) pts.push_back(nxt);
                else pts.insert(pts.begin(), nxt);
                progressing = true;
                break;
            }
        }
    };
    extend(true);
    extend(false);
    if (pts.size() < 2) {
        if (err) *err = "open-cut chain degenerate";
        return {};
    }
    // Closed chain → not an open cut (caller should use profile_face).
    if (near(pts.front()[0], pts.front()[1], pts.back()[0], pts.back()[1])) {
        if (err) *err = "profile is closed — use solid cut, not open-cut";
        return {};
    }

    // Average left-hand normals along the chain → cut side.
    double nx = 0.0, ny = 0.0;
    for (size_t i = 0; i + 1 < pts.size(); ++i) {
        double dx = pts[i + 1][0] - pts[i][0];
        double dy = pts[i + 1][1] - pts[i][1];
        double len = std::hypot(dx, dy);
        if (len < 1e-12) continue;
        nx += -dy / len;
        ny += dx / len;
    }
    double nlen = std::hypot(nx, ny);
    if (nlen < 1e-12) {
        if (err) *err = "open-cut normal undefined";
        return {};
    }
    nx /= nlen;
    ny /= nlen;
    if (flip_side) {
        nx = -nx;
        ny = -ny;
    }

    std::vector<std::array<double, 2>> poly = pts;
    // Far corners on the cut side (pad past the body silhouette).
    poly.push_back({pts.back()[0] + nx * pad_extent, pts.back()[1] + ny * pad_extent});
    poly.push_back({pts.front()[0] + nx * pad_extent, pts.front()[1] + ny * pad_extent});

    const auto n = plane_.normal();
    gp_Pln pln(gp_Pnt(plane_.origin[0], plane_.origin[1], plane_.origin[2]),
               gp_Dir(n[0], n[1], n[2]));
    gp_Dir xd(plane_.x_dir[0], plane_.x_dir[1], plane_.x_dir[2]);
    gp_Dir nd(n[0], n[1], n[2]);
    gp_Ax2 ax(gp_Pnt(plane_.origin[0], plane_.origin[1], plane_.origin[2]), nd, xd);
    auto to3d = [&](double u, double v) {
        gp_Pnt o = ax.Location();
        gp_XYZ x = ax.XDirection().XYZ(), y = ax.YDirection().XYZ();
        return gp_Pnt(o.XYZ() + x * u + y * v);
    };

    BRepBuilderAPI_MakeWire wire;
    for (size_t i = 0; i < poly.size(); ++i) {
        const auto& a = poly[i];
        const auto& b = poly[(i + 1) % poly.size()];
        gp_Pnt pa = to3d(a[0], a[1]);
        gp_Pnt pb = to3d(b[0], b[1]);
        if (pa.Distance(pb) < 1e-9) continue;
        wire.Add(BRepBuilderAPI_MakeEdge(pa, pb).Edge());
    }
    if (!wire.IsDone()) {
        if (err) *err = "open-cut wire failed";
        return {};
    }
    BRepBuilderAPI_MakeFace mk(pln, wire.Wire());
    if (!mk.IsDone()) {
        if (err) *err = "open-cut face failed";
        return {};
    }
    return mk.Face();
}

}  // namespace sx
