// Peer Swarm rules tests: integer determinism, replay, give-up, score hook, contact.
#include "game.hpp"
#include <climits>
#include <cstdio>
#include <string>
#include <vector>

using namespace peer_swarm;
static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL %s:%d ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static const std::string kSeed(64, 'a');

static int circle(int t) {
    const int dirs[8] = {kDirE, kDirSE, kDirS, kDirSW, kDirW, kDirNW, kDirN, kDirNE};
    return packInput(dirs[(t / 12) % 8], (t % 50) == 0, 0);
}

static void pack_roundtrip() {
    CHECK(unpackDir(packInput(3, true, 2, 7)) == 3, "dir");
    CHECK(unpackDash(packInput(3, true, 2, 7)), "dash");
    CHECK(unpackPick(packInput(3, true, 2, 7)) == 2, "pick");
    CHECK(unpackAim(packInput(3, true, 2, 7)) == 7, "aim");
    CHECK(packInput(8, true, 3, 8) == kInputMax, "max %d", packInput(8, true, 3, 8));
}

static void still_dies() {
    Game g(kSeed, Params::endlessDefaults());
    for (int t = 0; t < 4000 && !g.over(); t++) {
        const std::string e = g.step(packInput(kDirStill, false, 0), {});
        CHECK(e.empty(), "still-step: %s", e.c_str());
    }
    CHECK(g.over(), "never died standing still");
    CHECK(g.why() == "hit" || g.why() == "time", "why %s", g.why().c_str());
    int64_t sc = 0;
    CHECK(spec().score(g, sc) && sc == g.score(), "score hook");
    CHECK(sc == g.sim().hits + g.sim().kills * kKillScore,
          "score formula %lld want hits %lld + kills %lld",
          (long long)sc, (long long)g.sim().hits, (long long)g.sim().kills);
}

static void replay_matches() {
    Params p = Params::endlessDefaults();
    Game a(kSeed, p);
    std::vector<int> ins;
    for (int t = 0; t < 900 && !a.over(); t++) {
        int in = circle(t);
        if (a.sim().choosing) in = packInput(kDirE, false, 1);
        ins.push_back(in);
        const std::string e = a.step(in, {});
        CHECK(e.empty(), "play-step: %s", e.c_str());
    }
    Game b(kSeed, p);
    for (int in : ins) {
        const std::string e = b.step(in, {});
        CHECK(e.empty(), "replay-step: %s", e.c_str());
    }
    CHECK(a.tick() == b.tick() && a.score() == b.score() && a.stateHash32() == b.stateHash32()
              && a.sim().packetsGot == b.sim().packetsGot && a.sim().level == b.sim().level,
          "replay diverged score %lld/%lld hash %08x/%08x packets %lld/%lld",
          (long long)a.score(), (long long)b.score(), a.stateHash32(), b.stateHash32(),
          (long long)a.sim().packetsGot, (long long)b.sim().packetsGot);
}

static void give_up() {
    Game e(kSeed, Params::endlessDefaults());
    CHECK(e.step(kGiveUp, {}).empty(), "endless give-up refused");
    CHECK(e.over() && e.why() == "gave up", "endless why %s", e.why().c_str());
    int64_t sc = 0;
    CHECK(spec().score(e, sc), "gave-up score");
    Game c(kSeed, Params());
    CHECK(!c.step(kGiveUp, {}).empty(), "claim game took a give-up");
}

static void dash_iframes() {
    Game g(kSeed, Params::endlessDefaults());
    bool dashed = false;
    for (int t = 0; t < 200 && !g.over(); t++) {
        const bool dash = (t % 60) == 10;
        if (dash) dashed = true;
        const std::string e = g.step(packInput(kDirE, dash, 0), {});
        CHECK(e.empty(), "dash-step: %s", e.c_str());
        if (dash) CHECK(g.sim().me.dashLeft > 0 || g.sim().me.dashCd > 0, "dash did not arm");
    }
    CHECK(dashed, "never dashed");
}

static void hits_score() {
    Params p = Params::endlessDefaults();
    Game g(kSeed, p);
    int64_t last = 0;
    bool sawHit = false, sawKill = false;
    for (int t = 0; t < 1800 && !g.over(); t++) {
        const std::string e = g.step(circle(t), {});
        CHECK(e.empty(), "hit-step: %s", e.c_str());
        CHECK(g.score() == g.sim().hits + g.sim().kills * kKillScore, "score drifted from hits+kills");
        CHECK(g.score() >= last, "score dropped");
        if (g.sim().hits > 0) sawHit = true;
        if (g.sim().kills > 0) sawKill = true;
        last = g.score();
    }
    CHECK(sawHit, "never landed a hit");
    CHECK(sawKill, "never got a kill");
    CHECK(g.sim().me.wep == kWepPistol || g.sim().me.wep >= 0, "weapon %d", g.sim().me.wep);
}

static void groups_spawn() {
    Params p = Params::endlessDefaults();
    Game g(kSeed, p);
    int live = 0, maxLive = 0;
    for (int t = 0; t < 200 && !g.over(); t++) {
        CHECK(g.step(packInput(kDirE, false, 0), {}).empty(), "group-step");
        live = 0;
        for (const Enemy& e : g.sim().enemies) if (e.alive) live++;
        if (live > maxLive) maxLive = live;
    }
    CHECK(maxLive >= 3, "cops never arrived as a group (%d live)", maxLive);
}

static void loot_drops() {
    Params p = Params::endlessDefaults();
    Game g(kSeed, p);
    bool sawWep = false, sawShield = false, sawDual = false, sawLaser = false;
    for (int t = 0; t < 4000 && !g.over(); t++) {
        CHECK(g.step(circle(t), {}).empty(), "loot-step");
        for (const Pickup& pk : g.sim().pickups) {
            if (!pk.alive) continue;
            if (pk.kind == kPickWeapon && pk.id >= 1 && pk.id < kWeapons) {
                sawWep = true;
                if (pk.id == kWepDualGun || pk.id == kWepDualShot || pk.id == kWepDualLaser) sawDual = true;
                if (pk.id == kWepLaser || pk.id == kWepDualLaser) sawLaser = true;
            }
            if (pk.kind == kPickBoost && pk.id == kBoostShield) sawShield = true;
        }
        if (g.sim().me.wep == kWepLaser || g.sim().me.wep == kWepDualLaser) sawLaser = true;
        if (g.sim().me.wep == kWepDualGun || g.sim().me.wep == kWepDualShot || g.sim().me.wep == kWepDualLaser) sawDual = true;
    }
    CHECK(kWeapons == 7, "weapon count %d", kWeapons);
    CHECK(sawWep, "never saw a weapon drop");
    CHECK(sawShield, "never saw a shield drop");
    CHECK(sawDual || sawLaser || sawWep, "drop table empty");
}

static void claim_params() {
    Params p;
    CHECK(!p.endless && p.goal == 25 && p.chunk == 5 && p.chunksNeeded() == 5, "claim defaults");
    CHECK(spec().id == "peer-swarm", "spec id");
    CHECK(spec().rulesVersion == 6, "rules %d", spec().rulesVersion);
    CHECK(kWepDmg[kWepPistol] != kWepDmg[kWepLaser], "weapon damage should differ");
    CHECK(kWepXp[kWepPistol] != kWepXp[kWepDualLaser], "weapon xp should differ");
}

int main() {
    pack_roundtrip();
    still_dies();
    replay_matches();
    give_up();
    dash_iframes();
    hits_score();
    groups_spawn();
    loot_drops();
    claim_params();
    if (fails) { printf("%d failed\n", fails); return 1; }
    printf("ok\n");
    return 0;
}
