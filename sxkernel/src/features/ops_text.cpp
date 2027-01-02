#include "ops.hpp"

#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRep_Builder.hxx>
#include <TopoDS_Compound.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cctype>
#include <map>
#include <sstream>
#include <vector>

#include "sx/document.hpp"
#include "sx/print_profile.hpp"
#include "sx/shape_utils.hpp"
#include "sx/text_feature.hpp"
#include "sx/variables.hpp"
#include "ttf_outline.hpp"

using nlohmann::json;

namespace sx::feature_ops {
namespace {

// Unit-square stick font. Strokes are polylines; '|' separates strokes.
// Coordinates are 0..4 in X and 0..6 in Y (em). Self-contained, no third-party font.
const char* glyph_src(char ch) {
    switch (ch) {
        case 'A': return "0,0 2,6 4,0|0.7,2.4 3.3,2.4";
        case 'B': return "0,0 0,6 2.6,6 3.6,5 3.6,3.6 2.4,3 3.6,2.4 3.6,1 2.6,0 0,0|0,3 2.4,3";
        case 'C': return "3.8,5.2 2.8,6 0.8,6 0,4.8 0,1.2 0.8,0 2.8,0 3.8,0.8";
        case 'D': return "0,0 0,6 2.2,6 4,4.4 4,1.6 2.2,0 0,0";
        case 'E': return "4,6 0,6 0,0 4,0|0,3 3,3";
        case 'F': return "0,0 0,6 4,6|0,3 3,3";
        case 'G': return "3.8,5.2 2.8,6 0.8,6 0,4.8 0,1.2 0.8,0 2.8,0 4,1.2 4,3 2.2,3";
        case 'H': return "0,0 0,6|4,0 4,6|0,3 4,3";
        case 'I': return "1,0 3,0|2,0 2,6|1,6 3,6";
        case 'J': return "0,1.4 1,0 2.4,0 3.4,1.2 3.4,6|2,6 4,6";
        case 'K': return "0,0 0,6|4,6 0,3 4,0";
        case 'L': return "0,6 0,0 4,0";
        case 'M': return "0,0 0,6 2,2.4 4,6 4,0";
        case 'N': return "0,0 0,6 4,0 4,6";
        case 'O': return "0.8,0 3.2,0 4,1.2 4,4.8 3.2,6 0.8,6 0,4.8 0,1.2 0.8,0";
        case 'P': return "0,0 0,6 2.6,6 3.8,5 3.8,3.6 2.6,2.8 0,2.8";
        case 'Q': return "0.8,0 3.2,0 4,1.2 4,4.8 3.2,6 0.8,6 0,4.8 0,1.2 0.8,0|2.4,1.6 4,0";
        case 'R': return "0,0 0,6 2.6,6 3.8,5 3.8,3.6 2.6,2.8 0,2.8|1.8,2.8 4,0";
        case 'S': return "3.8,5.2 2.8,6 0.8,6 0,5 0.4,3.8 3.6,2.2 4,1 3.2,0 0.8,0 0,0.8";
        case 'T': return "0,6 4,6|2,6 2,0";
        case 'U': return "0,6 0,1.2 0.8,0 3.2,0 4,1.2 4,6";
        case 'V': return "0,6 2,0 4,6";
        case 'W': return "0,6 0.8,0 2,3.2 3.2,0 4,6";
        case 'X': return "0,0 4,6|0,6 4,0";
        case 'Y': return "0,6 2,3 4,6|2,3 2,0";
        case 'Z': return "0,6 4,6 0,0 4,0";
        case '0': return "0.6,0 3.4,0 4,1.2 4,4.8 3.4,6 0.6,6 0,4.8 0,1.2 0.6,0|0.8,1 3.2,5";
        case '1': return "1,4.8 2.2,6 2.2,0|1,0 3.4,0";
        case '2': return "0.2,5 1,6 3,6 3.8,5 3.8,4 0.2,0 4,0";
        case '3': return "0.2,5.2 1.2,6 3,6 3.8,5 3.2,3.4 2,3|3.2,3.4 3.8,1.6 3,0 1.2,0 0.2,0.8";
        case '4': return "3.2,0 3.2,6 0.2,2.2 4,2.2";
        case '5': return "3.8,6 0.4,6 0.4,3.4 2.8,3.4 3.8,2.4 3.8,0.8 2.8,0 0.6,0 0.2,0.8";
        case '6': return "3.6,5.4 2.6,6 0.8,6 0,4.6 0,1.2 0.8,0 3,0 4,1 4,2.6 3,3.4 0.4,3.4";
        case '7': return "0,6 4,6 1.4,0";
        case '8': return "0.8,3.2 0.2,4.4 0.6,6 3.4,6 3.8,4.4 3.2,3.2 0.8,3.2 0.2,1.8 0.8,0 3.2,0 3.8,1.8 3.2,3.2";
        case '9': return "0.4,0.6 1.4,0 3.2,0 4,1.4 4,4.8 3.2,6 1,6 0,5 0,3.6 1,2.6 3.6,2.6";
        case '-': return "0.4,3 3.6,3";
        case '_': return "0,0 4,0";
        case '.': return "1.6,0 2.4,0 2.4,0.8 1.6,0.8 1.6,0";
        case ':': return "1.6,1.2 2.4,1.2 2.4,2 1.6,2 1.6,1.2|1.6,4 2.4,4 2.4,4.8 1.6,4.8 1.6,4";
        default: return nullptr;
    }
}

struct Poly { std::vector<gp_Pnt> uv; };

std::vector<Poly> parse_glyph(char ch) {
    const char* src = glyph_src(static_cast<char>(std::toupper(static_cast<unsigned char>(ch))));
    std::vector<Poly> out;
    if (!src) return out;
    Poly cur;
    std::stringstream ss(src);
    std::string tok;
    while (ss >> tok) {
        if (tok.find('|') != std::string::npos) {
            const auto bar = tok.find('|');
            std::string a = tok.substr(0, bar);
            std::string b = tok.substr(bar + 1);
            if (!a.empty()) {
                const auto c = a.find(',');
                cur.uv.push_back(gp_Pnt(std::stod(a.substr(0, c)), std::stod(a.substr(c + 1)), 0));
            }
            if (cur.uv.size() >= 2) out.push_back(std::move(cur));
            cur = {};
            if (!b.empty()) {
                const auto c = b.find(',');
                cur.uv.push_back(gp_Pnt(std::stod(b.substr(0, c)), std::stod(b.substr(c + 1)), 0));
            }
            continue;
        }
        const auto c = tok.find(',');
        if (c == std::string::npos) continue;
        cur.uv.push_back(gp_Pnt(std::stod(tok.substr(0, c)), std::stod(tok.substr(c + 1)), 0));
    }
    if (cur.uv.size() >= 2) out.push_back(std::move(cur));
    return out;
}

gp_Pnt map_uv(const gp_Pnt& uv, double sx, double sy, const gp_Pnt& origin, const gp_Dir& x,
              const gp_Dir& y, double cyl_r, const gp_Pnt& cyl_o, const gp_Dir& cyl_ax) {
    const double u = uv.X() * sx;
    const double v = uv.Y() * sy;
    if (cyl_r > 1e-6) {
        const double theta = u / cyl_r;
        gp_Dir ref = (std::abs(cyl_ax.Dot(gp_Dir(0, 0, 1))) < 0.9) ? gp_Dir(0, 0, 1) : gp_Dir(1, 0, 0);
        gp_Dir r0 = cyl_ax.Crossed(ref);
        gp_Dir r1 = cyl_ax.Crossed(r0);
        const gp_Vec radial = gp_Vec(r0) * std::cos(theta) + gp_Vec(r1) * std::sin(theta);
        return cyl_o.Translated(radial * cyl_r + gp_Vec(cyl_ax) * v);
    }
    return origin.Translated(gp_Vec(x) * u + gp_Vec(y) * v);
}

TopoDS_Shape stroke_box(const gp_Pnt& a, const gp_Pnt& b, double width, double depth,
                        const gp_Dir& n) {
    gp_Vec along(a, b);
    double len = along.Magnitude();
    if (len < 1e-9) len = width;
    else along.Normalize();
    gp_Dir x(along);
    gp_Dir z = n;
    if (std::abs(x.Dot(z)) > 0.99) {
        z = (std::abs(x.Dot(gp_Dir(0, 0, 1))) < 0.9) ? gp_Dir(0, 0, 1) : gp_Dir(1, 0, 0);
    }
    gp_Dir y = z.Crossed(x);
    z = x.Crossed(y);
    const double pad = 0.5 * width;
    gp_Pnt o = a.Translated(gp_Vec(x) * (-pad) + gp_Vec(y) * (-0.5 * width));
    gp_Ax2 ax(o, z, x);
    return BRepPrimAPI_MakeBox(ax, len + width, width, depth).Shape();
}

TopoDS_Shape fuse_all(const std::vector<TopoDS_Shape>& parts) {
    TopoDS_Shape acc;
    for (const auto& s : parts) {
        if (s.IsNull()) continue;
        if (acc.IsNull()) {
            acc = s;
            continue;
        }
        BRepAlgoAPI_Fuse op(acc, s);
        if (op.IsDone() && !op.Shape().IsNull()) acc = op.Shape();
    }
    return acc;
}

// 5×7 bitmap rows, bit 0 = leftmost column. Stored top-to-bottom.
const uint8_t* glyph_bits5x7(char ch) {
    static const uint8_t kEmpty[7] = {0, 0, 0, 0, 0, 0, 0};
    switch (std::toupper(static_cast<unsigned char>(ch))) {
        case 'A': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x11, 0x1f, 0x11, 0x11, 0x11};
            return g;
        }
        case 'B': {
            static const uint8_t g[7] = {0x1e, 0x11, 0x11, 0x1e, 0x11, 0x11, 0x1e};
            return g;
        }
        case 'C': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0e};
            return g;
        }
        case 'D': {
            static const uint8_t g[7] = {0x1e, 0x11, 0x11, 0x11, 0x11, 0x11, 0x1e};
            return g;
        }
        case 'E': {
            static const uint8_t g[7] = {0x1f, 0x10, 0x10, 0x1e, 0x10, 0x10, 0x1f};
            return g;
        }
        case 'F': {
            static const uint8_t g[7] = {0x1f, 0x10, 0x10, 0x1e, 0x10, 0x10, 0x10};
            return g;
        }
        case 'G': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0f};
            return g;
        }
        case 'H': {
            static const uint8_t g[7] = {0x11, 0x11, 0x11, 0x1f, 0x11, 0x11, 0x11};
            return g;
        }
        case 'I': {
            static const uint8_t g[7] = {0x0e, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0e};
            return g;
        }
        case 'J': {
            static const uint8_t g[7] = {0x01, 0x01, 0x01, 0x01, 0x11, 0x11, 0x0e};
            return g;
        }
        case 'K': {
            static const uint8_t g[7] = {0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11};
            return g;
        }
        case 'L': {
            static const uint8_t g[7] = {0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1f};
            return g;
        }
        case 'M': {
            static const uint8_t g[7] = {0x11, 0x1b, 0x15, 0x15, 0x11, 0x11, 0x11};
            return g;
        }
        case 'N': {
            static const uint8_t g[7] = {0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11};
            return g;
        }
        case 'O': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0e};
            return g;
        }
        case 'P': {
            static const uint8_t g[7] = {0x1e, 0x11, 0x11, 0x1e, 0x10, 0x10, 0x10};
            return g;
        }
        case 'Q': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0d};
            return g;
        }
        case 'R': {
            static const uint8_t g[7] = {0x1e, 0x11, 0x11, 0x1e, 0x14, 0x12, 0x11};
            return g;
        }
        case 'S': {
            static const uint8_t g[7] = {0x0f, 0x10, 0x10, 0x0e, 0x01, 0x01, 0x1e};
            return g;
        }
        case 'T': {
            static const uint8_t g[7] = {0x1f, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04};
            return g;
        }
        case 'U': {
            static const uint8_t g[7] = {0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0e};
            return g;
        }
        case 'V': {
            static const uint8_t g[7] = {0x11, 0x11, 0x11, 0x11, 0x11, 0x0a, 0x04};
            return g;
        }
        case 'W': {
            static const uint8_t g[7] = {0x11, 0x11, 0x11, 0x15, 0x15, 0x1b, 0x11};
            return g;
        }
        case 'X': {
            static const uint8_t g[7] = {0x11, 0x11, 0x0a, 0x04, 0x0a, 0x11, 0x11};
            return g;
        }
        case 'Y': {
            static const uint8_t g[7] = {0x11, 0x11, 0x0a, 0x04, 0x04, 0x04, 0x04};
            return g;
        }
        case 'Z': {
            static const uint8_t g[7] = {0x1f, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1f};
            return g;
        }
        case '0': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0e};
            return g;
        }
        case '1': {
            static const uint8_t g[7] = {0x04, 0x0c, 0x04, 0x04, 0x04, 0x04, 0x0e};
            return g;
        }
        case '2': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x01, 0x06, 0x08, 0x10, 0x1f};
            return g;
        }
        case '3': {
            static const uint8_t g[7] = {0x1f, 0x02, 0x04, 0x02, 0x01, 0x11, 0x0e};
            return g;
        }
        case '4': {
            static const uint8_t g[7] = {0x02, 0x06, 0x0a, 0x12, 0x1f, 0x02, 0x02};
            return g;
        }
        case '5': {
            static const uint8_t g[7] = {0x1f, 0x10, 0x1e, 0x01, 0x01, 0x11, 0x0e};
            return g;
        }
        case '6': {
            static const uint8_t g[7] = {0x06, 0x08, 0x10, 0x1e, 0x11, 0x11, 0x0e};
            return g;
        }
        case '7': {
            static const uint8_t g[7] = {0x1f, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08};
            return g;
        }
        case '8': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x11, 0x0e, 0x11, 0x11, 0x0e};
            return g;
        }
        case '9': {
            static const uint8_t g[7] = {0x0e, 0x11, 0x11, 0x0f, 0x01, 0x02, 0x0c};
            return g;
        }
        default:
            return kEmpty;
    }
}

TopoDS_Shape pixel_quad(const gp_Pnt& o, double sx, double sy, const gp_Dir& x, const gp_Dir& y) {
    BRepBuilderAPI_MakePolygon poly;
    poly.Add(o);
    poly.Add(o.Translated(gp_Vec(x) * sx));
    poly.Add(o.Translated(gp_Vec(x) * sx + gp_Vec(y) * sy));
    poly.Add(o.Translated(gp_Vec(y) * sy));
    poly.Close();
    if (!poly.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(poly.Wire(), true);
    return face.IsDone() ? TopoDS_Shape(face.Face()) : TopoDS_Shape{};
}

double text_advance_width(const std::string& text, double height, double spacing = 1.0) {
    const double sx = height / 7.0;
    const double adv = 6.0 * sx * spacing;
    return adv * static_cast<double>(text.size());
}

gp_Pnt aligned_text_origin(const gp_Pnt& origin, const gp_Dir& x, const gp_Dir& y,
                           const std::string& text, double height, const std::string& halign,
                           const std::string& valign, double spacing = 1.0) {
    const double w = text_advance_width(text, height, spacing);
    double dx = 0.0, dy = 0.0;
    if (halign == "center")
        dx = -0.5 * w;
    else if (halign == "right")
        dx = -w;
    if (valign == "center")
        dy = -0.5 * height;
    else if (valign == "top")
        dy = -height;
    else if (valign == "bottom")
        dy = 0.0;
    return origin.Translated(gp_Vec(x) * dx + gp_Vec(y) * dy);
}

TopoDS_Shape stroke_quad_2d(const gp_Pnt& a, const gp_Pnt& b, double width, const gp_Dir& x,
                            const gp_Dir& y) {
    gp_Vec along(a, b);
    double len = along.Magnitude();
    if (len < 1e-9) {
        const double h = 0.5 * width;
        BRepBuilderAPI_MakePolygon poly;
        poly.Add(a.Translated(gp_Vec(x) * (-h) + gp_Vec(y) * (-h)));
        poly.Add(a.Translated(gp_Vec(x) * (h) + gp_Vec(y) * (-h)));
        poly.Add(a.Translated(gp_Vec(x) * (h) + gp_Vec(y) * (h)));
        poly.Add(a.Translated(gp_Vec(x) * (-h) + gp_Vec(y) * (h)));
        poly.Close();
        if (!poly.IsDone()) return {};
        BRepBuilderAPI_MakeFace face(poly.Wire(), true);
        return face.IsDone() ? TopoDS_Shape(face.Face()) : TopoDS_Shape{};
    }
    along.Normalize();
    gp_Dir z = x.Crossed(y);
    gp_Dir side = z.Crossed(gp_Dir(along));
    const double h = 0.5 * width;
    const gp_Pnt p0 = a.Translated(gp_Vec(along) * (-h) + gp_Vec(side) * (-h));
    const gp_Pnt p1 = b.Translated(gp_Vec(along) * (h) + gp_Vec(side) * (-h));
    const gp_Pnt p2 = b.Translated(gp_Vec(along) * (h) + gp_Vec(side) * (h));
    const gp_Pnt p3 = a.Translated(gp_Vec(along) * (-h) + gp_Vec(side) * (h));
    BRepBuilderAPI_MakePolygon poly;
    poly.Add(p0);
    poly.Add(p1);
    poly.Add(p2);
    poly.Add(p3);
    poly.Close();
    if (!poly.IsDone()) return {};
    BRepBuilderAPI_MakeFace face(poly.Wire(), true);
    return face.IsDone() ? TopoDS_Shape(face.Face()) : TopoDS_Shape{};
}

TopoDS_Shape build_text_solid(const std::string& text, double height, double stroke, double depth,
                              const gp_Pnt& origin, const gp_Dir& x, const gp_Dir& y, double cyl_r,
                              const gp_Pnt& cyl_o, const gp_Dir& cyl_ax, bool inward, bool planar,
                              double spacing = 1.0) {
    if (planar) {
        const double sy = height / 7.0;
        const double sx = sy;
        const double adv = 6.0 * sx * (spacing <= 1e-12 ? 1.0 : spacing);
        std::vector<TopoDS_Shape> parts;
        double cursor = 0.0;
        for (unsigned char uc : text) {
            const char ch = static_cast<char>(uc);
            if (ch == ' ') {
                cursor += adv;
                continue;
            }
            const uint8_t* bits = glyph_bits5x7(ch);
            for (int row = 0; row < 7; ++row) {
                const uint8_t line = bits[row];
                for (int col = 0; col < 5; ++col) {
                    if (((line >> (4 - col)) & 1) == 0) continue;
                    const double u = cursor + static_cast<double>(col) * sx;
                    const double v = static_cast<double>(6 - row) * sy;
                    gp_Pnt o = origin.Translated(gp_Vec(x) * u + gp_Vec(y) * v);
                    parts.push_back(pixel_quad(o, sx * 1.02, sy * 1.02, x, y));
                }
            }
            cursor += adv;
        }
        if (parts.empty()) return {};
        TopoDS_Shape fused = combine_planar_profiles(parts);
        return fused.IsNull() ? fuse_all(parts) : fused;
    }
    const double sy = height / 6.0;
    const double sx = sy;
    const double adv = 5.0 * sx * (spacing <= 1e-12 ? 1.0 : spacing);
    gp_Dir n = x.Crossed(y);
    if (cyl_r > 1e-6) n = gp_Dir(origin.XYZ() - cyl_o.XYZ());
    if (inward) n.Reverse();
    std::vector<TopoDS_Shape> parts;
    double cursor = 0.0;
    const bool lower_shift = false;
    (void)lower_shift;
    for (unsigned char uc : text) {
        const char ch = static_cast<char>(uc);
        if (ch == ' ') {
            cursor += adv;
            continue;
        }
        const bool lc = std::islower(uc) != 0;
        const double yscale = lc ? 0.72 : 1.0;
        auto polys = parse_glyph(ch);
        for (const auto& poly : polys) {
            for (size_t i = 1; i < poly.uv.size(); ++i) {
                gp_Pnt ua(poly.uv[i - 1].X(), poly.uv[i - 1].Y() * yscale, 0);
                gp_Pnt ub(poly.uv[i].X(), poly.uv[i].Y() * yscale, 0);
                ua.SetX(ua.X() + cursor / sx);
                ub.SetX(ub.X() + cursor / sx);
                const gp_Pnt a = map_uv(ua, sx, sy, origin, x, y, cyl_r, cyl_o, cyl_ax);
                const gp_Pnt b = map_uv(ub, sx, sy, origin, x, y, cyl_r, cyl_o, cyl_ax);
                if (planar) {
                    parts.push_back(stroke_quad_2d(a, b, stroke, x, y));
                    continue;
                }
                gp_Dir local_n = n;
                if (cyl_r > 1e-6) {
                    gp_Vec rad(cyl_o, a);
                    rad -= gp_Vec(cyl_ax) * rad.Dot(gp_Vec(cyl_ax));
                    if (rad.Magnitude() > 1e-9) local_n = gp_Dir(rad);
                    if (inward) local_n.Reverse();
                }
                parts.push_back(stroke_box(a, b, stroke, depth, local_n));
            }
        }
        cursor += adv;
    }
    return fuse_all(parts);
}

bool unit3(const json& a, gp_Dir& d) {
    if (!a.is_array() || a.size() < 3) return false;
    gp_Vec v(a[0].get<double>(), a[1].get<double>(), a[2].get<double>());
    if (v.Magnitude() < 1e-12) return false;
    d = gp_Dir(v);
    return true;
}

}  // namespace

bool apply_text(ApplyCtx& ctx) {
    Document& doc = ctx.doc;
    Feature& f = ctx.feature;
    const json& params = ctx.params;
    const auto& env = ctx.env;

    std::string text = params.value("text", "");
    if (text.empty())
        return ctx.fail("text is empty", ResultState::DidntConverge, {}, "text.empty");
    const std::string font = params.value("font", std::string());
    const bool have_ttf = sx::ttf::load_font(font);
    bool any = have_ttf;
    if (!any) {
        for (unsigned char c : text) {
            if (c == ' ' || glyph_src(static_cast<char>(std::toupper(c)))) any = true;
        }
    }
    if (!any) return ctx.fail("text is empty", ResultState::DidntConverge, {}, "text.empty");

    const std::string mode = params.value("mode", "raise");
    EntityId target = ctx.find_feature_body("target");
    const Body* tb = doc.body(target);
    if (!tb && params.contains("target") && params["target"].is_string() &&
        !params["target"].get<std::string>().empty())
        return ctx.fail("invalid text target", ResultState::DidntConverge, {target},
                        "text.invalid_target");

    const double height = num_param(params, "height", 8.0, env);
    const double spacing = num_param(params, "spacing", 1.0, env);
    const double depth = num_param(params, "depth", 0.8, env);
    double stroke = num_param(params, "stroke_mm", 0.0, env);
    if (stroke <= 1e-9) stroke = ::sx::default_text_stroke_mm(height);
    const double nozzle = doc.active_fit_profile().nozzle_mm;
    const bool printable = stroke + 1e-9 >= nozzle;
    f.params["min_stroke_mm"] = stroke;
    f.params["nozzle_mm"] = nozzle;
    f.params["printable_stroke"] = printable;
    if (!printable) {
        ctx.graph.add_warning(f.id, "min_stroke_mm below nozzle_mm");
    }

    gp_Pnt origin(0, 0, 0);
    if (params.contains("origin") && params["origin"].is_array() && params["origin"].size() >= 3) {
        origin = gp_Pnt(params["origin"][0].get<double>(), params["origin"][1].get<double>(),
                        params["origin"][2].get<double>());
    }
    const std::string halign = params.value("halign", std::string("left"));
    const std::string valign = params.value("valign", std::string("baseline"));
    gp_Dir x(1, 0, 0), y(0, 1, 0);
    if (params.contains("x_dir")) unit3(params["x_dir"], x);
    if (params.contains("y_dir")) unit3(params["y_dir"], y);
    double cyl_r = num_param(params, "cylinder_radius", 0.0, env);
    gp_Dir cyl_ax(0, 0, 1);
    gp_Pnt cyl_o = origin;
    if (params.contains("cylinder_axis")) unit3(params["cylinder_axis"], cyl_ax);
    if (params.contains("cylinder_origin") && params["cylinder_origin"].is_array() &&
        params["cylinder_origin"].size() >= 3) {
        cyl_o = gp_Pnt(params["cylinder_origin"][0].get<double>(),
                       params["cylinder_origin"][1].get<double>(),
                       params["cylinder_origin"][2].get<double>());
    }

    const bool standalone = (tb == nullptr);
    const bool planar = (mode == "2d" || (standalone && depth <= 1e-12));
    const bool inward = !standalone && (mode == "cut" || mode == "flush");
    gp_Dir n = x.Crossed(y);
    if (cyl_r > 1e-6) {
        gp_Vec rad(cyl_o, origin);
        rad -= gp_Vec(cyl_ax) * rad.Dot(gp_Vec(cyl_ax));
        if (rad.Magnitude() > 1e-9) n = gp_Dir(rad);
    }
    gp_Pnt placed = aligned_text_origin(origin, x, y, text, height, halign, valign, spacing);
    if (inward) placed.Translate(gp_Vec(n) * 0.05);

    TopoDS_Shape solid;
    if (planar && have_ttf) {
        auto layout = sx::ttf::layout_text(text, height, spacing, font);
        solid = sx::ttf::faces_of(layout, origin, x, y, halign, valign);
    }
    if (solid.IsNull()) {
        solid = build_text_solid(text, height, stroke, depth + (inward ? 0.1 : 0.0), placed, x, y,
                                 cyl_r, cyl_o, cyl_ax, inward, planar, spacing);
    }
    if (solid.IsNull())
        return ctx.fail("text solid failed", ResultState::DidntConverge, {target}, "text.failed");
    if (!planar) {
        try {
            if (shape::volume(solid) <= 1e-12)
                return ctx.fail("text solid failed", ResultState::DidntConverge, {target},
                                "text.failed");
        } catch (...) {
            return ctx.fail("text solid failed", ResultState::DidntConverge, {target}, "text.failed");
        }
    }

    if (standalone) {
        put_body(doc, f.output_body, solid, f.name);
        return true;
    }

    if (mode == "flush") {
        BRepAlgoAPI_Cut cut(tb->shape, solid);
        if (!cut.IsDone() || cut.Shape().IsNull())
            return ctx.fail("flush pocket failed", ResultState::DidntConverge, {target}, "text.failed");
        doc.replace_body_shape(target, cut.Shape());
        if (f.output_body.is_null()) f.output_body = EntityId::generate();
        put_body(doc, f.output_body, solid, "Text inlay");
        return true;
    }
    if (mode == "cut") {
        BRepAlgoAPI_Cut cut(tb->shape, solid);
        if (!cut.IsDone() || cut.Shape().IsNull() || shape::volume(cut.Shape()) <= 1e-12)
            return ctx.fail("cut text failed", ResultState::DidntConverge, {target}, "text.failed");
        doc.replace_body_shape(target, cut.Shape());
        return true;
    }
    BRepAlgoAPI_Fuse fuse(tb->shape, solid);
    if (!fuse.IsDone() || fuse.Shape().IsNull())
        return ctx.fail("raise text failed", ResultState::DidntConverge, {target}, "text.failed");
    doc.replace_body_shape(target, fuse.Shape());
    return true;
}

}  // namespace sx::feature_ops
