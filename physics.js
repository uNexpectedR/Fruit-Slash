/* Fruit Slash — spawn, gravity, and slash collision. */
(function (root) {
  "use strict";

  var GRAVITY = 1680;
  var GROUND_MARGIN = 48;

  var FRUIT_KINDS = [
    { id: "apple", fill: "#e23d2e", inner: "#ff8a70", leaf: "#3a9a3a", points: 10, r: 34 },
    { id: "orange", fill: "#f08a16", inner: "#ffd08a", leaf: "#4caf50", points: 10, r: 36 },
    { id: "lemon", fill: "#f5d031", inner: "#fff4a8", leaf: "#7cb342", points: 12, r: 32 },
    { id: "lime", fill: "#8bc34a", inner: "#e8f5a8", leaf: "#33691e", points: 12, r: 30 },
    { id: "plum", fill: "#7b3fa1", inner: "#d7a0ef", leaf: "#66bb6a", points: 14, r: 30 },
    { id: "peach", fill: "#ff9a6b", inner: "#ffe0c2", leaf: "#43a047", points: 14, r: 34 },
    { id: "coconut", fill: "#6d4c41", inner: "#efebe9", leaf: "#8d6e63", points: 16, r: 32 },
    { id: "melon", fill: "#2e7d32", inner: "#c62828", leaf: "#1b5e20", points: 20, r: 44 }
  ];

  function pick(arr) {
    return arr[(Math.random() * arr.length) | 0];
  }

  function launchVelocity(y, peakY) {
    var rise = Math.max(80, y - peakY);
    return -Math.sqrt(2 * GRAVITY * rise);
  }

  function spawnFruit(w, h) {
    var kind = pick(FRUIT_KINDS);
    return spawnThrown(w, h, {
      type: "fruit",
      kind: kind.id,
      fill: kind.fill,
      inner: kind.inner,
      leaf: kind.leaf,
      points: kind.points,
      r: kind.r * (0.88 + Math.random() * 0.22)
    });
  }

  function spawnBomb(w, h) {
    return spawnThrown(w, h, {
      type: "bomb",
      kind: "bomb",
      fill: "#1a1a1a",
      inner: "#3d0000",
      leaf: "#ff6d00",
      points: 0,
      r: 30 + Math.random() * 6
    });
  }

  function spawnThrown(w, h, proto) {
    var r = proto.r;
    var fromBottom = Math.random() < 0.72;
    var x;
    var y;
    var vx;
    var vy;
    var peakY = h * (0.12 + Math.random() * 0.3);

    if (fromBottom) {
      x = w * (0.1 + Math.random() * 0.8);
      y = h + r + 10;
      vy = launchVelocity(y, peakY);
      vx = (w * 0.5 - x) * (0.35 + Math.random() * 0.55) / Math.max(0.35, -vy / GRAVITY);
      vx += (Math.random() - 0.5) * 120;
    } else {
      var fromLeft = Math.random() < 0.5;
      x = fromLeft ? -r - 8 : w + r + 8;
      y = h * (0.55 + Math.random() * 0.35);
      vy = launchVelocity(h + r, peakY) * (0.72 + Math.random() * 0.2);
      var flight = Math.max(0.4, -vy / GRAVITY);
      var targetX = w * (fromLeft ? 0.55 + Math.random() * 0.3 : 0.15 + Math.random() * 0.3);
      vx = (targetX - x) / flight;
    }

    return {
      type: proto.type,
      kind: proto.kind,
      fill: proto.fill,
      inner: proto.inner,
      leaf: proto.leaf,
      points: proto.points,
      x: x,
      y: y,
      vx: vx,
      vy: vy,
      r: r,
      rot: Math.random() * Math.PI * 2,
      spin: (Math.random() - 0.5) * 6,
      alive: true,
      sliced: false,
      inPlay: false,
      fuse: Math.random() * Math.PI * 2
    };
  }

  function spawnHalf(fruit, nx, ny, sign) {
    var kick = 220 + Math.random() * 90;
    return {
      type: "half",
      kind: fruit.kind,
      fill: fruit.fill,
      inner: fruit.inner,
      leaf: fruit.leaf,
      x: fruit.x + nx * sign * 6,
      y: fruit.y + ny * sign * 6,
      vx: fruit.vx * 0.35 + nx * sign * kick,
      vy: fruit.vy * 0.25 + ny * sign * (80 + Math.random() * 70) - 40,
      r: fruit.r,
      rot: fruit.rot,
      spin: fruit.spin + sign * (4 + Math.random() * 6),
      cutNx: nx,
      cutNy: ny,
      sign: sign,
      alive: true,
      life: 0.9
    };
  }

  function spawnJuice(x, y, color, n) {
    var out = [];
    var i;
    for (i = 0; i < n; i++) {
      var a = Math.random() * Math.PI * 2;
      var s = 80 + Math.random() * 280;
      out.push({
        type: "juice",
        x: x,
        y: y,
        vx: Math.cos(a) * s,
        vy: Math.sin(a) * s - 80,
        r: 2 + Math.random() * 4,
        fill: color,
        life: 0.35 + Math.random() * 0.35,
        maxLife: 0.7
      });
    }
    return out;
  }

  function stepBody(body, dt, w, h) {
    body.vy += GRAVITY * dt;
    body.x += body.vx * dt;
    body.y += body.vy * dt;
    body.rot += body.spin * dt;
    if (body.fuse != null) body.fuse += dt * 10;
    if (body.life != null) {
      body.life -= dt;
      if (body.life <= 0) body.alive = false;
    }
    if (!body.inPlay && body.y < h - GROUND_MARGIN) body.inPlay = true;
    if (body.inPlay && body.y - body.r > h + 20) body.alive = false;
    if (body.x < -120 || body.x > w + 120) body.alive = false;
  }

  function closestPointOnSegment(ax, ay, bx, by, px, py) {
    var abx = bx - ax;
    var aby = by - ay;
    var ab2 = abx * abx + aby * aby;
    var t = 0;
    if (ab2 > 1e-8) {
      t = ((px - ax) * abx + (py - ay) * aby) / ab2;
      if (t < 0) t = 0;
      else if (t > 1) t = 1;
    }
    return { x: ax + abx * t, y: ay + aby * t, t: t };
  }

  function segmentHitsCircle(ax, ay, bx, by, cx, cy, r) {
    var p = closestPointOnSegment(ax, ay, bx, by, cx, cy);
    var dx = cx - p.x;
    var dy = cy - p.y;
    return dx * dx + dy * dy <= r * r;
  }

  function slashHitsBody(seg, body) {
    if (!body.alive || body.sliced || body.type === "half" || body.type === "juice") {
      return false;
    }
    return segmentHitsCircle(seg.ax, seg.ay, seg.bx, seg.by, body.x, body.y, body.r);
  }

  function slashNormal(seg) {
    var dx = seg.bx - seg.ax;
    var dy = seg.by - seg.ay;
    var len = Math.hypot(dx, dy) || 1;
    return { x: -dy / len, y: dx / len };
  }

  function splitFruit(fruit, seg) {
    var n = slashNormal(seg);
    return [spawnHalf(fruit, n.x, n.y, 1), spawnHalf(fruit, n.x, n.y, -1)];
  }

  root.FruitSlashPhysics = {
    GRAVITY: GRAVITY,
    FRUIT_KINDS: FRUIT_KINDS,
    spawnFruit: spawnFruit,
    spawnBomb: spawnBomb,
    spawnJuice: spawnJuice,
    stepBody: stepBody,
    segmentHitsCircle: segmentHitsCircle,
    slashHitsBody: slashHitsBody,
    slashNormal: slashNormal,
    splitFruit: splitFruit
  };
})(typeof window !== "undefined" ? window : this);
