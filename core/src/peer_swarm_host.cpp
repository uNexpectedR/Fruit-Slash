#include "peer_swarm_host.h"
#include "game.hpp"
#include "view.hpp"
#include <mutex>
#include <string>

using nlohmann::json;

namespace peer_swarm {

namespace {

struct View {
    std::mutex m;
    int last = -1;
    int aim = 0;
    std::string game;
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
    c.envPrefix = "PEER_SWARM";
    c.defaultParams = Params().toJson();
    c.scoreParams = Params::endlessDefaults().toJson();
    auto v = std::make_shared<View>();
    // {"up","down","left","right","dash": bools, "pick": 0..3, "aimX","aimY", "giveUp": bool (endless),
    //  "w","h": view size}. {} keeps the last input.
    c.input = [v](const json& in) {
        if (!in.is_object() || in.empty()) return -1;
        if (in.value("giveUp", false)) return kGiveUp;
        std::lock_guard<std::mutex> l(v->m);
        const int next = packFromView(in, v->aim);
        const std::string id = in.contains("gameId") && in["gameId"].is_string() ? in["gameId"].get<std::string>() : "";
        if (id != v->game) { v->game = id; v->last = -1; }
        if (next == v->last) return -1;
        v->last = next;
        return next;
    };
    c.pictureView = [](const gk::Game& gg, const json& in, json& out) {
        const Game& g = static_cast<const Game&>(gg);
        const Sim& s = g.sim();
        const int64_t w = jsonNum(in, "w", 960);
        const int64_t h = jsonNum(in, "h", 640);
        const int64_t ww = w > 0 ? w : 960;
        const int64_t hh = h > 0 ? h : 640;
        fillPicture(s, s.me, ww, hh, out);
        out["endless"] = g.isEndless();
        out["goal"] = g.params().goal;
    };
    return std::make_unique<gk::Host>(std::move(c));
}

}
