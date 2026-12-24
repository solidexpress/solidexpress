#pragma once
// One typed-number parser: decimals, mm/in, fractions, mixed numbers, math,
// and document variables. Canonical length is millimetres. Never rounds.

#include <functional>
#include <map>
#include <string>

namespace sx {

enum class ExactKind { Length, Angle, Scalar };

struct ExactValue {
    bool ok = false;
    double value = 0.0;
    std::string unit;
    std::string text;
    std::string error;
};

inline constexpr double kMmPerInch = 25.4;

// Parse `text` against already-resolved `env`. Length results are millimetres.
// Angle results are degrees unless the text names rad. Scalar does not convert
// a bare number; a length unit on the text still converts to millimetres.
ExactValue parse_exact(const std::string& text, const std::map<std::string, double>& env,
                       ExactKind kind = ExactKind::Length);

// Throws std::runtime_error on bad input. Used by VariableTable (nested lookup).
double eval_exact_expr(const std::string& expr,
                       const std::function<double(const std::string&)>& lookup,
                       ExactKind kind = ExactKind::Scalar);

}  // namespace sx
