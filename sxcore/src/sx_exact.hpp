#pragma once
// GDExtension facade over sx::parse_exact. One parser for fields and CommandBus.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>

namespace sx_godot {

class SxExact : public godot::RefCounted {
    GDCLASS(SxExact, godot::RefCounted)

public:
    SxExact() = default;
    ~SxExact() override = default;

    static godot::Dictionary parse(const godot::String& text, const godot::Dictionary& vars,
                                   const godot::String& kind);

protected:
    static void _bind_methods();
};

}  // namespace sx_godot
