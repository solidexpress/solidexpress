#include "sx/sim_motion.hpp"

#include <algorithm>
#include <cmath>
#include <filesystem>

#include "sx/aki.hpp"
#include "sx/document.hpp"
#include "sx/joints.hpp"
#include "sx/sxp.hpp"

namespace sx::sim {

MotionReport run_motion(const Document& doc, const MotionInput& in) {
    MotionReport out;
    out.joint = in.joint;
    out.from = in.from;
    out.to = in.to;
    out.steps = std::max(1, in.steps);

    const Joint* src = doc.joint(in.joint);
    if (!src) {
        out.message = "unknown joint";
        return out;
    }

    std::filesystem::path tmp =
        std::filesystem::temp_directory_path() / ("sx-sim-motion-" + in.joint.str() + ".sxp");
    std::string err;
    if (!save_sxp(doc, tmp.string(), &err)) {
        out.message = err.empty() ? "clone failed" : err;
        return out;
    }
    Document clone;
    if (!load_sxp(clone, tmp.string(), &err)) {
        std::filesystem::remove(tmp);
        out.message = err.empty() ? "load failed" : err;
        return out;
    }
    std::filesystem::remove(tmp);

    for (int i = 0; i <= out.steps; ++i) {
        const double t =
            in.from + (in.to - in.from) * (static_cast<double>(i) / static_cast<double>(out.steps));
        clone.set_joint_value(in.joint, t);
        apply_couplers(clone, in.joint);
        solve_joints(clone);
        solve_aki(clone);
        auto report = instance_interference(clone, 0.0, 0.5);
        MotionKeyframe kf;
        kf.frame = i;
        kf.parameter = t;
        const Joint* j = clone.joint(in.joint);
        kf.driven_parameter = j ? j->value : t;
        double min_clear = 1e9;
        bool clash = false;
        for (const auto& p : report.pairs) {
            min_clear = std::min(min_clear, p.distance_mm);
            if (p.clash || p.cls == PairClass::Clash) clash = true;
        }
        if (report.pairs.empty()) min_clear = 0.0;
        kf.min_clearance_mm = min_clear >= 1e9 ? 0.0 : min_clear;
        kf.clash = clash;
        if (clash && !out.first_clash_frame) {
            out.first_clash_frame = i;
            out.first_clash_parameter = t;
        }
        out.keyframes.push_back(kf);
    }

    auto study = sweep_joint(doc, in.joint, in.from, in.to, 1e-3);
    if (study.first_contact) {
        out.first_clash_parameter = study.first_contact->parameter;
        out.message = study.message;
        if (!out.first_clash_frame) {
            for (const auto& kf : out.keyframes) {
                if (kf.clash) {
                    out.first_clash_frame = kf.frame;
                    break;
                }
            }
        }
    } else {
        if (out.message.empty()) out.message = study.message.empty() ? "ok" : study.message;
    }
    if (out.message.empty()) out.message = out.first_clash_frame ? "contact" : "ok";
    return out;
}

}  // namespace sx::sim
