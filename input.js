/* Fruit Slash — whole-hand centroid (x, y, angle) and mouse-drag share one slash trail. */
(function (root) {
  "use strict";

  var TRAIL_MS = 320;
  var GAP_MS = 140;
  var MIN_SLASH_SPEED = 150;
  var HAND_LANDMARKS = 21;
  var WRIST = 0;
  var FINGER_TIPS = [8, 12, 16, 20];
  var HANDS_VERSION = "0.4.1675469240";
  var HANDS_CDN = "https://cdn.jsdelivr.net/npm/@mediapipe/hands@" + HANDS_VERSION;

  function createTrail() {
    return { points: [] };
  }

  function addPoint(trail, x, y, t) {
    var pts = trail.points;
    var last = pts.length ? pts[pts.length - 1] : null;
    var speed = 0;
    if (last) {
      var dt = Math.max(1, t - last.t) / 1000;
      speed = Math.hypot(x - last.x, y - last.y) / dt;
    }
    pts.push({ x: x, y: y, t: t, speed: speed });
    pruneTrail(trail, t);
    return speed;
  }

  function pruneTrail(trail, now) {
    var pts = trail.points;
    while (pts.length && now - pts[0].t > TRAIL_MS) pts.shift();
  }

  function slashSegments(trail, now) {
    if (now != null) pruneTrail(trail, now);
    var pts = trail.points;
    var segs = [];
    var i;
    var a;
    var b;
    for (i = 1; i < pts.length; i++) {
      a = pts[i - 1];
      b = pts[i];
      if (b.t - a.t > GAP_MS) continue;
      if (Math.max(a.speed, b.speed) < MIN_SLASH_SPEED) continue;
      segs.push({
        ax: a.x,
        ay: a.y,
        bx: b.x,
        by: b.y,
        speed: Math.max(a.speed, b.speed),
        t: b.t
      });
    }
    return segs;
  }

  function canvasPoint(canvas, evt) {
    var rect = canvas.getBoundingClientRect();
    var w = canvas._cssW || rect.width || 1;
    var h = canvas._cssH || rect.height || 1;
    return {
      x: ((evt.clientX - rect.left) / (rect.width || 1)) * w,
      y: ((evt.clientY - rect.top) / (rect.height || 1)) * h
    };
  }

  function loadScript(src) {
    return new Promise(function (resolve, reject) {
      var s = document.createElement("script");
      s.src = src;
      s.async = true;
      s.onload = function () { resolve(); };
      s.onerror = function () { reject(new Error("Failed to load " + src)); };
      document.head.appendChild(s);
    });
  }

  function mirrorPoint(landmark, w, h) {
    return {
      x: (1 - landmark.x) * w,
      y: landmark.y * h
    };
  }

  function wrapDelta(from, to) {
    var d = to - from;
    while (d > Math.PI) d -= Math.PI * 2;
    while (d < -Math.PI) d += Math.PI * 2;
    return d;
  }

  function handPose(landmarks, w, h) {
    var n = landmarks.length;
    var i;
    var pts = [];
    var sx = 0;
    var sy = 0;
    var p;
    for (i = 0; i < n; i++) {
      p = mirrorPoint(landmarks[i], w, h);
      pts.push(p);
      sx += p.x;
      sy += p.y;
    }
    var cx = sx / n;
    var cy = sy / n;
    var wrist = pts[WRIST] || { x: cx, y: cy };
    var tx = 0;
    var ty = 0;
    var c = 0;
    for (i = 0; i < FINGER_TIPS.length; i++) {
      p = pts[FINGER_TIPS[i]];
      if (!p) continue;
      tx += p.x;
      ty += p.y;
      c += 1;
    }
    if (c) {
      tx /= c;
      ty /= c;
    } else {
      tx = cx;
      ty = cy;
    }
    var mcp = pts[9] || pts[5] || wrist;
    var palm = Math.hypot(mcp.x - wrist.x, mcp.y - wrist.y);
    return {
      x: cx,
      y: cy,
      angle: Math.atan2(ty - wrist.y, tx - wrist.x),
      scale: Math.max(0.7, Math.min(1.7, palm / 72)),
      nx: cx / (w || 1),
      ny: cy / (h || 1)
    };
  }

  function smoothingFactor(dt, cutoff) {
    var r = 2 * Math.PI * cutoff * dt;
    return r / (r + 1);
  }

  function OneEuro(minCutoff, beta, dCutoff) {
    this.minCutoff = minCutoff;
    this.beta = beta;
    this.dCutoff = dCutoff || 1;
    this.prev = null;
    this.dx = 0;
  }

  OneEuro.prototype.reset = function () {
    this.prev = null;
    this.dx = 0;
  };

  OneEuro.prototype.filter = function (value, dt) {
    if (this.prev == null) {
      this.prev = value;
      this.dx = 0;
      return value;
    }
    dt = Math.max(0.001, dt);
    var speed = Math.abs(value - this.prev) / dt;
    var ad = smoothingFactor(dt, this.dCutoff);
    this.dx = ad * speed + (1 - ad) * this.dx;
    var a = smoothingFactor(dt, this.minCutoff + this.beta * this.dx);
    this.prev = a * value + (1 - a) * this.prev;
    return this.prev;
  };

  OneEuro.prototype.filterAngle = function (value, dt) {
    if (this.prev == null) return this.filter(value, dt);
    return this.filter(this.prev + wrapDelta(this.prev, value), dt);
  };

  function create(opts) {
    var canvas = opts.canvas;
    var video = opts.video;
    var trail = createTrail();
    var dragging = false;
    var pointerId = null;
    var cursor = null;
    var source = "none";
    var mouseHeading = -0.65;
    var lastMouse = null;
    var camera = {
      status: "off",
      detail: "",
      hands: null,
      busy: false,
      raf: 0,
      stream: null,
      lastInfer: 0,
      detect: null,
      detectCtx: null,
      wristNorm: null,
      lostAt: 0,
      target: null,
      display: null,
      heading: -0.65,
      scale: 1,
      normTarget: null,
      lastTick: 0,
      fx: new OneEuro(0.5, 0.05, 1),
      fy: new OneEuro(0.5, 0.05, 1),
      fa: new OneEuro(0.65, 0.05, 1),
      fs: new OneEuro(0.8, 0.03, 1),
      nx: new OneEuro(0.65, 0.85, 1),
      ny: new OneEuro(0.65, 0.85, 1)
    };
    var INFER_MS = 40;
    var DETECT_W = 128;
    var DETECT_H = 96;
    var LOST_MS = 280;
    var slashActive = false;

    function size() {
      return { w: canvas._cssW || canvas.clientWidth, h: canvas._cssH || canvas.clientHeight };
    }

    function onPointerDown(evt) {
      if (evt.pointerType === "mouse" && evt.button !== 0) return;
      dragging = true;
      pointerId = evt.pointerId;
      if (canvas.setPointerCapture) {
        try { canvas.setPointerCapture(evt.pointerId); } catch (e) {}
      }
      var p = canvasPoint(canvas, evt);
      lastMouse = { x: p.x, y: p.y };
      cursor = { x: p.x, y: p.y, from: "mouse", angle: mouseHeading, scale: 1 };
      source = "mouse";
      addPoint(trail, p.x, p.y, performance.now());
      evt.preventDefault();
    }

    function onPointerMove(evt) {
      var p = canvasPoint(canvas, evt);
      if (lastMouse) {
        var dx = p.x - lastMouse.x;
        var dy = p.y - lastMouse.y;
        if (dx * dx + dy * dy > 9) mouseHeading = Math.atan2(dy, dx);
      }
      lastMouse = { x: p.x, y: p.y };
      if (dragging && (pointerId == null || evt.pointerId === pointerId)) {
        cursor = { x: p.x, y: p.y, from: "mouse", angle: mouseHeading, scale: 1 };
        source = "mouse";
        addPoint(trail, p.x, p.y, performance.now());
      } else if (!dragging && camera.status !== "live") {
        cursor = { x: p.x, y: p.y, from: "hover", angle: mouseHeading, scale: 1 };
      }
    }

    function onPointerUp(evt) {
      if (pointerId != null && evt.pointerId !== pointerId) return;
      dragging = false;
      pointerId = null;
    }

    canvas.addEventListener("pointerdown", onPointerDown);
    canvas.addEventListener("pointermove", onPointerMove);
    canvas.addEventListener("pointerup", onPointerUp);
    canvas.addEventListener("pointercancel", onPointerUp);
    canvas.addEventListener("lostpointercapture", onPointerUp);
    canvas.style.touchAction = "none";

    function onHandsResults(results) {
      var now = performance.now();
      var marks = results && results.multiHandLandmarks;
      if (!marks || !marks.length || !marks[0] || marks[0].length < HAND_LANDMARKS) {
        if (camera.status === "live") {
          if (!camera.lostAt) camera.lostAt = now;
          if (now - camera.lostAt > LOST_MS) {
            camera.status = "nopointer";
            camera.wristNorm = null;
            camera.target = null;
            camera.display = null;
            camera.normTarget = null;
            camera.heading = -0.65;
            camera.scale = 1;
            camera.fx.reset();
            camera.fy.reset();
            camera.fa.reset();
            camera.fs.reset();
            camera.nx.reset();
            camera.ny.reset();
            if (source === "pointer") cursor = null;
          }
        }
        return;
      }
      camera.lostAt = 0;
      camera.status = "live";
      var dim = size();
      var pose = handPose(marks[0], dim.w, dim.h);
      camera.target = { x: pose.x, y: pose.y, angle: pose.angle, scale: pose.scale };
      camera.normTarget = { x: pose.nx, y: pose.ny };
      if (!camera.display) camera.display = { x: pose.x, y: pose.y };
      if (!camera.wristNorm) {
        camera.wristNorm = { x: pose.nx, y: pose.ny };
      }
    }

    function ensureDetect() {
      if (camera.detect) return;
      camera.detect = document.createElement("canvas");
      camera.detect.width = DETECT_W;
      camera.detect.height = DETECT_H;
      camera.detectCtx = camera.detect.getContext("2d", { alpha: false });
    }

    function friendlyCamError(err) {
      var name = (err && err.name) || "";
      var msg = ((err && err.message) || "").toLowerCase();
      if (name === "NotFoundError" || msg.indexOf("not found") !== -1) {
        return "No camera on this device. Drag the mouse through fruit.";
      }
      if (name === "NotAllowedError" || msg.indexOf("denied") !== -1 || msg.indexOf("permission") !== -1) {
        return "Camera permission denied. Drag the mouse through fruit.";
      }
      if (name === "NotReadableError" || msg.indexOf("in use") !== -1) {
        return "Camera is busy. Drag the mouse through fruit.";
      }
      return "Camera unavailable. Drag the mouse through fruit.";
    }

    function glidePointer(now) {
      if (!camera.target || camera.status !== "live") return;
      var dt = camera.lastTick ? Math.min(0.05, (now - camera.lastTick) / 1000) : 0.016;
      var x = camera.fx.filter(camera.target.x, dt);
      var y = camera.fy.filter(camera.target.y, dt);
      var ang = camera.fa.filterAngle(camera.target.angle, dt);
      var sc = camera.fs.filter(camera.target.scale || 1, dt);
      camera.display = { x: x, y: y };
      camera.heading = ang;
      camera.scale = sc;
      if (camera.normTarget) {
        camera.wristNorm = {
          x: camera.nx.filter(camera.normTarget.x, dt),
          y: camera.ny.filter(camera.normTarget.y, dt)
        };
      }
      cursor = { x: x, y: y, from: "pointer", angle: ang, scale: sc };
      source = "pointer";
      if (slashActive) {
        var last = trail.points.length ? trail.points[trail.points.length - 1] : null;
        if (!last || Math.hypot(x - last.x, y - last.y) >= 1.2) {
          addPoint(trail, x, y, now);
        }
      }
    }

    function tickCamera(now, opts) {
      opts = opts || {};
      slashActive = !!opts.slash;
      glidePointer(now);
      camera.lastTick = now;
      if (!camera.hands || !video) return;
      if (camera.status === "off" || camera.status === "error") return;
      if (document.hidden) return;
      if (camera.busy) return;
      if (video.readyState < 2) return;
      var gap = opts.slash ? INFER_MS : INFER_MS * 1.5;
      if (now - camera.lastInfer < gap) return;
      camera.lastInfer = now;
      ensureDetect();
      try {
        camera.detectCtx.drawImage(video, 0, 0, DETECT_W, DETECT_H);
      } catch (e) {
        return;
      }
      camera.busy = true;
      camera.hands
        .send({ image: camera.detect })
        .catch(function () {})
        .then(function () { camera.busy = false; });
    }

    function startCamera() {
      if (camera.status === "live" || camera.status === "requesting") {
        return Promise.resolve(camera.status);
      }
      if (!root.isSecureContext) {
        camera.status = "error";
        camera.detail = "Camera needs localhost or HTTPS. Mouse still works.";
        return Promise.reject(new Error(camera.detail));
      }
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        camera.status = "error";
        camera.detail = "No camera API in this browser. Mouse still works.";
        return Promise.reject(new Error(camera.detail));
      }
      camera.status = "requesting";
      camera.detail = "";

      var load = root.Hands
        ? Promise.resolve()
        : loadScript(HANDS_CDN + "/hands.js");

      return load
        .then(function () {
          if (!root.Hands) throw new Error("Hands library missing");
          if (!camera.hands) {
            camera.hands = new root.Hands({
              locateFile: function (file) {
                return HANDS_CDN + "/" + file;
              }
            });
            camera.hands.setOptions({
              maxNumHands: 1,
              modelComplexity: 0,
              minDetectionConfidence: 0.6,
              minTrackingConfidence: 0.4,
              selfieMode: false
            });
            camera.hands.onResults(onHandsResults);
          }
          return navigator.mediaDevices.getUserMedia({
            audio: false,
            video: {
              facingMode: "user",
              width: { ideal: 320 },
              height: { ideal: 240 },
              frameRate: { ideal: 24, max: 30 }
            }
          });
        })
        .then(function (stream) {
          camera.stream = stream;
          video.srcObject = stream;
          video.playsInline = true;
          video.muted = true;
          return video.play();
        })
        .then(function () {
          camera.status = "nopointer";
          return camera.status;
        })
        .catch(function (err) {
          camera.status = "error";
          camera.detail = friendlyCamError(err);
          throw err;
        });
    }

    function stopCamera() {
      if (camera.raf) cancelAnimationFrame(camera.raf);
      camera.raf = 0;
      camera.busy = false;
      if (camera.stream) {
        camera.stream.getTracks().forEach(function (t) { t.stop(); });
        camera.stream = null;
      }
      if (video) video.srcObject = null;
      camera.status = "off";
      camera.detail = "";
      camera.wristNorm = null;
      camera.target = null;
      camera.display = null;
      camera.normTarget = null;
      camera.heading = -0.65;
      camera.scale = 1;
      camera.lostAt = 0;
      camera.fx.reset();
      camera.fy.reset();
      camera.fa.reset();
      camera.fs.reset();
      camera.nx.reset();
      camera.ny.reset();
      if (source === "pointer") {
        cursor = null;
        source = "none";
      }
    }

    function destroy() {
      canvas.removeEventListener("pointerdown", onPointerDown);
      canvas.removeEventListener("pointermove", onPointerMove);
      canvas.removeEventListener("pointerup", onPointerUp);
      canvas.removeEventListener("pointercancel", onPointerUp);
      canvas.removeEventListener("lostpointercapture", onPointerUp);
      stopCamera();
    }

    return {
      trail: trail,
      addPoint: function (x, y, t) { return addPoint(trail, x, y, t); },
      slashSegments: function (now) { return slashSegments(trail, now); },
      prune: function (now) { pruneTrail(trail, now); },
      getCursor: function () { return cursor; },
      getVideo: function () { return video; },
      getPointerNorm: function () { return camera.wristNorm; },
      getWristNorm: function () { return camera.wristNorm; },
      cameraStatus: function () { return camera.status; },
      cameraDetail: function () { return camera.detail; },
      startCamera: startCamera,
      stopCamera: stopCamera,
      tick: tickCamera,
      destroy: destroy
    };
  }

  root.FruitSlashInput = {
    HAND_LANDMARKS: HAND_LANDMARKS,
    TRAIL_MS: TRAIL_MS,
    MIN_SLASH_SPEED: MIN_SLASH_SPEED,
    createTrail: createTrail,
    addPoint: addPoint,
    pruneTrail: pruneTrail,
    slashSegments: slashSegments,
    create: create
  };
})(typeof window !== "undefined" ? window : this);
