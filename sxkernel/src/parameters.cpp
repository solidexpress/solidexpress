#include "sx/parameters.hpp"

#include "sx/document.hpp"
#include "sx/exact_value.hpp"
#include "sx/features.hpp"
#include "sx/interop.hpp"
#include "sx/materials.hpp"
#include "sx/measure.hpp"
#include "sx/print.hpp"
#include "sx/shape_utils.hpp"
#include "sx/sim_types.hpp"
#include "sx/solver.hpp"
#include "sx/sxp.hpp"

#include <BRepBndLib.hxx>
#include <Bnd_Box.hxx>

#include <algorithm>
#include <cctype>
#include <cmath>
#include <fstream>
#include <functional>
#include <iostream>
#include <set>
#include <sstream>
#include <stdexcept>

using nlohmann::json;

namespace sx {
namespace {

bool is_dim_type(ConstraintType t) {
    return t == ConstraintType::Distance || t == ConstraintType::Radius ||
           t == ConstraintType::Angle || t == ConstraintType::Diameter;
}

std::string pascal_type(FeatureType t) {
    std::string s = to_string(t);
    std::string out;
    bool cap = true;
    for (char c : s) {
        if (c == '_') {
            cap = true;
            continue;
        }
        out += static_cast<char>(cap ? std::toupper(static_cast<unsigned char>(c))
                                     : c);
        cap = false;
    }
    return out;
}

std::string strip_eq(std::string e) {
    if (!e.empty() && e[0] == '=') e.erase(e.begin());
    return e;
}

bool looks_uuid(const std::string& s) {
    int dashes = 0;
    if (s.size() < 32) return false;
    for (char c : s)
        if (c == '-') ++dashes;
    return dashes >= 4;
}

bool json_numeric_param(const json& v, std::string* expr, double* literal, bool* is_lit) {
    if (v.is_number()) {
        *literal = v.get<double>();
        *is_lit = true;
        expr->clear();
        return true;
    }
    if (!v.is_string()) return false;
    const std::string& s = v.get_ref<const std::string&>();
    if (s.empty() || looks_uuid(s)) return false;
    if (s[0] == '=') {
        *expr = s.substr(1);
        *is_lit = false;
        *literal = 0;
        return true;
    }
    auto parsed = parse_exact(s, {}, ExactKind::Scalar);
    if (!parsed.ok) return false;
    *literal = parsed.value;
    *is_lit = true;
    *expr = s;
    return true;
}

struct Binding {
    std::string key;
    std::string expr;
    double literal = 0;
    bool is_literal = true;
};

std::vector<Binding> collect_bindings(const FeatureGraph& g) {
    std::vector<Binding> out;
    for (const auto& e : g.variables().entries()) {
        Binding b;
        b.key = e.first;
        std::string x = strip_eq(e.second);
        auto parsed = parse_exact(x, {}, ExactKind::Scalar);
        auto ids = extract_identifiers(x);
        if (parsed.ok && ids.empty()) {
            b.is_literal = true;
            b.literal = parsed.value;
            b.expr = x;
        } else {
            b.is_literal = false;
            b.expr = x;
        }
        out.push_back(std::move(b));
    }
    for (size_t i = 0; i < g.timeline().size(); ++i) {
        const Feature& f = g.timeline()[i];
        const std::string stem = canonical_feature_stem(g, i);
        if (f.params.is_object()) {
            for (auto it = f.params.begin(); it != f.params.end(); ++it) {
                Binding b;
                if (!json_numeric_param(it.value(), &b.expr, &b.literal, &b.is_literal))
                    continue;
                b.key = stem + "." + it.key();
                out.push_back(std::move(b));
            }
        }
        if (f.sketch) {
            int di = 0;
            for (const auto& c : f.sketch->constraints()) {
                if (!is_dim_type(c.type)) continue;
                ++di;
                std::string dim = c.name.empty() ? ("D" + std::to_string(di)) : c.name;
                Binding b;
                b.key = stem + "." + dim;
                if (!c.expr.empty()) {
                    b.is_literal = false;
                    b.expr = strip_eq(c.expr);
                } else {
                    b.is_literal = true;
                    b.literal = c.value;
                    if (c.type == ConstraintType::Angle)
                        b.literal = c.value * 180.0 / 3.14159265358979323846;
                }
                out.push_back(std::move(b));
            }
        }
    }
    return out;
}

std::map<std::string, double> eval_bindings(const std::vector<Binding>& binds) {
    std::map<std::string, const Binding*> by_key;
    for (const auto& b : binds) by_key[b.key] = &b;
    std::map<std::string, double> cache;
    std::set<std::string> visiting;

    std::function<double(const std::string&)> lookup = [&](const std::string& name) -> double {
        if (auto it = cache.find(name); it != cache.end()) return it->second;
        auto bit = by_key.find(name);
        if (bit == by_key.end())
            throw std::runtime_error("unknown variable: " + name);
        if (visiting.count(name))
            throw std::runtime_error("cyclic variable dependency: " + name);
        const Binding& b = *bit->second;
        if (b.is_literal) {
            cache[name] = b.literal;
            return b.literal;
        }
        visiting.insert(name);
        double v = eval_exact_expr(b.expr, lookup, ExactKind::Scalar);
        visiting.erase(name);
        cache[name] = v;
        return v;
    };

    for (const auto& b : binds) lookup(b.key);
    return cache;
}

bool choice_ok(const VariableMeta& m, const std::string& expr, double value) {
    if (m.choices.empty()) return true;
    for (const auto& c : m.choices) {
        if (c.is_number() && std::abs(c.get<double>() - value) < 1e-9) return true;
        if (c.is_string() && c.get<std::string>() == expr) return true;
        if (c.is_string()) {
            try {
                if (std::abs(std::stod(c.get<std::string>()) - value) < 1e-9) return true;
            } catch (...) {
            }
        }
    }
    return false;
}

json print_checks_json(const Document& doc) {
    json j = json::object();
    auto walls = print_check_min_wall(doc);
    auto over = print_check_overhangs(doc);
    j["wall_ok"] = walls.wall_ok;
    j["min_wall_mm"] = walls.min_wall;
    j["overhang_ok"] = over.overhang_ok;
    j["overhang_area"] = over.overhang_area;
    j["fits_bed"] = over.fits_bed;
    j["digest"] = walls.digest.empty() ? over.digest : walls.digest;
    return j;
}

void model_metrics(const Document& doc, ParamBatchResult& r) {
    Bnd_Box box;
    box.SetVoid();
    double vol = 0;
    double mass = 0;
    for (const auto& id : doc.body_ids()) {
        const Body* b = doc.body(id);
        if (!b || b->shape.IsNull()) continue;
        BRepBndLib::Add(b->shape, box);
        const double v = shape::volume(b->shape);
        vol += v;
        double dens = 1.0;
        if (auto mat = materials::find(b->material)) dens = mat->density_g_cm3;
        mass += sim::mass_g_from_mm3(v, dens);
    }
    if (!box.IsVoid()) {
        double x0, y0, z0, x1, y1, z1;
        box.Get(x0, y0, z0, x1, y1, z1);
        r.bbox_mm = {x0, y0, z0, x1, y1, z1};
    }
    r.volume_mm3 = vol;
    r.mass_g = mass;
    r.print_checks = print_checks_json(doc);
}

}  // namespace

std::string canonical_feature_stem(const FeatureGraph& g, size_t index) {
    if (index >= g.timeline().size()) return {};
    const FeatureType t = g.timeline()[index].type;
    int n = 0;
    for (size_t i = 0; i <= index; ++i) {
        if (g.timeline()[i].type == t) ++n;
    }
    return pascal_type(t) + std::to_string(n);
}

std::vector<ParameterRecord> list_all_parameters(const FeatureGraph& g) {
    std::vector<ParameterRecord> out;
    std::map<std::string, double> env;
    std::string eval_err;
    try {
        env = evaluate_all_parameters(g);
    } catch (const std::exception& e) {
        eval_err = e.what();
        try {
            env = g.variables().evaluate();
        } catch (...) {
        }
    }
    for (const auto& e : g.variables().entries()) {
        ParameterRecord p;
        p.key = e.first;
        p.kind = "user";
        p.param = e.first;
        p.expr = e.second;
        auto it = env.find(e.first);
        p.value = it == env.end() ? 0.0 : it->second;
        p.exposed = true;
        p.read_only = g.variables().expr_is_driven(e.first);
        if (const VariableMeta* m = g.variables().meta(e.first)) {
            p.meta = *m;
            p.exposed = m->exposed;
            if (m->read_only) p.read_only = true;
        }
        if (p.read_only) p.meta.read_only = true;
        out.push_back(std::move(p));
    }
    for (size_t i = 0; i < g.timeline().size(); ++i) {
        const Feature& f = g.timeline()[i];
        const std::string stem = canonical_feature_stem(g, i);
        if (f.params.is_object()) {
            for (auto it = f.params.begin(); it != f.params.end(); ++it) {
                std::string expr;
                double lit = 0;
                bool is_lit = true;
                if (!json_numeric_param(it.value(), &expr, &lit, &is_lit)) continue;
                ParameterRecord p;
                p.key = stem + "." + it.key();
                p.kind = "feature";
                p.feature_id = f.id.str();
                p.feature_name = f.name;
                p.param = it.key();
                p.expr = is_lit ? (expr.empty() ? json(lit).dump() : expr)
                                : ("=" + expr);
                auto eit = env.find(p.key);
                p.value = eit == env.end() ? lit : eit->second;
                p.read_only = !is_lit;
                p.exposed = false;
                out.push_back(std::move(p));
            }
        }
        if (f.sketch) {
            int di = 0;
            for (const auto& c : f.sketch->constraints()) {
                if (!is_dim_type(c.type)) continue;
                ++di;
                std::string dim = c.name.empty() ? ("D" + std::to_string(di)) : c.name;
                ParameterRecord p;
                p.key = stem + "." + dim;
                p.kind = "constraint";
                p.feature_id = f.id.str();
                p.feature_name = f.name.empty() ? f.sketch->name() : f.name;
                p.param = dim;
                p.expr = c.expr.empty() ? json(c.value).dump() : c.expr;
                p.driving = c.driving;
                p.weak = c.weak;
                auto eit = env.find(p.key);
                p.value = eit == env.end() ? c.value : eit->second;
                p.read_only = !c.expr.empty();
                p.exposed = false;
                out.push_back(std::move(p));
            }
        }
    }
    (void)eval_err;
    return out;
}

std::map<std::string, double> evaluate_all_parameters(const FeatureGraph& g) {
    return eval_bindings(collect_bindings(g));
}

nlohmann::json parameter_schema(const FeatureGraph& g, const Document* doc) {
    json props = json::object();
    json required = json::array();
    json x_sx = json::object();
    json variants = json::array();
    if (doc) {
        for (const auto& c : doc->configurations()) {
            json row = {{"name", c.name}, {"overrides", json::object()}};
            for (const auto& [k, v] : c.overrides) row["overrides"][k] = v;
            if (row["overrides"].empty()) {
                for (const auto& [k, v] : c.variables) row["overrides"][k] = v;
            }
            variants.push_back(std::move(row));
        }
    }
    for (const auto& p : list_all_parameters(g)) {
        if (p.kind != "user" || !p.exposed) continue;
        json schema = {{"type", "number"}, {"default", p.value}};
        json hint = {{"label", p.meta.label.empty() ? p.key : p.meta.label},
                     {"group", p.meta.group},
                     {"unit", p.meta.unit},
                     {"expr", p.expr},
                     {"read_only", p.read_only},
                     {"default", p.value}};
        if (p.meta.step) {
            schema["multipleOf"] = *p.meta.step;
            hint["step"] = *p.meta.step;
        }
        if (p.meta.min) schema["minimum"] = *p.meta.min;
        if (p.meta.max) schema["maximum"] = *p.meta.max;
        if (!p.meta.choices.empty()) {
            json enums = json::array();
            for (const auto& c : p.meta.choices) enums.push_back(c);
            schema["enum"] = enums;
        }
        if (!p.meta.description.empty()) schema["description"] = p.meta.description;
        props[p.key] = schema;
        x_sx[p.key] = hint;
        if (!p.read_only) required.push_back(p.key);
    }
    json out = {{"$schema", "https://json-schema.org/draft/2020-12/schema"},
                {"type", "object"},
                {"additionalProperties", false},
                {"properties", props},
                {"required", required},
                {"x-sx", {{"params", x_sx}, {"variants", variants}}}};
    return out;
}

PromoteResult promote_to_variable(FeatureGraph& g, const std::string& model_key,
                                  const std::string& user_name) {
    PromoteResult r;
    if (user_name.empty() || model_key.empty()) {
        r.error = "name and key required";
        return r;
    }
    if (g.variables().contains(user_name)) {
        r.error = "variable already exists";
        return r;
    }
    auto recs = list_all_parameters(g);
    const ParameterRecord* rec = nullptr;
    for (const auto& p : recs) {
        if (p.key == model_key) rec = &p;
    }
    if (!rec || rec->kind == "user") {
        r.error = "not a model parameter: " + model_key;
        return r;
    }
    std::ostringstream vs;
    vs << rec->value;
    g.variables().set(user_name, vs.str());
    const std::string bind = "=" + user_name;
    const auto dot = model_key.find('.');
    if (dot == std::string::npos) {
        r.error = "bad key";
        return r;
    }
    const std::string stem = model_key.substr(0, dot);
    const std::string param = model_key.substr(dot + 1);
    size_t idx = 0;
    Feature* f = nullptr;
    for (size_t i = 0; i < g.timeline().size(); ++i) {
        if (canonical_feature_stem(g, i) == stem) {
            f = g.feature(g.timeline()[i].id);
            idx = i;
            break;
        }
    }
    (void)idx;
    if (!f) {
        r.error = "feature missing";
        return r;
    }
    if (rec->kind == "feature") {
        f->params[param] = bind;
    } else if (f->sketch) {
        int di = 0;
        bool found = false;
        for (auto& c : f->sketch->constraints()) {
            if (!is_dim_type(c.type)) continue;
            ++di;
            std::string dim = c.name.empty() ? ("D" + std::to_string(di)) : c.name;
            if (dim == param) {
                f->sketch->set_constraint_expr(c.id, bind);
                found = true;
                break;
            }
        }
        if (!found) {
            r.error = "constraint missing";
            return r;
        }
    }
    r.ok = true;
    r.variable = user_name;
    r.bound_key = model_key;
    return r;
}

bool set_model_parameter(FeatureGraph& g, const std::string& model_key,
                         const std::string& expr, std::string* err) {
    auto recs = list_all_parameters(g);
    const ParameterRecord* rec = nullptr;
    for (const auto& p : recs) {
        if (p.key == model_key) rec = &p;
    }
    if (!rec || rec->kind == "user") {
        if (err) *err = "not a model parameter: " + model_key;
        return false;
    }
    const auto dot = model_key.find('.');
    if (dot == std::string::npos) {
        if (err) *err = "bad key";
        return false;
    }
    const std::string stem = model_key.substr(0, dot);
    const std::string param = model_key.substr(dot + 1);
    Feature* f = nullptr;
    for (size_t i = 0; i < g.timeline().size(); ++i) {
        if (canonical_feature_stem(g, i) == stem) {
            f = g.feature(g.timeline()[i].id);
            break;
        }
    }
    if (!f) {
        if (err) *err = "feature missing";
        return false;
    }
    auto as_json_value = [&]() -> json {
        std::string e = strip_eq(expr);
        if (!expr.empty() && expr[0] == '=') return "=" + e;
        auto parsed = parse_exact(e, {}, ExactKind::Scalar);
        if (parsed.ok && extract_identifiers(e).empty()) return parsed.value;
        if (!e.empty() && (std::isalpha(static_cast<unsigned char>(e[0])) || e[0] == '_'))
            return "=" + e;
        return e;
    };
    if (rec->kind == "feature") {
        f->params[param] = as_json_value();
        return true;
    }
    if (!f->sketch) {
        if (err) *err = "constraint missing";
        return false;
    }
    int di = 0;
    for (auto& c : f->sketch->constraints()) {
        if (!is_dim_type(c.type)) continue;
        ++di;
        std::string dim = c.name.empty() ? ("D" + std::to_string(di)) : c.name;
        if (dim != param) continue;
        std::string e = expr;
        if (!e.empty() && e[0] != '=' &&
            (std::isalpha(static_cast<unsigned char>(e[0])) || e.find('/') != std::string::npos ||
             e.find('*') != std::string::npos)) {
            e = "=" + e;
        }
        if (!e.empty() && (e[0] == '=' || !extract_identifiers(strip_eq(e)).empty())) {
            return f->sketch->set_constraint_expr(c.id, e);
        }
        try {
            double v = eval_expression(strip_eq(e), {});
            if (c.type == ConstraintType::Angle) v = v * 3.14159265358979323846 / 180.0;
            return f->sketch->set_constraint_value(c.id, v);
        } catch (const std::exception& ex) {
            if (err) *err = ex.what();
            return false;
        }
    }
    if (err) *err = "constraint missing";
    return false;
}

ParamBatchResult apply_parameter_batch(Document& doc,
                                       const std::map<std::string, std::string>& overrides,
                                       bool regenerate) {
    ParamBatchResult r;
    auto& vars = doc.graph().variables();
    std::map<std::string, double> preview;
    try {
        preview = evaluate_all_parameters(doc.graph());
    } catch (const std::exception& e) {
        r.error = e.what();
        r.exit_code = 3;
        return r;
    }
    for (const auto& [name, expr] : overrides) {
        if (!vars.contains(name)) {
            r.error = "unknown parameter: " + name;
            r.exit_code = 2;
            return r;
        }
        if (vars.expr_is_driven(name)) {
            r.error = "read_only parameter: " + name;
            r.exit_code = 2;
            return r;
        }
        const VariableMeta* m = vars.meta(name);
        double v = 0;
        try {
            std::map<std::string, double> env = preview;
            v = eval_expression(expr, env);
        } catch (const std::exception& e) {
            r.error = std::string(e.what());
            r.exit_code = 2;
            return r;
        }
        if (m) {
            if (m->min && v < *m->min - 1e-12) {
                r.error = name + " below min";
                r.exit_code = 2;
                return r;
            }
            if (m->max && v > *m->max + 1e-12) {
                r.error = name + " above max";
                r.exit_code = 2;
                return r;
            }
            if (!choice_ok(*m, expr, v)) {
                r.error = name + " not in choices";
                r.exit_code = 2;
                return r;
            }
        }
        preview[name] = v;
    }
    for (const auto& [name, expr] : overrides) vars.set(name, expr);
    if (regenerate) {
        std::string err;
        if (!doc.graph().regenerate(doc, &err)) {
            r.ok = false;
            r.exit_code = 3;
            r.error = err;
            r.solver = doc.graph().last_result();
            for (const auto& w : doc.graph().warnings())
                r.warnings.push_back(w.first + ": " + w.second);
            return r;
        }
        r.solver = doc.graph().last_result();
        for (const auto& w : doc.graph().warnings())
            r.warnings.push_back(w.first + ": " + w.second);
    }
    try {
        r.resolved = evaluate_all_parameters(doc.graph());
    } catch (const std::exception& e) {
        r.error = e.what();
        r.exit_code = 3;
        return r;
    }
    model_metrics(doc, r);
    r.ok = true;
    r.exit_code = 0;
    return r;
}

nlohmann::json configurations_report(const Document& doc) {
    json rows = json::array();
    const auto base = doc.graph().variables();
    for (const auto& c : doc.configurations()) {
        json row = {{"name", c.name}, {"ok", true}, {"params", json::object()}, {"error", ""}};
        VariableTable t = base;
        if (!c.variables.empty()) {
            VariableTable snap;
            for (const auto& [k, v] : c.variables) snap.set(k, v);
            t = std::move(snap);
            for (const auto& e : base.entries()) {
                if (const VariableMeta* m = base.meta(e.first)) t.set_meta(e.first, *m);
            }
        }
        for (const auto& [k, v] : c.overrides) t.set(k, v);
        try {
            auto env = t.evaluate();
            for (const auto& [k, v] : env) row["params"][k] = v;
        } catch (const std::exception& e) {
            row["ok"] = false;
            row["error"] = e.what();
        }
        rows.push_back(std::move(row));
    }
    return {{"active", doc.active_configuration()}, {"configurations", rows}};
}

nlohmann::json emit_customize_schema(const Document& doc) {
    return parameter_schema(doc.graph(), &doc);
}

CustomizeRenderResult customize_render(Document& doc, const nlohmann::json& params,
                                       const std::string& out_path) {
    CustomizeRenderResult out;
    std::map<std::string, std::string> ov;
    if (!params.is_object()) {
        out.exit_code = 2;
        out.json = {{"ok", false}, {"code", "params.invalid"}, {"message", "params must be an object"},
                    {"errors", json::array({"params must be an object"})}};
        return out;
    }
    for (auto it = params.begin(); it != params.end(); ++it) {
        if (it.value().is_number())
            ov[it.key()] = json(it.value().get<double>()).dump();
        else if (it.value().is_string())
            ov[it.key()] = it.value().get<std::string>();
        else {
            out.exit_code = 2;
            out.json = {{"ok", false},
                        {"code", "params.invalid"},
                        {"message", "parameter values must be numbers or strings"},
                        {"errors", json::array({it.key() + " is not a number"})}};
            return out;
        }
    }
    auto batch = apply_parameter_batch(doc, ov, true);
    json resolved = json::object();
    for (const auto& [k, v] : batch.resolved) resolved[k] = v;
    json errors = json::array();
    if (!batch.ok && !batch.error.empty()) errors.push_back(batch.error);
    json warnings = json::array();
    for (const auto& w : batch.warnings) warnings.push_back(w);
    json solver = batch.solver.to_json();
    if (!batch.ok) {
        out.exit_code = batch.exit_code ? batch.exit_code : 3;
        out.json = {{"ok", false},
                    {"code", batch.exit_code == 2 ? "params.bounds" : "rebuild.failed"},
                    {"message", batch.error},
                    {"errors", errors},
                    {"warnings", warnings},
                    {"resolved_params", resolved},
                    {"solver_status", solver},
                    {"ids", solver["ids"]}};
        return out;
    }
    std::string err;
    bool wrote = true;
    if (!out_path.empty()) {
        const auto dot = out_path.find_last_of('.');
        std::string ext = dot == std::string::npos ? "" : out_path.substr(dot);
        for (char& c : ext) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
#if defined(SX_WASM_SLIM)
        (void)ext;
        wrote = interop::export_3mf(doc, out_path, &err);
#else
        if (ext == ".stl")
            wrote = interop::export_stl(doc, out_path, true, &err);
        else if (ext == ".step" || ext == ".stp")
            wrote = interop::export_step(doc, out_path, &err);
        else
            wrote = interop::export_3mf(doc, out_path, &err);
#endif
        if (!wrote) {
            out.exit_code = 3;
            out.json = {{"ok", false},
                        {"code", "export.failed"},
                        {"message", err},
                        {"errors", json::array({err})}};
            return out;
        }
    }
    json bbox = json::array();
    for (double x : batch.bbox_mm) bbox.push_back(x);
    out.exit_code = 0;
    out.json = {{"ok", true},
                {"output_path", out_path},
                {"resolved_params", resolved},
                {"solver_status", solver},
                {"print_checks", batch.print_checks},
                {"bbox_mm", bbox},
                {"volume_mm3", batch.volume_mm3},
                {"mass_g", batch.mass_g},
                {"warnings", warnings},
                {"errors", json::array()}};
    return out;
}

namespace {

std::string read_all(std::istream& in) {
    std::ostringstream ss;
    ss << in.rdbuf();
    return ss.str();
}

void usage(std::ostream& err) {
    err << "usage: sx_customize_cli --emit-schema <model.sxp>\n"
        << "       sx_customize_cli --render <model.sxp> --params <file.json|-> --out <out.3mf|.stl|.step>\n";
}

}  // namespace

bool rebuild_sketch_with_diagnostics(Sketch& sketch, const std::map<std::string, double>& env,
                                     FeatureGraph& graph, std::string* err) {
    std::string xerr;
    if (!sketch.resolve_expressions(env, &xerr)) {
        OpResult r;
        r.state = ResultState::Inconsistent;
        r.message = xerr;
        graph.set_last_result(r);
        if (err) *err = xerr;
        return false;
    }
    bool has_expr_dim = false;
    for (const auto& c : sketch.constraints()) {
        if (!c.expr.empty() && c.driving && !c.weak) has_expr_dim = true;
    }
    auto solver = make_planegcs_backend();
    SolveResult res = solver->solve(sketch);
    if (has_expr_dim) {
        graph.set_last_result(res);
        if (!res.ok()) {
            if (err) {
                *err = std::string(to_string(res.state));
                if (!res.message.empty()) *err += ": " + res.message;
            }
            return false;
        }
    }
    return true;
}

int run_customize_cli(int argc, char** argv) {
    std::string mode;
    std::string model;
    std::string params_path;
    std::string out_path;
    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        auto need = [&](std::string& dest) {
            if (i + 1 >= argc) return false;
            dest = argv[++i];
            return true;
        };
        if (a == "--emit-schema") {
            mode = "schema";
            if (!need(model)) {
                usage(std::cerr);
                return 1;
            }
        } else if (a == "--render") {
            mode = "render";
            if (!need(model)) {
                usage(std::cerr);
                return 1;
            }
        } else if (a == "--params") {
            if (!need(params_path)) return 1;
        } else if (a == "--out") {
            if (!need(out_path)) return 1;
        } else if (a == "-h" || a == "--help") {
            usage(std::cout);
            return 0;
        } else {
            usage(std::cerr);
            return 1;
        }
    }
    if (mode.empty() || model.empty()) {
        usage(std::cerr);
        return 1;
    }
    Document doc;
    std::string err;
    if (!load_sxp(doc, model, &err)) {
        json j = {{"ok", false}, {"code", "load.failed"}, {"message", err},
                  {"errors", json::array({err})}};
        std::cout << j.dump(2) << "\n";
        return 3;
    }
    if (mode == "schema") {
        std::cout << emit_customize_schema(doc).dump(2) << "\n";
        return 0;
    }
    json params = json::object();
    try {
        std::string text;
        if (params_path == "-" || params_path.empty())
            text = read_all(std::cin);
        else {
            std::ifstream f(params_path);
            if (!f) throw std::runtime_error("cannot read params file");
            text = read_all(f);
        }
        if (!text.empty()) params = json::parse(text);
    } catch (const std::exception& e) {
        json j = {{"ok", false}, {"code", "params.invalid"}, {"message", e.what()},
                  {"errors", json::array({e.what()})}};
        std::cout << j.dump(2) << "\n";
        return 2;
    }
    auto result = customize_render(doc, params, out_path);
    std::cout << result.json.dump(2) << "\n";
    return result.exit_code;
}

}  // namespace sx
