#include "sx_exact.hpp"

#include "sx/exact_value.hpp"

#include <map>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>

using namespace godot;

namespace sx_godot {
namespace {

sx::ExactKind parse_kind(const String& kind) {
    const String k = kind.to_lower();
    if (k == "angle") return sx::ExactKind::Angle;
    if (k == "scalar") return sx::ExactKind::Scalar;
    return sx::ExactKind::Length;
}

std::map<std::string, double> env_from(const Dictionary& vars) {
    std::map<std::string, double> env;
    Array keys = vars.keys();
    for (int i = 0; i < keys.size(); ++i) {
        const String name = keys[i];
        env[std::string(name.utf8().get_data())] = double(vars[keys[i]]);
    }
    return env;
}

}  // namespace

Dictionary SxExact::parse(const String& text, const Dictionary& vars, const String& kind) {
    auto r = sx::parse_exact(std::string(text.utf8().get_data()), env_from(vars), parse_kind(kind));
    Dictionary d;
    d["ok"] = r.ok;
    d["value"] = r.value;
    PackedFloat64Array bits;
    bits.push_back(r.value);
    d["value64"] = bits;
    d["unit"] = String::utf8(r.unit.c_str());
    d["text"] = String::utf8(r.text.c_str());
    d["error"] = String::utf8(r.error.c_str());
    return d;
}

void SxExact::_bind_methods() {
    ClassDB::bind_static_method("SxExact", D_METHOD("parse", "text", "vars", "kind"),
                                &SxExact::parse);
}

}  // namespace sx_godot
