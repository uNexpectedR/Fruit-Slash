/* Fruit Slash — canvas game. FruitSlash.boot() for GameKit/Basecamp or a local static site. */
(function (root) {
  "use strict";

  var Physics = null;
  var Input = null;

  function clamp(v, a, b) {
    return v < a ? a : v > b ? b : v;
  }

  function roundRect(ctx, x, y, w, h, r) {
    var rr = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + rr, y);
    ctx.arcTo(x + w, y, x + w, y + h, rr);
    ctx.arcTo(x + w, y + h, x, y + h, rr);
    ctx.arcTo(x, y + h, x, y, rr);
    ctx.arcTo(x, y, x + w, y, rr);
    ctx.closePath();
  }

  function makeStars(w, h) {
    var stars = [];
    var i;
    for (i = 0; i < 80; i++) {
      stars.push({
        x: Math.random() * w,
        y: Math.random() * h * 0.72,
        r: Math.random() * 1.4 + 0.3,
        a: 0.25 + Math.random() * 0.55
      });
    }
    return stars;
  }

  function boot(opts) {
    opts = opts || {};
    Physics = root.FruitSlashPhysics;
    Input = root.FruitSlashInput;
    if (!Physics || !Input) {
      throw new Error("Fruit Slash needs physics.js and input.js");
    }

    var canvas = opts.canvas || document.getElementById("game");
    var video = opts.video || document.getElementById("cam");
    if (!canvas) throw new Error("Fruit Slash needs a canvas");

    var ctx = canvas.getContext("2d");
    var input = Input.create({ canvas: canvas, video: video });
    var running = true;
    var lastT = 0;
    var stars = [];

    var state = {
      mode: "title",
      w: 800,
      h: 600,
      bodies: [],
      pops: [],
      score: 0,
      best: 0,
      lives: 3,
      combo: 0,
      comboUntil: 0,
      spawnIn: 0.6,
      wave: 0,
      shake: 0,
      flash: 0,
      flashColor: "#fff",
      message: "",
      messageUntil: 0,
      paused: false,
      slicedCount: 0,
      coach: true,
      demoT: 0
    };

    try {
      state.best = parseInt(localStorage.getItem("fruit-slash-best") || "0", 10) || 0;
    } catch (e) {
      state.best = 0;
    }

    function saveBest() {
      if (state.score > state.best) {
        state.best = state.score;
        try { localStorage.setItem("fruit-slash-best", String(state.best)); } catch (e2) {}
      }
    }

    function resize() {
      var dpr = Math.min(2, root.devicePixelRatio || 1);
      var w = canvas.parentElement ? canvas.parentElement.clientWidth : root.innerWidth;
      var h = canvas.parentElement ? canvas.parentElement.clientHeight : root.innerHeight;
      if (!w || !h) {
        w = root.innerWidth || 800;
        h = root.innerHeight || 600;
      }
      canvas.width = Math.max(1, Math.floor(w * dpr));
      canvas.height = Math.max(1, Math.floor(h * dpr));
      canvas.style.width = w + "px";
      canvas.style.height = h + "px";
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      canvas._cssW = w;
      canvas._cssH = h;
      state.w = w;
      state.h = h;
      stars = makeStars(w, h);
    }

    function resetRun() {
      state.mode = "play";
      state.bodies = [];
      state.pops = [];
      state.score = 0;
      state.lives = 3;
      state.combo = 0;
      state.comboUntil = 0;
      state.spawnIn = 0.35;
      state.wave = 0;
      state.shake = 0;
      state.flash = 0;
      state.paused = false;
      state.slicedCount = 0;
      state.coach = true;
      state.message = "";
      state.messageUntil = 0;
    }

    function loseLife(reason) {
      state.lives -= 1;
      state.combo = 0;
      state.shake = 10;
      state.flash = 0.18;
      state.flashColor = reason === "bomb" ? "#ff3b30" : "#ffffff";
      if (state.lives <= 0) {
        state.mode = "over";
        saveBest();
      }
    }

    function addPop(x, y, text, color) {
      state.pops.push({ x: x, y: y, text: text, color: color, life: 0.7 });
    }

    function bombChance() {
      return Math.min(0.22, 0.06 + state.wave * 0.012);
    }

    function spawnWave() {
      state.wave += 1;
      var teaching = state.coach && state.slicedCount < 2;
      var n = teaching ? 1 : 1 + ((Math.random() * Math.min(4, 1 + state.wave / 4)) | 0);
      var i;
      for (i = 0; i < n; i++) {
        state.bodies.push(Physics.spawnFruit(state.w, state.h));
      }
      if (!teaching && state.wave > 2 && Math.random() < bombChance()) {
        state.bodies.push(Physics.spawnBomb(state.w, state.h));
      }
      state.spawnIn = teaching ? 2.4 : Math.max(0.72, 2.15 - state.wave * 0.06);
    }

    function applySlash(now) {
      var segs = input.slashSegments(now);
      if (!segs.length || state.mode !== "play" || state.paused) return;
      var slicedThisSwipe = 0;
      var i;
      var j;
      var body;
      var seg;
      var halves;
      var juice;

      for (i = 0; i < state.bodies.length; i++) {
        body = state.bodies[i];
        if (!body.alive || body.sliced) continue;
        for (j = 0; j < segs.length; j++) {
          seg = segs[j];
          if (!Physics.slashHitsBody(seg, body)) continue;
          body.sliced = true;
          body.alive = false;
          if (body.type === "bomb") {
            juice = Physics.spawnJuice(body.x, body.y, "#ff5722", 22);
            state.bodies = state.bodies.concat(juice);
            loseLife("bomb");
            addPop(body.x, body.y, "BOMB", "#ff5252");
            if (state.mode !== "play") return;
            break;
          }
          halves = Physics.splitFruit(body, seg);
          juice = Physics.spawnJuice(body.x, body.y, body.fill, 14);
          state.bodies.push(halves[0], halves[1]);
          state.bodies = state.bodies.concat(juice);
          slicedThisSwipe += 1;
          state.slicedCount += 1;
          if (state.slicedCount >= 2) state.coach = false;
          var gained = body.points * (slicedThisSwipe > 1 ? slicedThisSwipe : 1);
          state.score += gained;
          addPop(body.x, body.y - 10, "+" + gained, "#fff4c2");
          state.flash = Math.max(state.flash, 0.08);
          state.flashColor = "#fff7d6";
          break;
        }
      }

      if (slicedThisSwipe > 0) {
        if (now < state.comboUntil) state.combo += slicedThisSwipe;
        else state.combo = slicedThisSwipe;
        state.comboUntil = now + 700;
        if (state.combo >= 3) {
          var bonus = state.combo * 5;
          state.score += bonus;
          state.message = state.combo + " COMBO";
          state.messageUntil = now + 650;
        }
      }
    }

    function step(dt, now) {
      if (state.paused || state.mode !== "play") {
        input.prune(now);
        return;
      }
      state.spawnIn -= dt;
      if (state.spawnIn <= 0) spawnWave();

      applySlash(now);

      var i;
      var body;
      var missed = [];
      for (i = 0; i < state.bodies.length; i++) {
        body = state.bodies[i];
        Physics.stepBody(body, dt, state.w, state.h);
        if (!body.alive && body.type === "fruit" && !body.sliced && body.inPlay) {
          missed.push(body);
        }
      }
      for (i = 0; i < missed.length; i++) {
        loseLife("miss");
        addPop(clamp(missed[i].x, 40, state.w - 40), state.h - 70, "MISS", "#ff8a80");
        if (state.mode !== "play") break;
      }

      state.bodies = state.bodies.filter(function (b) { return b.alive; });

      for (i = 0; i < state.pops.length; i++) {
        state.pops[i].life -= dt;
        state.pops[i].y -= 46 * dt;
      }
      state.pops = state.pops.filter(function (p) { return p.life > 0; });

      if (state.shake > 0) state.shake = Math.max(0, state.shake - 40 * dt);
      if (state.flash > 0) state.flash = Math.max(0, state.flash - dt);
      if (now > state.comboUntil) state.combo = 0;
    }

    function drawBackground() {
      var w = state.w;
      var h = state.h;
      var g = ctx.createLinearGradient(0, 0, 0, h);
      g.addColorStop(0, "#140c22");
      g.addColorStop(0.55, "#2a1630");
      g.addColorStop(1, "#4a2a18");
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, w, h);

      var i;
      for (i = 0; i < stars.length; i++) {
        ctx.globalAlpha = stars[i].a;
        ctx.fillStyle = "#fff6d8";
        ctx.beginPath();
        ctx.arc(stars[i].x, stars[i].y, stars[i].r, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.globalAlpha = 1;

      var floor = ctx.createLinearGradient(0, h * 0.72, 0, h);
      floor.addColorStop(0, "rgba(0,0,0,0)");
      floor.addColorStop(1, "rgba(20,8,4,0.55)");
      ctx.fillStyle = floor;
      ctx.fillRect(0, h * 0.7, w, h * 0.3);

      ctx.fillStyle = "rgba(90, 48, 22, 0.45)";
      ctx.beginPath();
      ctx.ellipse(w / 2, h + 20, w * 0.62, 70, 0, 0, Math.PI * 2);
      ctx.fill();
    }

    function drawLeaf(body) {
      ctx.save();
      ctx.rotate(-0.7);
      ctx.fillStyle = body.leaf;
      ctx.beginPath();
      ctx.ellipse(0, -body.r * 0.92, body.r * 0.18, body.r * 0.34, 0.4, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    function drawFruitShape(body, clipHalf) {
      ctx.save();
      ctx.translate(body.x, body.y);
      ctx.rotate(body.rot);
      if (clipHalf) {
        ctx.beginPath();
        ctx.rect(clipHalf.sign > 0 ? 0 : -body.r - 2, -body.r - 2, body.r + 4, body.r * 2 + 4);
        ctx.clip();
        ctx.rotate(Math.atan2(clipHalf.ny, clipHalf.nx) - body.rot);
      }

      if (body.kind === "melon") {
        ctx.fillStyle = body.fill;
        ctx.beginPath();
        ctx.ellipse(0, 0, body.r, body.r * 0.86, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.strokeStyle = "rgba(10,40,10,0.45)";
        ctx.lineWidth = 5;
        var s;
        for (s = -2; s <= 2; s++) {
          ctx.beginPath();
          ctx.ellipse(0, 0, body.r * 0.92, body.r * 0.34 + s * 4, 0.9, 0, Math.PI * 2);
          ctx.stroke();
        }
        if (clipHalf) {
          ctx.fillStyle = body.inner;
          ctx.beginPath();
          ctx.ellipse(0, 0, body.r * 0.72, body.r * 0.62, 0, 0, Math.PI * 2);
          ctx.fill();
        }
      } else {
        var grd = ctx.createRadialGradient(-body.r * 0.3, -body.r * 0.35, 4, 0, 0, body.r);
        grd.addColorStop(0, "#fff8");
        grd.addColorStop(0.18, body.fill);
        grd.addColorStop(1, body.fill);
        ctx.fillStyle = grd;
        ctx.beginPath();
        ctx.arc(0, 0, body.r, 0, Math.PI * 2);
        ctx.fill();
        if (clipHalf) {
          ctx.fillStyle = body.inner;
          ctx.globalAlpha = 0.85;
          ctx.beginPath();
          ctx.arc(0, 0, body.r * 0.78, 0, Math.PI * 2);
          ctx.fill();
          ctx.globalAlpha = 1;
        }
        drawLeaf(body);
      }

      ctx.fillStyle = "rgba(255,255,255,0.28)";
      ctx.beginPath();
      ctx.ellipse(-body.r * 0.28, -body.r * 0.32, body.r * 0.18, body.r * 0.1, -0.5, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    function drawBomb(body) {
      ctx.save();
      ctx.translate(body.x, body.y);
      ctx.rotate(body.rot);
      ctx.fillStyle = "#111";
      ctx.beginPath();
      ctx.arc(0, 0, body.r, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = "#444";
      ctx.lineWidth = 3;
      ctx.stroke();
      var k;
      ctx.strokeStyle = "#222";
      ctx.lineWidth = 2;
      for (k = 0; k < 8; k++) {
        var a = (k / 8) * Math.PI * 2;
        ctx.beginPath();
        ctx.moveTo(Math.cos(a) * body.r * 0.7, Math.sin(a) * body.r * 0.7);
        ctx.lineTo(Math.cos(a) * (body.r + 5), Math.sin(a) * (body.r + 5));
        ctx.stroke();
      }
      ctx.strokeStyle = "#ff6d00";
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.moveTo(0, -body.r);
      ctx.quadraticCurveTo(12, -body.r - 16, 18, -body.r - 8);
      ctx.stroke();
      var spark = 3 + Math.sin(body.fuse) * 1.5;
      ctx.fillStyle = "#ffeb3b";
      ctx.beginPath();
      ctx.arc(18, -body.r - 8, spark, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = "#c62828";
      ctx.beginPath();
      ctx.arc(0, 2, 6, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    function drawJuice(body) {
      ctx.globalAlpha = clamp(body.life / 0.4, 0, 1);
      ctx.fillStyle = body.fill;
      ctx.beginPath();
      ctx.arc(body.x, body.y, body.r, 0, Math.PI * 2);
      ctx.fill();
      ctx.globalAlpha = 1;
    }

    function drawTrail(now) {
      var pts = input.trail.points;
      if (pts.length < 2) return;
      var i;
      var a;
      var b;
      var age;
      var width;
      var slash;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";
      for (i = 1; i < pts.length; i++) {
        a = pts[i - 1];
        b = pts[i];
        if (b.t - a.t > 140) continue;
        age = 1 - (now - b.t) / Input.TRAIL_MS;
        if (age <= 0) continue;
        slash = Math.max(a.speed, b.speed) >= Input.MIN_SLASH_SPEED;
        width = (slash ? 9 : 4) + Math.min(26, (b.speed || 0) / 200) * age;
        ctx.shadowColor = slash ? "#9ad8ff" : "rgba(255,250,220,0.4)";
        ctx.shadowBlur = slash ? 22 : 8;
        ctx.strokeStyle = "rgba(255, 252, 235, " + (0.2 + 0.75 * age) + ")";
        ctx.lineWidth = width;
        ctx.beginPath();
        ctx.moveTo(a.x, a.y);
        ctx.lineTo(b.x, b.y);
        ctx.stroke();
        if (slash) {
          ctx.shadowBlur = 10;
          ctx.strokeStyle = "rgba(210, 240, 255, " + (0.55 * age) + ")";
          ctx.lineWidth = Math.max(2, width * 0.35);
          ctx.beginPath();
          ctx.moveTo(a.x, a.y);
          ctx.lineTo(b.x, b.y);
          ctx.stroke();
        }
        ctx.shadowBlur = 0;
      }
    }

    function nearestTarget() {
      var i;
      var body;
      var best = null;
      var bestY = 1e9;
      for (i = 0; i < state.bodies.length; i++) {
        body = state.bodies[i];
        if (!body.alive || body.sliced) continue;
        if (body.type !== "fruit" && body.type !== "bomb") continue;
        if (body.y < -40 || body.y > state.h + 40) continue;
        if (body.y < bestY) {
          bestY = body.y;
          best = body;
        }
      }
      return best;
    }

    function drawDashedSlash(x, y, r, color, now) {
      var span = r + 36;
      var t = (now / 420) % 1;
      ctx.save();
      ctx.strokeStyle = color;
      ctx.lineWidth = 4;
      ctx.setLineDash([10, 8]);
      ctx.lineDashOffset = -t * 36;
      ctx.lineCap = "round";
      ctx.beginPath();
      ctx.moveTo(x - span, y);
      ctx.lineTo(x + span, y);
      ctx.stroke();
      ctx.setLineDash([]);
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.moveTo(x + span + 2, y);
      ctx.lineTo(x + span - 12, y - 8);
      ctx.lineTo(x + span - 12, y + 8);
      ctx.closePath();
      ctx.fill();
      ctx.restore();
    }

    function drawMachete(x, y, angle, scale, glow) {
      var s = (scale == null ? 1 : scale) * 1.7;
      ctx.save();
      ctx.translate(x, y);
      ctx.rotate(angle == null ? -0.65 : angle);
      ctx.scale(s, s);
      if (glow) {
        ctx.shadowColor = "rgba(210, 235, 255, 0.85)";
        ctx.shadowBlur = 18;
      }
      ctx.beginPath();
      ctx.moveTo(-22, -8);
      ctx.lineTo(54, -13);
      ctx.lineTo(78, -2);
      ctx.quadraticCurveTo(80, 4, 62, 14);
      ctx.quadraticCurveTo(18, 18, -22, 9);
      ctx.closePath();
      ctx.fillStyle = "#d7e2ef";
      ctx.fill();
      ctx.shadowBlur = 0;
      ctx.strokeStyle = "#6f7c8c";
      ctx.lineWidth = 1.4;
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(-18, -5);
      ctx.lineTo(56, -10);
      ctx.strokeStyle = "rgba(255,255,255,0.78)";
      ctx.lineWidth = 2.2;
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(-20, 7);
      ctx.quadraticCurveTo(20, 14, 60, 10);
      ctx.strokeStyle = "rgba(90, 104, 120, 0.45)";
      ctx.lineWidth = 1.5;
      ctx.stroke();
      ctx.fillStyle = "#4a2a14";
      roundRect(ctx, -58, -9, 38, 18, 4);
      ctx.fill();
      ctx.fillStyle = "#7a4a24";
      roundRect(ctx, -54, -6, 30, 12, 3);
      ctx.fill();
      ctx.fillStyle = "#c9a227";
      ctx.fillRect(-24, -10, 7, 20);
      ctx.strokeStyle = "rgba(40, 22, 10, 0.55)";
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(-48, -5);
      ctx.lineTo(-48, 5);
      ctx.moveTo(-38, -5);
      ctx.lineTo(-38, 5);
      ctx.stroke();
      ctx.restore();
    }

    function drawCursor(now) {
      var c = input.getCursor();
      if (!c) {
        if (input.cameraStatus() === "nopointer" || input.cameraStatus() === "requesting") return;
        return;
      }
      var pulse = 1 + 0.08 * Math.sin(now / 180);
      ctx.save();
      ctx.globalAlpha = 0.35;
      ctx.strokeStyle = c.from === "pointer" ? "rgba(126,224,255,0.9)" : "rgba(255,236,160,0.8)";
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(c.x, c.y, 34 * pulse, 0, Math.PI * 2);
      ctx.stroke();
      ctx.restore();
      drawMachete(c.x, c.y, c.angle, (c.scale || 1) * pulse, true);
    }

    function cameraLabel() {
      var st = input.cameraStatus();
      var narrow = state.w < 640;
      if (st === "live") return narrow ? "Hand = machete" : "Your hand is the machete  ·  swipe through fruit";
      if (st === "nopointer") return narrow ? "Show your hand" : "Hold up your whole hand — it is the machete";
      if (st === "requesting") return "Starting camera…";
      if (st === "error") return input.cameraDetail() || "Camera off — drag the machete through fruit";
      return narrow ? "Drag through fruit" : "Drag the machete through fruit  ·  or use the camera for your hand";
    }

    function drawCoach(now) {
      if (state.mode !== "play" || state.paused) return;
      var cam = input.cameraStatus();
      var c = input.getCursor();
      var target = nearestTarget();
      var usingWrist = cam === "live" || cam === "nopointer" || cam === "requesting";

      if (target && target.type === "fruit" && (state.coach || state.slicedCount < 3)) {
        drawDashedSlash(target.x, target.y, target.r, "rgba(255,236,160,0.9)", now);
        ctx.fillStyle = "#fff4c2";
        ctx.font = "800 18px 'Segoe UI', sans-serif";
        ctx.textAlign = "center";
        ctx.fillText("SWIPE THROUGH", clamp(target.x, 90, state.w - 90), Math.max(86, target.y - target.r - 18));
        if (c) {
          ctx.strokeStyle = "rgba(255,236,160,0.45)";
          ctx.lineWidth = 2;
          ctx.setLineDash([6, 6]);
          ctx.beginPath();
          ctx.moveTo(c.x, c.y);
          ctx.lineTo(target.x, target.y);
          ctx.stroke();
          ctx.setLineDash([]);
        }
      } else if (target && target.type === "bomb") {
        ctx.fillStyle = "#ff6b6b";
        ctx.font = "800 18px 'Segoe UI', sans-serif";
        ctx.textAlign = "center";
        ctx.fillText("AVOID", clamp(target.x, 40, state.w - 40), Math.max(86, target.y - target.r - 16));
      }

      var barW = Math.min(state.w - 20, 560);
      var barY = state.h - 50;
      roundRect(ctx, (state.w - barW) / 2, barY, barW, 38, 12);
      ctx.fillStyle = "rgba(10,6,16,0.78)";
      ctx.fill();
      ctx.fillStyle = "#ffe9b0";
      ctx.font = state.w < 500 ? "700 13px 'Segoe UI', sans-serif" : "700 15px 'Segoe UI', sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      var tip;
      if (usingWrist && c) {
        tip = state.w < 500 ? "Swipe your hand through fruit" : "Swipe your hand FAST across the fruit  ·  skip bombs";
      } else if (usingWrist) {
        tip = "Move the machete onto a fruit, then swipe through it";
      } else {
        tip = state.w < 500 ? "Drag through the fruit" : "Drag the machete straight through a fruit  ·  skip bombs";
      }
      ctx.fillText(tip, state.w / 2, barY + 19);
      ctx.textBaseline = "alphabetic";
    }

    function drawHud(now) {
      ctx.fillStyle = "rgba(255,244,214,0.92)";
      ctx.font = "700 28px 'Trebuchet MS', 'Segoe UI', sans-serif";
      ctx.textAlign = "left";
      ctx.fillText(String(state.score), 24, 40);
      ctx.font = "16px 'Segoe UI', sans-serif";
      ctx.fillStyle = "rgba(255,244,214,0.55)";
      ctx.fillText("best " + state.best, 24, 62);

      var i;
      for (i = 0; i < 3; i++) {
        ctx.fillStyle = i < state.lives ? "#ff5a4a" : "rgba(255,255,255,0.15)";
        ctx.beginPath();
        var hx = state.w - 28 - i * 28;
        var hy = 28;
        ctx.moveTo(hx, hy + 4);
        ctx.bezierCurveTo(hx, hy - 8, hx - 16, hy - 8, hx - 16, hy + 2);
        ctx.bezierCurveTo(hx - 16, hy + 14, hx, hy + 20, hx, hy + 28);
        ctx.bezierCurveTo(hx, hy + 20, hx + 16, hy + 14, hx + 16, hy + 2);
        ctx.bezierCurveTo(hx + 16, hy - 8, hx, hy - 8, hx, hy + 4);
        ctx.fill();
      }

      ctx.textAlign = "center";
      ctx.fillStyle = "rgba(255,244,214,0.8)";
      ctx.font = state.w < 560 ? "13px 'Segoe UI', sans-serif" : "15px 'Segoe UI', sans-serif";
      ctx.fillText(cameraLabel(), state.w / 2, state.w < 560 ? 78 : 28);

      if (state.combo >= 2 && now < state.comboUntil) {
        ctx.fillStyle = "#ffe082";
        ctx.font = "800 36px 'Trebuchet MS', sans-serif";
        ctx.fillText("x" + state.combo, state.w / 2, 72);
      }

      if (now < state.messageUntil) {
        ctx.fillStyle = "rgba(255,255,255,0.95)";
        ctx.font = "800 36px 'Trebuchet MS', sans-serif";
        ctx.fillText(state.message, state.w / 2, state.h * 0.2);
      }

      var i2;
      for (i2 = 0; i2 < state.pops.length; i2++) {
        var p = state.pops[i2];
        ctx.globalAlpha = clamp(p.life / 0.5, 0, 1);
        ctx.fillStyle = p.color;
        ctx.font = "700 20px 'Segoe UI', sans-serif";
        ctx.fillText(p.text, p.x, p.y);
        ctx.globalAlpha = 1;
      }

      drawCoach(now);
    }

    function hitButton(x, y, bx, by, bw, bh) {
      return x >= bx && x <= bx + bw && y >= by && y <= by + bh;
    }

    var buttons = [];

    function drawButton(id, label, x, y, w, h, accent) {
      buttons.push({ id: id, x: x, y: y, w: w, h: h });
      roundRect(ctx, x, y, w, h, 12);
      ctx.fillStyle = accent ? "#f3c14e" : "rgba(255,255,255,0.1)";
      ctx.fill();
      ctx.strokeStyle = accent ? "#fff1c2" : "rgba(255,255,255,0.25)";
      ctx.lineWidth = 1.5;
      ctx.stroke();
      ctx.fillStyle = accent ? "#2a1a08" : "#fff6e0";
      ctx.font = "700 18px 'Segoe UI', sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(label, x + w / 2, y + h / 2);
      ctx.textBaseline = "alphabetic";
    }

    function drawHowCard(x, y, w, h, n, title, body) {
      roundRect(ctx, x, y, w, h, 14);
      ctx.fillStyle = "rgba(10,6,18,0.62)";
      ctx.fill();
      ctx.strokeStyle = "rgba(255,233,176,0.28)";
      ctx.lineWidth = 1.5;
      ctx.stroke();
      ctx.fillStyle = "#f3c14e";
      ctx.beginPath();
      ctx.arc(x + 22, y + 24, 12, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = "#2a1a08";
      ctx.font = "800 14px 'Segoe UI', sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(String(n), x + 22, y + 24);
      ctx.textAlign = "left";
      ctx.fillStyle = "#ffe9b0";
      ctx.font = "700 16px 'Segoe UI', sans-serif";
      ctx.fillText(title, x + 42, y + 24);
      ctx.fillStyle = "rgba(255,236,200,0.92)";
      ctx.font = "14px 'Segoe UI', sans-serif";
      ctx.textBaseline = "alphabetic";
      wrapLine(body, x + 18, y + 50, w - 32, 18);
    }

    function wrapLine(text, x, y, maxW, lh) {
      var words = text.split(" ");
      var line = "";
      var yy = y;
      var i;
      var test;
      ctx.textAlign = "left";
      for (i = 0; i < words.length; i++) {
        test = line ? line + " " + words[i] : words[i];
        if (ctx.measureText(test).width > maxW && line) {
          ctx.fillText(line, x, yy);
          line = words[i];
          yy += lh;
        } else {
          line = test;
        }
      }
      if (line) ctx.fillText(line, x, yy);
    }

    function drawTitle(now) {
      buttons = [];
      var compact = state.h < 700;
      var stack = state.w < 860;
      ctx.textAlign = "center";
      ctx.fillStyle = "#ffe9b0";
      ctx.font = compact || stack ? "italic 800 36px Palatino, Georgia, serif" : "italic 800 58px Palatino, Georgia, serif";
      ctx.fillText("Fruit Slash", state.w / 2, stack ? 40 : compact ? 52 : 64);
      ctx.font = "15px 'Segoe UI', sans-serif";
      ctx.fillStyle = "rgba(255,236,200,0.88)";
      var sub = stack ? "Hand or mouse = machete. Swipe through fruit." : "Your whole hand — or the mouse — is a machete. Swipe it through fruit.";
      ctx.fillText(sub, state.w / 2, stack ? 62 : compact ? 78 : 96);

      var gap = 12;
      var cardW;
      var cardH;
      var x0;
      var cy;
      var c1 = "Show your whole hand to the camera, or click-drag. The corner mirror is you.";
      var c2 = "Mirror: hand right → machete right. Slash fast across the fruit.";
      var c3 = "Miss a fruit, lose a life. Three lives ends the run. Bombs cost a life too.";
      if (stack) {
        cardW = Math.min(state.w - 28, 420);
        cardH = state.h < 640 ? 72 : 82;
        x0 = (state.w - cardW) / 2;
        cy = 76;
        drawHowCard(x0, cy, cardW, cardH, 1, "Find the machete", c1);
        drawHowCard(x0, cy + cardH + 8, cardW, cardH, 2, "Swipe through fruit", c2);
        drawHowCard(x0, cy + (cardH + 8) * 2, cardW, cardH, 3, "Skip the bombs", c3);
        cy = cy + (cardH + 8) * 3;
      } else {
        cardW = Math.min(280, (state.w - 80 - gap * 2) / 3);
        cardH = compact ? 92 : 108;
        var total = cardW * 3 + gap * 2;
        x0 = (state.w - total) / 2;
        cy = compact ? 98 : 122;
        drawHowCard(x0, cy, cardW, cardH, 1, "Find the machete", c1);
        drawHowCard(x0 + cardW + gap, cy, cardW, cardH, 2, "Swipe through fruit", c2);
        drawHowCard(x0 + (cardW + gap) * 2, cy, cardW, cardH, 3, "Skip the bombs", c3);
        cy = cy + cardH;
      }

      var showDemo = state.h >= 640 && !stack;
      var demoY = cy + (showDemo ? 48 : 16);
      if (showDemo) drawDemoSlash(state.w / 2, demoY, now);

      var bw = Math.min(260, state.w - 32);
      var bh = 46;
      var bx = state.w / 2 - bw / 2;
      var by = showDemo ? Math.min(state.h - 124, demoY + 64) : Math.min(state.h - 124, cy + 20);
      if (by < cy + 8) by = cy + 8;
      drawButton("play", "Play — swipe to slice", bx, by, bw, bh, true);
      var camOn = input.cameraStatus() === "live" || input.cameraStatus() === "nopointer";
      drawButton("camera", camOn ? "Camera on — hand is machete" : "Use my hand (camera)", bx, by + 54, bw, bh, false);

      ctx.font = "13px 'Segoe UI', sans-serif";
      ctx.fillStyle = "rgba(255,236,200,0.82)";
      ctx.textAlign = "center";
      ctx.fillText(stack ? "Endless · 3 lives · miss costs a life" : "Endless  ·  miss a fruit, lose a life  ·  3 lives ends the run", state.w / 2, by + 112);
      if (input.cameraStatus() === "error") {
        ctx.fillStyle = "#ffab91";
        ctx.fillText(input.cameraDetail(), state.w / 2, by + 128);
      }
    }

    function drawDemoSlash(cx, cy, now) {
      ctx.save();
      ctx.translate(cx, cy);
      ctx.fillStyle = "#e23d2e";
      ctx.beginPath();
      ctx.arc(0, 0, 26, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = "rgba(255,255,255,0.3)";
      ctx.beginPath();
      ctx.ellipse(-8, -8, 6, 3.5, -0.5, 0, Math.PI * 2);
      ctx.fill();
      var t = (now / 1100) % 1;
      var x = -70 + t * 140;
      ctx.strokeStyle = "rgba(255,250,220,0.9)";
      ctx.lineWidth = 6;
      ctx.lineCap = "round";
      ctx.shadowColor = "#9ad8ff";
      ctx.shadowBlur = 12;
      ctx.beginPath();
      ctx.moveTo(x - 28, -6);
      ctx.lineTo(x + 8, 6);
      ctx.stroke();
      ctx.shadowBlur = 0;
      ctx.restore();
      ctx.save();
      drawMachete(cx + x, cy, 0.22, 0.72, true);
      ctx.restore();
      ctx.save();
      ctx.translate(cx, cy);
      ctx.fillStyle = "#ffe9b0";
      ctx.font = "700 13px 'Segoe UI', sans-serif";
      ctx.textAlign = "center";
      ctx.fillText("slash this way →", 0, 48);
      ctx.restore();
    }

    function drawOver() {
      buttons = [];
      ctx.fillStyle = "rgba(10, 4, 12, 0.45)";
      ctx.fillRect(0, 0, state.w, state.h);
      ctx.textAlign = "center";
      ctx.fillStyle = "#ffe9b0";
      ctx.font = "italic 800 52px Palatino, Georgia, serif";
      ctx.fillText("Run over", state.w / 2, state.h * 0.34);
      ctx.font = "22px 'Segoe UI', sans-serif";
      ctx.fillStyle = "#fff";
      ctx.fillText("Score " + state.score + "   ·   Best " + state.best, state.w / 2, state.h * 0.34 + 42);
      ctx.font = "15px 'Segoe UI', sans-serif";
      ctx.fillStyle = "rgba(255,236,200,0.7)";
      ctx.fillText("Endless — keep slicing until three lives are gone.", state.w / 2, state.h * 0.34 + 70);
      drawButton("retry", "Play again", state.w / 2 - 110, state.h * 0.52, 220, 48, true);
    }

    function drawPause() {
      buttons = [];
      ctx.fillStyle = "rgba(10, 4, 12, 0.4)";
      ctx.fillRect(0, 0, state.w, state.h);
      ctx.textAlign = "center";
      ctx.fillStyle = "#ffe9b0";
      ctx.font = "italic 800 48px Palatino, Georgia, serif";
      ctx.fillText("Paused", state.w / 2, state.h * 0.42);
      ctx.font = "16px 'Segoe UI', sans-serif";
      ctx.fillStyle = "rgba(255,236,200,0.7)";
      ctx.fillText("Press P or Esc", state.w / 2, state.h * 0.42 + 36);
    }

    function draw(now) {
      var sx = 0;
      var sy = 0;
      if (state.shake > 0) {
        sx = (Math.random() - 0.5) * state.shake;
        sy = (Math.random() - 0.5) * state.shake;
      }
      ctx.save();
      ctx.translate(sx, sy);
      drawBackground();

      var i;
      var body;
      for (i = 0; i < state.bodies.length; i++) {
        body = state.bodies[i];
        if (body.type === "juice") drawJuice(body);
        else if (body.type === "bomb") {
          drawBomb(body);
          if (state.mode === "play" && (state.coach || state.wave < 6)) {
            ctx.fillStyle = "#ff6b6b";
            ctx.font = "800 13px 'Segoe UI', sans-serif";
            ctx.textAlign = "center";
            ctx.fillText("AVOID", body.x, body.y + body.r + 16);
          }
        } else if (body.type === "half") {
          drawFruitShape(body, { sign: body.sign, nx: body.cutNx, ny: body.cutNy });
        } else {
          drawFruitShape(body, null);
          if (state.mode === "play" && state.coach && body.type === "fruit") {
            ctx.fillStyle = "#fff4c2";
            ctx.font = "800 13px 'Segoe UI', sans-serif";
            ctx.textAlign = "center";
            ctx.fillText("SLASH", body.x, body.y + body.r + 16);
          }
        }
      }

      drawTrail(now);
      if (state.mode === "play") drawCursor(now);
      ctx.restore();

      if (state.flash > 0) {
        ctx.fillStyle = state.flashColor;
        ctx.globalAlpha = state.flash * 0.55;
        ctx.fillRect(0, 0, state.w, state.h);
        ctx.globalAlpha = 1;
      }

      if (state.mode === "title") drawTitle(now);
      else {
        drawHud(now);
        if (state.mode === "over") drawOver();
        else if (state.paused) drawPause();
      }
      drawReflection();
    }

    function previewRect() {
      var w = clamp(state.w * 0.22, 128, 210);
      var h = w * 0.75;
      var x = 14;
      var y = state.h - h - (state.mode === "play" || state.mode === "over" ? 62 : 18);
      if (y < 80) y = 80;
      return { x: x, y: y, w: w, h: h };
    }

    function drawReflection() {
      var st = input.cameraStatus();
      if (st === "off" || st === "error") return;
      var vid = input.getVideo && input.getVideo();
      var r = previewRect();
      ctx.save();
      roundRect(ctx, r.x - 3, r.y - 3, r.w + 6, r.h + 22, 12);
      ctx.fillStyle = "rgba(8,4,14,0.78)";
      ctx.fill();
      ctx.strokeStyle = st === "live" ? "rgba(126,224,255,0.85)" : "rgba(255,233,176,0.45)";
      ctx.lineWidth = 2;
      ctx.stroke();

      ctx.save();
      roundRect(ctx, r.x, r.y, r.w, r.h, 8);
      ctx.clip();
      ctx.fillStyle = "#1a1020";
      ctx.fillRect(r.x, r.y, r.w, r.h);
      if (vid && vid.readyState >= 2 && vid.videoWidth) {
        ctx.save();
        ctx.translate(r.x + r.w, r.y);
        ctx.scale(-1, 1);
        ctx.drawImage(vid, 0, 0, r.w, r.h);
        ctx.restore();
      }
      var wn = input.getPointerNorm ? input.getPointerNorm() : null;
      var liveCursor = input.getCursor && input.getCursor();
      if (wn) {
        var px = r.x + wn.x * r.w;
        var py = r.y + wn.y * r.h;
        drawMachete(px, py, liveCursor && liveCursor.angle, 0.38, false);
      } else if (st === "nopointer" || st === "requesting") {
        ctx.fillStyle = "rgba(8,4,14,0.45)";
        ctx.fillRect(r.x, r.y, r.w, r.h);
        ctx.fillStyle = "#ffe9b0";
        ctx.font = "700 13px 'Segoe UI', sans-serif";
        ctx.textAlign = "center";
        ctx.fillText(st === "requesting" ? "Starting…" : "Show your hand", r.x + r.w / 2, r.y + r.h / 2);
      }
      ctx.restore();

      ctx.fillStyle = st === "live" ? "#7ee0ff" : "#ffe9b0";
      ctx.font = "700 11px 'Segoe UI', sans-serif";
      ctx.textAlign = "center";
        ctx.fillText(
          st === "live" ? "You  ·  mirror  ·  hand = machete" :
            st === "nopointer" ? "You  ·  show your hand" : "You  ·  mirror",
          r.x + r.w / 2,
          r.y + r.h + 14
        );
      ctx.restore();
    }

    function frame(t) {
      if (!running) return;
      if (!lastT) lastT = t;
      var dt = clamp((t - lastT) / 1000, 0, 0.05);
      lastT = t;
      if (input.tick) {
        input.tick(t, { slash: state.mode === "play" && !state.paused });
      }
      if (state.mode === "play" && !state.paused) step(dt, t);
      else input.prune(t);
      if (state.mode === "over") {
        var o;
        for (o = 0; o < state.bodies.length; o++) {
          Physics.stepBody(state.bodies[o], dt, state.w, state.h);
        }
        state.bodies = state.bodies.filter(function (b) { return b.alive; });
        if (state.shake > 0) state.shake = Math.max(0, state.shake - 40 * dt);
        if (state.flash > 0) state.flash = Math.max(0, state.flash - dt);
      }
      if (state.mode === "title") {
        state.bodies = [];
      }
      draw(t);
      root.requestAnimationFrame(frame);
    }

    function clickButtons(x, y) {
      var i;
      var b;
      for (i = 0; i < buttons.length; i++) {
        b = buttons[i];
        if (!hitButton(x, y, b.x, b.y, b.w, b.h)) continue;
        if (b.id === "play" || b.id === "retry") resetRun();
        if (b.id === "camera") {
          input.startCamera().catch(function () {});
        }
        return true;
      }
      return false;
    }

    canvas.addEventListener("pointerdown", function (evt) {
      var rect = canvas.getBoundingClientRect();
      var x = ((evt.clientX - rect.left) / rect.width) * state.w;
      var y = ((evt.clientY - rect.top) / rect.height) * state.h;
      if (state.mode === "title" || state.mode === "over") {
        if (clickButtons(x, y)) evt.stopPropagation();
      }
    });

    function onKey(evt) {
      if (evt.key === "p" || evt.key === "P" || evt.key === "Escape") {
        if (state.mode === "play") state.paused = !state.paused;
      } else if (evt.key === "c" || evt.key === "C") {
        if (input.cameraStatus() === "off" || input.cameraStatus() === "error") {
          input.startCamera().catch(function () {});
        } else {
          input.stopCamera();
        }
      } else if (evt.key === " " || evt.key === "Enter") {
        if (state.mode === "title" || state.mode === "over") resetRun();
      }
    }

    root.addEventListener("resize", resize);
    root.addEventListener("keydown", onKey);
    resize();
    root.requestAnimationFrame(frame);

    var api = {
      start: resetRun,
      stop: function () {
        running = false;
        input.destroy();
        root.removeEventListener("resize", resize);
        root.removeEventListener("keydown", onKey);
      },
      input: input,
      canvas: canvas
    };
    canvas._fruitSlash = api;
    return api;
  }

  function isHosted() {
    var gk = root.GameKit || root.gamekit || root.LogosArcade;
    if (!gk) return false;
    if (gk.managed || gk.host || gk.deferBoot) return true;
    return false;
  }

  var FruitSlash = {
    id: "fruit-slash",
    title: "Fruit Slash",
    boot: boot
  };

  root.FruitSlash = FruitSlash;

  var gk = root.GameKit || root.gamekit;
  if (gk && typeof gk.register === "function") {
    gk.register(FruitSlash);
  }

  function autoBoot() {
    if (isHosted()) return;
    if (!document.getElementById("game")) return;
    if (root.__fruitSlashSession) return;
    root.__fruitSlashSession = boot({
      canvas: document.getElementById("game"),
      video: document.getElementById("cam")
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", autoBoot);
  } else {
    autoBoot();
  }
})(typeof window !== "undefined" ? window : this);
