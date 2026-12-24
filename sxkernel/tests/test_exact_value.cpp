#include <catch.hpp>
#include <cstring>
#include <string>

#include "sx/exact_value.hpp"
#include "sx/variables.hpp"

using namespace sx;

static void require_bits(double got, double want, const char* label) {
    INFO(label << " got=" << got << " want=" << want);
    REQUIRE(std::memcmp(&got, &want, sizeof(double)) == 0);
}

TEST_CASE("exact_value: decimals bit-equal to stod", "[exact_value]") {
    for (const char* t : {"9.525", "12.34", "1.2", "2.54"}) {
        auto r = parse_exact(t, {}, ExactKind::Length);
        REQUIRE(r.ok);
        require_bits(r.value, std::stod(t), t);
        REQUIRE(r.text == t);
    }
}

TEST_CASE("exact_value: inch fractions to millimetres, bit-equal", "[exact_value]") {
    auto a = parse_exact("3/8 in", {}, ExactKind::Length);
    REQUIRE(a.ok);
    require_bits(a.value, (3.0 / 8.0) * kMmPerInch, "3/8 in");
    REQUIRE(a.value == Approx(9.525));

    auto b = parse_exact("1/32 in", {}, ExactKind::Length);
    REQUIRE(b.ok);
    require_bits(b.value, (1.0 / 32.0) * kMmPerInch, "1/32 in");
    REQUIRE(b.value == Approx(0.79375));

    auto c = parse_exact("1 1/2 in", {}, ExactKind::Length);
    REQUIRE(c.ok);
    require_bits(c.value, 1.5 * kMmPerInch, "1 1/2 in");
    REQUIRE(c.value == Approx(38.1));

    auto d = parse_exact("3/8in", {}, ExactKind::Length);
    REQUIRE(d.ok);
    require_bits(d.value, (3.0 / 8.0) * kMmPerInch, "3/8in");

    auto e = parse_exact("3/8\"", {}, ExactKind::Length);
    REQUIRE(e.ok);
    require_bits(e.value, (3.0 / 8.0) * kMmPerInch, "3/8\"");
}

TEST_CASE("exact_value: mm with and without space", "[exact_value]") {
    auto a = parse_exact("12.34 mm", {}, ExactKind::Length);
    REQUIRE(a.ok);
    require_bits(a.value, std::stod("12.34"), "12.34 mm");
    auto b = parse_exact("12.34mm", {}, ExactKind::Length);
    REQUIRE(b.ok);
    require_bits(b.value, std::stod("12.34"), "12.34mm");
}

TEST_CASE("exact_value: math and variables", "[exact_value]") {
    std::map<std::string, double> env{{"nozzle", 0.4}, {"jaw_af", 10.0}, {"clearance", 0.2}};
    auto a = parse_exact("3*nozzle", env, ExactKind::Length);
    REQUIRE(a.ok);
    require_bits(a.value, 3.0 * 0.4, "3*nozzle");

    auto b = parse_exact("jaw_af+clearance", env, ExactKind::Length);
    REQUIRE(b.ok);
    require_bits(b.value, 10.0 + 0.2, "jaw_af+clearance");

    REQUIRE(eval_expression("2+3*4", {}) == Approx(14.0));
    REQUIRE(eval_expression("(2+3)*4", {}) == Approx(20.0));
}

TEST_CASE("exact_value: bad input is an error, not a rounded number", "[exact_value]") {
    auto a = parse_exact("3/", {}, ExactKind::Length);
    REQUIRE_FALSE(a.ok);
    REQUIRE(a.error.find("incomplete") != std::string::npos);

    auto b = parse_exact("abc", {}, ExactKind::Length);
    REQUIRE_FALSE(b.ok);
    REQUIRE(b.error.find("unknown variable") != std::string::npos);

    auto c = parse_exact("", {}, ExactKind::Length);
    REQUIRE_FALSE(c.ok);
}

TEST_CASE("exact_value: num_param accepts fractions and units", "[exact_value]") {
    std::map<std::string, double> env{};
    nlohmann::json p = {{"distance", "3/8 in"}, {"depth", "12.34"}};
    require_bits(num_param(p, "distance", 0.0, env), (3.0 / 8.0) * kMmPerInch, "num_param 3/8 in");
    require_bits(num_param(p, "depth", 0.0, env), std::stod("12.34"), "num_param 12.34");
}

TEST_CASE("exact_value: angle degrees", "[exact_value]") {
    auto a = parse_exact("1.25", {}, ExactKind::Angle);
    REQUIRE(a.ok);
    require_bits(a.value, std::stod("1.25"), "1.25 deg");
    auto b = parse_exact("51.428571 deg", {}, ExactKind::Angle);
    REQUIRE(b.ok);
    require_bits(b.value, std::stod("51.428571"), "51.428571 deg");
}
