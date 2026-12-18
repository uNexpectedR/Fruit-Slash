#include "peer_swarm_host.h"
#include "game.hpp"
#include <mutex>
#include <string>

using nlohmann::json;

namespace peer_swarm {

namespace {

int64_t numI(const json& j, const char* k, int64_t fallback) {
    if (!j.contains(k) || !j[k].is_number()) return fallback;
    if (j[k].is_number_integer()) return j[k].get<int64_t>();
    return (int64_t)j[k].get<double>();
}

int dirFromKeys(const json& in) {
    const int dx = (in.value("right", false) ? 1 : 0) - (in.value("left", false) ? 1 : 0);
    const int dy = (in.value("down", false) ? 1 : 0) - (in.value("up", false) ? 1 : 0);
    if (dx == 0 && dy == 0) return kDirStill;
    return dir8(dx, dy);
}

int packFromView(const json& in, int& lastAim) {
    const int dir = dirFromKeys(in);
    const bool dash = in.contains("dash") && in["dash"].is_boolean() && in["dash"].get<bool>();
    int pick = 0;
    if (in.contains("pick") && in["pick"].is_number_integer()) {
        pick = (int)in["pick"].get<int64_t>();
        if (pick < 0) pick = 0;
        if (pick > 3) pick = 3;
    }
    int aim = lastAim;
    if (in.contains("aimX") && in.contains("aimY")) {
        const int64_t w = numI(in, "w", 960);
        const int64_t h = numI(in, "h", 640);
        const int64_t dx = numI(in, "aimX", w / 2) - w / 2;
        const int64_t dy = numI(in, "aimY", h / 2) - h / 2;
        if (dx * dx + dy * dy >= 16) {
            aim = dir256(dx, dy);
            lastAim = aim;
        }
    }
    return packInput(dir, dash, pick, aim);
}

int64_t vx(int64_t world, int64_t origin, int64_t w) {
    return (world - origin) * w / kViewW + w / 2;
}
int64_t vy(int64_t world, int64_t origin, int64_t w, int64_t h) {
    return (world - origin) * w / kViewW + h / 2;
}
int64_t vr(int64_t r, int64_t w) {
    int64_t o = r * w / kViewW;
    return o < 1 ? 1 : o;
}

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
        const int64_t w = numI(in, "w", 960);
        const int64_t h = numI(in, "h", 640);
        const int64_t ww = w > 0 ? w : 960;
        const int64_t hh = h > 0 ? h : 640;
        const int64_t ox = s.me.x, oy = s.me.y;
        json enemies = json::array();
        for (const Enemy& e : s.enemies) {
            if (!e.alive) continue;
            const int64_t x = vx(e.x, ox, ww), y = vy(e.y, oy, ww, hh), r = vr(e.r, ww);
            if (x < -r || y < -r || x > ww + r || y > hh + r) continue;
            enemies.push_back({x, y, r, e.kind, e.hp, e.maxHp, e.slow > 0 ? 1 : 0, e.dir});
        }
        json pings = json::array();
        for (const Ping& p : s.pings) {
            if (!p.alive) continue;
            pings.push_back({vx(p.x, ox, ww), vy(p.y, oy, ww, hh), vr(p.r, ww), p.style, p.dir, p.wep});
        }
        json drops = json::array();
        for (const Packet& p : s.packets) {
            if (!p.alive) continue;
            drops.push_back({vx(p.x, ox, ww), vy(p.y, oy, ww, hh)});
        }
        json loot = json::array();
        for (const Pickup& p : s.pickups) {
            if (!p.alive) continue;
            loot.push_back({vx(p.x, ox, ww), vy(p.y, oy, ww, hh), vr(kLootR, ww), p.kind, p.id});
        }
        json trail = json::array();
        const int n = s.trailN;
        for (int k = n - 1; k >= 0; k--) {
            const TrailPt& pt = s.trail[(s.trailI - 1 - k + kTrail * 4) % kTrail];
            trail.push_back(vx(pt.x, ox, ww));
            trail.push_back(vy(pt.y, oy, ww, hh));
        }
        json offered = json::array();
        if (s.choosing) {
            for (int i = 0; i < s.nOffer; i++) offered.push_back(s.offer[i]);
        }
        json ups = json::array();
        for (int i = 0; i < kUpgrades; i++) ups.push_back(s.up[i]);
        out["me"] = {
            {"x", ww / 2}, {"y", hh / 2}, {"r", vr(kNodeR, ww)},
            {"hp", s.me.hp}, {"maxHp", s.me.maxHp},
            {"dash", s.me.dashLeft > 0}, {"dashCd", s.me.dashCd},
            {"iframes", s.me.hurt > 0 || s.me.dashLeft > 0},
            {"trace", s.me.trace}, {"moving", s.me.moving}, {"dir", s.me.dir},
            {"aim", s.me.aim}, {"wep", s.me.wep},
            {"wepLv", (s.me.wep >= 0 && s.me.wep < kWeapons && s.wepLv[s.me.wep] > 0) ? s.wepLv[s.me.wep] : 1}
        };
        out["enemies"] = enemies;
        out["pings"] = pings;
        out["packets"] = drops;
        out["pickups"] = loot;
        out["t"] = s.t;
        out["trail"] = trail;
        out["burst"] = {
            {"on", s.burst.life > 0},
            {"x", vx(s.burst.x, ox, ww)},
            {"y", vy(s.burst.y, oy, ww, hh)},
            {"r", vr(s.burst.r, ww)},
            {"life", s.burst.life},
            {"max", s.burst.max}
        };
        out["mesh"] = {
            {"on", s.meshWave.life > 0},
            {"x", vx(s.meshWave.x, ox, ww)},
            {"y", vy(s.meshWave.y, oy, ww, hh)},
            {"r", vr(s.meshWave.r, ww)},
            {"life", s.meshWave.life},
            {"max", s.meshWave.max},
            {"stacks", s.up[kUpMesh]}
        };
        out["xp"] = s.xp;
        out["need"] = s.need;
        out["level"] = s.level;
        out["speedBoost"] = s.speedBoost;
        out["triggerBoost"] = s.triggerBoost;
        out["wave"] = s.wave;
        out["packetsGot"] = s.packetsGot;
        out["hits"] = s.hits;
        out["kills"] = s.kills;
        out["score"] = s.score();
        out["choosing"] = s.choosing;
        out["offered"] = offered;
        out["upgrades"] = ups;
        out["endless"] = g.isEndless();
        out["seconds"] = s.aliveTicks / kTickHz;
        out["goal"] = g.params().goal;
        out["world"] = {
            {"x", vx(0, ox, ww)}, {"y", vy(0, oy, ww, hh)},
            {"s", vr(kWorld, ww)}, {"grid", vr(40 * kU, ww)}
        };
    };
    return std::make_unique<gk::Host>(std::move(c));
}

}
