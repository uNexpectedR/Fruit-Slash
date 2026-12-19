#include "view.hpp"
#include "game.hpp"

using nlohmann::json;

namespace peer_swarm {

int64_t jsonNum(const json& j, const char* k, int64_t fallback) {
    if (!j.contains(k) || !j[k].is_number()) return fallback;
    if (j[k].is_number_integer()) return j[k].get<int64_t>();
    return (int64_t)j[k].get<double>();
}

namespace {

int dirFromKeys(const json& in) {
    const int dx = (in.value("right", false) ? 1 : 0) - (in.value("left", false) ? 1 : 0);
    const int dy = (in.value("down", false) ? 1 : 0) - (in.value("up", false) ? 1 : 0);
    if (dx == 0 && dy == 0) return kDirStill;
    return dir8(dx, dy);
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

json nodePic(const Node& n, int64_t ox, int64_t oy, int64_t ww, int64_t hh, const Sim& s, bool center) {
    json j = {
        {"x", center ? ww / 2 : vx(n.x, ox, ww)},
        {"y", center ? hh / 2 : vy(n.y, oy, ww, hh)},
        {"r", vr(kNodeR, ww)},
        {"hp", n.hp}, {"maxHp", n.maxHp},
        {"dash", n.dashLeft > 0}, {"dashCd", n.dashCd},
        {"iframes", n.hurt > 0 || n.dashLeft > 0},
        {"trace", n.trace}, {"moving", n.moving}, {"dir", n.dir},
        {"aim", n.aim}, {"wep", n.wep},
        {"wepLv", (n.wep >= 0 && n.wep < kWeapons && s.wepLv[n.wep] > 0) ? s.wepLv[n.wep] : 1}
    };
    return j;
}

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
        const int64_t w = jsonNum(in, "w", 960);
        const int64_t h = jsonNum(in, "h", 640);
        const int64_t dx = jsonNum(in, "aimX", w / 2) - w / 2;
        const int64_t dy = jsonNum(in, "aimY", h / 2) - h / 2;
        if (dx * dx + dy * dy >= 16) {
            aim = dir256(dx, dy);
            lastAim = aim;
        }
    }
    return packInput(dir, dash, pick, aim);
}

void fillPicture(const Sim& s, const Node& cam, int64_t ww, int64_t hh, json& out) {
    const int64_t ox = cam.x, oy = cam.y;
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
    json offered = json::array();
    if (s.choosing) {
        for (int i = 0; i < s.nOffer; i++) offered.push_back(s.offer[i]);
    }
    json ups = json::array();
    for (int i = 0; i < kUpgrades; i++) ups.push_back(s.up[i]);
    const bool camIsMe = (&cam == &s.me);
    out["me"] = nodePic(cam, ox, oy, ww, hh, s, true);
    if (s.duo) {
        const Node& other = camIsMe ? s.mate : s.me;
        out["mate"] = nodePic(other, ox, oy, ww, hh, s, false);
    }
    out["enemies"] = enemies;
    out["pings"] = pings;
    out["packets"] = drops;
    out["pickups"] = loot;
    out["t"] = s.t;
    out["tick"] = s.t;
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
    out["seconds"] = s.aliveTicks / kTickHz;
    out["world"] = {
        {"x", vx(0, ox, ww)}, {"y", vy(0, oy, ww, hh)},
        {"s", vr(kWorld, ww)}, {"grid", vr(40 * kU, ww)}
    };
    out["over"] = s.dead;
    out["ok"] = true;
    out["duo"] = s.duo;
}

}
