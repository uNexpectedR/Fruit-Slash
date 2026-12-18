#pragma once
// Peer Swarm on gamekit (the Logos game SDK). A node on the grid, Waku pings, escalating
// swarm. Deterministic: integers only, xoshiro128** from the game seed, 30 Hz, fixed order.
//
// Endless (scored): survive until a hit with no ZK Shield left; score is alive ticks plus
// packets. Claim: gather `goal` packets, each `chunk` of them a proof of work.

#include <cstdint>
#include <climits>
#include <string>
#include <vector>
#include <nlohmann/json.hpp>
#include "game.h"
#include "sim.hpp"

namespace peer_swarm {

constexpr int kRulesVersion = 1;

// dir 0..8, dash bit, pick 0..3 (0 = none).
constexpr int kDashBit = 9;
constexpr int kPickMul = 18;
constexpr int kInputMax = 8 + kDashBit + 3 * kPickMul;  // 71
constexpr int kGiveUp = kInputMax + 1;

inline int packInput(int dir, bool dash, int pick) {
    if (dir < 0) dir = 0;
    if (dir > 8) dir = 8;
    if (pick < 0) pick = 0;
    if (pick > 3) pick = 3;
    return dir + (dash ? kDashBit : 0) + pick * kPickMul;
}
inline int unpackDir(int in) { return in % kDashBit; }
inline bool unpackDash(int in) { return (in % kPickMul) >= kDashBit; }
inline int unpackPick(int in) { return in / kPickMul; }

struct Params {
    int64_t goal = 25;
    int64_t chunk = 5;
    int64_t minTicks = 0;
    int64_t maxTicks = 36000;
    bool endless = false;
    int64_t chunksNeeded() const { return endless ? INT64_MAX / 4 : (goal + chunk - 1) / chunk; }
    static Params endlessDefaults() {
        Params p;
        p.endless = true;
        p.goal = 0;
        p.chunk = 5;
        p.minTicks = 0;
        p.maxTicks = 216000;
        return p;
    }
    nlohmann::json toJson() const;
    static bool fromJson(const nlohmann::json& j, Params& out);
};

class Game : public gk::Game {
public:
    Game(const std::string& seedHex, const Params& p);

    std::string step(int input, const std::vector<int64_t>& digests) override;
    int64_t tick() const override { return t_; }
    bool over() const override { return over_; }
    bool won() const override { return won_; }
    std::string why() const override { return why_; }
    int64_t chunks() const override { return (int64_t)digested.size(); }
    const std::vector<gk::Queued>& queue() const override { return q_; }
    uint32_t stateHash32() const override;
    nlohmann::json summary() const override;

    const Params& params() const { return p; }
    const Sim& sim() const { return sim_; }
    int64_t score() const { return sim_.score(); }
    bool isEndless() const { return p.endless; }

private:
    void queueWork();

    Params p;
    gk::Rng rng;
    Sim sim_;
    std::vector<gk::Queued> q_;
    std::vector<gk::Queued> digested;
    int64_t t_ = 0;
    int lastInput = 0;
    bool over_ = false, won_ = false;
    std::string why_;
};

gk::Spec spec();

}
