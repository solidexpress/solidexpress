#include "sx/exact_value.hpp"

#include <cctype>
#include <cmath>
#include <functional>
#include <stdexcept>

namespace sx {
namespace {

using Lookup = std::function<double(const std::string&)>;

bool is_ident_start(unsigned char c) {
    return std::isalpha(c) || c == '_';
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

    double parse() {
        skip();
        if (i >= s.size()) error("empty input");
        double v = expr();
        std::string u = try_unit();
        if (!u.empty()) v = apply_unit(v, u);
        skip();
        if (i != s.size()) error("unexpected trailing input");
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
            } else
                break;
        }
        std::string u = try_unit();
        return apply_unit(v, u);
    }

    double factor() {
        skip();
        if (i < s.size() && s[i] == '-') {
            ++i;
            return -factor();
        }
        if (i < s.size() && s[i] == '+') {
            ++i;
            return factor();
        }
        return primary();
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
            double v = expr();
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
            return lookup(s.substr(start, i - start));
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
