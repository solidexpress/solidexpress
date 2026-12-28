#include "sx/sketch_json.hpp"

#include <stdexcept>

using nlohmann::json;

namespace sx {

// Friend of Sketch: rebuilds private state on load.
struct SketchSerde {
    static void restore(Sketch& sk, const json& j) {
        sk.id_ = EntityId::from_string(j.at("id").get<std::string>());
        sk.name_ = j.value("name", "Sketch");

        const auto& jp = j.at("plane");
        for (int i = 0; i < 3; ++i) {
            sk.plane_.origin[i] = jp.at("origin")[i].get<double>();
            sk.plane_.x_dir[i] = jp.at("x_dir")[i].get<double>();
            sk.plane_.y_dir[i] = jp.at("y_dir")[i].get<double>();
        }

        sk.params_.clear();
        for (const auto& v : j.at("params")) sk.params_.push_back(v.get<double>());

        sk.entities_.clear();
        for (const auto& je : j.at("entities")) {
            SketchEntity e;
            e.id = EntityId::from_string(je.at("id").get<std::string>());
            std::string t = je.at("type").get<std::string>();
            if (t == "point") e.type = SketchEntityType::Point;
            else if (t == "line") e.type = SketchEntityType::Line;
            else if (t == "circle") e.type = SketchEntityType::Circle;
            else if (t == "arc") e.type = SketchEntityType::Arc;
            else if (t == "spline") e.type = SketchEntityType::Spline;
            else if (t == "ellipse") e.type = SketchEntityType::Ellipse;
            else if (t == "elliptical_arc") e.type = SketchEntityType::EllipticalArc;
            else
                throw std::runtime_error("unknown sketch entity type: " + t);
            e.construction = je.value("construction", false);
            e.external = je.value("external", false);
            e.projected_from = je.value("projected_from", "");
            for (const auto& idx : je.at("params")) e.params.push_back(idx.get<size_t>());
            if (e.type == SketchEntityType::Spline && je.contains("native_spline")) {
                const auto& jn = je["native_spline"];
                SketchSplineNative n;
                n.degree = jn.value("degree", 3);
                n.periodic = jn.value("periodic", false);
                if (jn.contains("poles")) {
                    for (const auto& jp : jn["poles"])
                        n.poles.push_back({jp.at(0).get<double>(), jp.at(1).get<double>()});
                }
                if (jn.contains("knots")) {
                    for (const auto& k : jn["knots"]) n.knots.push_back(k.get<double>());
                }
                if (jn.contains("multiplicities")) {
                    for (const auto& m : jn["multiplicities"]) n.multiplicities.push_back(m.get<int>());
                }
                if (jn.contains("weights")) {
                    for (const auto& w : jn["weights"]) n.weights.push_back(w.get<double>());
                }
                n.ok = n.poles.size() >= 2 && n.knots.size() == n.multiplicities.size() &&
                       !n.knots.empty();
                e.native_spline = std::move(n);
            }
            sk.entities_.push_back(std::move(e));
        }

        sk.constraints_.clear();
        for (const auto& jc : j.at("constraints")) {
            SketchConstraint c;
            c.id = EntityId::from_string(jc.at("id").get<std::string>());
            std::string t = jc.at("type").get<std::string>();
            if (auto ct = constraint_type_from_string(t)) c.type = *ct;
            else throw std::runtime_error("unknown sketch constraint type: " + t);
            c.value = jc.value("value", 0.0);
            c.driving = jc.value("driving", true);
            c.weak = jc.value("weak", false);
            c.expr = jc.value("expr", "");
            c.name = jc.value("name", "");
            if (jc.contains("locked") && jc["locked"].is_array()) {
                for (const auto& v : jc["locked"]) c.locked.push_back(v.get<double>());
            }
            for (const auto& jr : jc.at("refs")) {
                PointRef r;
                r.entity = EntityId::from_string(jr.at("entity").get<std::string>());
                std::string role = jr.value("role", "self");
                if (role == "start") r.role = PointRole::Start;
                else if (role == "end") r.role = PointRole::End;
                else if (role == "center") r.role = PointRole::Center;
                else if (role == "minor_start") r.role = PointRole::MinorStart;
                else if (role == "minor_end") r.role = PointRole::MinorEnd;
                else r.role = PointRole::Self;
                c.refs.push_back(r);
            }
            sk.constraints_.push_back(std::move(c));
        }
        ++sk.revision_;
    }
};

static const char* role_name(PointRole r) {
    switch (r) {
        case PointRole::Start: return "start";
        case PointRole::End: return "end";
        case PointRole::Center: return "center";
        case PointRole::MinorStart: return "minor_start";
        case PointRole::MinorEnd: return "minor_end";
        case PointRole::Self: return "self";
    }
    return "self";
}

json sketch_to_json(const Sketch& sk) {
    json j;
    j["id"] = sk.id().str();
    j["name"] = sk.name();
    j["plane"] = {
        {"origin", sk.plane().origin},
        {"x_dir", sk.plane().x_dir},
        {"y_dir", sk.plane().y_dir},
    };
    json params = json::array();
    for (size_t i = 0; i < sk.param_count(); ++i) params.push_back(sk.param(i));
    j["params"] = params;

    json entities = json::array();
    for (const auto& e : sk.entities()) {
        json je;
        je["id"] = e.id.str();
        switch (e.type) {
            case SketchEntityType::Point: je["type"] = "point"; break;
            case SketchEntityType::Line: je["type"] = "line"; break;
            case SketchEntityType::Circle: je["type"] = "circle"; break;
            case SketchEntityType::Arc: je["type"] = "arc"; break;
            case SketchEntityType::Spline: je["type"] = "spline"; break;
            case SketchEntityType::Ellipse: je["type"] = "ellipse"; break;
            case SketchEntityType::EllipticalArc: je["type"] = "elliptical_arc"; break;
        }
        je["construction"] = e.construction;
        je["external"] = e.external;
        je["projected_from"] = e.projected_from;
        je["params"] = e.params;
        if (e.type == SketchEntityType::Spline && e.native_spline.ok &&
            e.native_spline.poles.size() >= 2) {
            json jn;
            jn["degree"] = e.native_spline.degree;
            jn["periodic"] = e.native_spline.periodic;
            json poles = json::array();
            for (const auto& p : e.native_spline.poles) poles.push_back({p[0], p[1]});
            jn["poles"] = poles;
            jn["knots"] = e.native_spline.knots;
            jn["multiplicities"] = e.native_spline.multiplicities;
            if (!e.native_spline.weights.empty()) jn["weights"] = e.native_spline.weights;
            je["native_spline"] = jn;
        }
        entities.push_back(je);
    }
    j["entities"] = entities;

    json constraints = json::array();
    for (const auto& c : sk.constraints()) {
        json jc;
        jc["id"] = c.id.str();
        jc["type"] = to_string(c.type);
        jc["value"] = c.value;
        jc["driving"] = c.driving;
        jc["weak"] = c.weak;
        if (!c.expr.empty()) jc["expr"] = c.expr;
        if (!c.name.empty()) jc["name"] = c.name;
        if (!c.locked.empty()) jc["locked"] = c.locked;
        json refs = json::array();
        for (const auto& r : c.refs)
            refs.push_back({{"entity", r.entity.str()}, {"role", role_name(r.role)}});
        jc["refs"] = refs;
        constraints.push_back(jc);
    }
    j["constraints"] = constraints;
    return j;
}

std::shared_ptr<Sketch> sketch_from_json(const json& j) {
    auto sk = std::make_shared<Sketch>();
    SketchSerde::restore(*sk, j);
    return sk;
}

}  // namespace sx
