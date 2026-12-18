.pragma library
// Shared slash helpers for the QML view: One Euro filter, trail, whole-hand blob.

var TRAIL_MS = 320
var GAP_MS = 140
var MIN_SLASH_SPEED = 150
var BLADE_SCALE = 1.7

function wrapDelta(from, to) {
    var d = to - from
    while (d > Math.PI) d -= Math.PI * 2
    while (d < -Math.PI) d += Math.PI * 2
    return d
}

function smoothingFactor(dt, cutoff) {
    var r = 2 * Math.PI * cutoff * dt
    return r / (r + 1)
}

function createEuro(minCutoff, beta, dCutoff) {
    return { minCutoff: minCutoff, beta: beta, dCutoff: dCutoff || 1, prev: null, dx: 0 }
}

function resetEuro(f) {
    f.prev = null
    f.dx = 0
}

function filterEuro(f, value, dt) {
    if (f.prev === null || f.prev === undefined) {
        f.prev = value
        f.dx = 0
        return value
    }
    dt = Math.max(0.001, dt)
    var speed = Math.abs(value - f.prev) / dt
    var ad = smoothingFactor(dt, f.dCutoff)
    f.dx = ad * speed + (1 - ad) * f.dx
    var a = smoothingFactor(dt, f.minCutoff + f.beta * f.dx)
    f.prev = a * value + (1 - a) * f.prev
    return f.prev
}

function filterAngle(f, value, dt) {
    if (f.prev === null || f.prev === undefined) return filterEuro(f, value, dt)
    return filterEuro(f, f.prev + wrapDelta(f.prev, value), dt)
}

function createTrail() {
    return { points: [] }
}

function pruneTrail(trail, now) {
    var pts = trail.points
    while (pts.length && now - pts[0].t > TRAIL_MS) pts.shift()
}

function addPoint(trail, x, y, t) {
    var pts = trail.points
    var last = pts.length ? pts[pts.length - 1] : null
    var speed = 0
    if (last) {
        var dt = Math.max(1, t - last.t) / 1000
        speed = Math.sqrt((x - last.x) * (x - last.x) + (y - last.y) * (y - last.y)) / dt
    }
    pts.push({ x: x, y: y, t: t, speed: speed })
    pruneTrail(trail, t)
    return speed
}

function lastSpeed(trail) {
    var pts = trail.points
    if (!pts.length) return 0
    return pts[pts.length - 1].speed || 0
}

function isSkin(r, g, b) {
    return r > 80 && g > 30 && b > 15 && r > g + 8 && r > b && (r - g) > 12
}

// Motion-weighted skin centroid. Face sits still in the top of the frame; a waving
// hand is the moving blob. Returns {ok, nx, ny, scale, gray} with nx,ny in 0..1.
function fromPixels(data, w, h, prevGray) {
    if (!data || !w || !h) return { ok: false, gray: prevGray }
    var gray = []
    gray.length = w * h
    var sx = 0, sy = 0, sw = 0
    var mx = 0, my = 0, mw = 0
    var i, x, y, r, g, b, gv, motion, skin, wgt, idx, pix
    for (y = 0; y < h; y++) {
        for (x = 0; x < w; x++) {
            idx = y * w + x
            pix = idx * 4
            r = data[pix]; g = data[pix + 1]; b = data[pix + 2]
            gv = (r * 3 + g * 6 + b) / 10
            gray[idx] = gv
            motion = 0
            if (prevGray && prevGray.length === w * h)
                motion = Math.abs(gv - prevGray[idx])
            skin = isSkin(r, g, b)
            wgt = 0
            if (skin) wgt += (y < h * 0.22) ? 0.2 : 1
            if (motion > 18 && skin) wgt += 4
            else if (motion > 30) wgt += 1.2
            if (wgt > 0) { sx += x * wgt; sy += y * wgt; sw += wgt }
            if (motion > 22 && skin) { mx += x; my += y; mw++ }
        }
    }
    if (mw > 14) { sx = mx; sy = my; sw = mw }
    if (sw < 16) return { ok: false, gray: gray }
    var cx = sx / sw, cy = sy / sw
    return {
        ok: true,
        nx: cx / w,
        ny: cy / h,
        scale: Math.max(0.9, Math.min(1.55, Math.sqrt(sw) / 10)),
        gray: gray
    }
}
