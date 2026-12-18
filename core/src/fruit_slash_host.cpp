#include "fruit_slash_host.h"
#include "fruit_slash.h"
#include <mutex>

using nlohmann::json;

namespace fruit_slash {

namespace {

int64_t clamp64(int64_t v, int64_t lo, int64_t hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

int64_t numI(const json& j, const char* k, int64_t fallback) {
    if (!j.contains(k) || !j[k].is_number()) return fallback;
    if (j[k].is_number_integer()) return j[k].get<int64_t>();
    return (int64_t)j[k].get<double>();
}

int packFromView(const json& in) {
    const int64_t w = numI(in, "w", 960);
    const int64_t h = numI(in, "h", 640);
    if (w <= 0 || h <= 0) return -1;
    if (!in.contains("x") || !in.contains("y") || !in["x"].is_number() || !in["y"].is_number()) return -1;
    const int64_t x = numI(in, "x", 0);
    const int64_t y = numI(in, "y", 0);
    const bool slash = in.contains("slash") && in["slash"].is_boolean() && in["slash"].get<bool>();
    const int qx = (int)clamp64(x * kGridX / w, 0, kGridX - 1);
    const int qy = (int)clamp64(y * kGridY / h, 0, kGridY - 1);
    return packInput(qx, qy, slash);
}

struct View {
    std::mutex m;
    int last = -1;
};

}  // namespace

std::unique_ptr<gk::Host> makeHost(std::function<std::string()> dataDir,
                                   std::function<std::unique_ptr<gk::ScoreTransport>()> transport,
                                   std::function<std::unique_ptr<gk::Claimer>()> claimer) {
    gk::HostConfig c;
    c.claimer = std::move(claimer);
    c.dataDir = std::move(dataDir);
    c.scoreTransport = std::move(transport);
    c.spec = spec();
    c.envPrefix = "FRUIT_SLASH";
    c.defaultParams = Params().toJson();
    c.scoreParams = Params::endlessDefaults().toJson();
    auto v = std::make_shared<View>();
    // {"x","y": pointer in view pixels, "slash": blade is cutting, "w","h": view size,
    //  "giveUp": bool (endless)}. {} keeps the last input.
    c.input = [v](const json& in) {
        if (!in.is_object() || in.empty()) return -1;
        if (in.value("giveUp", false)) return kGiveUp;
        const int next = packFromView(in);
        if (next < 0) return -1;
        std::lock_guard<std::mutex> l(v->m);
        if (next == v->last) return -1;
        v->last = next;
        return next;
    };
    c.pictureView = [](const gk::Game& gg, const json& in, json& out) {
        const Game& g = static_cast<const Game&>(gg);
        const int64_t w = numI(in, "w", 960);
        const int64_t h = numI(in, "h", 640);
        const int64_t ww = w > 0 ? w : 960;
        const int64_t hh = h > 0 ? h : 640;
        json bodies = json::array();
        for (const Body& b : g.bodies()) {
            if (!b.alive) continue;
            bodies.push_back({
                {"x", b.x * ww / kW},
                {"y", b.y * hh / kH},
                {"r", b.r * ww / kW},
                {"rot", b.rot},
                {"kind", b.kind},
                {"sliced", b.sliced}
            });
        }
        out["bodies"] = bodies;
        out["pointer"] = {
            {"x", g.px() * ww / kW},
            {"y", g.py() * hh / kH},
            {"slash", g.slashing()},
            {"heading", g.heading()}
        };
        out["score"] = g.score();
        out["lives"] = g.lives();
        out["combo"] = g.combo();
        out["fruits"] = g.fruits();
        out["goal"] = g.params().goal;
        out["chunk"] = g.params().chunk;
        out["chunks"] = g.chunks();
        out["pending"] = (int64_t)g.queue().size();
        out["endless"] = g.isEndless();
        out["seconds"] = g.tick() / kTickHz;
        out["world"] = {{"w", 960}, {"h", 640}};
    };
    return std::make_unique<gk::Host>(std::move(c));
}

}
