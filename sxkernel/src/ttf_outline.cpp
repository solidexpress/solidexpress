#include "ttf_outline.hpp"

#include "features/ops.hpp"

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb/stb_truetype.h"

#include <BRep_Builder.hxx>
#include <TopoDS_Compound.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <vector>

namespace sx::ttf {
namespace {

struct FontBlob {
    std::vector<unsigned char> bytes;
    stbtt_fontinfo info{};
    bool ok = false;
    int units_per_em = 2048;
    bool bold = false;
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

const FontBlob& pick_font(const std::string& spec) {
    try_load_pair();
    if (wants_bold(spec) && g_bold.ok) return g_bold;
    return g_regular;
}

gp_Pnt qbez(const gp_Pnt& a, const gp_Pnt& c, const gp_Pnt& b, double t) {
    const double u = 1.0 - t;
    return gp_Pnt(u * u * a.X() + 2 * u * t * c.X() + t * t * b.X(),
                  u * u * a.Y() + 2 * u * t * c.Y() + t * t * b.Y(), 0);
}

std::vector<std::vector<gp_Pnt>> contours_of(const FontBlob& font, int glyph, double scale,
                                             double x0, double y0) {
    std::vector<std::vector<gp_Pnt>> loops;
    stbtt_vertex* verts = nullptr;
    const int n = stbtt_GetGlyphShape(&font.info, glyph, &verts);
    if (n <= 0 || !verts) return loops;
    std::vector<gp_Pnt> cur;
    auto add = [&](double x, double y) {
        gp_Pnt p(x0 + x * scale, y0 + y * scale, 0);
        if (!cur.empty()) {
            const double dx = p.X() - cur.back().X();
            const double dy = p.Y() - cur.back().Y();
            if (dx * dx + dy * dy < 1e-14) return; // 1e-8 mm after scale
        }
        cur.push_back(p);
    };
    gp_Pnt from(0, 0, 0);
    constexpr int kBez = 8;
    for (int i = 0; i < n; ++i) {
        const stbtt_vertex& v = verts[i];
        if (v.type == STBTT_vmove) {
            if (cur.size() >= 3) loops.push_back(std::move(cur));
            cur.clear();
            add(v.x, v.y);
            from = gp_Pnt(v.x, v.y, 0);
        } else if (v.type == STBTT_vline) {
            add(v.x, v.y);
            from = gp_Pnt(v.x, v.y, 0);
        } else if (v.type == STBTT_vcurve) {
            gp_Pnt ctrl(v.cx, v.cy, 0);
            gp_Pnt to(v.x, v.y, 0);
            for (int s = 1; s <= kBez; ++s) {
                const double t = static_cast<double>(s) / static_cast<double>(kBez);
                gp_Pnt p = qbez(from, ctrl, to, t);
                add(p.X(), p.Y());
            }
            from = to;
        } else if (v.type == STBTT_vcubic) {
            gp_Pnt c1(v.cx, v.cy, 0), c2(v.cx1, v.cy1, 0), to(v.x, v.y, 0);
            for (int s = 1; s <= kBez; ++s) {
                const double t = static_cast<double>(s) / static_cast<double>(kBez);
                const double u = 1.0 - t;
                gp_Pnt p(u * u * u * from.X() + 3 * u * u * t * c1.X() + 3 * u * t * t * c2.X() + t * t * t * to.X(),
                         u * u * u * from.Y() + 3 * u * u * t * c1.Y() + 3 * u * t * t * c2.Y() + t * t * t * to.Y(),
                         0);
                add(p.X(), p.Y());
            }
            from = to;
        }
    }
    if (cur.size() >= 3) loops.push_back(std::move(cur));
    stbtt_FreeShape(&font.info, verts);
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
    const FontBlob& font = pick_font(font_spec);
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
        if (cp != ' ' && gi != 0) {
            g.loops = contours_of(font, gi, os, cursor, 0.0);
        }
        cursor += g.advance;
        out.glyphs.push_back(std::move(g));
    }
    out.width = cursor;
    out.ascend = ascend;
    out.descend = descend;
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
    for (const auto& g : layout.glyphs) {
        if (g.loops.empty()) continue;
        std::vector<std::vector<gp_Pnt>> mapped;
        mapped.reserve(g.loops.size());
        for (const auto& lp : g.loops) {
            std::vector<gp_Pnt> m;
            m.reserve(lp.size());
            for (const auto& p : lp) m.push_back(map_pt(p));
            mapped.push_back(std::move(m));
        }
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
