#include "ttf_outline.hpp"

#include "features/ops.hpp"

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb/stb_truetype.h"

#include <BRep_Builder.hxx>
#include <TopoDS_Compound.hxx>
#include <gp_Dir.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <map>
#include <utility>
#include <vector>

namespace sx::ttf {
namespace {

struct FontBlob {
    std::vector<unsigned char> bytes;
    stbtt_fontinfo info{};
    bool ok = false;
    int units_per_em = 2048;
    bool bold = false;
    // Font-unit polylines keyed by glyph index (origin at 0). Flattened once.
    std::map<int, std::vector<std::vector<std::pair<double, double>>>> glyphs;
};

FontBlob g_regular;
FontBlob g_bold;

bool read_file_bytes(const std::string& path, std::vector<unsigned char>* out) {
    std::ifstream in(path, std::ios::binary);
    if (!in) return false;
    in.seekg(0, std::ios::end);
    const auto n = static_cast<std::streamoff>(in.tellg());
    if (n <= 0) return false;
    in.seekg(0, std::ios::beg);
    out->resize(static_cast<size_t>(n));
    in.read(reinterpret_cast<char*>(out->data()), static_cast<std::streamsize>(n));
    return in.good() || in.eof();
}

bool init_blob(FontBlob* blob, const std::string& path) {
    blob->ok = false;
    if (!read_file_bytes(path, &blob->bytes)) return false;
    const int offset = stbtt_GetFontOffsetForIndex(blob->bytes.data(), 0);
    if (offset < 0) return false;
    if (!stbtt_InitFont(&blob->info, blob->bytes.data(), offset)) return false;
    blob->units_per_em = blob->info.fontstart >= 0 ? 2048 : 2048;
    // head.unitsPerEm lives at the 'head' table; stb exposes it via mapping.
    const int upem = static_cast<int>(
        std::lround(1.0 / std::max(1e-12, static_cast<double>(stbtt_ScaleForMappingEmToPixels(&blob->info, 1.0)))));
    if (upem > 16 && upem < 16384) blob->units_per_em = upem;
    blob->ok = true;
    return true;
}

bool wants_bold(const std::string& spec) {
    if (spec.empty()) return false;
    std::string s = spec;
    for (char& c : s) {
        if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
    }
    return s.find("bold") != std::string::npos || s.find(":style=bold") != std::string::npos;
}

void try_load_pair() {
    if (g_regular.ok) return;
    const char* regular[] = {
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/Supplemental/Helvetica.ttc",
        "/Library/Fonts/Arial.ttf",
        "C:\\Windows\\Fonts\\arial.ttf",
        "C:/Windows/Fonts/arial.ttf",
        nullptr,
    };
    const char* bold[] = {
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/Library/Fonts/Arial Bold.ttf",
        "C:\\Windows\\Fonts\\arialbd.ttf",
        "C:/Windows/Fonts/arialbd.ttf",
        nullptr,
    };
    for (int i = 0; regular[i]; ++i) {
        if (init_blob(&g_regular, regular[i])) break;
    }
    for (int i = 0; bold[i]; ++i) {
        if (init_blob(&g_bold, bold[i])) break;
    }
    if (!g_bold.ok) g_bold = g_regular;
}

FontBlob& pick_font(const std::string& spec) {
    try_load_pair();
    if (wants_bold(spec) && g_bold.ok) return g_bold;
    return g_regular;
}

int chord_segments(double x0, double y0, double cx, double cy, double x1, double y1) {
    // Quadratic deviation from the chord is ~0.5 * |ctrl - midpoint|.
    const double mx = 0.5 * (x0 + x1);
    const double my = 0.5 * (y0 + y1);
    const double dev = 0.5 * std::hypot(cx - mx, cy - my);
    // Font units: a typical 10 mm glyph is ~0.007 mm/unit. Target ~0.05 mm.
    if (dev < 12.0) return 2;
    if (dev < 28.0) return 3;
    return 4;
}

int cubic_segments(double x0, double y0, double c1x, double c1y, double c2x, double c2y, double x1,
                   double y1) {
    const double d1 = std::hypot(c1x - x0, c1y - y0);
    const double d2 = std::hypot(c2x - x1, c2y - y1);
    const double dev = 0.5 * (d1 + d2);
    if (dev < 12.0) return 2;
    if (dev < 28.0) return 3;
    return 4;
}

std::vector<std::vector<std::pair<double, double>>> flatten_glyph(const FontBlob& font, int glyph) {
    std::vector<std::vector<std::pair<double, double>>> loops;
    stbtt_vertex* verts = nullptr;
    const int n = stbtt_GetGlyphShape(&font.info, glyph, &verts);
    if (n <= 0 || !verts) return loops;
    std::vector<std::pair<double, double>> cur;
    auto add = [&](double x, double y) {
        if (!cur.empty()) {
            const double dx = x - cur.back().first;
            const double dy = y - cur.back().second;
            if (dx * dx + dy * dy < 0.25) return;  // 0.5 font-unit
        }
        cur.emplace_back(x, y);
    };
    double fx = 0, fy = 0;
    for (int i = 0; i < n; ++i) {
        const stbtt_vertex& v = verts[i];
        if (v.type == STBTT_vmove) {
            if (cur.size() >= 3) loops.push_back(std::move(cur));
            cur.clear();
            add(v.x, v.y);
            fx = v.x;
            fy = v.y;
        } else if (v.type == STBTT_vline) {
            add(v.x, v.y);
            fx = v.x;
            fy = v.y;
        } else if (v.type == STBTT_vcurve) {
            const int ns = chord_segments(fx, fy, v.cx, v.cy, v.x, v.y);
            for (int s = 1; s <= ns; ++s) {
                const double t = static_cast<double>(s) / static_cast<double>(ns);
                const double u = 1.0 - t;
                add(u * u * fx + 2 * u * t * v.cx + t * t * v.x,
                    u * u * fy + 2 * u * t * v.cy + t * t * v.y);
            }
            fx = v.x;
            fy = v.y;
        } else if (v.type == STBTT_vcubic) {
            const int ns = cubic_segments(fx, fy, v.cx, v.cy, v.cx1, v.cy1, v.x, v.y);
            for (int s = 1; s <= ns; ++s) {
                const double t = static_cast<double>(s) / static_cast<double>(ns);
                const double u = 1.0 - t;
                add(u * u * u * fx + 3 * u * u * t * v.cx + 3 * u * t * t * v.cx1 + t * t * t * v.x,
                    u * u * u * fy + 3 * u * u * t * v.cy + 3 * u * t * t * v.cy1 + t * t * t * v.y);
            }
            fx = v.x;
            fy = v.y;
        }
    }
    if (cur.size() >= 3) loops.push_back(std::move(cur));
    stbtt_FreeShape(&font.info, verts);
    return loops;
}

const std::vector<std::vector<std::pair<double, double>>>& glyph_em(FontBlob& font, int glyph) {
    auto it = font.glyphs.find(glyph);
    if (it != font.glyphs.end()) return it->second;
    auto loops = flatten_glyph(font, glyph);
    auto ins = font.glyphs.emplace(glyph, std::move(loops));
    return ins.first->second;
}

std::vector<std::vector<gp_Pnt>> contours_of(FontBlob& font, int glyph, double scale, double x0,
                                             double y0) {
    std::vector<std::vector<gp_Pnt>> loops;
    const auto& em = glyph_em(font, glyph);
    const double tol2 = 1.0e-8;  // mm² after scale (~0.0001 mm)
    for (const auto& lp : em) {
        std::vector<gp_Pnt> cur;
        cur.reserve(lp.size());
        for (const auto& q : lp) {
            gp_Pnt p(x0 + q.first * scale, y0 + q.second * scale, 0);
            if (!cur.empty()) {
                const double dx = p.X() - cur.back().X();
                const double dy = p.Y() - cur.back().Y();
                if (dx * dx + dy * dy < tol2) continue;
            }
            cur.push_back(p);
        }
        if (cur.size() >= 3) loops.push_back(std::move(cur));
    }
    return loops;
}

TopoDS_Shape glyph_faces(const std::vector<std::vector<gp_Pnt>>& loops) {
    return sx::feature_ops::planar_face_from_loops(loops);
}

std::vector<uint32_t> utf8_cps(const std::string& s) {
    std::vector<uint32_t> out;
    for (size_t i = 0; i < s.size();) {
        const unsigned char c = static_cast<unsigned char>(s[i]);
        uint32_t cp = c;
        size_t n = 1;
        if ((c & 0x80) == 0) {
            cp = c;
            n = 1;
        } else if ((c & 0xe0) == 0xc0 && i + 1 < s.size()) {
            cp = ((c & 0x1f) << 6) | (static_cast<unsigned char>(s[i + 1]) & 0x3f);
            n = 2;
        } else if ((c & 0xf0) == 0xe0 && i + 2 < s.size()) {
            cp = ((c & 0x0f) << 12) | ((static_cast<unsigned char>(s[i + 1]) & 0x3f) << 6) |
                 (static_cast<unsigned char>(s[i + 2]) & 0x3f);
            n = 3;
        } else if ((c & 0xf8) == 0xf0 && i + 3 < s.size()) {
            cp = ((c & 0x07) << 18) | ((static_cast<unsigned char>(s[i + 1]) & 0x3f) << 12) |
                 ((static_cast<unsigned char>(s[i + 2]) & 0x3f) << 6) |
                 (static_cast<unsigned char>(s[i + 3]) & 0x3f);
            n = 4;
        }
        out.push_back(cp);
        i += n;
    }
    return out;
}

}  // namespace

bool load_font(const std::string& font_spec) {
    try_load_pair();
    return pick_font(font_spec).ok;
}

Layout layout_text(const std::string& text, double size, double spacing,
                   const std::string& font_spec) {
    Layout out;
    FontBlob& font = pick_font(font_spec);
    if (!font.ok || size <= 1e-12) return out;
    const double os = size * (100.0 / 72.0) / static_cast<double>(font.units_per_em);
    const double advs = os / 1.024;
    const double sp = spacing <= 1e-12 ? 1.0 : spacing;
    double cursor = 0.0;
    double ascend = 0.0, descend = 0.0;
    for (uint32_t cp : utf8_cps(text)) {
        GlyphLoops g;
        const int gi = stbtt_FindGlyphIndex(&font.info, static_cast<int>(cp));
        int ax = 0, lsb = 0;
        stbtt_GetGlyphHMetrics(&font.info, gi, &ax, &lsb);
        g.advance = static_cast<double>(ax) * advs * sp;
        int x0 = 0, y0 = 0, x1 = 0, y1 = 0;
        if (stbtt_GetGlyphBox(&font.info, gi, &x0, &y0, &x1, &y1)) {
            const double asc = std::max(0.0, static_cast<double>(y1) * advs);
            const double desc = std::max(0.0, -static_cast<double>(y0) * advs);
            ascend = std::max(ascend, asc);
            descend = std::max(descend, desc);
        }
        g.glyph = gi;
        cursor += g.advance;
        out.glyphs.push_back(std::move(g));
    }
    out.width = cursor;
    out.ascend = ascend;
    out.descend = descend;
    out.outline_scale = os;
    out.font_spec = font_spec;
    return out;
}

TopoDS_Shape faces_of(const Layout& layout, const gp_Pnt& origin, const gp_Dir& x, const gp_Dir& y,
                      const std::string& halign, const std::string& valign) {
    double xmin = 1e300, ymin = 1e300, xmax = -1e300, ymax = -1e300;
    bool have_bb = false;
    for (const auto& g : layout.glyphs) {
        for (const auto& lp : g.loops) {
            for (const auto& p : lp) {
                have_bb = true;
                xmin = std::min(xmin, p.X());
                xmax = std::max(xmax, p.X());
                ymin = std::min(ymin, p.Y());
                ymax = std::max(ymax, p.Y());
            }
        }
    }
    double dx = 0.0, dy = 0.0;
    if (halign == "center")
        dx = -0.5 * layout.width;
    else if (halign == "right")
        dx = -layout.width;
    if (valign == "top")
        dy = have_bb ? -ymax : -layout.ascend;
    else if (valign == "center")
        dy = have_bb ? -0.5 * (ymin + ymax) : (layout.descend - layout.ascend) * 0.5;
    else if (valign == "bottom")
        dy = have_bb ? -ymin : layout.descend;
    const gp_Pnt o = origin.Translated(gp_Vec(x) * dx + gp_Vec(y) * dy);
    auto map_pt = [&](const gp_Pnt& p) {
        return o.Translated(gp_Vec(x) * p.X() + gp_Vec(y) * p.Y());
    };
    std::vector<TopoDS_Shape> parts;
    FontBlob& font = pick_font(layout.font_spec);
    double cursor = 0.0;
    const bool used_cache = font.ok && layout.outline_scale > 1e-18;
    for (const auto& g : layout.glyphs) {
        std::vector<std::vector<gp_Pnt>> mapped;
        if (used_cache && g.glyph != 0) {
            auto local = contours_of(font, g.glyph, 1.0, 0.0, 0.0);
            mapped.reserve(local.size());
            const double s = layout.outline_scale;
            for (const auto& lp : local) {
                std::vector<gp_Pnt> m;
                m.reserve(lp.size());
                for (const auto& p : lp) {
                    m.push_back(o.Translated(gp_Vec(x) * (p.X() * s + cursor) +
                                             gp_Vec(y) * (p.Y() * s)));
                }
                if (m.size() >= 3) mapped.push_back(std::move(m));
            }
        } else if (!g.loops.empty()) {
            mapped.reserve(g.loops.size());
            for (const auto& lp : g.loops) {
                std::vector<gp_Pnt> m;
                m.reserve(lp.size());
                for (const auto& p : lp) m.push_back(map_pt(p));
                mapped.push_back(std::move(m));
            }
        }
        cursor += g.advance;
        if (mapped.empty()) continue;
        TopoDS_Shape f = glyph_faces(mapped);
        if (!f.IsNull()) parts.push_back(f);
    }
    if (parts.empty()) return {};
    if (parts.size() == 1) return parts[0];
    BRep_Builder bb;
    TopoDS_Compound c;
    bb.MakeCompound(c);
    for (const auto& p : parts) bb.Add(c, p);
    return c;
}

}  // namespace sx::ttf
