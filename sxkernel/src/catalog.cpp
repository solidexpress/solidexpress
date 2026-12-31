#include "sx/catalog.hpp"

#include <BRepAlgoAPI_Fuse.hxx>

#include "sx/document.hpp"
#include "sx/manifold.hpp"
#include "sx/shape_utils.hpp"

namespace sx::catalog {

const std::vector<Fastener>& fasteners() {
    static const std::vector<Fastener> table = {
        {"M3x10", 3.0, 10.0, "hex_bolt"},
        {"M4x12", 4.0, 12.0, "hex_bolt"},
        {"M5x16", 5.0, 16.0, "hex_bolt"},
        {"M6x20", 6.0, 20.0, "hex_bolt"},
        {"M8x25", 8.0, 25.0, "hex_bolt"},
        {"M10x30", 10.0, 30.0, "hex_bolt"},
    };
    return table;
}

std::optional<Fastener> find_fastener(const std::string& designation) {
    for (const auto& f : fasteners()) {
        if (f.designation == designation) return f;
    }
    return std::nullopt;
}

const std::vector<MechanicTool>& mechanic_tools() {
    // Minimal, opinionated set of shop-tool sizes (metric-focused).
    // AF = across flats (mm). Nozzle assumes common hotend hex sizes.
    static const std::vector<MechanicTool> table = {
        // Open-end wrench heads (blank) — AF flats for hex hardware
        {"open_end", "AF8", 8.0, 0.0},
        {"open_end", "AF10", 10.0, 0.0},
        {"open_end", "AF12", 12.0, 0.0},
        {"open_end", "AF13", 13.0, 0.0},
        {"open_end", "AF17", 17.0, 0.0},
        // Hex socket (internal hex) — Allen sizes seen on M4–M8 fasteners
        {"hex_socket", "AF4", 4.0, 0.0},
        {"hex_socket", "AF5", 5.0, 0.0},
        {"hex_socket", "AF6", 6.0, 0.0},
        {"hex_socket", "AF8", 8.0, 0.0},
        {"hex_socket", "AF10", 10.0, 0.0},
        // Driver bit blank — 1/4\" hex (6.35) and metric options
        {"driver_bit", "AF6", 6.0, 0.0},
        {"driver_bit", "AF6.35", 6.35, 0.0},
        {"driver_bit", "AF8", 8.0, 0.0},
        {"driver_bit", "AF10", 10.0, 0.0},
        // 3D printer nozzle hex (typical 7 mm; include one alternate)
        {"nozzle_hex", "7mm", 7.0, 0.4},
        {"nozzle_hex", "8mm", 8.0, 0.6},
    };
    return table;
}

std::vector<MechanicTool> mechanic_tools_of_kind(const std::string& kind) {
    std::vector<MechanicTool> out;
    for (const auto& t : mechanic_tools()) {
        if (t.kind == kind) out.push_back(t);
    }
    return out;
}

namespace {

Fitting make_fitting(const char* id, const char* kind, const char* thread, double major, double af,
                     double len) {
    Fitting f;
    f.id = id;
    f.kind = kind;
    f.thread = thread;
    f.major_mm = major;
    f.hex_af_mm = af;
    f.length_mm = len;
    f.mate_refs.push_back({"port_axis", "axis", {0, 0, 0}, {0, 0, 1}});
    f.mate_refs.push_back({"seat_face", "plane", {0, 0, 0}, {0, 0, 1}});
    return f;
}

}  // namespace

const std::vector<Fitting>& fittings() {
    static const std::vector<Fitting> table = {
        make_fitting("ptc_m10_straight", "straight", "M10", 10.0, 16.0, 18.0),
        make_fitting("ptc_m5_straight", "straight", "M5", 5.0, 10.0, 14.0),
        make_fitting("ptc_m5_elbow", "elbow", "M5", 5.0, 10.0, 16.0),
        make_fitting("hex_plug_m5", "plug", "M5", 5.0, 8.0, 8.0),
        make_fitting("hex_plug_m10", "plug", "M10", 10.0, 16.0, 10.0),
    };
    return table;
}

std::optional<Fitting> find_fitting(const std::string& id) {
    for (const auto& f : fittings()) {
        if (f.id == id) return f;
    }
    return std::nullopt;
}

nlohmann::json fitting_json(const Fitting& f) {
    nlohmann::json refs = nlohmann::json::array();
    for (const auto& m : f.mate_refs) {
        refs.push_back({{"name", m.name},
                        {"kind", m.kind},
                        {"origin", {m.origin[0], m.origin[1], m.origin[2]}},
                        {"direction", {m.direction[0], m.direction[1], m.direction[2]}}});
    }
    return {{"id", f.id},
            {"kind", f.kind},
            {"thread", f.thread},
            {"major_mm", f.major_mm},
            {"hex_af_mm", f.hex_af_mm},
            {"length_mm", f.length_mm},
            {"mate_refs", refs}};
}

nlohmann::json insert_and_mate(sx::Document& doc, const nlohmann::json& args, std::string* err) {
    const std::string id = args.value("fitting", args.value("id", ""));
    auto f = find_fitting(id);
    if (!f) {
        if (err) *err = "catalog.unknown";
        return {{"ok", false}, {"code", "catalog.unknown"}, {"message", "unknown fitting"}};
    }
    std::array<double, 3> origin{0, 0, 0};
    std::array<double, 3> axis{0, 0, 1};
    const std::string port_name = args.value("port", "");
    if (!port_name.empty()) {
        for (const auto& p : sx::ports_on_document(doc)) {
            if (p.name == port_name) {
                origin = p.origin;
                axis = p.axis;
                break;
            }
        }
    }
    if (args.contains("origin") && args["origin"].is_array() && args["origin"].size() >= 3) {
        origin = {args["origin"][0].get<double>(), args["origin"][1].get<double>(),
                  args["origin"][2].get<double>()};
    }
    if (args.contains("axis") && args["axis"].is_array() && args["axis"].size() >= 3) {
        axis = {args["axis"][0].get<double>(), args["axis"][1].get<double>(),
                args["axis"][2].get<double>()};
    }
    shape::Placement hexp;
    hexp.origin = {origin[0] - 0.5 * f->hex_af_mm, origin[1] - 0.5 * f->hex_af_mm, origin[2]};
    hexp.z_dir = axis;
    hexp.x_dir = std::abs(axis[2]) > 0.9 ? std::array<double, 3>{1, 0, 0} : std::array<double, 3>{0, 0, 1};
    TopoDS_Shape hex = shape::make_box(f->hex_af_mm, f->hex_af_mm, 0.4 * f->length_mm, hexp);
    shape::Placement stem;
    stem.origin = origin;
    stem.z_dir = {-axis[0], -axis[1], -axis[2]};
    stem.x_dir = hexp.x_dir;
    TopoDS_Shape cyl = shape::make_cylinder(0.5 * f->major_mm * 0.9, 0.6 * f->length_mm, stem);
    BRepAlgoAPI_Fuse fuse(hex, cyl);
    TopoDS_Shape solid = (fuse.IsDone() && !fuse.Shape().IsNull()) ? fuse.Shape() : hex;
    auto bid = doc.add_body(solid, f->id);
    nlohmann::json refs = nlohmann::json::array();
    for (const auto& m : f->mate_refs) refs.push_back({{"name", m.name}, {"kind", m.kind}});
    return {{"ok", true},
            {"body", bid.str()},
            {"fitting", f->id},
            {"port", port_name},
            {"mate_refs", f->mate_refs.empty() ? refs : fitting_json(*f)["mate_refs"]},
            {"ids", nlohmann::json::array({bid.str()})}};
}

}  // namespace sx::catalog
