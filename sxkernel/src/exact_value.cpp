#include "sx/exact_value.hpp"

#include <cctype>
#include <cmath>
#include <functional>
#include <limits>
#include <stdexcept>
#include <vector>

namespace sx {
namespace {

using Lookup = std::function<double(const std::string&)>;

bool is_ident_start(unsigned char c) {
    return std::isalpha(c) || c == '_' || c == '$';
}

bool is_ident_cont(unsigned char c) {
    return std::isalnum(c) || c == '_';
}

struct Parser {
    const std::string& s;
    Lookup lookup;
    ExactKind kind;
    size_t i = 0;
    bool saw_length_unit = false;
    bool saw_angle_unit = false;

    Parser(const std::string& expr, Lookup lu, ExactKind k)
        : s(expr), lookup(std::move(lu)), kind(k) {}

    void skip() {
        while (i < s.size() && std::isspace(static_cast<unsigned char>(s[i]))) ++i;
    }

    [[noreturn]] void error(const std::string& msg) const {
        throw std::runtime_error(msg);
    }

    bool starts_with(const char* w) const {
        size_t n = 0;
        while (w[n]) ++n;
        if (i + n > s.size()) return false;
        for (size_t k = 0; k < n; ++k) {
            if (s[i + k] != w[k]) return false;
        }
        if (i + n < s.size() && is_ident_cont(static_cast<unsigned char>(s[i + n])))
            return false;
        return true;
    }

    // Returns "mm", "in", "deg", "rad", or empty.
    std::string try_unit() {
        skip();
        if (i >= s.size()) return {};
        if (s[i] == '"') {
            ++i;
            return "in";
        }
        if (s[i] == static_cast<char>(0xC2) && i + 1 < s.size() &&
            static_cast<unsigned char>(s[i + 1]) == 0xB0) {
            // UTF-8 degree sign.
            i += 2;
            return "deg";
        }
        if (starts_with("millimeters") || starts_with("millimeter") || starts_with("mm")) {
            if (starts_with("millimeters"))
                i += 11;
            else if (starts_with("millimeter"))
                i += 10;
            else
                i += 2;
            return "mm";
        }
        if (starts_with("inches") || starts_with("inch") || starts_with("in")) {
            if (starts_with("inches"))
                i += 6;
            else if (starts_with("inch"))
                i += 4;
            else
                i += 2;
            return "in";
        }
        if (starts_with("degrees") || starts_with("degree") || starts_with("deg")) {
            if (starts_with("degrees"))
                i += 7;
            else if (starts_with("degree"))
                i += 6;
            else
                i += 3;
            return "deg";
        }
        if (starts_with("radians") || starts_with("radian") || starts_with("rad")) {
            if (starts_with("radians"))
                i += 7;
            else if (starts_with("radian"))
                i += 6;
            else
                i += 3;
            return "rad";
        }
        return {};
    }

    double apply_unit(double v, const std::string& unit) {
        if (unit.empty()) return v;
        if (unit == "mm" || unit == "in") {
            if (kind == ExactKind::Angle) error("unit '" + unit + "' is not an angle");
            saw_length_unit = true;
            if (unit == "in") return v * kMmPerInch;
            return v;
        }
        if (unit == "deg" || unit == "rad") {
            if (kind == ExactKind::Length) error("unit '" + unit + "' is not a length");
            saw_angle_unit = true;
            if (unit == "rad") return v * (180.0 / 3.14159265358979323846);
            return v;
        }
        error("unknown unit");
    }

    static bool truthy(double x) { return !std::isnan(x) && x != 0.0; }

    static double eq_undef(double a, double b) {
        const bool ua = std::isnan(a);
        const bool ub = std::isnan(b);
        if (ua || ub) return (ua && ub) ? 1.0 : 0.0;
        return a == b ? 1.0 : 0.0;
    }

    double call_fn(const std::string& name, const std::vector<double>& a) {
        auto need = [&](size_t n) {
            if (a.size() < n) error(name + ": too few arguments");
        };
        const double deg = 3.14159265358979323846 / 180.0;
        if (name == "sin") {
            need(1);
            return std::sin(a[0] * deg);
        }
        if (name == "cos") {
            need(1);
            return std::cos(a[0] * deg);
        }
        if (name == "tan") {
            need(1);
            return std::tan(a[0] * deg);
        }
        if (name == "asin") {
            need(1);
            return std::asin(a[0]) / deg;
        }
        if (name == "acos") {
            need(1);
            return std::acos(a[0]) / deg;
        }
        if (name == "atan") {
            need(1);
            return std::atan(a[0]) / deg;
        }
        if (name == "atan2") {
            need(2);
            return std::atan2(a[0], a[1]) / deg;
        }
        if (name == "abs") {
            need(1);
            return std::fabs(a[0]);
        }
        if (name == "sign") {
            need(1);
            return a[0] < 0 ? -1.0 : (a[0] > 0 ? 1.0 : 0.0);
        }
        if (name == "floor") {
            need(1);
            return std::floor(a[0]);
        }
        if (name == "ceil") {
            need(1);
            return std::ceil(a[0]);
        }
        if (name == "round") {
            need(1);
            return std::round(a[0]);
        }
        if (name == "sqrt") {
            need(1);
            return std::sqrt(a[0]);
        }
        if (name == "pow") {
            need(2);
            return std::pow(a[0], a[1]);
        }
        if (name == "exp") {
            need(1);
            return std::exp(a[0]);
        }
        if (name == "ln" || name == "log") {
            need(1);
            return std::log(a[0]);
        }
        if (name == "log10") {
            need(1);
            return std::log10(a[0]);
        }
        if (name == "hypot") {
            need(2);
            return std::hypot(a[0], a[1]);
        }
        if (name == "min") {
            if (a.empty()) error("min: too few arguments");
            double m = a[0];
            for (size_t k = 1; k < a.size(); ++k) m = std::min(m, a[k]);
            return m;
        }
        if (name == "max") {
            if (a.empty()) error("max: too few arguments");
            double m = a[0];
            for (size_t k = 1; k < a.size(); ++k) m = std::max(m, a[k]);
            return m;
        }
        if (name == "len") {
            return static_cast<double>(a.size());
        }
        error("unknown function: " + name);
    }

    double parse() {
        skip();
        if (i >= s.size()) error("empty input");
        double v = ternary();
        std::string u = try_unit();
        if (!u.empty()) v = apply_unit(v, u);
        skip();
        if (i != s.size()) error("unexpected trailing input");
        return v;
    }

    bool match_op(const char* op) {
        skip();
        size_t n = 0;
        while (op[n]) ++n;
        if (i + n > s.size()) return false;
        for (size_t k = 0; k < n; ++k) {
            if (s[i + k] != op[k]) return false;
        }
        i += n;
        return true;
    }

    double ternary() {
        double c = or_expr();
        skip();
        if (i < s.size() && s[i] == '?') {
            ++i;
            double a = ternary();
            skip();
            if (i >= s.size() || s[i] != ':') error("expected ':'");
            ++i;
            double b = ternary();
            return truthy(c) ? a : b;
        }
        return c;
    }

    double or_expr() {
        double v = and_expr();
        for (;;) {
            size_t save = i;
            if (!match_op("||")) {
                i = save;
                break;
            }
            double r = and_expr();
            v = (truthy(v) || truthy(r)) ? 1.0 : 0.0;
        }
        return v;
    }

    double and_expr() {
        double v = cmp();
        for (;;) {
            size_t save = i;
            if (!match_op("&&")) {
                i = save;
                break;
            }
            double r = cmp();
            v = (truthy(v) && truthy(r)) ? 1.0 : 0.0;
        }
        return v;
    }

    double cmp() {
        double v = expr();
        skip();
        if (i + 1 < s.size() && s[i] == '=' && s[i + 1] == '=') {
            i += 2;
            return eq_undef(v, expr());
        }
        if (i + 1 < s.size() && s[i] == '!' && s[i + 1] == '=') {
            i += 2;
            return eq_undef(v, expr()) == 0.0 ? 1.0 : 0.0;
        }
        if (i + 1 < s.size() && s[i] == '<' && s[i + 1] == '=') {
            i += 2;
            return v <= expr() ? 1.0 : 0.0;
        }
        if (i + 1 < s.size() && s[i] == '>' && s[i + 1] == '=') {
            i += 2;
            return v >= expr() ? 1.0 : 0.0;
        }
        if (i < s.size() && s[i] == '<') {
            ++i;
            return v < expr() ? 1.0 : 0.0;
        }
        if (i < s.size() && s[i] == '>') {
            ++i;
            return v > expr() ? 1.0 : 0.0;
        }
        return v;
    }

    double expr() {
        double v = term();
        for (;;) {
            skip();
            if (i < s.size() && s[i] == '+') {
                ++i;
                v += term();
            } else if (i < s.size() && s[i] == '-') {
                ++i;
                v -= term();
            } else
                break;
        }
        return v;
    }

    double term() {
        // Glued units bind to the whole product/quotient: "3/8in" is (3/8) in,
        // not 3/(8 in).
        double v = factor();
        for (;;) {
            skip();
            if (i < s.size() && s[i] == '*') {
                ++i;
                v *= factor();
            } else if (i < s.size() && s[i] == '/') {
                ++i;
                if (i >= s.size()) error("incomplete fraction");
                double d = factor();
                if (d == 0.0) error("division by zero");
                v /= d;
            } else if (i < s.size() && s[i] == '%') {
                ++i;
                double d = factor();
                if (d == 0.0) error("division by zero");
                v = std::fmod(v, d);
            } else
                break;
        }
        std::string u = try_unit();
        return apply_unit(v, u);
    }

    double factor() {
        skip();
        if (i < s.size() && s[i] == '!') {
            ++i;
            return truthy(factor()) ? 0.0 : 1.0;
        }
        if (i < s.size() && s[i] == '-') {
            ++i;
            return -factor();
        }
        if (i < s.size() && s[i] == '+') {
            ++i;
            return factor();
        }
        double v = primary();
        skip();
        if (i < s.size() && s[i] == '^') {
            ++i;
            v = std::pow(v, factor());
        }
        return v;
    }

    double number_token() {
        size_t start = i;
        bool saw_digit = false;
        bool saw_dot = false;
        while (i < s.size()) {
            unsigned char c = static_cast<unsigned char>(s[i]);
            if (std::isdigit(c)) {
                saw_digit = true;
                ++i;
            } else if (c == '.' && !saw_dot) {
                saw_dot = true;
                ++i;
            } else
                break;
        }
        if (!saw_digit) error("invalid number");
        try {
            return std::stod(s.substr(start, i - start));
        } catch (...) {
            error("invalid number");
        }
    }

    // Integer + space + fraction, e.g. "1 1/2". Requires a space.
    bool try_mixed(double whole, double& out) {
        if (i >= s.size() || !std::isspace(static_cast<unsigned char>(s[i]))) return false;
        size_t save = i;
        skip();
        if (i >= s.size() || !std::isdigit(static_cast<unsigned char>(s[i]))) {
            i = save;
            return false;
        }
        size_t num_start = i;
        while (i < s.size() && std::isdigit(static_cast<unsigned char>(s[i]))) ++i;
        if (i >= s.size() || s[i] != '/') {
            i = save;
            return false;
        }
        ++i;
        if (i >= s.size() || !std::isdigit(static_cast<unsigned char>(s[i]))) error("incomplete fraction");
        size_t den_start = i;
        while (i < s.size() && std::isdigit(static_cast<unsigned char>(s[i]))) ++i;
        double num = std::stod(s.substr(num_start, den_start - 1 - num_start));
        double den = std::stod(s.substr(den_start, i - den_start));
        if (den == 0.0) error("division by zero");
        out = whole + num / den;
        return true;
    }

    double primary() {
        skip();
        if (i >= s.size()) error("unexpected end of expression");

        if (s[i] == '(') {
            ++i;
            double v = ternary();
            skip();
            if (i >= s.size() || s[i] != ')') error("expected ')'");
            ++i;
            std::string u = try_unit();
            return apply_unit(v, u);
        }

        if (std::isdigit(static_cast<unsigned char>(s[i])) || s[i] == '.') {
            size_t num_begin = i;
            double v = number_token();
            bool integer = true;
            for (size_t k = num_begin; k < i; ++k) {
                if (s[k] == '.') integer = false;
            }
            if (integer) {
                double mixed = 0.0;
                if (try_mixed(v, mixed)) v = mixed;
            }
            return v;
        }

        if (is_ident_start(static_cast<unsigned char>(s[i]))) {
            size_t start = i;
            ++i;
            while (i < s.size() && is_ident_cont(static_cast<unsigned char>(s[i]))) ++i;
            while (i < s.size() && s[i] == '.' && i + 1 < s.size() &&
                   is_ident_start(static_cast<unsigned char>(s[i + 1]))) {
                ++i;
                while (i < s.size() && is_ident_cont(static_cast<unsigned char>(s[i]))) ++i;
            }
            const std::string name = s.substr(start, i - start);
            skip();
            if (i < s.size() && s[i] == '(') {
                ++i;
                std::vector<double> args;
                skip();
                if (i < s.size() && s[i] != ')') {
                    args.push_back(ternary());
                    for (;;) {
                        skip();
                        if (i < s.size() && s[i] == ',') {
                            ++i;
                            args.push_back(ternary());
                        } else
                            break;
                    }
                }
                skip();
                if (i >= s.size() || s[i] != ')') error("expected ')'");
                ++i;
                return call_fn(name, args);
            }
            if (name == "true" || name == "PI" || name == "pi") {
                if (name == "true") return 1.0;
                return 3.14159265358979323846;
            }
            if (name == "false") return 0.0;
            if (name == "undef") return std::numeric_limits<double>::quiet_NaN();
            return lookup(name);
        }

        error("unexpected character");
    }
};

std::string trim_copy(const std::string& in) {
    size_t a = 0;
    while (a < in.size() && std::isspace(static_cast<unsigned char>(in[a]))) ++a;
    size_t b = in.size();
    while (b > a && std::isspace(static_cast<unsigned char>(in[b - 1]))) --b;
    return in.substr(a, b - a);
}

}  // namespace

double eval_exact_expr(const std::string& expr, const std::function<double(const std::string&)>& lookup,
                      ExactKind kind) {
    std::string text = trim_copy(expr);
    Parser p(text, lookup, kind);
    double v = p.parse();
    // Preserve NaN so OpenSCAD `undef` stays distinguishable in `==` / `&&`.
    if (std::isnan(v)) return v;
    if (!std::isfinite(v)) throw std::runtime_error("not a finite number");
    return v;
}

ExactValue parse_exact(const std::string& text, const std::map<std::string, double>& env,
                       ExactKind kind) {
    ExactValue out;
    out.text = trim_copy(text);
    try {
        Parser p(out.text, [&](const std::string& name) -> double {
            auto it = env.find(name);
            if (it == env.end())
                throw std::runtime_error("unknown variable: " + name);
            return it->second;
        }, kind);
        out.value = p.parse();
        if (std::isnan(out.value)) out.value = 0.0;
        if (!std::isfinite(out.value)) {
            out.error = "not a finite number";
            return out;
        }
        out.ok = true;
        if (p.saw_length_unit)
            out.unit = "mm";
        else if (p.saw_angle_unit)
            out.unit = "deg";
        else if (kind == ExactKind::Length)
            out.unit = "mm";
        else if (kind == ExactKind::Angle)
            out.unit = "deg";
        return out;
    } catch (const std::exception& ex) {
        out.error = ex.what();
        return out;
    }
}

}  // namespace sx
