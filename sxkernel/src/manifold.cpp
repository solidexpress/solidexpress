#include "sx/manifold.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepClass3d_SolidClassifier.hxx>
#include <Bnd_Box.hxx>
#include <IntCurvesFace_ShapeIntersector.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Lin.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <unordered_map>
#include <vector>

#include "sx/document.hpp"
#include "sx/fastener_pockets.hpp"
#include "sx/features.hpp"
#include "sx/printable_thread.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/thread_standards.hpp"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

namespace sx {
namespace {

TopoDS_Shape fuse2(const TopoDS_Shape& a, const TopoDS_Shape& b, std::string* err, const char* what) {
    if (a.IsNull()) return b;
    if (b.IsNull()) return a;
    BRepAlgoAPI_Fuse op(a, b);
    if (!op.IsDone() || op.Shape().IsNull()) {
        if (err) *err = std::string(what) + " fuse failed";
        return {};
    }
    return op.Shape();
}

TopoDS_Shape cut2(const TopoDS_Shape& a, const TopoDS_Shape& b, std::string* err, const char* what) {
    BRepAlgoAPI_Cut op(a, b);
    if (!op.IsDone() || op.Shape().IsNull()) {
        if (err) *err = std::string(what) + " cut failed";
        return {};
    }
    return op.Shape();
}

nlohmann::json vecj(const std::array<double, 3>& a) { return nlohmann::json::array({a[0], a[1], a[2]}); }

std::array<double, 3> arr3(const nlohmann::json& j, const char* k, std::array<double, 3> d) {
    if (!j.contains(k) || !j[k].is_array() || j[k].size() < 3) return d;
    return {j[k][0].get<double>(), j[k][1].get<double>(), j[k][2].get<double>()};
}

double num(const nlohmann::json& j, const char* k, double d) {
    return j.contains(k) && j[k].is_number() ? j[k].get<double>() : d;
}

std::string str(const nlohmann::json& j, const char* k, const std::string& d) {
    return j.contains(k) && j[k].is_string() ? j[k].get<std::string>() : d;
}

ThreadSpec thread_or_custom(const std::string& designation, double major, double pitch) {
    if (auto t = find_thread(designation)) {
        if (major > 0.0) t->major_diameter_mm = major;
        if (pitch > 0.0) t->pitch_mm = pitch;
        return *t;
    }
    ThreadSpec t;
    t.designation = designation;
    t.major_diameter_mm = major > 0.0 ? major : 10.0;
    t.pitch_mm = pitch > 0.0 ? pitch : 1.5;
    t.form = ThreadForm::Iso60;
    t.included_angle_deg = 60.0;
    return t;
}

shape::Placement ax_place(std::array<double, 3> o, std::array<double, 3> z, std::array<double, 3> x) {
    shape::Placement p;
    p.origin = o;
    p.z_dir = z;
    p.x_dir = x;
    return p;
}

bool point_out(BRepClass3d_SolidClassifier& cl, const gp_Pnt& p) {
    cl.Perform(p, 1e-6);
    return cl.State() != TopAbs_IN;
}

double ray_out(const TopoDS_Shape& solid, const gp_Pnt& start, const gp_Dir& dir) {
    gp_Lin lin(start, dir);
    IntCurvesFace_ShapeIntersector isect;
    isect.Load(solid, 1e-7);
    isect.Perform(lin, 1e-4, 1.0e6);
    double best = 1.0e9;
    for (int i = 1; i <= isect.NbPnt(); ++i) {
        const double w = isect.WParameter(i);
        if (w > 1e-4 && w < best) best = w;
    }
    return best > 1.0e8 ? 0.0 : best;
}

int voxel_id(int ix, int iy, int iz, int nx, int ny) { return (iz * ny + iy) * nx + ix; }

}  // namespace

ManifoldParams manifold_params_from_json(const nlohmann::json& j) {
    ManifoldParams p;
    p.length_mm = num(j, "length_mm", p.length_mm);
    p.width_mm = num(j, "width_mm", p.width_mm);
    p.height_mm = num(j, "height_mm", p.height_mm);
    p.gallery_dia_mm = num(j, "gallery_dia_mm", p.gallery_dia_mm);
    p.inlet_thread = str(j, "inlet_thread", p.inlet_thread);
    p.outlet_thread = str(j, "outlet_thread", p.outlet_thread);
    p.inlet_major_mm = num(j, "inlet_major_mm", p.inlet_major_mm);
    p.inlet_pitch_mm = num(j, "inlet_pitch_mm", p.inlet_pitch_mm);
    p.outlet_major_mm = num(j, "outlet_major_mm", p.outlet_major_mm);
    p.outlet_pitch_mm = num(j, "outlet_pitch_mm", p.outlet_pitch_mm);
    if (j.contains("outlet_count") && j["outlet_count"].is_number())
        p.outlet_count = std::max(1, j["outlet_count"].get<int>());
    p.nozzle_mm = num(j, "nozzle_mm", p.nozzle_mm);
    p.clearance_fit = str(j, "clearance_fit", p.clearance_fit);
    if (j.contains("cut_threads") && j["cut_threads"].is_boolean())
        p.cut_threads = j["cut_threads"].get<bool>();
    if (j.contains("cut_pockets") && j["cut_pockets"].is_boolean())
        p.cut_pockets = j["cut_pockets"].get<bool>();
    p.insert_size = str(j, "insert_size", p.insert_size);
    p.nut_size = str(j, "nut_size", p.nut_size);
    return p;
}

nlohmann::json manifold_port_json(const ManifoldPort& p) {
    return {{"name", p.name},
            {"role", p.role},
            {"thread", p.thread},
            {"origin", vecj(p.origin)},
            {"axis", vecj(p.axis)},
            {"radius_mm", p.radius_mm},
            {"depth_mm", p.depth_mm},
            {"probe", vecj(p.probe)}};
}

nlohmann::json manifold_result_json(const ManifoldResult& r) {
    nlohmann::json j;
    j["ok"] = r.ok;
    j["code"] = r.code;
    j["message"] = r.message;
    j["body"] = r.body.is_null() ? "" : r.body.str();
    j["feature"] = r.feature.is_null() ? "" : r.feature.str();
    j["insert_feature"] = r.insert_feature.is_null() ? "" : r.insert_feature.str();
    j["nut_feature"] = r.nut_feature.is_null() ? "" : r.nut_feature.str();
    j["gallery_radius_mm"] = r.gallery_radius_mm;
    j["gallery_wall_mm"] = r.gallery_wall_mm;
    j["volume"] = r.volume;
    nlohmann::json ports = nlohmann::json::array();
    for (const auto& p : r.ports) ports.push_back(manifold_port_json(p));
    j["ports"] = ports;
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : r.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

nlohmann::json manifold_check_json(const ManifoldCheck& c) {
    nlohmann::json j;
    j["ok"] = c.ok;
    j["code"] = c.code;
    j["message"] = c.message;
    j["connected"] = c.connected;
    j["min_wall_mm"] = c.min_wall_mm;
    j["nozzle_mm"] = c.nozzle_mm;
    j["wall_limit_mm"] = c.wall_limit_mm;
    j["disconnected"] = c.disconnected;
    nlohmann::json ports = nlohmann::json::array();
    for (const auto& p : c.ports) ports.push_back(manifold_port_json(p));
    j["ports"] = ports;
    nlohmann::json ids = nlohmann::json::array();
    for (const auto& id : c.ids) ids.push_back(id.str());
    j["ids"] = ids;
    return j;
}

nlohmann::json manifold_dims_json() {
    return {{"length_mm", kManifoldLengthMm},
            {"width_mm", kManifoldWidthMm},
            {"height_mm", kManifoldHeightMm},
            {"gallery_dia_mm", kManifoldGalleryDiaMm},
            {"inlet_thread", kManifoldInletThread},
            {"outlet_thread", kManifoldOutletThread},
            {"outlet_count", kManifoldOutletCount},
            {"wall_limit_mm", 2.0 * kManifoldNozzleMm}};
}

std::vector<ManifoldPort> default_manifold_ports(const ManifoldParams& p) {
    std::vector<ManifoldPort> ports;
    const double hx = 0.5 * p.length_mm;
    const double hy = 0.5 * p.width_mm;
    const double gr = 0.5 * p.gallery_dia_mm;
    ManifoldPort gal;
    gal.name = "gallery";
    gal.role = "gallery";
    gal.origin = {-hx + 8.0, 0, 0};
    gal.axis = {1, 0, 0};
    gal.radius_mm = gr;
    gal.depth_mm = p.length_mm - 16.0;
    gal.probe = {0, 0, 0};
    ports.push_back(gal);

    const auto inlet = thread_or_custom(p.inlet_thread, p.inlet_major_mm, p.inlet_pitch_mm);
    ManifoldPort inn;
    inn.name = "inlet";
    inn.role = "inlet";
    inn.thread = inlet.designation;
    inn.origin = {-hx, 0, 0};
    inn.axis = {1, 0, 0};
    inn.radius_mm = 0.5 * inlet.minor_diameter_mm();
    inn.depth_mm = 14.0;
    inn.probe = {-hx + 8.0, 0, 0};
    ports.push_back(inn);

    const auto outlet = thread_or_custom(p.outlet_thread, p.outlet_major_mm, p.outlet_pitch_mm);
    const int n = std::max(1, p.outlet_count);
    const double span = p.length_mm * 0.5;
    for (int i = 0; i < n; ++i) {
        const double t = n == 1 ? 0.5 : static_cast<double>(i) / static_cast<double>(n - 1);
        const double x = -0.5 * span + t * span;
        ManifoldPort o;
        o.name = "outlet_" + std::to_string(i);
        o.role = "outlet";
        o.thread = outlet.designation;
        o.origin = {x, hy, 0};
        o.axis = {0, -1, 0};
        o.radius_mm = 0.5 * outlet.minor_diameter_mm();
        o.depth_mm = hy + 2.0;
        o.probe = {x, 4.0, 0};
        ports.push_back(o);
    }
    return ports;
}

std::vector<ManifoldPort> ports_from_json(const nlohmann::json& j) {
    std::vector<ManifoldPort> ports;
    const nlohmann::json& arr = j.is_array() ? j : (j.contains("ports") ? j["ports"] : nlohmann::json::array());
    if (!arr.is_array()) return ports;
    for (const auto& pj : arr) {
        ManifoldPort p;
        p.name = pj.value("name", "");
        p.role = pj.value("role", "");
        p.thread = pj.value("thread", "");
        p.radius_mm = pj.value("radius_mm", 3.0);
        p.depth_mm = pj.value("depth_mm", 12.0);
        auto take = [](const nlohmann::json& v) -> std::array<double, 3> {
            if (!v.is_array() || v.size() < 3) return {0, 0, 0};
            return {v[0].get<double>(), v[1].get<double>(), v[2].get<double>()};
        };
        if (pj.contains("origin")) p.origin = take(pj["origin"]);
        if (pj.contains("axis")) p.axis = take(pj["axis"]);
        if (pj.contains("probe")) p.probe = take(pj["probe"]);
        ports.push_back(p);
    }
    return ports;
}

std::vector<ManifoldPort> ports_on_document(const Document& doc) {
    for (const auto& f : doc.graph().timeline()) {
        if (f.params.is_object() && f.params.contains("recipe") && f.params["recipe"].is_string() &&
            f.params["recipe"].get<std::string>() == "manifold" && f.params.contains("ports"))
            return ports_from_json(f.params["ports"]);
    }
    return {};
}

bool build_manifold(Document& doc, const ManifoldParams& p, ManifoldResult* out, std::string* err) {
    ManifoldResult local;
    ManifoldResult& r = out ? *out : local;
    r = {};
    r.ports = default_manifold_ports(p);
    r.gallery_radius_mm = 0.5 * p.gallery_dia_mm;
    r.gallery_wall_mm = 0.5 * p.height_mm - r.gallery_radius_mm;

    const double hx = 0.5 * p.length_mm;
    const double hy = 0.5 * p.width_mm;
    const double hz = 0.5 * p.height_mm;
    shape::Placement boxp = ax_place({-hx, -hy, -hz}, {0, 0, 1}, {1, 0, 0});
    TopoDS_Shape solid = shape::make_box(p.length_mm, p.width_mm, p.height_mm, boxp);
    const double ear = 10.0;
    TopoDS_Shape left =
        shape::make_box(ear, 16.0, 8.0, ax_place({-hx - ear, -8.0, -hz}, {0, 0, 1}, {1, 0, 0}));
    TopoDS_Shape right =
        shape::make_box(ear, 16.0, 8.0, ax_place({hx, -8.0, -hz}, {0, 0, 1}, {1, 0, 0}));
    solid = fuse2(solid, left, err, "left ear");
    if (solid.IsNull()) return false;
    solid = fuse2(solid, right, err, "right ear");
    if (solid.IsNull()) return false;

    for (const auto& port : r.ports) {
        shape::Placement cp = ax_place(port.origin, port.axis, {0, 0, 1});
        if (std::abs(port.axis[2]) > 0.9) cp.x_dir = {1, 0, 0};
        else if (std::abs(port.axis[1]) > 0.9)
            cp.x_dir = {1, 0, 0};
        TopoDS_Shape bore = shape::make_cylinder(port.radius_mm, port.depth_mm, cp);
        solid = cut2(solid, bore, err, port.name.c_str());
        if (solid.IsNull()) return false;
    }

    const auto& profile = doc.active_fit_profile();
    if (p.cut_pockets) {
        HeatSetRequest hs;
        hs.size = p.insert_size;
        hs.origin = {-hx - 5.0, 0.0, -hz + 8.0};
        hs.z_dir = {0, 0, -1};
        if (!cut_heat_set_insert(solid, hs, profile, err)) return false;
        CaptiveNutRequest cn;
        cn.size = p.nut_size;
        cn.origin = {hx + 5.0, 0.0, -hz + 8.0};
        cn.z_dir = {0, 0, -1};
        cn.slot_dir = {0, 1, 0};
        if (!cut_captive_nut(solid, cn, profile, err)) return false;
    }

    if (p.cut_threads) {
        const double fit = profile.fit_mm(p.clearance_fit);
        for (const auto& port : r.ports) {
            if (port.role == "gallery" || port.thread.empty()) continue;
            auto spec = thread_or_custom(port.thread, 0, 0);
            gp_Dir z(port.axis[0], port.axis[1], port.axis[2]);
            gp_Dir x = std::abs(z.Z()) > 0.9 ? gp_Dir(1, 0, 0) : gp_Dir(0, 0, 1);
            gp_Ax2 axis(gp_Pnt(port.origin[0], port.origin[1], port.origin[2]), z, x);
            PrintableThreadParams tp = params_from_spec(spec, axis, 2.0, true, fit);
            tp.helical = false;
            tp.chamfer_mm = 0.4;
            if (!cut_printable_thread(solid, tp, err)) return false;
        }
    }

    r.body = doc.add_body(solid, "manifold");
    doc.set_body_material(r.body, "PETG");
    Feature f;
    f.type = FeatureType::UserFeature;
    f.name = "manifold";
    nlohmann::json ports = nlohmann::json::array();
    for (const auto& port : r.ports) ports.push_back(manifold_port_json(port));
    f.params = {{"recipe", "manifold"},
                {"schema", "sx_custom_feature_v1"},
                {"applied", true},
                {"ports", ports},
                {"length_mm", p.length_mm},
                {"width_mm", p.width_mm},
                {"height_mm", p.height_mm},
                {"gallery_dia_mm", p.gallery_dia_mm},
                {"inlet_thread", p.inlet_thread},
                {"outlet_thread", p.outlet_thread},
                {"gallery_radius_mm", r.gallery_radius_mm},
                {"nozzle_mm", p.nozzle_mm}};
    f.output_body = r.body;
    r.feature = doc.graph().add(std::move(f));
    r.volume = shape::volume(solid);
    r.ok = true;
    r.ids.push_back(r.body);
    r.ids.push_back(r.feature);
    return true;
}

bool check_manifold_channels(const Document& doc, const EntityId& body,
                             const std::vector<ManifoldPort>& ports_in, double nozzle_mm,
                             ManifoldCheck* out, std::string* err) {
    ManifoldCheck local;
    ManifoldCheck& c = out ? *out : local;
    c = {};
    c.ports = ports_in;
    c.nozzle_mm = nozzle_mm > 0.0 ? nozzle_mm : doc.active_fit_profile().nozzle_mm;
    c.wall_limit_mm = 2.0 * c.nozzle_mm;
    const Body* b = doc.body(body);
    if (!b) {
        c.code = "manifold.failed";
        c.message = "missing body";
        if (err) *err = c.message;
        return false;
    }
    c.ids.push_back(body);
    const TopoDS_Shape& s = b->shape;
    BRepClass3d_SolidClassifier cl;
    cl.Load(s);

    ManifoldPort gallery;
    std::vector<ManifoldPort> ports;
    for (const auto& p : ports_in) {
        if (p.role == "gallery") gallery = p;
        else
            ports.push_back(p);
    }
    if (gallery.name.empty()) {
        c.code = "manifold.failed";
        c.message = "gallery port required";
        if (err) *err = c.message;
        return false;
    }

    gp_Pnt g(gallery.probe[0], gallery.probe[1], gallery.probe[2]);
    if (!point_out(cl, g)) {
        c.code = "manifold.disconnected_port";
        c.message = "gallery is blocked";
        c.disconnected.push_back(gallery.name);
        if (err) *err = c.message;
        return false;
    }

    auto lerp_open = [&](const gp_Pnt& a, const gp_Pnt& b, int steps) -> bool {
        for (int i = 0; i <= steps; ++i) {
            const double t = static_cast<double>(i) / static_cast<double>(steps);
            gp_Pnt m(a.X() + t * (b.X() - a.X()), a.Y() + t * (b.Y() - a.Y()),
                     a.Z() + t * (b.Z() - a.Z()));
            if (!point_out(cl, m)) return false;
        }
        return true;
    };
    auto junction = [&](const gp_Pnt& p) -> gp_Pnt {
        gp_Vec d(gallery.axis[0], gallery.axis[1], gallery.axis[2]);
        if (d.Magnitude() < 1e-9) return g;
        d.Normalize();
        gp_Pnt o(gallery.origin[0], gallery.origin[1], gallery.origin[2]);
        const double t = std::clamp(gp_Vec(o, p).Dot(d), 0.0, gallery.depth_mm);
        return o.Translated(d * t);
    };

    for (const auto& p : ports) {
        gp_Pnt a(p.probe[0], p.probe[1], p.probe[2]);
        if (!point_out(cl, a)) {
            c.disconnected.push_back(p.name);
            continue;
        }
        const gp_Pnt j = junction(a);
        if (!lerp_open(a, j, 10) || !lerp_open(j, g, 10)) c.disconnected.push_back(p.name);
    }

    Bnd_Box box;
    BRepBndLib::AddOptimal(s, box, false);
    double x0, y0, z0, x1, y1, z1;
    box.Get(x0, y0, z0, x1, y1, z1);
    const double vs = 2.0;
    const int nx = std::max(4, static_cast<int>(std::ceil((x1 - x0) / vs)));
    const int ny = std::max(4, static_cast<int>(std::ceil((y1 - y0) / vs)));
    const int nz = std::max(4, static_cast<int>(std::ceil((z1 - z0) / vs)));
    const int n = nx * ny * nz;
    std::vector<char> voidv(static_cast<size_t>(n), 0);
    auto at = [&](int ix, int iy, int iz) -> gp_Pnt {
        return gp_Pnt(x0 + (ix + 0.5) * (x1 - x0) / nx, y0 + (iy + 0.5) * (y1 - y0) / ny,
                      z0 + (iz + 0.5) * (z1 - z0) / nz);
    };
    for (int iz = 0; iz < nz; ++iz)
        for (int iy = 0; iy < ny; ++iy)
            for (int ix = 0; ix < nx; ++ix) {
                if (point_out(cl, at(ix, iy, iz)))
                    voidv[static_cast<size_t>(voxel_id(ix, iy, iz, nx, ny))] = 1;
            }
    std::vector<int> parent(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) parent[static_cast<size_t>(i)] = i;
    auto find = [&](auto&& self, int a) -> int {
        if (parent[static_cast<size_t>(a)] != a)
            parent[static_cast<size_t>(a)] = self(self, parent[static_cast<size_t>(a)]);
        return parent[static_cast<size_t>(a)];
    };
    auto unite = [&](int a, int b) {
        a = find(find, a);
        b = find(find, b);
        if (a != b) parent[static_cast<size_t>(a)] = b;
    };
    auto try_join = [&](int a, int b) {
        if (a < 0 || b < 0 || a >= n || b >= n) return;
        if (voidv[static_cast<size_t>(a)] && voidv[static_cast<size_t>(b)]) unite(a, b);
    };
    for (int iz = 0; iz < nz; ++iz)
        for (int iy = 0; iy < ny; ++iy)
            for (int ix = 0; ix < nx; ++ix) {
                const int id = voxel_id(ix, iy, iz, nx, ny);
                if (ix + 1 < nx) try_join(id, voxel_id(ix + 1, iy, iz, nx, ny));
                if (iy + 1 < ny) try_join(id, voxel_id(ix, iy + 1, iz, nx, ny));
                if (iz + 1 < nz) try_join(id, voxel_id(ix, iy, iz + 1, nx, ny));
            }
    auto voxel_of_point = [&](const std::array<double, 3>& p) -> int {
        int ix = static_cast<int>((p[0] - x0) / ((x1 - x0) / nx));
        int iy = static_cast<int>((p[1] - y0) / ((y1 - y0) / ny));
        int iz = static_cast<int>((p[2] - z0) / ((z1 - z0) / nz));
        ix = std::clamp(ix, 0, nx - 1);
        iy = std::clamp(iy, 0, ny - 1);
        iz = std::clamp(iz, 0, nz - 1);
        return voxel_id(ix, iy, iz, nx, ny);
    };
    const int gcomp = find(find, voxel_of_point(gallery.probe));
    for (const auto& p : ports) {
        const int pc = find(find, voxel_of_point(p.probe));
        if (pc != gcomp &&
            std::find(c.disconnected.begin(), c.disconnected.end(), p.name) == c.disconnected.end())
            c.disconnected.push_back(p.name);
    }
    std::sort(c.disconnected.begin(), c.disconnected.end());
    c.disconnected.erase(std::unique(c.disconnected.begin(), c.disconnected.end()),
                         c.disconnected.end());
    c.connected = c.disconnected.empty();
    if (!c.connected) {
        c.code = "manifold.disconnected_port";
        c.message = "port does not reach gallery";
        if (err) *err = c.message;
        return false;
    }

    double min_t = 1e9;
    auto sample_cyl = [&](const ManifoldPort& p) {
        gp_Pnt o(p.origin[0], p.origin[1], p.origin[2]);
        gp_Dir z(p.axis[0], p.axis[1], p.axis[2]);
        gp_Dir x = std::abs(z.Z()) > 0.9 ? gp_Dir(1, 0, 0) : gp_Dir(0, 0, 1);
        gp_Dir y = z.Crossed(x);
        x = y.Crossed(z);
        const double skip = std::max(2.0, 4.0 * c.nozzle_mm);
        for (int k = 2; k <= 4; ++k) {
            const double along = p.depth_mm * (0.18 * k);
            gp_Pnt ctr = o.Translated(gp_Vec(z) * along);
            for (int a = 0; a < 8; ++a) {
                const double ang = a * (M_PI / 4.0);
                gp_Dir n = gp_Dir(gp_Vec(x) * std::cos(ang) + gp_Vec(y) * std::sin(ang));
                gp_Pnt start = ctr.Translated(gp_Vec(n) * (p.radius_mm + skip));
                if (point_out(cl, start)) continue;
                const double t = ray_out(s, start, n);
                if (t > 1e-4 && t < min_t) min_t = t + skip;
            }
        }
    };
    sample_cyl(gallery);
    for (const auto& p : ports) sample_cyl(p);
    c.min_wall_mm = (min_t > 1e8) ? 0.0 : min_t;
    if (c.min_wall_mm + 1e-6 < c.wall_limit_mm) {
        c.code = "manifold.thin_channel_wall";
        c.message = "channel wall thinner than 2 * nozzle";
        if (err) *err = c.message;
        return false;
    }
    c.ok = true;
    return true;
}

}  // namespace sx
