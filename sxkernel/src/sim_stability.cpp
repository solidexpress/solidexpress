#include "sx/sim_stability.hpp"

#include <algorithm>
#include <cmath>
#include <limits>
#include <map>
#include <set>
#include <utility>

#include "sx/document.hpp"
#include "sx/instances.hpp"
#include "sx/materials.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/tessellate.hpp"

namespace sx::sim {
namespace {

struct V3 {
    double x = 0, y = 0, z = 0;
    V3 operator+(const V3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    V3 operator-(const V3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    V3 operator*(double s) const { return {x * s, y * s, z * s}; }
};

double dot(const V3& a, const V3& b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
V3 cross(const V3& a, const V3& b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
double norm2(const V3& a) { return dot(a, a); }
double norm(const V3& a) { return std::sqrt(std::max(0.0, norm2(a))); }
V3 nrm(const V3& a) {
    const double n = norm(a);
    return n > 1e-18 ? a * (1.0 / n) : V3{0, 0, 1};
}

V3 from_arr(const std::array<double, 3>& a) { return {a[0], a[1], a[2]}; }
Vec3 to_vec(const V3& a) { return {a.x, a.y, a.z}; }

V3 mul_rot(const std::array<double, 9>& R, const V3& p) {
    return {R[0] * p.x + R[1] * p.y + R[2] * p.z, R[3] * p.x + R[4] * p.y + R[5] * p.z,
            R[6] * p.x + R[7] * p.y + R[8] * p.z};
}

V3 xform_instance(const Instance& inst, const V3& p) {
    const gp_Trsf t = transform_of(inst);
    gp_Pnt q(p.x, p.y, p.z);
    q.Transform(t);
    return {q.X(), q.Y(), q.Z()};
}

struct Orthonormal {
    V3 origin;
    V3 u, v, n;
};

Orthonormal plane_from_up(const V3& origin, const V3& up) {
    Orthonormal o;
    o.origin = origin;
    o.n = nrm(up);
    V3 a = std::fabs(o.n.z) < 0.9 ? V3{0, 0, 1} : V3{1, 0, 0};
    o.u = nrm(cross(a, o.n));
    o.v = cross(o.n, o.u);
    return o;
}

struct P2 {
    double x = 0, y = 0;
    int idx = 0;
};

int cross2(const P2& o, const P2& a, const P2& b) {
    const double v = (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
    if (v > 1e-15) return 1;
    if (v < -1e-15) return -1;
    return 0;
}

// Andrew's monotone chain. Input is sorted by (x,y) then idx.
std::vector<P2> convex_hull_2d(std::vector<P2> pts) {
    std::sort(pts.begin(), pts.end(), [](const P2& a, const P2& b) {
        if (a.x != b.x) return a.x < b.x;
        if (a.y != b.y) return a.y < b.y;
        return a.idx < b.idx;
    });
    pts.erase(std::unique(pts.begin(), pts.end(),
                          [](const P2& a, const P2& b) {
                              return std::fabs(a.x - b.x) < 1e-12 && std::fabs(a.y - b.y) < 1e-12;
                          }),
              pts.end());
    if (pts.size() <= 2) return pts;
    std::vector<P2> lo, hi;
    for (const auto& p : pts) {
        while (lo.size() >= 2 && cross2(lo[lo.size() - 2], lo.back(), p) <= 0) lo.pop_back();
        lo.push_back(p);
    }
    for (int i = static_cast<int>(pts.size()) - 1; i >= 0; --i) {
        const auto& p = pts[static_cast<size_t>(i)];
        while (hi.size() >= 2 && cross2(hi[hi.size() - 2], hi.back(), p) <= 0) hi.pop_back();
        hi.push_back(p);
    }
    lo.pop_back();
    hi.pop_back();
    lo.insert(lo.end(), hi.begin(), hi.end());
    return lo;
}

bool strictly_inside(const std::vector<P2>& hull, const P2& q) {
    if (hull.size() < 3) return false;
    for (size_t i = 0; i < hull.size(); ++i) {
        const P2& a = hull[i];
        const P2& b = hull[(i + 1) % hull.size()];
        if (cross2(a, b, q) <= 0) return false;
    }
    return true;
}

double dist_point_seg(const P2& p, const P2& a, const P2& b, P2* closest) {
    const double vx = b.x - a.x, vy = b.y - a.y;
    const double len2 = vx * vx + vy * vy;
    double t = 0.0;
    if (len2 > 1e-24) t = std::clamp(((p.x - a.x) * vx + (p.y - a.y) * vy) / len2, 0.0, 1.0);
    P2 c{a.x + t * vx, a.y + t * vy, 0};
    if (closest) *closest = c;
    return std::hypot(p.x - c.x, p.y - c.y);
}

double signed_edge_dist(const P2& p, const P2& a, const P2& b) {
    const double vx = b.x - a.x, vy = b.y - a.y;
    const double len = std::hypot(vx, vy);
    if (len < 1e-18) return std::hypot(p.x - a.x, p.y - a.y);
    // inward for CCW is left of the edge = +cross / len
    return ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / len;
}

struct Tri {
    int a = 0, b = 0, c = 0;
    V3 n{};
    double off = 0.0;
};

double orient3(const V3& a, const V3& b, const V3& c, const V3& d) {
    return dot(cross(b - a, c - a), d - a);
}

std::vector<Tri> quickhull(const std::vector<V3>& pts) {
    std::vector<Tri> faces;
    if (pts.size() < 4) return faces;
    int i0 = 0, i1 = 1, i2 = 2, i3 = 3;
    double best = -1.0;
    for (int i = 1; i < static_cast<int>(pts.size()); ++i) {
        const double d = norm2(pts[static_cast<size_t>(i)] - pts[0]);
        if (d > best) {
            best = d;
            i1 = i;
        }
    }
    best = -1.0;
    for (int i = 0; i < static_cast<int>(pts.size()); ++i) {
        if (i == i0 || i == i1) continue;
        const double d = norm2(cross(pts[static_cast<size_t>(i1)] - pts[0],
                                     pts[static_cast<size_t>(i)] - pts[0]));
        if (d > best) {
            best = d;
            i2 = i;
        }
    }
    best = -1.0;
    for (int i = 0; i < static_cast<int>(pts.size()); ++i) {
        if (i == i0 || i == i1 || i == i2) continue;
        const double d = std::fabs(orient3(pts[0], pts[static_cast<size_t>(i1)],
                                           pts[static_cast<size_t>(i2)], pts[static_cast<size_t>(i)]));
        if (d > best) {
            best = d;
            i3 = i;
        }
    }
    if (best < 1e-18) return faces;
    if (orient3(pts[static_cast<size_t>(i0)], pts[static_cast<size_t>(i1)],
                pts[static_cast<size_t>(i2)], pts[static_cast<size_t>(i3)]) < 0)
        std::swap(i2, i3);

    auto make_face = [&](int a, int b, int c) {
        Tri t{a, b, c};
        t.n = nrm(cross(pts[static_cast<size_t>(b)] - pts[static_cast<size_t>(a)],
                        pts[static_cast<size_t>(c)] - pts[static_cast<size_t>(a)]));
        t.off = -dot(t.n, pts[static_cast<size_t>(a)]);
        return t;
    };
    faces = {make_face(i0, i1, i2), make_face(i0, i3, i1), make_face(i0, i2, i3),
             make_face(i1, i3, i2)};

    auto visible = [&](const Tri& f, const V3& p) { return dot(f.n, p) + f.off > 1e-9; };

    for (int pi = 0; pi < static_cast<int>(pts.size()); ++pi) {
        if (pi == i0 || pi == i1 || pi == i2 || pi == i3) continue;
        const V3& p = pts[static_cast<size_t>(pi)];
        std::vector<int> vis;
        for (int fi = 0; fi < static_cast<int>(faces.size()); ++fi) {
            if (visible(faces[static_cast<size_t>(fi)], p)) vis.push_back(fi);
        }
        if (vis.empty()) continue;
        std::map<std::pair<int, int>, int> edge_use;
        auto add_edge = [&](int a, int b) {
            if (edge_use[{b, a}] > 0) {
                edge_use[{b, a}]--;
                return;
            }
            edge_use[{a, b}]++;
        };
        for (int fi : vis) {
            const Tri& f = faces[static_cast<size_t>(fi)];
            add_edge(f.a, f.b);
            add_edge(f.b, f.c);
            add_edge(f.c, f.a);
        }
        std::sort(vis.begin(), vis.end());
        vis.erase(std::unique(vis.begin(), vis.end()), vis.end());
        for (int k = static_cast<int>(vis.size()) - 1; k >= 0; --k) {
            faces.erase(faces.begin() + vis[static_cast<size_t>(k)]);
        }
        for (const auto& e : edge_use) {
            if (e.second <= 0) continue;
            faces.push_back(make_face(e.first.first, e.first.second, pi));
        }
    }
    return faces;
}

double tri_area(const V3& a, const V3& b, const V3& c) { return 0.5 * norm(cross(b - a, c - a)); }

std::vector<EntityId> resolve_bodies(const Document& doc, const std::vector<EntityId>& asked) {
    if (!asked.empty()) return asked;
    return doc.body_ids();
}

double density_of(const Body* b, const std::optional<std::string>& override_mat, std::string* used) {
    std::string name = override_mat ? *override_mat : (b ? b->material : "Unspecified");
    auto m = materials::find(name);
    if (!m) {
        name = "Unspecified";
        m = materials::find(name);
    }
    if (used && used->empty()) *used = name;
    return m ? m->density_g_cm3 : 1.0;
}

}  // namespace

StabilityReport analyze_stability(const Document& doc, const StabilityInput& in) {
    StabilityReport out;
    out.study = StudyId::generate();
    out.frame = in.frame;
    const auto bodies = resolve_bodies(doc, in.bodies);
    V3 g = nrm(V3{in.gravity_dir.x, in.gravity_dir.y, in.gravity_dir.z});
    if (norm2(g) < 1e-18) g = {0, 0, -1};
    V3 up = g * -1.0;

    const PrintSetup& ps = doc.print_setup();
    const bool print_frame = in.frame == Frame::Print;

    struct Weighted {
        V3 com;
        double mass = 0;
        double vol = 0;
        std::array<double, 9> inertia{};
        EntityId id;
    };
    std::vector<Weighted> parts;
    std::vector<V3> mesh_pts;
    const double lin = std::max(0.05, ps.mesh_linear);
    const double ang = std::max(0.05, ps.mesh_angular);

    auto consider_body = [&](const EntityId& bid, const Instance* inst) {
        const Body* b = doc.body(bid);
        if (!b) return;
        auto mp = measure::mass_properties(doc, bid);
        if (!mp) return;
        std::string used;
        const double dens = density_of(b, in.material, &used);
        if (out.material.empty()) out.material = used;
        V3 com = from_arr(mp->center_of_mass);
        if (inst) com = xform_instance(*inst, com);
        if (print_frame) com = mul_rot(ps.rot, com);
        Weighted w;
        w.com = com;
        w.vol = mp->volume;
        w.mass = mass_g_from_mm3(mp->volume, dens);
        w.inertia = mp->inertia;
        w.id = bid;
        // Scale inertia from volume-density-1 (mm^5) to g·mm².
        const double scale = dens / 1000.0;
        for (double& x : w.inertia) x *= scale;
        parts.push_back(w);

        PrintTriMesh mesh = tessellate_print(doc, bid, lin, ang);
        for (size_t i = 0; i + 2 < mesh.positions.size(); i += 3) {
            V3 p{mesh.positions[i], mesh.positions[i + 1], mesh.positions[i + 2]};
            if (inst) p = xform_instance(*inst, p);
            if (print_frame) p = mul_rot(ps.rot, p);
            mesh_pts.push_back(p);
        }
    };

    if (doc.instances().empty()) {
        for (const auto& bid : bodies) consider_body(bid, nullptr);
    } else {
        std::set<EntityId> want(bodies.begin(), bodies.end());
        for (const auto& inst : doc.instances()) {
            if (!want.empty() && want.find(inst.source_body) == want.end() &&
                want.find(inst.id) == want.end())
                continue;
            consider_body(inst.source_body, &inst);
        }
        if (parts.empty()) {
            for (const auto& bid : bodies) consider_body(bid, nullptr);
        }
    }

    double msum = 0.0, vsum = 0.0;
    V3 com_acc{};
    for (const auto& p : parts) {
        msum += p.mass;
        vsum += p.vol;
        com_acc = com_acc + p.com * p.mass;
    }
    out.mass_g = msum;
    out.volume_mm3 = vsum;
    V3 com = msum > 1e-18 ? com_acc * (1.0 / msum) : V3{};
    out.com = to_vec(com);

    if (mesh_pts.empty()) {
        out.verdict = "unstable";
        return out;
    }

    double hmin = std::numeric_limits<double>::infinity();
    for (const auto& p : mesh_pts) hmin = std::min(hmin, dot(p, up));
    std::vector<V3> contact;
    std::vector<P2> p2;
    Orthonormal pl = plane_from_up(up * hmin, up);
    for (int i = 0; i < static_cast<int>(mesh_pts.size()); ++i) {
        const V3& p = mesh_pts[static_cast<size_t>(i)];
        if (dot(p, up) <= hmin + in.contact_tol_mm) {
            contact.push_back(p);
            const V3 d = p - pl.origin;
            p2.push_back({dot(d, pl.u), dot(d, pl.v), static_cast<int>(p2.size())});
        }
    }
    auto hull = convex_hull_2d(p2);
    out.support_polygon.clear();
    for (const auto& h : hull) {
        const V3 wpt = pl.origin + pl.u * h.x + pl.v * h.y;
        out.support_polygon.push_back(to_vec(wpt));
    }

    const V3 com_on = com - up * (dot(com, up) - hmin);
    out.com_height_mm = dot(com, up) - hmin;
    P2 com2{dot(com_on - pl.origin, pl.u), dot(com_on - pl.origin, pl.v), -1};

    double hull_min_w = 0.0, hull_max_w = 0.0;
    if (hull.size() >= 2) {
        double xmin = 1e300, xmax = -1e300, ymin = 1e300, ymax = -1e300;
        for (const auto& h : hull) {
            xmin = std::min(xmin, h.x);
            xmax = std::max(xmax, h.x);
            ymin = std::min(ymin, h.y);
            ymax = std::max(ymax, h.y);
        }
        hull_min_w = std::min(xmax - xmin, ymax - ymin);
        hull_max_w = std::max(xmax - xmin, ymax - ymin);
    }
    // Faceted cylinder-on-side: a thin rectangular facet is still line contact.
    const bool skinny = hull.size() >= 3 && hull_max_w > 1e-9 && hull_min_w / hull_max_w < 0.15;
    const bool line_or_point = hull.size() < 3 || skinny;
    double min_d = 0.0;
    int tip_i = 0;
    if (!line_or_point) {
        min_d = std::numeric_limits<double>::infinity();
        for (size_t i = 0; i < hull.size(); ++i) {
            const double d = signed_edge_dist(com2, hull[i], hull[(i + 1) % hull.size()]);
            if (d < min_d) {
                min_d = d;
                tip_i = static_cast<int>(i);
            }
        }
    }

    out.stable = !line_or_point && strictly_inside(hull, com2);
    if (line_or_point) {
        out.verdict = "balanced/rolls";
        out.stable = false;
        out.margin_mm = 0.0;
        out.tip_angle_deg = 0.0;
        out.critical_accel_g = 0.0;
        if (hull.size() == 2) {
            out.tip_edge_a = out.support_polygon[0];
            out.tip_edge_b = out.support_polygon[1];
        }
    } else {
        out.margin_mm = min_d;
        const double h = std::max(out.com_height_mm, 1e-12);
        out.critical_accel_g = min_d / h;
        out.tip_angle_deg = deg_from_rad(std::atan(std::max(0.0, min_d) / h));
        out.verdict = out.stable ? "stable" : "unstable";
        const auto& a = hull[static_cast<size_t>(tip_i)];
        const auto& b = hull[(static_cast<size_t>(tip_i) + 1) % hull.size()];
        out.tip_edge_a = to_vec(pl.origin + pl.u * a.x + pl.v * a.y);
        out.tip_edge_b = to_vec(pl.origin + pl.u * b.x + pl.v * b.y);
    }

    double min_width = 0.0;
    if (hull.size() >= 2) {
        min_width = std::numeric_limits<double>::infinity();
        for (size_t i = 0; i < hull.size(); ++i) {
            P2 dummy;
            const double d = dist_point_seg(hull[(i + hull.size() / 2) % hull.size()], hull[i],
                                            hull[(i + 1) % hull.size()], &dummy);
            (void)d;
        }
        // min_support_width: bounding width of hull (min of AABB)
        double xmin = 1e300, xmax = -1e300, ymin = 1e300, ymax = -1e300;
        for (const auto& h : hull) {
            xmin = std::min(xmin, h.x);
            xmax = std::max(xmax, h.x);
            ymin = std::min(ymin, h.y);
            ymax = std::max(ymax, h.y);
        }
        min_width = std::min(xmax - xmin, ymax - ymin);
    }
    if (min_width > 1e-9 && out.com_height_mm / min_width > 3.0) {
        out.tall_part_heuristic = "tall part, consider a brim";
    }

    // Unique hull vertices (quantize) then 3D quickhull rest poses.
    std::vector<V3> uniq;
    {
        std::vector<V3> sorted = mesh_pts;
        std::sort(sorted.begin(), sorted.end(), [](const V3& a, const V3& b) {
            if (a.x != b.x) return a.x < b.x;
            if (a.y != b.y) return a.y < b.y;
            return a.z < b.z;
        });
        for (const auto& p : sorted) {
            if (uniq.empty() || norm(p - uniq.back()) > 1e-6) uniq.push_back(p);
        }
    }
    auto faces = quickhull(uniq);
    struct Cluster {
        V3 n{};
        V3 origin{};
        double area = 0;
        std::vector<V3> pts;
    };
    std::vector<Cluster> clusters;
    for (const auto& f : faces) {
        if (f.a < 0 || f.b < 0 || f.c < 0) continue;
        const V3& A = uniq[static_cast<size_t>(f.a)];
        const V3& B = uniq[static_cast<size_t>(f.b)];
        const V3& C = uniq[static_cast<size_t>(f.c)];
        const double area = tri_area(A, B, C);
        if (area < 1e-8) continue;
        V3 n = f.n;
        int found = -1;
        for (int ci = 0; ci < static_cast<int>(clusters.size()); ++ci) {
            if (dot(clusters[static_cast<size_t>(ci)].n, n) > 0.999) {  // ~2.5°
                found = ci;
                break;
            }
        }
        if (found < 0) {
            Cluster c;
            c.n = n;
            c.origin = A;
            c.area = area;
            c.pts = {A, B, C};
            clusters.push_back(c);
        } else {
            auto& c = clusters[static_cast<size_t>(found)];
            c.area += area;
            c.pts.push_back(A);
            c.pts.push_back(B);
            c.pts.push_back(C);
        }
    }
    std::vector<RestPose> poses;
    for (auto& c : clusters) {
        c.n = nrm(c.n);
        Orthonormal fp = plane_from_up(c.origin, c.n);
        std::vector<P2> fp2;
        for (int i = 0; i < static_cast<int>(c.pts.size()); ++i) {
            const V3 d = c.pts[static_cast<size_t>(i)] - fp.origin;
            fp2.push_back({dot(d, fp.u), dot(d, fp.v), i});
        }
        auto fh = convex_hull_2d(fp2);
        if (fh.size() < 3) continue;
        const double h = std::max(0.0, dot(com - c.origin, c.n));
        const V3 proj = com - c.n * h;
        P2 q{dot(proj - fp.origin, fp.u), dot(proj - fp.origin, fp.v), -1};
        double md = 1e300;
        for (size_t i = 0; i < fh.size(); ++i)
            md = std::min(md, signed_edge_dist(q, fh[i], fh[(i + 1) % fh.size()]));
        // Strictly inside (positive margin). On-edge / outside is not a rest pose.
        if (md <= 1e-6) continue;
        RestPose rp;
        rp.normal = to_vec(c.n);
        rp.origin = to_vec(c.origin);
        rp.area_mm2 = c.area;
        rp.margin_mm = md;
        rp.com_height_mm = h;
        rp.tip_angle_deg = deg_from_rad(std::atan(md / std::max(h, 1e-12)));
        poses.push_back(rp);
    }
    std::sort(poses.begin(), poses.end(), [](const RestPose& a, const RestPose& b) {
        if (std::fabs(a.area_mm2 - b.area_mm2) > 1e-6) return a.area_mm2 > b.area_mm2;
        return a.margin_mm > b.margin_mm;
    });
    out.rest_poses = std::move(poses);
    return out;
}

}  // namespace sx::sim
