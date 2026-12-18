#include "game.hpp"

using nlohmann::json;

namespace peer_swarm {

json Params::toJson() const {
    json j = {{"goal", goal}, {"chunk", chunk}, {"minTicks", minTicks}, {"maxTicks", maxTicks}};
    if (endless) j["endless"] = true;
    return j;
}

bool Params::fromJson(const json& j, Params& o) {
    if (!j.is_object()) return false;
    if (j.contains("endless") && !j["endless"].is_boolean()) return false;
    o = j.value("endless", false) ? endlessDefaults() : Params();
    auto get = [&](const char* k, int64_t& v, int64_t lo, int64_t hi) {
        if (!j.contains(k)) return true;
        if (!j[k].is_number_integer()) return false;
        v = j[k].get<int64_t>();
        return v >= lo && v <= hi;
    };
    return get("goal", o.goal, 0, 10000) && get("chunk", o.chunk, 1, 1000)
        && get("minTicks", o.minTicks, 0, 1000000) && get("maxTicks", o.maxTicks, 1, 10000000);
}

Game::Game(const std::string& seedHex, const Params& params) : p(params) {
    rng.seed(seedHex);
    sim_.reset(&rng);
}

void Game::queueWork() {
    const int64_t earned = sim_.packetsGot / p.chunk;
    int64_t have = (int64_t)(q_.size() + digested.size());
    const int64_t cap = p.endless ? INT64_MAX / 4 : p.chunksNeeded();
    if (earned <= have) return;
    const uint32_t h = stateHash32();
    while (have < earned && have < cap) {
        q_.push_back({t_, h});
        have++;
    }
}

std::string Game::step(int input, const std::vector<int64_t>& digests) {
    if (over_) return "the game is over";
    if (input != -1 && input != kGiveUp && (input < 0 || input > kInputMax))
        return "bad input at tick " + std::to_string(t_);
    const int raw = input == -1 ? lastInput : input;
    if (input != -1) lastInput = input;

    if (raw == kGiveUp) {
        if (!p.endless) return "giving up is for endless games, at tick " + std::to_string(t_);
        over_ = true;
        won_ = false;
        why_ = "gave up";
        q_.clear();
        t_++;
        return "";
    }

    for (int64_t c : digests) {
        if (c != (int64_t)digested.size())
            return "chunk " + std::to_string(c) + " out of order at tick " + std::to_string(t_);
        if (q_.empty())
            return "chunk " + std::to_string(c) + " with nothing to digest at tick " + std::to_string(t_);
        digested.push_back(q_.front());
        q_.erase(q_.begin());
    }

    sim_.tick(unpackDir(raw), unpackDash(raw), unpackPick(raw), unpackAim(raw));
    queueWork();

    if (sim_.dead && !over_) {
        over_ = true;
        won_ = false;
        why_ = "hit";
        q_.clear();
    }
    if (!over_ && !p.endless && sim_.packetsGot >= p.goal && t_ >= p.minTicks
            && (int64_t)digested.size() >= p.chunksNeeded()) {
        over_ = true;
        won_ = true;
        why_ = "goal";
    }
    if (!over_ && t_ >= p.maxTicks) {
        over_ = true;
        why_ = "time";
    }
    t_++;
    return "";
}

uint32_t Game::stateHash32() const {
    uint32_t h = 0x811c9dc5u;
    auto mix = [&](int64_t v) { h = (h ^ (uint32_t)v) * 16777619u; };
    mix(t_);
    mix(sim_.aliveTicks);
    mix(sim_.packetsGot);
    mix(sim_.hits);
    mix(sim_.kills);
    mix(sim_.xp);
    mix(sim_.level);
    mix(sim_.wave);
    mix(sim_.me.x);
    mix(sim_.me.y);
    mix(sim_.me.hp);
    mix(sim_.me.wep);
    mix(sim_.me.trace);
    mix(sim_.me.dashLeft);
    mix(sim_.choosing ? 1 : 0);
    mix(sim_.dead ? 1 : 0);
    for (int i = 0; i < kUpgrades; i++) mix(sim_.up[i]);
    for (int i = 0; i < 4; i++) mix(rng.s[i]);
    int n = 0;
    for (const Enemy& e : sim_.enemies) {
        if (!e.alive) continue;
        mix(e.x); mix(e.y); mix(e.hp); mix(e.kind);
        if (++n > 24) break;
    }
    mix((int64_t)q_.size());
    mix((int64_t)digested.size());
    return h;
}

json Game::summary() const {
    json j = {
        {"score", sim_.score()},
        {"packets", sim_.packetsGot},
        {"hits", sim_.hits},
        {"kills", sim_.kills},
        {"seconds", sim_.aliveTicks / kTickHz},
        {"level", sim_.level},
        {"wave", sim_.wave},
        {"chunks", (int64_t)digested.size()}
    };
    return j;
}

gk::Spec spec() {
    gk::Spec s;
    s.id = "peer-swarm";
    s.rulesVersion = kRulesVersion;
    s.make = [](const std::string& seedHex, const json& params, gk::Limits& lim, std::string& why)
        -> std::unique_ptr<gk::Game> {
        Params p;
        if (!Params::fromJson(params.is_object() ? params : json::object(), p)) {
            why = "bad params";
            return nullptr;
        }
        lim.goalChunks = p.chunksNeeded();
        lim.minTicks = p.minTicks;
        lim.maxTicks = p.maxTicks;
        lim.tickHz = kTickHz;
        return std::make_unique<Game>(seedHex, p);
    };
    s.score = [](const gk::Game& gg, int64_t& score) {
        const Game& g = static_cast<const Game&>(gg);
        if (!g.params().endless || !g.over()) return false;
        score = g.score();
        return true;
    };
    s.lowerIsBetter = false;
    s.scoreUnit = "points";
    return s;
}

}
