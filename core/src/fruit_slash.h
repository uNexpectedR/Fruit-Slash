#pragma once
// Fruit Slash on gamekit (the Logos game SDK). Deterministic by construction: integers only,
// seeded randomness, a fixed 30 Hz tick, a fixed update order. The view draws; the core decides.
//
// Endless (scored): three lives, miss a fruit or hit a bomb and you lose one, score is the points
// when the run ends. Claim: slice `goal` fruits with those three lives; each `chunk` fruits is a
// proof of work the gifter will replay.

#include <cstdint>
#include <climits>
#include <string>
#include <vector>
#include <nlohmann/json.hpp>
#include "game.h"

namespace fruit_slash {

constexpr int kRulesVersion = 1;
constexpr int kTickHz = 30;
constexpr int64_t kU = 16;                 // units per px
constexpr int64_t kW = 960 * kU;           // world width
constexpr int64_t kH = 640 * kU;           // world height
constexpr int64_t kGravity = 30;           // units / tick²  (~1680 px/s²)

// Pointer on a 240×160 grid (4 px cells) plus a slash bit. Give-up is one past the last cell.
constexpr int kGridX = 240, kGridY = 160;
constexpr int kCells = kGridX * kGridY;
constexpr int kInputMax = 2 * kCells - 1;
constexpr int kGiveUp = kInputMax + 1;
inline int packInput(int qx, int qy, bool slash) {
    if (qx < 0) qx = 0;
    if (qx >= kGridX) qx = kGridX - 1;
    if (qy < 0) qy = 0;
    if (qy >= kGridY) qy = kGridY - 1;
    return qx + kGridX * qy + (slash ? kCells : 0);
}
inline int unpackX(int in) { return (in % kCells) % kGridX; }
inline int unpackY(int in) { return (in % kCells) / kGridX; }
inline bool unpackSlash(int in) { return in >= kCells && in <= kInputMax; }

constexpr int kKinds = 9;                  // 0..7 fruit, 8 bomb
constexpr int kBomb = 8;
constexpr int kMaxBodies = 16;
constexpr int64_t kMinSlash = 6 * kU;      // ignore a twitch
constexpr int64_t kComboWindow = 45;       // ticks a combo stays open
constexpr int kStartLives = 3;

struct Params {
    int64_t goal = 20;        // fruits to slice for a claim win
    int64_t chunk = 5;        // fruits per proof-of-work chunk
    int64_t minTicks = 0;
    int64_t maxTicks = 36000; // 20 minutes
    bool endless = false;
    int64_t chunksNeeded() const { return endless ? INT64_MAX / 2 : (goal + chunk - 1) / chunk; }
    static Params endlessDefaults() {
        Params p;
        p.endless = true;
        p.goal = 0;
        p.chunk = 5;
        p.minTicks = 0;
        p.maxTicks = 216000;  // two hours: lives end the run, not the clock
        return p;
    }
    nlohmann::json toJson() const;
    static bool fromJson(const nlohmann::json& j, Params& out);
};

struct Body {
    int64_t x = 0, y = 0, vx = 0, vy = 0, r = 0;
    int kind = 0;
    int64_t rot = 0, spin = 0;
    bool alive = false;
    bool sliced = false;
    bool inPlay = false;
};

struct Game : public gk::Game {
    explicit Game(const std::string& seedHex, const Params& p);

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
    const std::vector<Body>& bodies() const { return bodies_; }
    int64_t score() const { return score_; }
    int lives() const { return lives_; }
    int64_t combo() const { return combo_; }
    int64_t fruits() const { return fruits_; }
    int64_t px() const { return px_; }
    int64_t py() const { return py_; }
    bool slashing() const { return slash_; }
    int64_t heading() const { return heading_; }   // 0..359, last slash direction
    bool isEndless() const { return p.endless; }

  private:
    void spawnThrown(int kind);
    void maybeSpawn();
    void slashStroke(int64_t x0, int64_t y0, int64_t x1, int64_t y1);
    void hit(Body& b);
    void loseLife(const char* whyHit);
    void queueWork();

    Params p;
    gk::Rng rng;
    std::vector<Body> bodies_;
    std::vector<gk::Queued> q_;
    std::vector<gk::Queued> digested;

    int64_t t_ = 0, score_ = 0, fruits_ = 0, combo_ = 0, comboUntil_ = 0;
    int lives_ = kStartLives;
    int64_t spawnIn_ = 18;
    int64_t spawned_ = 0;
    int lastInput = 0;
    int64_t px_ = kW / 2, py_ = kH / 2, heading_ = 0;
    bool slash_ = false;
    bool over_ = false, won_ = false;
    std::string why_;
};

gk::Spec spec();
int64_t isqrt(int64_t n);

}
