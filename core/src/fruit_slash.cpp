// Fruit Slash rules. Integers only; one random draw per statement (argument-eval order differs
// between GCC and Clang, and the WASM verifier would then disagree with the native build).

#include "fruit_slash.h"

using nlohmann::json;

namespace fruit_slash {

namespace {

constexpr int64_t kR[kKinds] = {
    34 * kU, 36 * kU, 32 * kU, 30 * kU, 30 * kU, 34 * kU, 32 * kU, 44 * kU, 32 * kU
};
constexpr int kPts[kKinds] = {10, 10, 12, 12, 14, 14, 16, 20, 0};

int64_t cellX(int qx) { return ((int64_t)qx * kW) / kGridX + kW / (2 * kGridX); }
int64_t cellY(int qy) { return ((int64_t)qy * kH) / kGridY + kH / (2 * kGridY); }

// Closest point on segment (x1,y1)-(x2,y2) to (cx,cy) is within r.
bool segmentHits(int64_t x1, int64_t y1, int64_t x2, int64_t y2, int64_t cx, int64_t cy, int64_t r) {
    const int64_t dx = x2 - x1, dy = y2 - y1;
    const int64_t fx = cx - x1, fy = cy - y1;
    const int64_t rr = r * r;
    const int64_t len2 = dx * dx + dy * dy;
    if (len2 == 0) return fx * fx + fy * fy <= rr;
    const int64_t tnum = fx * dx + fy * dy;
    if (tnum <= 0) return fx * fx + fy * fy <= rr;
    if (tnum >= len2) {
        const int64_t gx = cx - x2, gy = cy - y2;
        return gx * gx + gy * gy <= rr;
    }
    // |f|² − tnum²/len2 ≤ r²  →  |f|²·len2 − tnum² ≤ r²·len2
    return (fx * fx + fy * fy) * len2 - tnum * tnum <= rr * len2;
}

int headingOf(int64_t dx, int64_t dy) {
    if (dx == 0 && dy == 0) return 0;
    // atan2 in 1° steps via integer comparisons on a 64-entry table is overkill; 16-way is enough
    // for the blade drawing. Quantize to 5.625° (64 dirs) then to degrees.
    static const int COS[64] = {1024,1019,1004,980,946,903,851,792,724,650,569,483,392,297,200,100,0,-100,-200,-297,-392,-483,-569,-650,-724,-792,-851,-903,-946,-980,-1004,-1019,-1024,-1019,-1004,-980,-946,-903,-851,-792,-724,-650,-569,-483,-392,-297,-200,-100,0,100,200,297,392,483,569,650,724,792,851,903,946,980,1004,1019};
    static const int SIN[64] = {0,100,200,297,392,483,569,650,724,792,851,903,946,980,1004,1019,1024,1019,1004,980,946,903,851,792,724,650,569,483,392,297,200,100,0,-100,-200,-297,-392,-483,-569,-650,-724,-792,-851,-903,-946,-980,-1004,-1019,-1024,-1019,-1004,-980,-946,-903,-851,-792,-724,-650,-569,-483,-392,-297,-200,-100};
    int best = 0;
    int64_t bestDot = INT64_MIN;
    for (int i = 0; i < 64; i++) {
        const int64_t d = (int64_t)COS[i] * dx + (int64_t)SIN[i] * dy;
        if (d > bestDot) { bestDot = d; best = i; }
    }
    return (best * 360) / 64;
}

}  // namespace

int64_t isqrt(int64_t n) {
    if (n < 2) return n;
    int64_t x = n, y = (x + 1) / 2;
    while (y < x) { x = y; y = (x + n / x) / 2; }
    return x;
}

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
    bodies_.reserve(kMaxBodies);
}

void Game::spawnThrown(int kind) {
    Body b;
    b.kind = kind;
    b.r = kR[kind];
    b.alive = true;
    const int64_t fromBottomRoll = rng.below(100);
    const int64_t peakY = kH * 12 / 100 + rng.below(kH * 30 / 100);
    const int64_t spinRoll = rng.below(21);
    b.spin = spinRoll - 10;
    b.rot = rng.below(360);
    if (fromBottomRoll < 72) {
        b.x = kW * 10 / 100 + rng.below(kW * 80 / 100);
        b.y = kH + b.r + 10 * kU;
        int64_t rise = b.y - peakY;
        if (rise < 80 * kU) rise = 80 * kU;
        b.vy = -isqrt(2 * kGravity * rise);
        int64_t flight = -b.vy / kGravity;
        if (flight < 8) flight = 8;
        const int64_t pullPct = 35 + rng.below(56);
        const int64_t pull = (kW / 2 - b.x) * pullPct / (100 * flight);
        const int64_t jitter = (int64_t)rng.below(120 * kU) - 60 * kU;
        b.vx = pull + jitter;
    } else {
        const int64_t side = rng.below(2);
        b.x = side == 0 ? -b.r - 8 * kU : kW + b.r + 8 * kU;
        b.y = kH * 55 / 100 + rng.below(kH * 35 / 100);
        int64_t rise = kH + b.r - peakY;
        if (rise < 80 * kU) rise = 80 * kU;
        const int64_t full = -isqrt(2 * kGravity * rise);
        const int64_t scale = 72 + rng.below(21);
        b.vy = full * scale / 100;
        int64_t flight = -b.vy / kGravity;
        if (flight < 12) flight = 12;
        const int64_t lo = side == 0 ? kW * 55 / 100 : kW * 15 / 100;
        const int64_t target = lo + rng.below(kW * 30 / 100);
        b.vx = (target - b.x) / flight;
    }
    bodies_.push_back(b);
}

void Game::maybeSpawn() {
    if (spawnIn_ > 0) { spawnIn_--; return; }
    int live = 0;
    for (const Body& b : bodies_) if (b.alive && !b.sliced) live++;
    if (live >= kMaxBodies) { spawnIn_ = 4; return; }
    const int64_t wave = spawned_ / 8;
    const int64_t bombRoll = rng.below(100);
    int kind = 0;
    if (wave >= 1 && bombRoll < 12) kind = kBomb;
    else kind = (int)rng.below(8);
    spawnThrown(kind);
    spawned_++;
    int64_t delay = 18 - wave;
    if (delay < 8) delay = 8;
    spawnIn_ = delay;
}

void Game::queueWork() {
    const int64_t earned = fruits_ / p.chunk;
    int64_t have = (int64_t)(q_.size() + digested.size());
    const int64_t cap = p.endless ? INT64_MAX / 4 : p.chunksNeeded();
    if (earned <= have) return;
    const uint32_t h = stateHash32();
    while (have < earned && have < cap) {
        q_.push_back({t_, h});
        have++;
    }
}

void Game::loseLife(const char* whyHit) {
    if (lives_ <= 0) return;
    lives_--;
    combo_ = 0;
    comboUntil_ = 0;
    if (lives_ <= 0) {
        over_ = true;
        won_ = false;
        why_ = whyHit;
        q_.clear();
    }
}

void Game::hit(Body& b) {
    if (!b.alive || b.sliced) return;
    b.sliced = true;
    if (b.kind == kBomb) {
        loseLife("bomb");
        return;
    }
    if (t_ > comboUntil_) combo_ = 0;
    const int64_t pts = (int64_t)kPts[b.kind] + combo_ * 2;
    score_ += pts;
    fruits_++;
    combo_++;
    comboUntil_ = t_ + kComboWindow;
    queueWork();
}

void Game::slashStroke(int64_t x0, int64_t y0, int64_t x1, int64_t y1) {
    const int64_t dx = x1 - x0, dy = y1 - y0;
    if (dx * dx + dy * dy < kMinSlash * kMinSlash) return;
    heading_ = headingOf(dx, dy);
    for (Body& b : bodies_) {
        if (!b.alive || b.sliced) continue;
        if (segmentHits(x0, y0, x1, y1, b.x, b.y, b.r + 4 * kU)) hit(b);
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
        if (c != (int64_t)digested.size()) return "chunk " + std::to_string(c) + " out of order at tick " + std::to_string(t_);
        if (q_.empty()) return "chunk " + std::to_string(c) + " with nothing to digest at tick " + std::to_string(t_);
        digested.push_back(q_.front());
        q_.erase(q_.begin());
    }

    maybeSpawn();

    const int64_t ground = kH - 48 * kU;
    std::vector<Body> next;
    next.reserve(bodies_.size());
    for (Body& b : bodies_) {
        if (!b.alive) continue;
        if (b.sliced) continue;   // shown on last picture, drop now
        b.vy += kGravity;
        b.x += b.vx;
        b.y += b.vy;
        b.rot += b.spin;
        if (!b.inPlay && b.y < ground) b.inPlay = true;
        if (b.inPlay && b.y - b.r > kH + 20 * kU) {
            if (b.kind != kBomb) loseLife("miss");
            continue;
        }
        if (b.x < -kW / 4 || b.x > kW + kW / 4) continue;
        next.push_back(b);
    }
    bodies_.swap(next);

    const int64_t nx = cellX(unpackX(raw));
    const int64_t ny = cellY(unpackY(raw));
    const bool ns = unpackSlash(raw);
    if (!over_ && ns) slashStroke(px_, py_, nx, ny);
    px_ = nx;
    py_ = ny;
    slash_ = ns;

    if (!over_ && !p.endless && fruits_ >= p.goal && t_ >= p.minTicks
            && (int64_t)digested.size() >= p.chunksNeeded()) {
        over_ = true;
        won_ = true;
        why_ = "goal";
    }
    if (!over_ && t_ >= p.maxTicks) { over_ = true; why_ = "time"; }
    t_++;
    return "";
}

uint32_t Game::stateHash32() const {
    uint32_t h = 0x811c9dc5u;
    auto mix = [&](int64_t v) { h = (h ^ (uint32_t)v) * 16777619u; };
    mix(t_); mix(score_); mix(fruits_); mix(lives_); mix(combo_); mix(px_); mix(py_); mix(slash_ ? 1 : 0);
    mix((int64_t)bodies_.size());
    for (const Body& b : bodies_) {
        mix(b.x); mix(b.y); mix(b.vx); mix(b.vy); mix(b.kind); mix(b.sliced ? 1 : 0);
    }
    for (int i = 0; i < 4; i++) mix(rng.s[i]);
    mix((int64_t)q_.size()); mix((int64_t)digested.size());
    return h;
}

json Game::summary() const {
    json j = {{"score", score_}, {"fruits", fruits_}, {"lives", lives_}, {"chunks", (int64_t)digested.size()}};
    return j;
}

gk::Spec spec() {
    gk::Spec s;
    s.id = "fruit-slash";
    s.rulesVersion = kRulesVersion;
    s.make = [](const std::string& seedHex, const json& params, gk::Limits& lim, std::string& why) -> std::unique_ptr<gk::Game> {
        Params p;
        if (!Params::fromJson(params.is_object() ? params : json::object(), p)) { why = "bad params"; return nullptr; }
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
