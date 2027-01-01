#pragma once
// Internal OpenSCAD AST used by parse / minkowski-lower / emit.

#include <nlohmann/json.hpp>

#include <map>
#include <string>
#include <vector>

namespace sx::oscad {

using json = nlohmann::json;

enum class Kind {
    Empty,
    Group,
    Cube,
    Cylinder,
    Sphere,
    Square,
    Circle,
    Polygon,
    Polyhedron,
    Text,
    Union,
    Difference,
    Intersection,
    Minkowski,
    Hull,
    Translate,
    Rotate,
    Scale,
    Mirror,
    Multmatrix,
    Color,
    Offset,
    LinearExtrude,
    RotateExtrude,
    Projection,
    Resize,
    If,
    For,
    ModuleCall,
    Let,
    Assign,
};

inline const char* kind_name(Kind k) {
    switch (k) {
        case Kind::Empty:
            return "empty";
        case Kind::Group:
            return "group";
        case Kind::Cube:
            return "cube";
        case Kind::Cylinder:
            return "cylinder";
        case Kind::Sphere:
            return "sphere";
        case Kind::Square:
            return "square";
        case Kind::Circle:
            return "circle";
        case Kind::Polygon:
            return "polygon";
        case Kind::Polyhedron:
            return "polyhedron";
        case Kind::Text:
            return "text";
        case Kind::Union:
            return "union";
        case Kind::Difference:
            return "difference";
        case Kind::Intersection:
            return "intersection";
        case Kind::Minkowski:
            return "minkowski";
        case Kind::Hull:
            return "hull";
        case Kind::Translate:
            return "translate";
        case Kind::Rotate:
            return "rotate";
        case Kind::Scale:
            return "scale";
        case Kind::Mirror:
            return "mirror";
        case Kind::Multmatrix:
            return "multmatrix";
        case Kind::Color:
            return "color";
        case Kind::Offset:
            return "offset";
        case Kind::LinearExtrude:
            return "linear_extrude";
        case Kind::RotateExtrude:
            return "rotate_extrude";
        case Kind::Projection:
            return "projection";
        case Kind::Resize:
            return "resize";
        case Kind::If:
            return "if";
        case Kind::For:
            return "for";
        case Kind::ModuleCall:
            return "module_call";
        case Kind::Let:
            return "let";
        case Kind::Assign:
            return "assign";
    }
    return "empty";
}

inline Kind kind_from(const std::string& s) {
    if (s == "cube") return Kind::Cube;
    if (s == "cylinder") return Kind::Cylinder;
    if (s == "sphere") return Kind::Sphere;
    if (s == "square") return Kind::Square;
    if (s == "circle") return Kind::Circle;
    if (s == "polygon") return Kind::Polygon;
    if (s == "polyhedron") return Kind::Polyhedron;
    if (s == "text") return Kind::Text;
    if (s == "union") return Kind::Union;
    if (s == "difference") return Kind::Difference;
    if (s == "intersection") return Kind::Intersection;
    if (s == "minkowski") return Kind::Minkowski;
    if (s == "hull") return Kind::Hull;
    if (s == "translate") return Kind::Translate;
    if (s == "rotate") return Kind::Rotate;
    if (s == "scale") return Kind::Scale;
    if (s == "mirror") return Kind::Mirror;
    if (s == "multmatrix") return Kind::Multmatrix;
    if (s == "color") return Kind::Color;
    if (s == "offset") return Kind::Offset;
    if (s == "linear_extrude") return Kind::LinearExtrude;
    if (s == "rotate_extrude") return Kind::RotateExtrude;
    if (s == "projection") return Kind::Projection;
    if (s == "resize") return Kind::Resize;
    if (s == "if") return Kind::If;
    if (s == "for" || s == "intersection_for") return Kind::For;
    if (s == "group" || s == "render") return Kind::Group;
    if (s == "let") return Kind::Let;
    return Kind::ModuleCall;
}

struct Node {
    Kind kind = Kind::Empty;
    std::string name;  // module call name
    json args = json::object();
    std::vector<Node> children;
    std::string condition;  // if
    std::string var;        // for
    json range = json::object();
    int line = 0;
    bool lowered = false;
    bool root = false;  // OpenSCAD `!` modifier: isolate as CSG root
    std::string lower_tier;
};

struct CustomizerVar {
    std::string name;
    std::string expr;
    std::string comment;
    json meta = json::object();  // min, max, step, choices, label
    bool is_string = false;
    std::string string_value;
    json value = nullptr;  // string / array literals substituted at flatten
};

struct FunctionDef {
    std::string name;
    std::vector<std::string> params;
    std::string expr;
    json ast;
    int line = 0;
    bool recursive = false;
};

struct ModuleDef {
    std::string name;
    std::vector<std::pair<std::string, json>> params;  // name -> default expr/json
    std::vector<Node> body;
    int line = 0;
    std::vector<ModuleDef> locals;
    std::vector<FunctionDef> local_fns;
};

struct Script {
    std::vector<CustomizerVar> variables;
    std::vector<ModuleDef> modules;
    std::vector<FunctionDef> functions;
    std::vector<Node> body;
    std::vector<std::string> warnings;
};

struct ParseResult {
    bool ok = false;
    std::string error;
    int line = 0;
    Script script;
};

ParseResult parse_openscad(const std::string& src, const std::string& path = {});

// Inline modules / non-recursive functions. Mutates script.body.
void flatten_modules(Script& script);

struct LowerResult {
    int seen = 0;
    int lowered = 0;
    int diagnostic = 0;
    std::vector<std::string> tiers;
    std::vector<std::string> warnings;
};

LowerResult lower_minkowski(std::vector<Node>& nodes);

std::vector<json> emit_features(const std::vector<Node>& nodes);

// Flatten an AST expr (number / {op,a,b} / {id} / array) to a P30c formula.
std::string formula_of(const json& j);
// Number stays a JSON number; anything else becomes "=" + formula.
json as_param(const json& j);

}  // namespace sx::oscad
