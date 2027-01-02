#pragma once
// Self-contained TrueType outline helper for OpenSCAD 2D text().
// Header-only stb_truetype parser, no extra CMake/system font libraries.

#include <string>
#include <vector>

#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <TopoDS_Shape.hxx>

namespace sx::ttf {

struct GlyphLoops {
    // Closed polylines in the glyph's local XY (already scaled + advanced).
    std::vector<std::vector<gp_Pnt>> loops;
    double advance = 0.0;
    int glyph = 0;
};

struct Layout {
    std::vector<GlyphLoops> glyphs;
    double width = 0.0;
    double ascend = 0.0;
    double descend = 0.0;
    double outline_scale = 1.0;
    std::string font_spec;
};

// Load Liberation Sans (or Arial/Helvetica fallback). Empty path uses
// system lookup. Returns false when no TTF is available (caller falls back).
bool load_font(const std::string& font_spec);

// OpenSCAD 2021.01 FreetypeRenderer metrics: size * (100/72) / em for
// outlines, advances divided by an extra 1.024 (the historic 1000/1024
// unscale). valign uses glyph bbox ascend/descend.
Layout layout_text(const std::string& text, double size, double spacing,
                   const std::string& font_spec);

// Planar faces at `origin` with `x`/`y` axes. Glyphs with holes become a
// single face (outer wire + reversed inner wires).
TopoDS_Shape faces_of(const Layout& layout, const gp_Pnt& origin, const gp_Dir& x,
                      const gp_Dir& y, const std::string& halign,
                      const std::string& valign);

}  // namespace sx::ttf
