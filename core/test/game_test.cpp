// Peer Swarm rules tests: integer determinism, replay, give-up, score hook, contact.
#include "game.hpp"
#include "record.h"
#include "duo.hpp"
#include "board.h"
#include <climits>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <string>
#include <thread>
#include <vector>
#include <nlohmann/json.hpp>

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
    CHECK(unpackAim(packInput(3, false, 0, 192)) == 192, "aim256");
    CHECK(packInput(8, true, 3, 255) == kInputMax, "max %d", packInput(8, true, 3, 255));
    CHECK(dir256(100, 0) == 0, "east %d", dir256(100, 0));
    CHECK(dir256(0, 100) == 64, "south %d", dir256(0, 100));
    CHECK(dir256(-100, 0) == 128, "west %d", dir256(-100, 0));
    CHECK(dir256(0, -100) == 192, "north %d", dir256(0, -100));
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

static int aimNearest(const Sim& s) {
    int64_t bd = INT64_MAX;
    int64_t dx = 1, dy = 0;
    for (const Enemy& e : s.enemies) {
        if (!e.alive) continue;
        const int64_t d = dist2(s.me.x, s.me.y, e.x, e.y);
        if (d < bd) {
            bd = d;
            dx = e.x - s.me.x;
            dy = e.y - s.me.y;
        }
    }
    return dir256(dx, dy);
}

static void hits_score() {
    Params p = Params::endlessDefaults();
    Game g(kSeed, p);
    int64_t last = 0;
    bool sawHit = false, sawKill = false;
    const int dirs[8] = {kDirE, kDirSE, kDirS, kDirSW, kDirW, kDirNW, kDirN, kDirNE};
    for (int t = 0; t < 1800 && !g.over(); t++) {
        const int in = packInput(dirs[(t / 12) % 8], (t % 50) == 0, 0, aimNearest(g.sim()));
        const std::string e = g.step(in, {});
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
    gk::Rng rng;
    rng.seed(kSeed);
    Sim s;
    s.reset(&rng);
    bool sawWep = false, sawWepUp = false, sawShield = false, sawDual = false, sawLaser = false;
    bool sawId[kWeapons] = {};
    auto note = [&]() {
        for (const Pickup& pk : s.pickups) {
            if (!pk.alive) continue;
            if (pk.kind == kPickWeapon && pk.id >= 0 && pk.id < kWeapons) {
                sawWep = true;
                sawId[pk.id] = true;
                if (wepIsDual(pk.id)) sawDual = true;
                if (wepFamily(pk.id) == kWepLaser) sawLaser = true;
            }
            if (pk.kind == kPickWepUp) sawWepUp = true;
            if (pk.kind == kPickBoost && pk.id == kBoostShield) sawShield = true;
        }
    };
    note();
    for (int i = 0; i < 400; i++) {
        for (Pickup& pk : s.pickups) pk.alive = false;
        s.lootIn = 0;
        s.spawnLoot();
        note();
    }
    CHECK(kWeapons == 8, "weapon count %d", kWeapons);
    CHECK(wepDualId(kWepPistol) == kWepDualGun, "pistol dual");
    CHECK(wepDualId(kWepMachine) == kWepDualMachine, "mg dual");
    CHECK(kLootGrab > 20 * kU, "grab");
    CHECK(sawWep, "never saw a weapon drop");
    CHECK(sawWepUp, "never saw a weapon-upgrade drop");
    CHECK(sawShield, "never saw a shield drop");
    CHECK(sawDual, "never saw a dual drop");
    CHECK(sawLaser, "never saw a laser drop");
    for (int i = 0; i < kWeapons; i++) CHECK(sawId[i], "weapon %d never dropped", i);
}

static const Ping* firstPing(const Sim& s) {
    for (const Ping& p : s.pings) if (p.alive) return &p;
    return nullptr;
}

static void shots_from_barrel() {
    Game east(kSeed, Params::endlessDefaults());
    const Ping* pe = nullptr;
    for (int t = 0; t < 30 && !pe; t++) {
        CHECK(east.step(packInput(kDirStill, false, 0, 0), {}).empty(), "east-fire");
        pe = firstPing(east.sim());
    }
    CHECK(pe, "no east shot");
    const int64_t edx = pe->x - east.sim().me.x;
    const int64_t edy = pe->y - east.sim().me.y;
    CHECK(edx > 40 * kU, "east shot should leave the barrel, not the chest (dx=%lld)", (long long)edx);
    CHECK(edy < 0, "barrel is above the feet (dy=%lld)", (long long)edy);

    Game west(kSeed, Params::endlessDefaults());
    const Ping* pw = nullptr;
    for (int t = 0; t < 30 && !pw; t++) {
        CHECK(west.step(packInput(kDirStill, false, 0, 128), {}).empty(), "west-fire");
        pw = firstPing(west.sim());
    }
    CHECK(pw, "no west shot");
    const int64_t wdx = pw->x - west.sim().me.x;
    CHECK(wdx < -kNodeR, "west shot should leave the barrel, not the chest (dx=%lld)", (long long)wdx);
}

static void shield_burst_with_mesh() {
    Sim s;
    s.reset(nullptr);
    s.up[kUpMesh] = 1;
    Pickup pk;
    pk.x = s.me.x;
    pk.y = s.me.y;
    pk.kind = kPickBoost;
    pk.id = kBoostShield;
    pk.alive = true;
    s.pickups.push_back(pk);
    s.fireIn = 50;
    s.tick(kDirStill, false, 0, 0);
    CHECK(s.me.maxHp == 3, "shield should raise max hp, got %lld", (long long)s.me.maxHp);
    CHECK(s.burst.life > 0, "shield pickup should explode");
    CHECK(s.burst.r >= 160 * kU, "shield burst radius %lld", (long long)s.burst.r);
    const int64_t shieldR = s.burst.r;
    const int64_t shieldLife = s.burst.life;
    s.fireIn = 0;
    s.tick(kDirStill, false, 0, 0);
    CHECK(s.burst.r == shieldR, "mesh shot must not eat the shield burst (r %lld vs %lld)",
          (long long)s.burst.r, (long long)shieldR);
    CHECK(s.burst.life > 0 && s.burst.life <= shieldLife,
          "shield burst should keep playing (life %lld)", (long long)s.burst.life);
    CHECK(s.meshWave.life > 0, "mesh wave should run beside the shield burst");
}

static void dual_pickup_switches() {
    Sim s;
    s.reset(nullptr);
    s.me.wep = kWepDualGun;
    s.wepLv[kWepDualGun] = 2;
    s.applyWeapon(kWepShotgun);
    CHECK(s.me.wep == kWepShotgun, "dual pistols should switch to shotgun, got %d", s.me.wep);
    s.me.wep = kWepDualMachine;
    s.wepLv[kWepDualMachine] = 3;
    s.applyWeapon(kWepLaser);
    CHECK(s.me.wep == kWepLaser, "dual MG should switch to laser, got %d", s.me.wep);
    s.me.wep = kWepDualGun;
    s.applyWeapon(kWepPistol);
    CHECK(s.me.wep == kWepDualGun, "same-family single must not drop dual, got %d", s.me.wep);
}

static void claim_params() {
    Params p;
    CHECK(!p.endless && p.goal == 25 && p.chunk == 5 && p.chunksNeeded() == 5, "claim defaults");
    CHECK(spec().id == "peer-swarm", "spec id");
    CHECK(spec().rulesVersion == 19, "rules %d", spec().rulesVersion);
    CHECK(Node{}.hp == 2 && Node{}.maxHp == 2, "start hp");
    CHECK(levelNeed(1) == 16, "need L1 %lld", (long long)levelNeed(1));
    CHECK(levelNeed(3) > levelNeed(1), "levels should cost more XP");
    CHECK(kWepDmg[kWepPistol] != kWepDmg[kWepLaser], "weapon damage should differ");
    CHECK(kWepXp[kWepPistol] != kWepXp[kWepDualLaser], "weapon xp should differ");
    CHECK(kWepLvMax == 5, "gun levels");
    CHECK(kAimWays == 256, "aim ways");
}

static void gun_levels_and_far_loot() {
    Game g(kSeed, Params::endlessDefaults());
    CHECK(g.sim().wepLv[kWepPistol] == 1, "pistol starts L1");
    CHECK(g.sim().wepLv[kWepShotgun] == 0, "shotgun locked");
    const int64_t min2 = (80LL * kU) * (80LL * kU);
    std::vector<std::pair<int64_t, int64_t>> seen;
    for (int t = 0; t < 2500 && !g.over(); t++) {
        CHECK(g.step(circle(t), {}).empty(), "lv-step");
        for (const Pickup& pk : g.sim().pickups) {
            if (!pk.alive) continue;
            bool old = false;
            for (const auto& s : seen) if (s.first == pk.x && s.second == pk.y) old = true;
            if (old) continue;
            seen.push_back({pk.x, pk.y});
            CHECK(dist2(pk.x, pk.y, g.sim().me.x, g.sim().me.y) > min2,
                  "loot spawned too close");
        }
    }
    CHECK((int)seen.size() >= 2, "start-of-run loot should be on the map");
    CHECK(g.sim().wepLv[kWepPistol] >= 1, "pistol level held");
}

static void progressive_cops_and_xp() {
    Game g(kSeed, Params::endlessDefaults());
    CHECK(g.sim().need == levelNeed(1), "start need");
    CHECK(g.sim().level == 1, "start level");
    int firstLive = 0;
    bool firstWereEasy = true;
    bool sawFirst = false;
    for (int t = 0; t < 90 && !g.over(); t++) {
        CHECK(g.step(packInput(kDirE, (t % 40) == 8, 0, aimNearest(g.sim())), {}).empty(), "early-step");
        int live = 0;
        for (const Enemy& e : g.sim().enemies) {
            if (!e.alive) continue;
            live++;
            sawFirst = true;
            if (e.kind != kKindTracker) firstWereEasy = false;
        }
        if (live > firstLive) firstLive = live;
    }
    CHECK(sawFirst, "first cops never showed");
    CHECK(firstWereEasy, "first cops should be the easy kind");
    CHECK(firstLive >= 2 && firstLive <= 4, "first wave size %d", firstLive);

    int lateLive = 0, maxLate = 0;
    bool sawTough = false;
    for (int t = 90; t < 1400 && !g.over(); t++) {
        CHECK(g.step(packInput(kDirE, (t % 60) == 10, 0, aimNearest(g.sim())), {}).empty(), "late-step");
        lateLive = 0;
        for (const Enemy& e : g.sim().enemies) {
            if (!e.alive) continue;
            lateLive++;
            if (e.kind == kKindCrawler || e.kind == kKindCensor) sawTough = true;
        }
        if (lateLive > maxLate) maxLate = lateLive;
    }
    CHECK(maxLate >= firstLive, "later waves should not shrink (%d then %d)", firstLive, maxLate);
    CHECK(g.sim().wave >= 2, "waves should progress (%lld)", (long long)g.sim().wave);
    if (g.sim().wave >= 3) CHECK(sawTough || maxLate > firstLive, "cops should get tougher or more numerous");
    CHECK(g.sim().need >= levelNeed(g.sim().level), "need keeps up with level");
}

static std::string toHex(const std::vector<unsigned char>& b) {
    static const char* d = "0123456789abcdef";
    std::string s;
    s.reserve(b.size() * 2);
    for (unsigned char c : b) { s += d[c >> 4]; s += d[c & 15]; }
    return s;
}

static void write_vectors_if_asked() {
    const char* path = std::getenv("WRITE_VECTORS");
    if (!path || !*path) return;
    Params p = Params::endlessDefaults();
    Game g(kSeed, p);
    gk::Record rec;
    const int n = 240;
    for (int t = 0; t < n && !g.over(); t++) {
        int in = circle(t);
        if (g.sim().choosing) in = packInput(kDirE, false, 1);
        rec.add(t, in, {});
        const std::string e = g.step(in, {});
        CHECK(e.empty(), "vector-step: %s", e.c_str());
    }
    if (!g.over()) {
        rec.add(g.tick(), kGiveUp, {});
        CHECK(g.step(kGiveUp, {}).empty(), "vector give-up");
    }
    rec.end = g.tick();
    nlohmann::json v = nlohmann::json::array();
    v.push_back({
        {"seed", kSeed},
        {"params", p.toJson()},
        {"record", toHex(rec.toBin())},
        {"won", g.won()},
        {"hash", g.stateHash32()}
    });
    FILE* f = std::fopen(path, "w");
    CHECK(f, "WRITE_VECTORS fopen %s", path);
    if (!f) return;
    const std::string s = v.dump();
    std::fwrite(s.data(), 1, s.size(), f);
    std::fclose(f);
    printf("wrote %s (%zu bytes)\n", path, s.size());
}

static void park_spawns() {
    gk::Rng r;
    r.seed(kSeed);
    Sim s;
    s.reset(&r);
    s.beginDuo(kMapPark);
    CHECK(s.duo, "duo flag");
    CHECK(s.me.x == kSpawn0X && s.me.y == kSpawn0Y, "spawn0 %lld %lld", (long long)s.me.x, (long long)s.me.y);
    CHECK(s.mate.x == kSpawn1X && s.mate.y == kSpawn1Y, "spawn1 %lld %lld", (long long)s.mate.x, (long long)s.mate.y);
}

static void duo_room_code() {
    CHECK(parseRoomCode("ab-cd") == "ABCD", "parse %s", parseRoomCode("ab-cd").c_str());
    CHECK(parseRoomCode("  k7qm ") == "K7QM", "spaces");
    CHECK(duoTopic("K7QM") == "/peer-swarm/1/duo/K7QM/bin", "topic");
    CHECK(parseRoomCode("127.0.0.1:17420").empty(), "reject ip");
    CHECK(makeRoomCode().size() == 4, "make");
}

namespace {
struct TestBus {
    std::mutex m;
    std::vector<gk::ScoreTransport::OnMessage> listeners;
};
struct TestLoop : gk::ScoreTransport {
    std::shared_ptr<TestBus> bus;
    bool joined = false;
    bool up(const std::string&, OnMessage on, std::string& status) override {
        std::lock_guard<std::mutex> lock(bus->m);
        if (!joined) {
            bus->listeners.push_back(std::move(on));
            joined = true;
        }
        status = "ok";
        return true;
    }
    bool send(const std::string&, const std::vector<unsigned char>& bytes, std::string& why) override {
        std::vector<OnMessage> to;
        {
            std::lock_guard<std::mutex> lock(bus->m);
            to = bus->listeners;
        }
        for (auto& f : to) f("", bytes);
        why = "ok";
        return true;
    }
    nlohmann::json health() override { return {{"light", "green"}, {"text", "connected"}, {"fix", ""}, {"peers", 1}}; }
};
}

static nlohmann::json duoKeys(bool right) {
    return {{"w", 960}, {"h", 640}, {"left", false}, {"right", right}, {"up", false}, {"down", false},
            {"dash", false}, {"pick", 0}, {"aimX", right ? 80 : -80}, {"aimY", 0}};
}

static void duo_delivery_room() {
    auto bus = std::make_shared<TestBus>();
    auto make = [bus]() {
        auto t = std::make_unique<TestLoop>();
        t->bus = bus;
        return std::unique_ptr<gk::ScoreTransport>(std::move(t));
    };
    DuoRoom host(make);
    DuoRoom guest(make);
    const auto h0 = host.host({{"room", "K7QM"}});
    CHECK(h0.value("ok", false), "host ok %s", h0.dump().c_str());
    CHECK(h0.value("room", "") == "K7QM", "host room");
    CHECK(h0.value("topic", "") == "/peer-swarm/1/duo/K7QM/bin", "host topic");
    const auto bad = guest.join({{"host", "127.0.0.1"}, {"port", 17420}});
    CHECK(!bad.value("ok", true), "reject ip join");
    const auto j0 = guest.join({{"room", "k7qm"}});
    CHECK(j0.value("ok", false), "join ok %s", j0.dump().c_str());
    nlohmann::json hf, gf;
    bool linked = false;
    for (int i = 0; i < 80; i++) {
        hf = host.frame(duoKeys(true));
        gf = guest.frame(duoKeys(false));
        if (!hf.value("waiting", true) && gf.value("ok", false) && !gf.value("waiting", true)) {
            linked = true;
            break;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
    }
    CHECK(linked, "handshake host wait=%s guest=%s", hf.dump().c_str(), gf.dump().c_str());
    CHECK(hf.value("room", "") == "K7QM" && gf.value("room", "") == "K7QM", "same room");
    CHECK(hf.value("seed", "") == gf.value("seed", "") && hf.value("seed", "").size() == 64, "shared seed");
    CHECK(hf.value("seat", -1) == 0 && gf.value("seat", -1) == 1, "seats");
    for (int i = 0; i < 30; i++) {
        hf = host.frame(duoKeys(true));
        gf = guest.frame(duoKeys(false));
        std::this_thread::sleep_for(std::chrono::milliseconds(5));
    }
    CHECK(hf.contains("me") && gf.contains("me"), "pictures");
    CHECK(!hf.value("waiting", true) && !gf.value("waiting", true), "playing");
}

static void duo_lockstep() {
    gk::Rng ra, rb;
    ra.seed(kSeed);
    rb.seed(kSeed);
    Sim a, b;
    a.reset(&ra);
    b.reset(&rb);
    a.beginDuo(kMapPark);
    b.beginDuo(kMapPark);
    for (int t = 0; t < 240; t++) {
        const int i0 = packInput(((t / 8) % 8) + 1, t % 40 == 0, 0, (t * 3) & 255);
        const int i1 = packInput(((t / 11) % 8) + 1, t % 37 == 0, 0, (128 + t * 5) & 255);
        a.tick2(unpackDir(i0), unpackDash(i0), unpackPick(i0), unpackAim(i0),
                unpackDir(i1), unpackDash(i1), unpackPick(i1), unpackAim(i1));
        b.tick2(unpackDir(i0), unpackDash(i0), unpackPick(i0), unpackAim(i0),
                unpackDir(i1), unpackDash(i1), unpackPick(i1), unpackAim(i1));
    }
    CHECK(a.t == b.t && a.me.x == b.me.x && a.me.y == b.me.y
              && a.mate.x == b.mate.x && a.mate.y == b.mate.y
              && a.hits == b.hits && a.kills == b.kills && a.dead == b.dead,
          "duo lockstep t %lld/%lld me %lld/%lld mate %lld/%lld",
          (long long)a.t, (long long)b.t, (long long)a.me.x, (long long)b.me.x,
          (long long)a.mate.x, (long long)b.mate.x);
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
    gun_levels_and_far_loot();
    shots_from_barrel();
    shield_burst_with_mesh();
    dual_pickup_switches();
    progressive_cops_and_xp();
    park_spawns();
    duo_lockstep();
    duo_room_code();
    duo_delivery_room();
    write_vectors_if_asked();
    if (fails) { printf("%d failed\n", fails); return 1; }
    printf("ok\n");
    return 0;
}
