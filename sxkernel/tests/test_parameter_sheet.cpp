#include <catch.hpp>

#include "test_temp.hpp"

#include <cmath>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <string>
#ifdef __linux__
#include <unistd.h>
#endif

#include "sx/document.hpp"
#include "sx/features.hpp"
#include "sx/parameters.hpp"
#include "sx/shape_utils.hpp"
#include "sx/solver.hpp"
#include "sx/sxp.hpp"
#include "sx/variables.hpp"

using namespace sx;
using nlohmann::json;

namespace {

Feature make_box(double a, double b, double c, const std::string& ae = "") {
    Feature box;
    box.type = FeatureType::Primitive;
    box.params = {{"kind", "box"}, {"a", a}, {"b", b}, {"c", c}};
    if (!ae.empty()) box.params["a"] = ae;
    return box;
}

std::string cli_path() {
    namespace fs = std::filesystem;
#ifdef __linux__
    char buf[4096];
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n > 0) {
        buf[n] = 0;
        fs::path p(buf);
        auto cand = p.parent_path() / "sx_customize_cli";
        if (fs::exists(cand)) return cand.string();
    }
#endif
    if (const char* e = std::getenv("SX_CUSTOMIZE_CLI")) return e;
    return "sx_customize_cli";
}

}  // namespace

TEST_CASE("variable metadata round-trips in json", "[parameters][variables]") {
    VariableTable t;
    t.set("w", "20");
    VariableMeta m;
    m.label = "Width";
    m.description = "Plate width";
    m.group = "Size";
    m.unit = "mm";
    m.min = 5;
    m.max = 80;
    m.step = 1;
    m.choices = {10, 20, 40};
    m.exposed = true;
    REQUIRE(t.set_meta("w", m));
    auto j = t.to_json();
    REQUIRE(j["w"].is_object());
    REQUIRE(j["w"]["expr"] == "20");
    REQUIRE(j["w"]["label"] == "Width");
    auto r = VariableTable::from_json(j);
    REQUIRE(*r.get("w") == "20");
    REQUIRE(r.meta("w")->label == "Width");
    REQUIRE(r.meta("w")->min == Approx(5));
    auto old = VariableTable::from_json(json{{"h", "12"}});
    REQUIRE(*old.get("h") == "12");
}

TEST_CASE("driven expressions are read_only", "[parameters][variables]") {
    VariableTable t;
    t.set("w", "20");
    t.set("h", "w/2");
    REQUIRE_FALSE(t.expr_is_driven("w"));
    REQUIRE(t.expr_is_driven("h"));
}

TEST_CASE("formula cross-ref to feature params", "[parameters]") {
    Document doc;
    doc.graph().variables().set("half", "Primitive1.a / 2");
    Feature box = make_box(20, 10, 5);
    doc.graph().add(std::move(box));
    auto env = evaluate_all_parameters(doc.graph());
    REQUIRE(env["Primitive1.a"] == Approx(20));
    REQUIRE(env["half"] == Approx(10));
    auto recs = list_all_parameters(doc.graph());
    bool saw_model = false, saw_user = false;
    for (const auto& p : recs) {
        if (p.key == "Primitive1.a") saw_model = true;
        if (p.key == "half" && p.read_only) saw_user = true;
    }
    REQUIRE(saw_model);
    REQUIRE(saw_user);
}

TEST_CASE("cycle between user var and feature param is diagnosed", "[parameters]") {
    Document doc;
    doc.graph().variables().set("w", "Primitive1.a");
    Feature box = make_box(20, 10, 5, "=w");
    doc.graph().add(std::move(box));
    REQUIRE_THROWS_WITH(evaluate_all_parameters(doc.graph()), Catch::Matchers::Contains("cyclic"));
}

TEST_CASE("promote model param to user variable", "[parameters]") {
    Document doc;
    auto fid = doc.graph().add(make_box(20, 10, 5));
    REQUIRE(doc.graph().regenerate(doc));
    auto r = promote_to_variable(doc.graph(), "Primitive1.a", "width");
    REQUIRE(r.ok);
    REQUIRE(*doc.graph().variables().get("width") == "20");
    REQUIRE(doc.graph().feature(fid)->params["a"] == "=width");
    REQUIRE(doc.graph().regenerate(doc));
    doc.graph().variables().set("width", "30");
    REQUIRE(doc.graph().regenerate(doc));
    EntityId body = doc.graph().feature(fid)->output_body;
    REQUIRE(shape::volume(doc.body(body)->shape) == Approx(30 * 10 * 5));
}

TEST_CASE("inline model parameter edit rebuilds", "[parameters]") {
    Document doc;
    auto fid = doc.graph().add(make_box(20, 10, 5));
    REQUIRE(doc.graph().regenerate(doc));
    std::string err;
    REQUIRE(set_model_parameter(doc.graph(), "Primitive1.a", "40", &err));
    REQUIRE(doc.graph().regenerate(doc, &err));
    EntityId body = doc.graph().feature(fid)->output_body;
    REQUIRE(shape::volume(doc.body(body)->shape) == Approx(40 * 10 * 5));
}

TEST_CASE("configuration overrides validate in one call", "[parameters][configurations]") {
    Document doc;
    doc.graph().variables().set("w", "20");
    Document::Configuration c;
    c.name = "Large";
    c.overrides["w"] = "40";
    doc.restore_configuration(std::move(c), false);
    auto report = configurations_report(doc);
    REQUIRE(report["configurations"].size() == 1);
    REQUIRE(report["configurations"][0]["ok"] == true);
    REQUIRE(report["configurations"][0]["params"]["w"] == Approx(40));
}

TEST_CASE("apply_parameter_batch rejects out of bounds", "[parameters]") {
    Document doc;
    doc.graph().variables().set("w", "20");
    VariableMeta m;
    m.min = 10;
    m.max = 30;
    doc.graph().variables().set_meta("w", m);
    auto bad = apply_parameter_batch(doc, {{"w", "80"}}, false);
    REQUIRE_FALSE(bad.ok);
    REQUIRE(bad.exit_code == 2);
    auto ok = apply_parameter_batch(doc, {{"w", "25"}}, false);
    REQUIRE(ok.ok);
}

TEST_CASE("schema emit includes x-sx hints", "[parameters][schema]") {
    Document doc;
    doc.graph().variables().set("w", "20");
    VariableMeta m;
    m.label = "Width";
    m.unit = "mm";
    m.step = 0.5;
    m.group = "Size";
    doc.graph().variables().set_meta("w", m);
    auto schema = emit_customize_schema(doc);
    REQUIRE(schema["$schema"].get<std::string>().find("2020-12") != std::string::npos);
    REQUIRE(schema["properties"]["w"]["default"] == Approx(20));
    REQUIRE(schema["x-sx"]["params"]["w"]["label"] == "Width");
    REQUIRE(schema["x-sx"]["params"]["w"]["unit"] == "mm");
}

TEST_CASE("customize render writes stl and reports metrics", "[parameters][cli]") {
    Document doc;
    doc.graph().variables().set("w", "20");
    Feature box = make_box(20, 10, 5, "=w");
    auto fid = doc.graph().add(std::move(box));
    REQUIRE(doc.graph().regenerate(doc));
    (void)fid;
    sx::test::TmpFile sxp("sx_param_box.sxp");
    sx::test::TmpFile stl("sx_param_box.stl");
    std::string err;
    REQUIRE(save_sxp(doc, sxp.path, &err));
    Document loaded;
    REQUIRE(load_sxp(loaded, sxp.path, &err));
    auto rendered = customize_render(loaded, json{{"w", 30}}, stl.path);
    REQUIRE(rendered.exit_code == 0);
    REQUIRE(rendered.json["ok"] == true);
    REQUIRE(rendered.json["volume_mm3"] == Approx(30 * 10 * 5));
    REQUIRE(std::filesystem::exists(stl.path));
}

TEST_CASE("customize render rejects unknown and out-of-bounds json", "[parameters][cli]") {
    Document doc;
    doc.graph().variables().set("w", "20");
    VariableMeta m;
    m.min = 1;
    m.max = 50;
    doc.graph().variables().set_meta("w", m);
    auto r = customize_render(doc, json{{"nope", 1}}, "");
    REQUIRE(r.exit_code == 2);
    auto r2 = customize_render(doc, json{{"w", 999}}, "");
    REQUIRE(r2.exit_code == 2);
}

TEST_CASE("parameter-driven rebuild across constraint types", "[parameters][solver]") {
    auto solver = make_planegcs_backend();
    const double w0 = 20.0;
    const double w1 = w0 * 1.3;

    auto drive = [&](Sketch& sk, const EntityId& dim, const char* label) {
        REQUIRE(sk.set_constraint_expr(dim, "=w"));
        std::map<std::string, double> env{{"w", w0}};
        REQUIRE(sk.resolve_expressions(env));
        auto a = solver->solve(sk);
        REQUIRE(a.ok());
        env["w"] = w1;
        REQUIRE(sk.resolve_expressions(env));
        auto b = solver->solve(sk);
        INFO(label);
        REQUIRE(b.ok());
    };

    SECTION("Distance") {
        Sketch sk;
        auto l = sk.add_line(0, 0, 20, 0);
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident, {{o, PointRole::Self}, {l, PointRole::Start}});
        sk.add_constraint(ConstraintType::Horizontal, {{l, PointRole::Self}});
        auto d = sk.add_constraint(ConstraintType::Distance,
                                   {{l, PointRole::Start}, {l, PointRole::End}}, 20);
        drive(sk, d, "Distance");
        double dx = sk.param(sk.entity(l)->params[2]) - sk.param(sk.entity(l)->params[0]);
        REQUIRE(std::hypot(dx, 0.0) == Approx(w1).margin(0.05));
    }
    SECTION("Radius") {
        Sketch sk;
        auto c = sk.add_circle(0, 0, 10);
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident,
                          {{o, PointRole::Self}, {c, PointRole::Center}});
        auto d = sk.add_constraint(ConstraintType::Radius, {{c, PointRole::Self}}, 10);
        drive(sk, d, "Radius");
        REQUIRE(sk.param(sk.entity(c)->params[2]) == Approx(w1).margin(0.05));
    }
    SECTION("Diameter") {
        Sketch sk;
        auto c = sk.add_circle(0, 0, 10);
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident,
                          {{o, PointRole::Self}, {c, PointRole::Center}});
        auto d = sk.add_constraint(ConstraintType::Diameter, {{c, PointRole::Self}}, 20);
        REQUIRE(sk.set_constraint_expr(d, "=w"));
        std::map<std::string, double> env{{"w", 20.0}};
        REQUIRE(sk.resolve_expressions(env));
        REQUIRE(solver->solve(sk).ok());
        env["w"] = 26.0;
        REQUIRE(sk.resolve_expressions(env));
        REQUIRE(solver->solve(sk).ok());
        REQUIRE(sk.param(sk.entity(c)->params[2]) == Approx(13.0).margin(0.05));
    }
    SECTION("Angle degrees") {
        Sketch sk;
        auto a = sk.add_line(0, 0, 20, 0);
        auto b = sk.add_line(0, 0, 20, 10);
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident, {{o, PointRole::Self}, {a, PointRole::Start}});
        sk.add_constraint(ConstraintType::Coincident, {{o, PointRole::Self}, {b, PointRole::Start}});
        sk.add_constraint(ConstraintType::Horizontal, {{a, PointRole::Self}});
        sk.add_constraint(ConstraintType::Distance, {{a, PointRole::Start}, {a, PointRole::End}}, 20);
        sk.add_constraint(ConstraintType::Distance, {{b, PointRole::Start}, {b, PointRole::End}}, 20);
        auto ang = sk.add_constraint(ConstraintType::Angle,
                                     {{a, PointRole::Self}, {b, PointRole::Self}},
                                     30.0 * 3.141592653589793 / 180.0);
        REQUIRE(sk.set_constraint_expr(ang, "=30"));
        std::map<std::string, double> env;
        REQUIRE(sk.resolve_expressions(env));
        REQUIRE(sk.constraints().back().value == Approx(30.0 * 3.141592653589793 / 180.0).margin(1e-6));
        REQUIRE(solver->solve(sk).ok());
        REQUIRE(sk.set_constraint_expr(ang, "=45"));
        REQUIRE(sk.resolve_expressions(env));
        REQUIRE(solver->solve(sk).ok());
    }
    SECTION("geometric cluster") {
        Sketch sk;
        auto l1 = sk.add_line(0, 0, 20, 0);
        auto l2 = sk.add_line(20, 0, 20, 10);
        auto l3 = sk.add_line(20, 10, 0, 10);
        auto l4 = sk.add_line(0, 10, 0, 0);
        sk.add_constraint(ConstraintType::Coincident, {{l1, PointRole::End}, {l2, PointRole::Start}});
        sk.add_constraint(ConstraintType::Coincident, {{l2, PointRole::End}, {l3, PointRole::Start}});
        sk.add_constraint(ConstraintType::Coincident, {{l3, PointRole::End}, {l4, PointRole::Start}});
        sk.add_constraint(ConstraintType::Coincident, {{l4, PointRole::End}, {l1, PointRole::Start}});
        sk.add_constraint(ConstraintType::Horizontal, {{l1, PointRole::Self}});
        sk.add_constraint(ConstraintType::Horizontal, {{l3, PointRole::Self}});
        sk.add_constraint(ConstraintType::Vertical, {{l2, PointRole::Self}});
        sk.add_constraint(ConstraintType::Vertical, {{l4, PointRole::Self}});
        sk.add_constraint(ConstraintType::Parallel, {{l1, PointRole::Self}, {l3, PointRole::Self}});
        sk.add_constraint(ConstraintType::Perpendicular, {{l1, PointRole::Self}, {l2, PointRole::Self}});
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident, {{o, PointRole::Self}, {l1, PointRole::Start}});
        auto d = sk.add_constraint(ConstraintType::Distance,
                                   {{l1, PointRole::Start}, {l1, PointRole::End}}, 20);
        auto mid = sk.add_point(10, 0);
        sk.add_constraint(ConstraintType::Midpoint, {{mid, PointRole::Self}, {l1, PointRole::Self}});
        auto c1 = sk.add_circle(5, 5, 2);
        auto c2 = sk.add_circle(15, 5, 2);
        sk.add_constraint(ConstraintType::Equal, {{c1, PointRole::Self}, {c2, PointRole::Self}});
        drive(sk, d, "rect+cluster");
    }
    SECTION("Concentric") {
        Sketch sk;
        auto c1 = sk.add_circle(0, 0, 8);
        auto c2 = sk.add_circle(0.2, 0.1, 4);
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident,
                          {{o, PointRole::Self}, {c1, PointRole::Center}});
        sk.add_constraint(ConstraintType::Concentric, {{c1, PointRole::Self}, {c2, PointRole::Self}});
        auto d = sk.add_constraint(ConstraintType::Radius, {{c1, PointRole::Self}}, 8);
        drive(sk, d, "Concentric");
    }
    SECTION("Tangent Collinear Symmetric PointOnLine") {
        Sketch sk;
        auto l = sk.add_line(0, 0, 30, 0);
        auto c = sk.add_circle(15, 10, 10);
        sk.add_constraint(ConstraintType::Horizontal, {{l, PointRole::Self}});
        auto o = sk.add_point(0, 0);
        sk.set_construction(o, true);
        sk.add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
        sk.add_constraint(ConstraintType::Coincident, {{o, PointRole::Self}, {l, PointRole::Start}});
        sk.add_constraint(ConstraintType::Tangent, {{l, PointRole::Self}, {c, PointRole::Self}});
        auto d = sk.add_constraint(ConstraintType::Radius, {{c, PointRole::Self}}, 10);
        auto l2 = sk.add_line(40, 0, 50, 0);
        sk.add_constraint(ConstraintType::Collinear, {{l, PointRole::Self}, {l2, PointRole::Self}});
        auto p = sk.add_point(10, 0);
        sk.add_constraint(ConstraintType::PointOnLine, {{p, PointRole::Self}, {l, PointRole::Self}});
        auto a = sk.add_point(5, 4);
        auto bpt = sk.add_point(5, -4);
        sk.add_constraint(ConstraintType::Symmetric,
                          {{a, PointRole::Self}, {bpt, PointRole::Self}, {l, PointRole::Self}});
        drive(sk, d, "tangent-cluster");
    }
}

TEST_CASE("impossible parameter combo reports solver ids", "[parameters][solver]") {
    Document doc;
    auto sk = std::make_shared<Sketch>("Sketch");
    auto l1 = sk->add_line(0, 0, 20, 0);
    auto l2 = sk->add_line(20, 0, 20, 10);
    auto l3 = sk->add_line(20, 10, 0, 10);
    auto l4 = sk->add_line(0, 10, 0, 0);
    sk->add_constraint(ConstraintType::Coincident, {{l1, PointRole::End}, {l2, PointRole::Start}});
    sk->add_constraint(ConstraintType::Coincident, {{l2, PointRole::End}, {l3, PointRole::Start}});
    sk->add_constraint(ConstraintType::Coincident, {{l3, PointRole::End}, {l4, PointRole::Start}});
    sk->add_constraint(ConstraintType::Coincident, {{l4, PointRole::End}, {l1, PointRole::Start}});
    sk->add_constraint(ConstraintType::Horizontal, {{l1, PointRole::Self}});
    sk->add_constraint(ConstraintType::Horizontal, {{l3, PointRole::Self}});
    sk->add_constraint(ConstraintType::Vertical, {{l2, PointRole::Self}});
    sk->add_constraint(ConstraintType::Vertical, {{l4, PointRole::Self}});
    auto o = sk->add_point(0, 0);
    sk->set_construction(o, true);
    sk->add_constraint(ConstraintType::Fix, {{o, PointRole::Self}});
    sk->add_constraint(ConstraintType::Coincident, {{o, PointRole::Self}, {l1, PointRole::Start}});
    auto d = sk->add_constraint(ConstraintType::Distance,
                                {{l1, PointRole::Start}, {l1, PointRole::End}}, 20);
    sk->set_constraint_expr(d, "=w");
    sk->add_constraint(ConstraintType::Distance, {{l2, PointRole::Start}, {l2, PointRole::End}}, 10);
    Feature sf;
    sf.type = FeatureType::Sketch;
    sf.name = "Sketch";
    sf.sketch = sk;
    auto sid = doc.graph().add(std::move(sf));
    Feature ex;
    ex.type = FeatureType::Extrude;
    ex.params = {{"sketch", sid.str()}, {"distance", 5.0}, {"op", "new"}};
    doc.graph().add(std::move(ex));
    doc.graph().variables().set("w", "20");
    std::string err;
    REQUIRE(doc.graph().regenerate(doc, &err));
    // Conflicting driving dims: same span locked to 20 and to =w.
    auto d2 = sk->add_constraint(ConstraintType::Distance,
                                 {{l1, PointRole::Start}, {l1, PointRole::End}}, 20);
    (void)d2;
    doc.graph().variables().set("w", "8");
    bool ok = doc.graph().regenerate(doc, &err);
    REQUIRE_FALSE(ok);
    REQUIRE_FALSE(err.empty());
    auto last = doc.graph().last_result();
    REQUIRE((last.state == ResultState::Inconsistent || last.state == ResultState::DidntConverge ||
             last.state == ResultState::Redundant));
}

TEST_CASE("sx_customize_cli --emit-schema and --render", "[parameters][cli]") {
    Document doc;
    doc.graph().variables().set("w", "20");
    doc.graph().add(make_box(20, 10, 5, "=w"));
    REQUIRE(doc.graph().regenerate(doc));
    sx::test::TmpFile sxp("sx_cli_box.sxp");
    sx::test::TmpFile out3mf("sx_cli_box.3mf");
    sx::test::TmpFile params("sx_cli_params.json");
    std::string err;
    REQUIRE(save_sxp(doc, sxp.path, &err));
    {
        std::ofstream f(params.path);
        f << "{\"w\": 24}\n";
    }
    const std::string cli = cli_path();
    if (!std::filesystem::exists(cli)) {
        WARN("sx_customize_cli not beside tests; skip process spawn");
        return;
    }
    std::string cmd_schema = cli + " --emit-schema " + sxp.path + " > " +
                             sx::test::temp_path("sx_cli_schema.json");
    REQUIRE(std::system(cmd_schema.c_str()) == 0);
    std::string cmd_render = cli + " --render " + sxp.path + " --params " + params.path +
                             " --out " + out3mf.path;
    int rc = std::system(cmd_render.c_str());
    REQUIRE(rc == 0);
    REQUIRE(std::filesystem::exists(out3mf.path));
    std::string cmd_bad = cli + " --render " + sxp.path + " --params " + params.path +
                          " --out /no/such/dir/x.3mf";
    (void)cmd_bad;
}
