#include "sim.hpp"
#include <climits>

namespace peer_swarm {

namespace {

// 8-way, 1024 ≈ 1. Index 0 is still.
const int COS[9] = {0, 0, 724, 1024, 724, 0, -724, -1024, -724};
const int SIN[9] = {0, -1024, -724, 0, 724, 1024, 724, 0, -724};

const int64_t kKindR[3] = {9 * kU, 11 * kU, 13 * kU};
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
    for (int i = 0; i < kUpgrades; i++) up[i] = 0;
    speedBoost = 0;
    triggerBoost = 0;
    nOffer = 0;
    choosing = false;
    t = 0;
    aliveTicks = 0;
    packetsGot = 0;
    hits = 0;
    xp = 0;
    need = 4;
    level = 1;
    wave = 0;
    spawnIn = 24;
    lootIn = 18;
    fireIn = 6;
    dead = false;
}

int64_t Sim::nodeSpeed() const {
    return kBaseSpeed + up[kUpBand] * 18 + speedBoost;
}

int64_t Sim::firePeriod() const {
    int64_t period = 16;
    if (me.wep == kWepSmg) period = 7;
    else if (me.wep == kWepShotgun) period = 24;
    else if (me.wep == kWepRifle) period = 14;
    period -= up[kUpWaku] * 2;
    period -= triggerBoost;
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
    if (trailN < 2) return;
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

void Sim::spawnEnemy(int kind) {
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
    e.kind = kind;
    e.r = kKindR[kind];
    e.hp = e.maxHp = kKindHp[kind] + wave / 3;
    int tries = 0;
    do {
        const int64_t side = rng->below(4);
        const int64_t along = rng->below(kWorld);
        if (side == 0) { e.x = 0; e.y = along; }
        else if (side == 1) { e.x = kWorld; e.y = along; }
        else if (side == 2) { e.x = along; e.y = 0; }
        else { e.x = along; e.y = kWorld; }
        tries++;
    } while (tries < 8 && dist2(e.x, e.y, me.x, me.y) < (220 * kU) * (220 * kU));
    e.dir = dir8(me.x - e.x, me.y - e.y);
}

void Sim::spawnWave() {
    if (spawnIn > 0) { spawnIn--; return; }
    int live = 0;
    for (const Enemy& e : enemies) if (e.alive) live++;
    if (live >= kMaxEnemies) { spawnIn = 12; return; }
    wave++;
    int n = 3 + (int)wave + (int)(wave / 4);
    if (n > 14) n = 14;
    for (int i = 0; i < n; i++) {
        int kind = kKindCrawler;
        const int64_t roll = rng->below(100);
        if (wave >= 4 && roll < 18) kind = kKindCensor;
        else if (wave >= 2 && roll < 55) kind = kKindTracker;
        else if (wave >= 1 && roll < 35) kind = kKindTracker;
        spawnEnemy(kind);
    }
    int64_t gap = 110 - wave * 4;
    if (gap < 48) gap = 48;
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
    p.alive = true;
    const int64_t lo = 120 * kU;
    const int64_t span = 1560 * kU;
    int tries = 10;
    do {
        p.x = lo + rng->below(span);
        p.y = lo + rng->below(span);
        tries--;
    } while (tries > 0 && dist2(p.x, p.y, me.x, me.y) <= 0x4c8fff);
    if (rng->below(100) < 48) {
        p.kind = kPickWeapon;
        p.id = (int)rng->below(kWeapons);
    } else {
        p.kind = kPickBoost;
        p.id = (int)rng->below(kBoosts);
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

void Sim::emitPing(int dir, int64_t dmg, int64_t pierce) {
    if (dir <= 0 || dir >= kDirs) return;
    Ping p;
    p.alive = true;
    p.x = me.x;
    p.y = me.y;
    p.vx = (int64_t)COS[dir] * kPingSpeed / 1024;
    p.vy = (int64_t)SIN[dir] * kPingSpeed / 1024;
    p.dmg = dmg;
    p.life = me.wep == kWepRifle ? kRifleLife : kPingLife;
    p.pierce = pierce;
    p.r = kPingR;
    if ((int)pings.size() < kMaxPings) pings.push_back(p);
    else {
        for (Ping& slot : pings) if (!slot.alive) { slot = p; return; }
    }
}

void Sim::fire() {
    if (fireIn > 0) { fireIn--; return; }
    const int idx = nearest(me.x, me.y);
    if (idx < 0) { fireIn = 4; return; }
    fireIn = firePeriod();
    const Enemy& tgt = enemies[(size_t)idx];
    const int aim = dir8(tgt.x - me.x, tgt.y - me.y);
    if (aim == kDirStill) return;
    me.aim = aim;
    int64_t dmg = 2 + up[kUpWaku];
    int64_t pierce = up[kUpOnion];
    if (me.wep == kWepSmg) dmg = 1 + up[kUpWaku];
    else if (me.wep == kWepRifle) {
        dmg = 4 + up[kUpWaku];
        if (pierce < 1) pierce = 1;
    }
    const bool spread = me.wep == kWepShotgun || up[kUpOnion] >= 2;
    emitPing(aim, dmg, pierce);
    if (spread) {
        int a = aim - 1; if (a < 1) a = 8;
        int b = aim + 1; if (b > 8) b = 1;
        emitPing(a, dmg, pierce);
        emitPing(b, dmg, pierce);
    }
    if (up[kUpMesh] > 0) {
        const int64_t br = (36 + 10 * up[kUpMesh]) * kU;
        burst = {me.x, me.y, br, 8};
        const int64_t bdmg = up[kUpMesh];
        const int64_t rr = br * br;
        for (Enemy& e : enemies) {
            if (!e.alive) continue;
            if (dist2(me.x, me.y, e.x, e.y) <= rr) hurtEnemy(e, bdmg);
        }
    }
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
            const int64_t hitR = e.r + pr;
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
            xp++;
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
    } else if (id == kBoostDash) {
        if (up[kUpBand] < kUpMax) up[kUpBand]++;
    } else if (id == kBoostTrigger) {
        triggerBoost += 2;
        if (triggerBoost > 10) triggerBoost = 10;
    }
}

void Sim::collectLoot() {
    const int64_t grab = (20 * kU) * (20 * kU);
    for (Pickup& p : pickups) {
        if (!p.alive) continue;
        if (dist2(p.x, p.y, me.x, me.y) > grab) continue;
        p.alive = false;
        if (p.kind == kPickWeapon) {
            if (p.id >= 0 && p.id < kWeapons) me.wep = p.id;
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
    xp -= need;
    level++;
    need = 4 + level * 3;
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

void Sim::tick(int dir, bool dash, int pick) {
    if (dead) return;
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
