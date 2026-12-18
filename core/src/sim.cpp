#include "sim.hpp"
#include <climits>

namespace peer_swarm {

namespace {

// 8-way, 1024 ≈ 1. Index 0 is still.
const int COS[9] = {0, 0, 724, 1024, 724, 0, -724, -1024, -724};
const int SIN[9] = {0, -1024, -724, 0, 724, 1024, 724, 0, -724};

// 256-way mouse aim. Index 0 is east, +Y is south (screen).
const int C256[256] = {
     1024,  1024,  1023,  1021,  1019,  1016,  1013,  1009,  1004,   999,   993,   987,   980,   972,   964,   955,
      946,   936,   926,   915,   903,   891,   878,   865,   851,   837,   822,   807,   792,   775,   759,   742,
      724,   706,   688,   669,   650,   630,   610,   590,   569,   548,   526,   505,   483,   460,   438,   415,
      392,   369,   345,   321,   297,   273,   249,   224,   200,   175,   150,   125,   100,    75,    50,    25,
        0,   -25,   -50,   -75,  -100,  -125,  -150,  -175,  -200,  -224,  -249,  -273,  -297,  -321,  -345,  -369,
     -392,  -415,  -438,  -460,  -483,  -505,  -526,  -548,  -569,  -590,  -610,  -630,  -650,  -669,  -688,  -706,
     -724,  -742,  -759,  -775,  -792,  -807,  -822,  -837,  -851,  -865,  -878,  -891,  -903,  -915,  -926,  -936,
     -946,  -955,  -964,  -972,  -980,  -987,  -993,  -999, -1004, -1009, -1013, -1016, -1019, -1021, -1023, -1024,
    -1024, -1024, -1023, -1021, -1019, -1016, -1013, -1009, -1004,  -999,  -993,  -987,  -980,  -972,  -964,  -955,
     -946,  -936,  -926,  -915,  -903,  -891,  -878,  -865,  -851,  -837,  -822,  -807,  -792,  -775,  -759,  -742,
     -724,  -706,  -688,  -669,  -650,  -630,  -610,  -590,  -569,  -548,  -526,  -505,  -483,  -460,  -438,  -415,
     -392,  -369,  -345,  -321,  -297,  -273,  -249,  -224,  -200,  -175,  -150,  -125,  -100,   -75,   -50,   -25,
        0,    25,    50,    75,   100,   125,   150,   175,   200,   224,   249,   273,   297,   321,   345,   369,
      392,   415,   438,   460,   483,   505,   526,   548,   569,   590,   610,   630,   650,   669,   688,   706,
      724,   742,   759,   775,   792,   807,   822,   837,   851,   865,   878,   891,   903,   915,   926,   936,
      946,   955,   964,   972,   980,   987,   993,   999,  1004,  1009,  1013,  1016,  1019,  1021,  1023,  1024,
};
const int S256[256] = {
        0,    25,    50,    75,   100,   125,   150,   175,   200,   224,   249,   273,   297,   321,   345,   369,
      392,   415,   438,   460,   483,   505,   526,   548,   569,   590,   610,   630,   650,   669,   688,   706,
      724,   742,   759,   775,   792,   807,   822,   837,   851,   865,   878,   891,   903,   915,   926,   936,
      946,   955,   964,   972,   980,   987,   993,   999,  1004,  1009,  1013,  1016,  1019,  1021,  1023,  1024,
     1024,  1024,  1023,  1021,  1019,  1016,  1013,  1009,  1004,   999,   993,   987,   980,   972,   964,   955,
      946,   936,   926,   915,   903,   891,   878,   865,   851,   837,   822,   807,   792,   775,   759,   742,
      724,   706,   688,   669,   650,   630,   610,   590,   569,   548,   526,   505,   483,   460,   438,   415,
      392,   369,   345,   321,   297,   273,   249,   224,   200,   175,   150,   125,   100,    75,    50,    25,
        0,   -25,   -50,   -75,  -100,  -125,  -150,  -175,  -200,  -224,  -249,  -273,  -297,  -321,  -345,  -369,
     -392,  -415,  -438,  -460,  -483,  -505,  -526,  -548,  -569,  -590,  -610,  -630,  -650,  -669,  -688,  -706,
     -724,  -742,  -759,  -775,  -792,  -807,  -822,  -837,  -851,  -865,  -878,  -891,  -903,  -915,  -926,  -936,
     -946,  -955,  -964,  -972,  -980,  -987,  -993,  -999, -1004, -1009, -1013, -1016, -1019, -1021, -1023, -1024,
    -1024, -1024, -1023, -1021, -1019, -1016, -1013, -1009, -1004,  -999,  -993,  -987,  -980,  -972,  -964,  -955,
     -946,  -936,  -926,  -915,  -903,  -891,  -878,  -865,  -851,  -837,  -822,  -807,  -792,  -775,  -759,  -742,
     -724,  -706,  -688,  -669,  -650,  -630,  -610,  -590,  -569,  -548,  -526,  -505,  -483,  -460,  -438,  -415,
     -392,  -369,  -345,  -321,  -297,  -273,  -249,  -224,  -200,  -175,  -150,  -125,  -100,   -75,   -50,   -25,
};

const int64_t kKindR[3] = {13 * kU, 14 * kU, 15 * kU};
const int64_t kKindHp[3] = {3, 7, 10};
const int64_t kKindSp[3] = {96, 54, 72};

int64_t clamp64(int64_t v, int64_t lo, int64_t hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

}  // namespace

int64_t dist2(int64_t ax, int64_t ay, int64_t bx, int64_t by) {
    const int64_t dx = ax - bx, dy = ay - by;
    return dx * dx + dy * dy;
}

int64_t clampW(int64_t v) {
    return clamp64(v, 0, kWorld);
}

int dir8(int64_t dx, int64_t dy) {
    if (dx == 0 && dy == 0) return kDirStill;
    const int64_t ax = dx < 0 ? -dx : dx;
    const int64_t ay = dy < 0 ? -dy : dy;
    if (ax * 2 < ay) return dy < 0 ? kDirN : kDirS;
    if (ay * 2 < ax) return dx > 0 ? kDirE : kDirW;
    if (dx > 0) return dy < 0 ? kDirNE : kDirSE;
    return dy < 0 ? kDirNW : kDirSW;
}

int dir256(int64_t dx, int64_t dy) {
    if (dx == 0 && dy == 0) return 0;
    const int64_t ax = dx < 0 ? -dx : dx;
    const int64_t ay = dy < 0 ? -dy : dy;
    const int64_t u = ax >= ay ? ax : ay;
    const int64_t v = ax >= ay ? ay : ax;
    int n = 0;
    if (u > 0) n = (int)((v * 32 + u / 2) / u);
    if (n > 32) n = 32;
    const int a = ax >= ay ? n : (64 - n);
    if (dx >= 0 && dy >= 0) return a & 255;
    if (dx < 0 && dy >= 0) return (128 - a) & 255;
    if (dx < 0 && dy < 0) return (128 + a) & 255;
    return (256 - a) & 255;
}

void moveDir(int64_t& x, int64_t& y, int dir, int64_t speed) {
    if (dir <= 0 || dir >= kDirs || speed <= 0) return;
    x = clampW(x + (int64_t)COS[dir] * speed / 1024);
    y = clampW(y + (int64_t)SIN[dir] * speed / 1024);
}

void Sim::reset(gk::Rng* r) {
    rng = r;
    me = Node{};
    enemies.clear();
    pings.clear();
    packets.clear();
    pickups.clear();
    enemies.reserve(kMaxEnemies);
    pings.reserve(kMaxPings);
    packets.reserve(kMaxPackets);
    pickups.reserve(kMaxPickups);
    trailN = trailI = 0;
    burst = Burst{};
    meshWave = Burst{};
    for (int i = 0; i < kUpgrades; i++) up[i] = 0;
    speedBoost = 0;
    triggerBoost = 0;
    nOffer = 0;
    choosing = false;
    t = 0;
    aliveTicks = 0;
    packetsGot = 0;
    hits = 0;
    kills = 0;
    xp = 0;
    need = levelNeed(1);
    level = 1;
    wave = 0;
    spawnIn = 40;
    lootIn = 8;
    fireIn = 6;
    dead = false;
    for (int i = 0; i < kWeapons; i++) wepLv[i] = 0;
    wepLv[kWepPistol] = 1;
    if (rng) {
        lootIn = 0;
        spawnLoot();
        lootIn = 0;
        spawnLoot();
        lootIn = 18;
    }
}

int64_t Sim::nodeSpeed() const {
    return kBaseSpeed + up[kUpBand] * 18 + speedBoost;
}

int64_t Sim::firePeriod() const {
    int64_t period = 16;
    if (me.wep == kWepMachine) period = 6;
    else if (me.wep == kWepShotgun) period = 24;
    else if (me.wep == kWepDualGun) period = 13;
    else if (me.wep == kWepDualShot) period = 26;
    else if (me.wep == kWepLaser) period = 11;
    else if (me.wep == kWepDualLaser) period = 13;
    else if (me.wep == kWepDualMachine) period = 7;
    int lv = 1;
    if (me.wep >= 0 && me.wep < kWeapons && wepLv[me.wep] > 0) lv = wepLv[me.wep];
    period -= up[kUpRelay] * 2;
    period -= triggerBoost;
    period -= (lv - 1);
    if (period < 5) period = 5;
    return period;
}

int64_t Sim::speedOf(const Enemy& e) const {
    int64_t s = kKindSp[e.kind];
    s = s * (100 + me.trace) / 100;
    if (e.slow > 0) {
        const int64_t mul = e.kind == kKindCensor ? 75 : 50;
        s = s * mul / 100;
    }
    if (s < 8) s = 8;
    return s;
}

int Sim::nearest(int64_t x, int64_t y) const {
    int best = -1;
    int64_t bd = INT64_MAX;
    for (int i = 0; i < (int)enemies.size(); i++) {
        if (!enemies[(size_t)i].alive) continue;
        const int64_t d = dist2(x, y, enemies[(size_t)i].x, enemies[(size_t)i].y);
        if (d < bd) { bd = d; best = i; }
    }
    return best;
}

void Sim::trailPush() {
    if (!me.moving) return;
    trail[trailI] = {me.x, me.y};
    trailI = (trailI + 1) % kTrail;
    if (trailN < kTrail) trailN++;
}

void Sim::trailHit() {
    return; // walking leaves no line and no trail damage
    const int64_t rr = (12 * kU) * (12 * kU);
    for (Enemy& e : enemies) {
        if (!e.alive) continue;
        bool hit = false;
        const int n = trailN;
        for (int k = 0; k < n; k++) {
            const TrailPt& p = trail[(trailI - 1 - k + kTrail * 4) % kTrail];
            if (dist2(e.x, e.y, p.x, p.y) <= rr) { hit = true; break; }
        }
        if (!hit) continue;
        e.slow = 10;
        if ((t & 3) == 0) hurtEnemy(e, 1);
    }
}

void Sim::spawnEnemyAt(int kind, int64_t x, int64_t y) {
    Enemy* slot = nullptr;
    for (Enemy& e : enemies) if (!e.alive) { slot = &e; break; }
    if (!slot) {
        if ((int)enemies.size() >= kMaxEnemies) return;
        enemies.push_back(Enemy{});
        slot = &enemies.back();
    }
    Enemy& e = *slot;
    e = Enemy{};
    e.alive = true;
    e.kind = kind < 0 ? 0 : (kind > 2 ? 2 : kind);
    e.r = kKindR[e.kind];
    int64_t bonus = 0;
    if (wave > 3) bonus = (wave - 3) / 2;
    e.hp = e.maxHp = kKindHp[e.kind] + bonus;
    e.x = clampW(x);
    e.y = clampW(y);
    e.dir = dir8(me.x - e.x, me.y - e.y);
}

void Sim::spawnGroup(int n) {
    if (n < 1) return;
    int64_t ox = 0, oy = 0;
    int tries = 0;
    do {
        const int64_t side = rng->below(4);
        const int64_t along = rng->below(kWorld);
        if (side == 0) { ox = 0; oy = along; }
        else if (side == 1) { ox = kWorld; oy = along; }
        else if (side == 2) { ox = along; oy = 0; }
        else { ox = along; oy = kWorld; }
        tries++;
    } while (tries < 8 && dist2(ox, oy, me.x, me.y) < (220 * kU) * (220 * kU));
    const int64_t spread = 20 * kU;
    for (int i = 0; i < n; i++) {
        int kind = kKindTracker;
        if (wave <= 1) {
            kind = kKindTracker;
        } else if (wave == 2) {
            kind = (i == 0) ? kKindCrawler : kKindTracker;
        } else {
            const int64_t roll = rng->below(100);
            if (wave >= 4 && roll < 30) kind = kKindCensor;
            else if (roll < 58) kind = kKindCrawler;
        }
        const int64_t jx = (int64_t)rng->below(9) - 4;
        const int64_t jy = (int64_t)rng->below(9) - 4;
        spawnEnemyAt(kind, ox + jx * spread, oy + jy * spread);
    }
}

void Sim::spawnWave() {
    if (spawnIn > 0) { spawnIn--; return; }
    int live = 0;
    for (const Enemy& e : enemies) if (e.alive) live++;
    if (live >= kMaxEnemies) { spawnIn = 12; return; }
    wave++;
    int groups = 1;
    if (wave >= 5) groups = 2;
    if (wave >= 8) groups = 3;
    if (wave >= 12) groups = 4;
    int squad = 3;
    if (wave >= 4) squad = 4;
    if (wave >= 7) squad = 5;
    if (wave >= 11) squad = 6;
    for (int g = 0; g < groups; g++) spawnGroup(squad);
    int64_t gap = 150 - wave * 6;
    if (gap < 55) gap = 55;
    spawnIn = gap;
}

void Sim::spawnLoot() {
    if (lootIn > 0) { lootIn--; return; }
    lootIn = 50 + rng->below(40);
    Pickup* slot = nullptr;
    int live = 0;
    for (Pickup& p : pickups) {
        if (p.alive) live++;
        else if (!slot) slot = &p;
    }
    if (live >= kMaxPickups) return;
    if (!slot) {
        if ((int)pickups.size() >= kMaxPickups) return;
        pickups.push_back(Pickup{});
        slot = &pickups.back();
    }
    Pickup& p = *slot;
    p = Pickup{};
    const int64_t lo = 120 * kU;
    const int64_t span = 1560 * kU;
    const int64_t minD = 110 * kU;
    const int64_t min2 = minD * minD;
    int tries = 48;
    bool far = false;
    do {
        p.x = lo + rng->below(span);
        p.y = lo + rng->below(span);
        far = dist2(p.x, p.y, me.x, me.y) > min2;
        if (far) {
            for (const Pickup& o : pickups) {
                if (!o.alive) continue;
                if (&o == &p) continue;
                if (dist2(p.x, p.y, o.x, o.y) <= (140 * kU) * (140 * kU)) { far = false; break; }
            }
        }
        tries--;
    } while (tries > 0 && !far);
    if (!far) return;
    p.alive = true;
    // 36% a gun (all 8 ids), 32% LV+ for the held gun, 32% shield.
    const int roll = (int)rng->below(100);
    if (roll < 36) {
        p.kind = kPickWeapon;
        p.id = (int)rng->below(kWeapons);
    } else if (roll < 68) {
        p.kind = kPickWepUp;
        p.id = me.wep;
    } else {
        p.kind = kPickBoost;
        p.id = kBoostShield;
    }
}

void Sim::thinkEnemies() {
    for (Enemy& e : enemies) {
        if (!e.alive) continue;
        if (e.slow > 0) e.slow--;
        if (e.wait > 0) { e.wait--; }
        else {
            e.dir = dir8(me.x - e.x, me.y - e.y);
            if (e.kind == kKindCrawler) {
                const int64_t jx = rng->below(5);
                const int64_t jy = rng->below(5);
                e.dir = dir8(me.x - e.x + (jx - 2) * 40 * kU, me.y - e.y + (jy - 2) * 40 * kU);
                e.wait = 6;
            } else if (e.kind == kKindCensor) {
                e.wait = 2;
            } else {
                e.wait = 1;
            }
        }
        moveDir(e.x, e.y, e.dir, speedOf(e));
    }
}

void Sim::hurtEnemy(Enemy& e, int64_t dmg) {
    if (!e.alive || dmg <= 0) return;
    const int64_t dealt = dmg < e.hp ? dmg : e.hp;
    e.hp -= dmg;
    hits += dealt;
    if (e.hp <= 0) killEnemy(e);
}

void Sim::killEnemy(Enemy& e) {
    if (!e.alive) return;
    e.alive = false;
    kills++;
    if ((int)packets.size() >= kMaxPackets) {
        for (Packet& p : packets) if (!p.alive) {
            p.alive = true;
            p.x = e.x;
            p.y = e.y;
            return;
        }
        return;
    }
    packets.push_back({e.x, e.y, true});
}

void Sim::emitShot(int dir, int64_t x, int64_t y, int64_t dmg, int64_t pierce,
                   int64_t speed, int64_t life, int style) {
    const int a = dir & 255;
    Ping p;
    p.alive = true;
    p.x = x;
    p.y = y;
    p.vx = (int64_t)C256[a] * speed / 1024;
    p.vy = (int64_t)S256[a] * speed / 1024;
    p.dmg = dmg;
    p.life = life;
    p.pierce = pierce;
    p.r = style == kPingLaser ? kLaserR : kPingR;
    p.dir = a;
    p.style = style;
    p.wep = me.wep;
    if ((int)pings.size() < kMaxPings) pings.push_back(p);
    else {
        for (Ping& slot : pings) if (!slot.alive) { slot = p; return; }
    }
}

void Sim::emitSpread(int dir, int64_t x, int64_t y, int64_t dmg, int64_t pierce,
                     int64_t speed, int64_t life, int style) {
    emitShot(dir, x, y, dmg, pierce, speed, life, style);
    emitShot((dir - 12) & 255, x, y, dmg, pierce, speed, life, style);
    emitShot((dir + 12) & 255, x, y, dmg, pierce, speed, life, style);
}

void Sim::pulse(int64_t radius, int64_t dmg) {
    if (radius < 0) radius = 0;
    // Shield / big burst. Mesh shot-waves must not replace this.
    burst = {me.x, me.y, radius, 36, 36};
    const int64_t rr = radius * radius;
    for (Enemy& e : enemies) {
        if (!e.alive) continue;
        if (dist2(me.x, me.y, e.x, e.y) <= rr) hurtEnemy(e, dmg);
    }
}

void Sim::meshPulse(int64_t radius, int64_t dmg) {
    if (radius < 0) radius = 0;
    meshWave = {me.x, me.y, radius, 20, 20};
    const int64_t rr = radius * radius;
    for (Enemy& e : enemies) {
        if (!e.alive) continue;
        if (dist2(me.x, me.y, e.x, e.y) <= rr) hurtEnemy(e, dmg);
    }
}

void Sim::fire() {
    if (fireIn > 0) { fireIn--; return; }
    fireIn = firePeriod();
    const int aim = me.aim & 255;
    int wi = me.wep;
    if (wi < 0 || wi >= kWeapons) wi = 0;
    int lv = wepLv[wi];
    if (lv < 1) lv = 1;
    int64_t dmg = kWepDmg[wi] + (lv - 1) + up[kUpRelay];
    int64_t pierce = up[kUpOnion];
    int style = kPingBullet;
    int64_t speed = kPingSpeed;
    int64_t life = kPingLife;
    const bool laser = wepFamily(me.wep) == kWepLaser;
    if (laser) {
        style = kPingLaser;
        speed = kLaserSpeed;
        life = kLaserLife;
        if (pierce < 2) pierce = 2;
    }
    const bool shotgun = wepFamily(me.wep) == kWepShotgun || up[kUpOnion] >= 2;
    const bool dual = wepIsDual(me.wep);
    const int64_t fx = (int64_t)C256[aim] * kMuzzle / 1024;
    const int64_t fy = (int64_t)S256[aim] * kMuzzle / 1024;
    const int64_t screenRight = kHandRight;
    const int64_t rx = clampW(me.x + screenRight + fx);
    const int64_t ry = clampW(me.y + kHandY + fy);
    const int64_t lx = clampW(me.x - kHandLeft + fx);
    const int64_t ly = clampW(me.y + kHandY + fy);
    const int64_t sx = clampW(me.x + screenRight + fx);
    const int64_t sy = clampW(me.y + kHandY + fy);
    if (dual) {
        if (shotgun && !laser) {
            emitSpread(aim, rx, ry, dmg, pierce, speed, life, style);
            emitSpread(aim, lx, ly, dmg, pierce, speed, life, style);
        } else {
            emitShot(aim, rx, ry, dmg, pierce, speed, life, style);
            emitShot(aim, lx, ly, dmg, pierce, speed, life, style);
        }
    } else if (shotgun) {
        emitSpread(aim, sx, sy, dmg, pierce, speed, life, style);
    } else {
        emitShot(aim, sx, sy, dmg, pierce, speed, life, style);
    }
    if (up[kUpMesh] > 0) meshPulse((88 + 18 * up[kUpMesh]) * kU, 2 + up[kUpMesh]);
}

void Sim::movePings() {
    for (Ping& p : pings) {
        if (!p.alive) continue;
        p.x += p.vx;
        p.y += p.vy;
        p.life--;
        if (p.life <= 0 || p.x < 0 || p.y < 0 || p.x > kWorld || p.y > kWorld) {
            p.alive = false;
            continue;
        }
        const int64_t pr = p.r;
        for (Enemy& e : enemies) {
            if (!e.alive) continue;
            const int64_t hitR = e.r + pr + 2 * kU;
            if (dist2(p.x, p.y, e.x, e.y) <= hitR * hitR) {
                hurtEnemy(e, p.dmg);
                if (p.pierce > 0) p.pierce--;
                else { p.alive = false; break; }
            }
        }
    }
}

void Sim::movePackets() {
    const int64_t mag2 = kMagnet * kMagnet;
    const int64_t grab = (kNodeR + 6 * kU) * (kNodeR + 6 * kU);
    for (Packet& p : packets) {
        if (!p.alive) continue;
        const int64_t d = dist2(p.x, p.y, me.x, me.y);
        if (d <= grab) continue;
        if (d < mag2) {
            const int dir = dir8(me.x - p.x, me.y - p.y);
            moveDir(p.x, p.y, dir, 240);
        }
    }
}

void Sim::collect() {
    const int64_t grab = (kNodeR + 8 * kU) * (kNodeR + 8 * kU);
    for (Packet& p : packets) {
        if (!p.alive) continue;
        if (dist2(p.x, p.y, me.x, me.y) <= grab) {
            p.alive = false;
            packetsGot++;
            int wi = me.wep;
            if (wi < 0 || wi >= kWeapons) wi = 0;
            int lv = wepLv[wi];
            if (lv < 1) lv = 1;
            xp += kWepXp[wi] + (lv - 1);
        }
    }
}

void Sim::applyBoost(int id) {
    if (id == kBoostSpeed) {
        speedBoost += 24;
        if (speedBoost > 120) speedBoost = 120;
    } else if (id == kBoostShield) {
        me.maxHp++;
        me.hp++;
        pulse(168 * kU, 8 + up[kUpRelay]);
    } else if (id == kBoostDash) {
        if (up[kUpBand] < kUpMax) up[kUpBand]++;
    } else if (id == kBoostTrigger) {
        triggerBoost += 2;
        if (triggerBoost > 10) triggerBoost = 10;
    }
}

void Sim::applyWeapon(int id) {
    if (id < 0 || id >= kWeapons) return;
    bumpWepLv(wepLv[id]);
    const int cur = me.wep;
    if (id == cur) return;
    if (wepFamily(id) == wepFamily(cur)) {
        if (wepIsDual(id) && !wepIsDual(cur)) {
            if (wepLv[id] < wepLv[cur]) wepLv[id] = wepLv[cur];
            me.wep = id;
        }
        return;
    }
    me.wep = id;
}

void Sim::collectLoot() {
    const int64_t grab = kLootGrab * kLootGrab;
    for (Pickup& p : pickups) {
        if (!p.alive) continue;
        if (dist2(p.x, p.y, me.x, me.y) > grab) continue;
        p.alive = false;
        if (p.kind == kPickWeapon) applyWeapon(p.id);
        else if (p.kind == kPickWepUp) {
            int w = me.wep;
            if (w < 0 || w >= kWeapons) w = 0;
            bumpWepLv(wepLv[w]);
        } else {
            applyBoost(p.id);
        }
    }
}

void Sim::contact() {
    if (me.dashLeft > 0 || me.hurt > 0) return;
    for (const Enemy& e : enemies) {
        if (!e.alive) continue;
        const int64_t rr = e.r + 9 * kU;
        if (dist2(me.x, me.y, e.x, e.y) <= rr * rr) {
            if (me.hp > 1) {
                me.hp--;
                me.hurt = kHurtIframes;
            } else {
                me.hp = 0;
                dead = true;
            }
            return;
        }
    }
}

void Sim::rollOffers() {
    int avail[kUpgrades];
    int n = 0;
    for (int i = 0; i < kUpgrades; i++) if (up[i] < kUpMax) avail[n++] = i;
    if (n == 0) { choosing = false; nOffer = 0; return; }
    for (int i = n - 1; i > 0; i--) {
        const int j = (int)rng->below(i + 1);
        const int tmp = avail[i];
        avail[i] = avail[j];
        avail[j] = tmp;
    }
    nOffer = n < 3 ? n : 3;
    for (int i = 0; i < nOffer; i++) offer[i] = avail[i];
    choosing = true;
}

void Sim::applyUpgrade(int id) {
    if (id < 0 || id >= kUpgrades) return;
    if (up[id] >= kUpMax) return;
    up[id]++;
    if (id == kUpZk) {
        me.maxHp++;
        me.hp++;
    }
}

void Sim::maybeLevel() {
    if (choosing) return;
    if (xp < need) return;
    int avail = 0;
    for (int i = 0; i < kUpgrades; i++) if (up[i] < kUpMax) avail++;
    if (avail == 0) {
        if (xp > need) xp = need;
        return;
    }
    xp -= need;
    if (xp < 0) xp = 0;
    level++;
    need = levelNeed(level);
    rollOffers();
}

void Sim::moveNode(int dir, bool dash) {
    if (me.dashCd > 0) me.dashCd--;
    if (me.hurt > 0) me.hurt--;
    if (dash && me.dashLeft == 0 && me.dashCd == 0 && dir != kDirStill) {
        me.dashLeft = kDashTicks;
        int64_t cd = kDashCd - up[kUpBand] * 6;
        if (cd < 18) cd = 18;
        me.dashCd = cd;
    }
    int64_t sp = nodeSpeed();
    if (me.dashLeft > 0) {
        sp = sp * kDashMul / 100;
        me.dashLeft--;
    }
    me.dir = dir;
    me.moving = dir != kDirStill;
    if (me.moving) {
        moveDir(me.x, me.y, dir, sp);
        if (me.trace > 0) {
            me.trace -= 4;
            if (me.trace < 0) me.trace = 0;
        }
    } else {
        me.trace += 2;
        if (me.trace > kTraceMax) me.trace = kTraceMax;
    }
}

void Sim::tick(int dir, bool dash, int pick, int aim) {
    if (dead) return;
    me.aim = aim & 255;
    if (choosing) {
        if (pick >= 1 && pick <= nOffer) {
            applyUpgrade(offer[pick - 1]);
            choosing = false;
            nOffer = 0;
        }
        t++;
        return;
    }
    if (burst.life > 0) burst.life--;
    if (meshWave.life > 0) meshWave.life--;
    moveNode(dir, dash);
    trailPush();
    spawnWave();
    spawnLoot();
    thinkEnemies();
    trailHit();
    fire();
    movePings();
    movePackets();
    collect();
    collectLoot();
    contact();
    maybeLevel();
    if (!dead) aliveTicks++;
    t++;
}

}
