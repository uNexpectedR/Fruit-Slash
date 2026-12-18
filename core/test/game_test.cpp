// Fruit Slash rules tests: integer determinism, three lives, endless give-up, claim refuse give-up.
#include "fruit_slash.h"
#include <climits>
#include <cstdio>
#include <string>
#include <vector>

using namespace fruit_slash;
static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL %s:%d ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static const std::string kSeed(64, 'a');

static int aim(const Game& g) {
    int64_t best = INT64_MAX;
    int in = packInput(kGridX / 2, kGridY / 2, false);
    for (const Body& b : g.bodies()) {
        if (!b.alive || b.sliced || b.kind == kBomb) continue;
        const int64_t dx = b.x - g.px(), dy = b.y - g.py();
        const int64_t d = dx * dx + dy * dy;
        if (d < best) {
            best = d;
            in = packInput((int)(b.x * kGridX / kW), (int)(b.y * kGridY / kH), true);
        }
    }
    return in;
}

static void three_lives_miss() {
    Game g(kSeed, Params::endlessDefaults());
    CHECK(g.lives() == 3, "start lives %d", g.lives());
    for (int t = 0; t < 4000 && !g.over(); t++) {
        const std::string e = g.step(packInput(2, 2, false), {});
        CHECK(e.empty(), "miss-step: %s", e.c_str());
    }
    CHECK(g.over(), "never ended after standing still");
    CHECK(g.lives() == 0, "lives left %d", g.lives());
    CHECK(g.why() == "miss" || g.why() == "time", "why %s", g.why().c_str());
}

static void replay_matches() {
    Params p = Params::endlessDefaults();
    Game a(kSeed, p);
    std::vector<int> ins;
    for (int t = 0; t < 600 && !a.over(); t++) {
        const int in = aim(a);
        ins.push_back(in);
        const std::string e = a.step(in, {});
        CHECK(e.empty(), "play-step: %s", e.c_str());
    }
    Game b(kSeed, p);
    for (int in : ins) {
        const std::string e = b.step(in, {});
        CHECK(e.empty(), "replay-step: %s", e.c_str());
    }
    CHECK(a.tick() == b.tick() && a.score() == b.score() && a.lives() == b.lives()
              && a.stateHash32() == b.stateHash32() && a.fruits() == b.fruits(),
          "replay diverged score %lld/%lld lives %d/%d hash %08x/%08x",
          (long long)a.score(), (long long)b.score(), a.lives(), b.lives(),
          a.stateHash32(), b.stateHash32());
    CHECK(a.score() >= 0, "negative score");
}

static void give_up() {
    Game e(kSeed, Params::endlessDefaults());
    CHECK(e.step(kGiveUp, {}).empty(), "endless give-up refused");
    CHECK(e.over() && e.why() == "gave up", "endless why %s", e.why().c_str());
    Game c(kSeed, Params());
    CHECK(!c.step(kGiveUp, {}).empty(), "claim game took a give-up");
}

static void claim_params() {
    Params p;
    CHECK(!p.endless && p.goal == 20 && p.chunk == 5 && p.chunksNeeded() == 4, "claim defaults");
    CHECK(kStartLives == 3, "lives");
}

int main() {
    three_lives_miss();
    replay_matches();
    give_up();
    claim_params();
    if (fails) { printf("%d failed\n", fails); return 1; }
    printf("ok\n");
    return 0;
}
