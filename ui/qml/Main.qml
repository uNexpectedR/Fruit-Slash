// Peer Swarm on gamekit: peer_swarm_core is a gk::Host. This view draws the grid and
// sends keys. Rules, record, proof of work, check and claim live in the core.
//
// WASD / arrows move. Space or Shift dashes (i-frames). Pistol auto-fires. Cops chase in groups.
// Park grass, a line in the grass behind you. Score is hits plus kills. R / Enter restarts.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Logos.Theme
import Logos.Controls

Item {
    id: root
    width: 960
    height: 640
    focus: true

    function tok(v, fb) { return (v === undefined || v === null) ? fb : v }
    readonly property var pal: (typeof Theme !== "undefined" && Theme.palette) ? Theme.palette : ({})
    readonly property color cBg: tok(pal.background, "#143018")
    readonly property color cSurface: tok(pal.surface, "#101820")
    readonly property color cRaised: tok(pal.surfaceRaised, "#18222c")
    readonly property color cText: tok(pal.text, "#e8f4f2")
    readonly property color cSub: tok(pal.textSecondary, "#8aa4a8")
    readonly property color cFaint: tok(pal.textTertiary, "#5a7074")
    readonly property color cLine: tok(pal.borderHairline, "#1a2a38")
    readonly property color cAccent: tok(pal.primary, "#3ee0c0")
    readonly property color cOk: tok(pal.success, "#5fbf7f")
    readonly property color cBad: tok(pal.error, "#ef6f6c")
    readonly property color cPing: "#f2d36b"
    readonly property color cTrail: "#d8e05a"
    readonly property color cTrailDirt: "#6b5a32"
    readonly property color cGrass: "#3d9a4a"
    readonly property color cGrassDark: "#2e7a38"
    readonly property color cGrassLite: "#54b05a"
    readonly property color cPacket: "#8cff6a"
    readonly property color cTrace: "#ff6b4a"
    readonly property color cSkin: "#c9a07a"
    readonly property color cGold: "#c9a227"
    readonly property var upName: ["Waku Relay", "Onion Routing", "ZK Shield", "Mesh Burst", "Bandwidth Boost"]
    readonly property var upBlurb: [
        "Shots fire faster and hit harder.",
        "Shots pierce. At two stacks they split.",
        "Another hit before you drop.",
        "Each shot pulses damage around you.",
        "Move quicker. Dash comes back sooner."
    ]
    readonly property var wepName: ["Pistol", "Machine gun", "Shotgun", "Dual guns", "Dual shotguns", "Laser", "Dual lasers"]
    readonly property var boostName: ["Speed", "Shield", "Dash", "Trigger"]
    readonly property var dirX: [0, 0, 0.7, 1, 0.7, 0, -0.7, -1, -0.7]
    readonly property var dirY: [0, -1, -0.7, 0, 0.7, 1, 0.7, 0, -0.7]

    readonly property string coreName: "peer_swarm_core"
    function _deliver(cb, raw) { if (cb) { try { cb(raw === undefined || raw === null ? "" : raw) } catch (e) { console.warn("peer swarm view: " + e) } } }
    function callVia(method, args, cb) {
        if (typeof logos === "undefined" || logos === null || typeof logos.callModuleAsync !== "function") { Qt.callLater(function () { root._deliver(cb, "") }); return }
        try { logos.callModuleAsync(root.coreName, method, args || [], function (res) { root._deliver(cb, res) }, 30000) }
        catch (e) { Qt.callLater(function () { root._deliver(cb, "") }) }
    }
    function parse(raw) {
        var v = raw
        for (var i = 0; i < 3 && typeof v === "string"; i++) {
            var s = v.trim(); if (s === "") return null
            try { v = JSON.parse(s) } catch (e) { return null }
        }
        return (v && typeof v === "object") ? v : null
    }

    property string screen: "start"
    property string message: ""
    property var info: null
    property var fr: null
    property int inFlight: 0
    property var keys: ({})
    property bool dashKey: false
    property int pick: 0
    property var claim: ({ state: "", result: null })
    property bool claimable: false
    property bool paused: false
    property var scores: ({})
    property string nickname: ""
    property bool nameLoaded: false
    property var posted: ({ state: "", result: null })
    property bool endless: true
    readonly property bool playing: root.screen === "play" || root.screen === "checking"
    readonly property bool activeNow: Qt.application.state === Qt.ApplicationActive && root.visible
    readonly property bool boardBeside: root.width >= 760

    function startGame(scored) {
        root.forceActiveFocus()
        if (root.info) callVia("abandon", [root.info.gameId], null)
        root.screen = "starting"; root.message = ""; root.fr = null
        root.claim = { state: "", result: null }
        root.endless = scored !== false
        root.posted = { state: "", result: null }; root.paused = false
        root.pick = 0; root.dashKey = false
        const opt = root.endless ? "{\"scored\":true}" : "{}"
        callVia("newGame", [opt], function (raw) {
            var r = root.parse(raw)
            if (!r || !r.ok) { root.screen = "start"; root.message = (r && r.error) || "peer_swarm_core did not answer."; return }
            root.info = r
            root.endless = !!r.scored
            root.claimable = !!r.claimable
            root.screen = "play"
            root.forceActiveFocus()
        })
    }

    function restartNow() { root.startGame(root.endless) }

    function giveUp() {
        if (!root.info || root.screen !== "play") return
        if (root.endless) {
            callVia("frame", [root.info.gameId, JSON.stringify({ giveUp: true })], null)
            return
        }
        callVia("abandon", [root.info.gameId], null)
        root.screen = "over"; root.message = "You ran."
    }

    function publishScore() {
        if (!root.info) return
        root.posted = { state: "posting", result: null }
        root.forceActiveFocus()
        const gameId = root.info.gameId
        callVia("setNickname", [nameField.text], function (rawName) {
            const n = root.parse(rawName)
            if (n && n.ok) { root.nickname = n.name; nameField.text = n.name }
            callVia("postScore", [gameId], function (raw) {
                const r = root.parse(raw)
                root.posted = r && r.ok ? { state: "done", result: r } : { state: "failed", result: { error: r && r.error ? r.error : "peer_swarm_core did not answer" } }
                root.pollBoard()
            })
        })
    }
    function pollBoard() {
        callVia("leaderboard", [], function (raw) {
            const r = root.parse(raw)
            if (r && r.ok) {
                root.scores = r
                if (r.nickname !== undefined && !root.nameLoaded) { root.nickname = r.nickname; nameField.text = r.nickname; root.nameLoaded = true }
            }
        })
    }
    Timer { interval: root.screen === "play" ? 15000 : 5000; repeat: true; triggeredOnStart: true; onTriggered: root.pollBoard(); running: root.activeNow }

    function inputObj() {
        return {
            up: !!root.keys.up, down: !!root.keys.down, left: !!root.keys.left, right: !!root.keys.right,
            dash: root.dashKey, pick: root.pick,
            gameId: root.info ? root.info.gameId : "",
            w: Math.round(board.width), h: Math.round(board.height)
        }
    }

    function pump() {
        if (root.inFlight >= 3 || !root.info) return
        root.inFlight++
        const sentPick = root.pick
        callVia("frame", [root.info.gameId, JSON.stringify(root.inputObj())], function (raw) {
            root.inFlight = Math.max(0, root.inFlight - 1)
            if (sentPick && root.pick === sentPick) root.pick = 0
            var f = root.parse(raw)
            if (!f || !f.ok) return
            if (root.fr && f.tick <= root.fr.tick && !f.over) return
            root.fr = f
            board.requestPaint()
            if (f.over && root.screen === "play") {
                if (f.won || root.endless) root.screen = "checking"
                else { root.screen = "over"; root.message = f.why === "time" ? "Out of time." : ("The cops got you.") }
            }
            if (root.screen === "checking" && f.check && f.check.state === "done") {
                root.screen = f.check.result && f.check.result.ok ? (root.endless ? "scored" : "won") : "over"
                if (!(f.check.result && f.check.result.ok)) root.message = "The check refused the game: " + ((f.check.result && f.check.result.reason) || "no reason given")
            }
        })
    }
    Timer { interval: 33; repeat: true; running: root.playing && root.activeNow && !root.paused; onTriggered: root.pump() }
    Timer { interval: 16; repeat: true; running: root.playing && root.activeNow && root.fr !== null && !root.paused; onTriggered: board.requestPaint() }

    function setKey(k, down) {
        var n = null
        if (k === Qt.Key_Left || k === Qt.Key_A) n = "left"
        else if (k === Qt.Key_Right || k === Qt.Key_D) n = "right"
        else if (k === Qt.Key_Up || k === Qt.Key_W) n = "up"
        else if (k === Qt.Key_Down || k === Qt.Key_S) n = "down"
        if (!n) return false
        var c = Object.assign({}, root.keys); c[n] = down; root.keys = c
        return true
    }

    Keys.onPressed: function (e) {
        if (e.isAutoRepeat) { e.accepted = true; return }
        const k = e.key
        if (k === Qt.Key_Escape) { if (root.paused) root.paused = false; root.giveUp(); e.accepted = true; return }
        if (k === Qt.Key_P && root.screen === "play") { root.paused = !root.paused; e.accepted = true; return }
        if ((k === Qt.Key_R || k === Qt.Key_Return || k === Qt.Key_Enter) && (root.screen === "start" || root.screen === "over" || root.screen === "scored" || root.screen === "won" || root.screen === "checking")) {
            root.restartNow(); e.accepted = true; return
        }
        if (k === Qt.Key_1) { root.pick = 1; e.accepted = true; return }
        if (k === Qt.Key_2) { root.pick = 2; e.accepted = true; return }
        if (k === Qt.Key_3) { root.pick = 3; e.accepted = true; return }
        if (k === Qt.Key_Space || k === Qt.Key_Shift) { root.dashKey = true; e.accepted = true; return }
        if (root.setKey(k, true)) e.accepted = true
    }
    Keys.onReleased: function (e) {
        if (e.isAutoRepeat) return
        if (e.key === Qt.Key_Space || e.key === Qt.Key_Shift) { root.dashKey = false; return }
        root.setKey(e.key, false)
    }

    Rectangle { anchors.fill: parent; color: root.cBg }

    Canvas {
        id: board
        anchors.fill: parent
        visible: root.fr !== null
        renderStrategy: Canvas.Cooperative
        onPaint: {
            var ctx = getContext("2d")
            var w = width, h = height
            ctx.fillStyle = root.cGrass
            ctx.fillRect(0, 0, w, h)
            var f = root.fr
            if (!f) return
            var world = f.world || { x: 0, y: 0, s: w, grid: 40 }
            var step = Math.max(22, world.grid || 40)
            var gx0 = world.x % step; if (gx0 > 0) gx0 -= step
            var gy0 = world.y % step; if (gy0 > 0) gy0 -= step
            ctx.fillStyle = root.cGrassDark
            ctx.globalAlpha = 0.22
            for (var gy = gy0; gy <= h; gy += step) {
                ctx.fillRect(0, gy, w, Math.max(2, step * 0.18))
            }
            ctx.fillStyle = root.cGrassLite
            ctx.globalAlpha = 0.16
            for (var gx = gx0; gx <= w; gx += step) {
                ctx.fillRect(gx, 0, Math.max(2, step * 0.12), h)
            }
            ctx.globalAlpha = 1
            var tuft = Math.max(28, step)
            var tx0 = world.x % tuft; if (tx0 > 0) tx0 -= tuft
            var ty0 = world.y % tuft; if (ty0 > 0) ty0 -= tuft
            ctx.fillStyle = "#2a6e34"
            for (var txx = tx0; txx <= w + tuft; txx += tuft) {
                for (var tyy = ty0; tyy <= h + tuft; tyy += tuft) {
                    var hx = Math.floor((txx - world.x) / tuft)
                    var hy = Math.floor((tyy - world.y) / tuft)
                    var hv = (hx * 131 + hy * 97 + (hx * hy) * 13) % 11
                    if (hv > 6) {
                        ctx.globalAlpha = 0.35
                        ctx.beginPath()
                        ctx.arc(txx + 8, tyy + 10, 9, 0, Math.PI * 2)
                        ctx.fill()
                    } else if (hv < 2) {
                        ctx.globalAlpha = 0.55
                        ctx.beginPath()
                        ctx.arc(txx + 6, tyy + 8, 3.2, 0, Math.PI * 2)
                        ctx.fill()
                    }
                }
            }
            ctx.globalAlpha = 1
            ctx.strokeStyle = "#1f5a28"
            ctx.lineWidth = 3
            ctx.strokeRect(world.x, world.y, world.s, world.s)

            var tr = f.trail || []
            if (tr.length >= 4) {
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.strokeStyle = root.cTrailDirt
                ctx.lineWidth = 14
                ctx.globalAlpha = 0.55
                ctx.beginPath()
                ctx.moveTo(tr[0], tr[1])
                for (var i = 2; i < tr.length; i += 2) ctx.lineTo(tr[i], tr[i + 1])
                ctx.stroke()
                ctx.strokeStyle = root.cTrail
                ctx.lineWidth = 6
                ctx.globalAlpha = 0.95
                ctx.beginPath()
                ctx.moveTo(tr[0], tr[1])
                for (var i2 = 2; i2 < tr.length; i2 += 2) ctx.lineTo(tr[i2], tr[i2 + 1])
                ctx.stroke()
                ctx.strokeStyle = "#f4f7c8"
                ctx.lineWidth = 2
                ctx.globalAlpha = 0.8
                ctx.beginPath()
                ctx.moveTo(tr[0], tr[1])
                for (var i3 = 2; i3 < tr.length; i3 += 2) ctx.lineTo(tr[i3], tr[i3 + 1])
                ctx.stroke()
                ctx.globalAlpha = 1
            }

            var burst = f.burst
            if (burst && burst.on) {
                ctx.strokeStyle = root.cAccent
                ctx.globalAlpha = 0.35
                ctx.lineWidth = 2
                ctx.beginPath(); ctx.arc(burst.x, burst.y, burst.r, 0, Math.PI * 2); ctx.stroke()
                ctx.globalAlpha = 1
            }

            var drops = f.packets || []
            ctx.fillStyle = root.cPacket
            for (var p = 0; p < drops.length; p++) {
                var d = drops[p], px = d[0], py = d[1], pr = 5
                ctx.beginPath()
                ctx.moveTo(px, py - pr); ctx.lineTo(px + pr, py); ctx.lineTo(px, py + pr); ctx.lineTo(px - pr, py)
                ctx.closePath(); ctx.fill()
            }

            var loot = f.pickups || []
            for (var li = 0; li < loot.length; li++) {
                var L = loot[li]
                var lx = L[0], ly = L[1], lr = Math.max(6, L[2])
                var isWep = L[3] === 0
                var lid = L[4] || 0
                var laserDrop = isWep && (lid === 5 || lid === 6)
                var shieldDrop = !isWep
                ctx.globalAlpha = 0.22
                ctx.fillStyle = laserDrop ? "#5cf0ff" : (isWep ? "#d4b24a" : "#7ee8d4")
                ctx.beginPath(); ctx.arc(lx, ly, lr + 5, 0, Math.PI * 2); ctx.fill()
                ctx.globalAlpha = 1
                ctx.fillStyle = laserDrop ? "#148a9a" : (isWep ? "#c9a227" : "#1f6f62")
                ctx.beginPath(); ctx.arc(lx, ly, lr, 0, Math.PI * 2); ctx.fill()
                ctx.strokeStyle = laserDrop ? "#a8f6ff" : (isWep ? "#f3e0a8" : "#7ee8d4")
                ctx.lineWidth = 1.5
                ctx.stroke()
                ctx.strokeStyle = "#f4f7f6"
                ctx.lineWidth = 2
                ctx.beginPath()
                if (shieldDrop) {
                    ctx.arc(lx, ly, lr * 0.45, 0, Math.PI * 2)
                    ctx.moveTo(lx, ly - lr * 0.7)
                    ctx.lineTo(lx, ly + lr * 0.7)
                    ctx.moveTo(lx - lr * 0.7, ly)
                    ctx.lineTo(lx + lr * 0.7, ly)
                } else if (lid === 3 || lid === 4 || lid === 6) {
                    ctx.moveTo(lx - lr * 0.5, ly - lr * 0.2)
                    ctx.lineTo(lx + lr * 0.45, ly - lr * 0.2)
                    ctx.moveTo(lx - lr * 0.5, ly + lr * 0.22)
                    ctx.lineTo(lx + lr * 0.45, ly + lr * 0.22)
                } else {
                    ctx.moveTo(lx - lr * 0.45, ly)
                    ctx.lineTo(lx + lr * 0.5, ly)
                    ctx.moveTo(lx - lr * 0.2, ly)
                    ctx.lineTo(lx - lr * 0.2, ly + lr * 0.35)
                }
                ctx.stroke()
            }

            function drawHuman(x, y, r, dir, moving, tick, cop, kind, aim, gun) {
                var d = dir || 0
                if (d < 0 || d > 8) d = 0
                var a = (aim === undefined || aim === null) ? d : aim
                if (a < 0 || a > 8) a = d
                var fx = root.dirX[a] || 0, fy = root.dirY[a] || 0
                var swing = moving ? Math.sin(tick * 0.42) : 0
                var leg = r * 0.48 * swing
                var hx = x, hy = y - r * 0.78
                var hr = Math.max(4.5, r * 0.46)
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.fillStyle = "rgba(20,40,18,0.28)"
                ctx.beginPath(); ctx.arc(x, y + r * 1.05, r * 0.55, 0, Math.PI * 2); ctx.fill()
                ctx.strokeStyle = cop ? "#0b1220" : "#14110e"
                ctx.lineWidth = Math.max(2.4, r * 0.3)
                ctx.beginPath()
                ctx.moveTo(x - r * 0.1, y + r * 0.2)
                ctx.lineTo(x - r * 0.32 + (moving ? -leg : 0), y + r * 1.18)
                ctx.moveTo(x + r * 0.1, y + r * 0.2)
                ctx.lineTo(x + r * 0.32 + (moving ? leg : 0), y + r * 1.18)
                ctx.stroke()
                ctx.fillStyle = cop ? "#0c1424" : "#1a1614"
                ctx.beginPath()
                ctx.moveTo(x - r * 0.38, y + r * 0.95)
                ctx.lineTo(x - r * 0.22, y + r * 0.4)
                ctx.lineTo(x + r * 0.22, y + r * 0.4)
                ctx.lineTo(x + r * 0.38, y + r * 0.95)
                ctx.closePath(); ctx.fill()
                var vest = cop ? (kind === 2 ? "#101828" : "#1a2748") : "#1c1c1e"
                ctx.fillStyle = vest
                ctx.beginPath()
                ctx.moveTo(x - r * 0.5, y - r * 0.18)
                ctx.lineTo(x + r * 0.5, y - r * 0.18)
                ctx.lineTo(x + r * 0.4, y + r * 0.58)
                ctx.lineTo(x - r * 0.4, y + r * 0.58)
                ctx.closePath(); ctx.fill()
                if (cop) {
                    ctx.fillStyle = "#2f6ad4"
                    ctx.fillRect(x - r * 0.5, y - r * 0.02, r, r * 0.18)
                    ctx.fillStyle = "#cfd6e4"
                    ctx.beginPath(); ctx.arc(x, y + r * 0.18, r * 0.11, 0, Math.PI * 2); ctx.fill()
                    ctx.strokeStyle = "#8a93a4"
                    ctx.lineWidth = 1
                    ctx.stroke()
                } else {
                    ctx.fillStyle = root.cGold
                    ctx.beginPath()
                    ctx.moveTo(x - r * 0.52, y - r * 0.2)
                    ctx.lineTo(x - r * 0.08, y - r * 0.2)
                    ctx.lineTo(x - r * 0.14, y + r * 0.12)
                    ctx.lineTo(x - r * 0.48, y + r * 0.08)
                    ctx.closePath(); ctx.fill()
                    ctx.fillStyle = "#8a5a18"
                    ctx.fillRect(x - r * 0.48, y - r * 0.04, r * 0.34, r * 0.08)
                }
                ctx.lineWidth = Math.max(2.6, r * 0.26)
                ctx.strokeStyle = cop ? "#152038" : "#2a241c"
                ctx.beginPath()
                ctx.moveTo(x - r * 0.12, y - r * 0.02)
                ctx.lineTo(x - r * 0.62 + (moving ? leg * 0.25 : 0), y + r * 0.38)
                ctx.stroke()
                ctx.strokeStyle = cop ? "#0e1628" : root.cGold
                ctx.beginPath()
                ctx.moveTo(x + r * 0.12, y - r * 0.02)
                ctx.lineTo(x + r * 0.62 + (moving ? -leg * 0.25 : 0), y + r * 0.38)
                ctx.stroke()
                if (gun >= 0) {
                    var dual = gun === 3 || gun === 4 || gun === 6
                    var laserGun = gun === 5 || gun === 6
                    var barrels = dual ? [-0.22, 0.22] : [0]
                    for (var bi = 0; bi < barrels.length; bi++) {
                        var side = barrels[bi]
                        var px = -fy * r * side, py = fx * r * side
                        var gx0 = x + fx * r * 0.4 + px, gy0 = y - r * 0.02 + fy * r * 0.12 + py
                        var gx1 = x + fx * r * 1.55 + px, gy1 = y - r * 0.02 + fy * r * 1.12 + py
                        ctx.strokeStyle = laserGun ? "#0a4a52" : "#2a2c30"
                        ctx.lineWidth = Math.max(3, r * 0.28)
                        ctx.beginPath(); ctx.moveTo(gx0, gy0); ctx.lineTo(gx1, gy1); ctx.stroke()
                        ctx.strokeStyle = laserGun ? "#5cf0ff" : "#c9ccd1"
                        ctx.lineWidth = Math.max(1.6, r * 0.14)
                        ctx.beginPath(); ctx.moveTo(gx0, gy0); ctx.lineTo(gx1, gy1); ctx.stroke()
                        ctx.fillStyle = laserGun ? "#8ff6ff" : "#8a9098"
                        ctx.beginPath(); ctx.arc(gx1, gy1, Math.max(1.6, r * 0.12), 0, Math.PI * 2); ctx.fill()
                    }
                }
                ctx.fillStyle = root.cSkin
                ctx.beginPath(); ctx.arc(hx, hy, hr, 0, Math.PI * 2); ctx.fill()
                ctx.fillStyle = cop ? "#12161e" : "#1a1512"
                ctx.beginPath()
                ctx.moveTo(hx - hr * 0.95, hy - hr * 0.1)
                ctx.quadraticCurveTo(hx, hy - hr * 1.55, hx + hr * 0.95, hy - hr * 0.1)
                ctx.lineTo(hx + hr * 0.7, hy - hr * 0.35)
                ctx.lineTo(hx + hr * 0.15, hy - hr * 0.95)
                ctx.lineTo(hx - hr * 0.2, hy - hr * 0.55)
                ctx.lineTo(hx - hr * 0.75, hy - hr * 0.35)
                ctx.closePath(); ctx.fill()
                ctx.fillStyle = "#07080a"
                ctx.fillRect(hx - hr * 0.82, hy - hr * 0.12, hr * 1.64, hr * 0.34)
                if (!cop) {
                    ctx.strokeStyle = root.cGold
                    ctx.lineWidth = 1.2
                    ctx.beginPath()
                    ctx.moveTo(hx - hr * 0.82, hy - hr * 0.12)
                    ctx.lineTo(hx + hr * 0.82, hy - hr * 0.12)
                    ctx.stroke()
                }
                ctx.fillStyle = cop ? "#1a2748" : "#2a2018"
                ctx.beginPath()
                ctx.moveTo(hx - hr * 0.12, hy + hr * 0.45)
                ctx.lineTo(hx + hr * 0.12, hy + hr * 0.45)
                ctx.lineTo(hx, hy + hr * 0.82)
                ctx.closePath(); ctx.fill()
                if (cop) {
                    ctx.fillStyle = "#0a1020"
                    ctx.beginPath()
                    ctx.moveTo(hx - hr * 1.05, hy - hr * 0.35)
                    ctx.lineTo(hx + hr * 1.05, hy - hr * 0.35)
                    ctx.lineTo(hx + hr * 0.85, hy - hr * 0.72)
                    ctx.lineTo(hx - hr * 0.85, hy - hr * 0.72)
                    ctx.closePath(); ctx.fill()
                    ctx.fillStyle = "#2f6ad4"
                    ctx.fillRect(hx - hr * 0.28, hy - hr * 0.58, hr * 0.56, hr * 0.16)
                }
            }

            var tick = f.t || 0
            var ens = f.enemies || []
            for (var j = 0; j < ens.length; j++) {
                var e = ens[j]
                ctx.globalAlpha = e[6] ? 0.7 : 1
                drawHuman(e[0], e[1], e[2], e[7] || 0, true, tick + j * 3, true, e[3], e[7] || 0, -1)
                ctx.globalAlpha = 1
                if (e[5] > 0) {
                    ctx.fillStyle = "#1a1010"
                    ctx.fillRect(e[0] - e[2], e[1] - e[2] - 8, e[2] * 2, 2)
                    ctx.fillStyle = root.cBad
                    ctx.fillRect(e[0] - e[2], e[1] - e[2] - 8, e[2] * 2 * Math.max(0, e[4] / e[5]), 2)
                }
            }

            var pings = f.pings || []
            for (var n = 0; n < pings.length; n++) {
                var g = pings[n]
                var laserShot = g[3] === 1
                var pd = g[4] || 3
                if (pd < 0 || pd > 8) pd = 3
                if (laserShot) {
                    var lx1 = g[0] - (root.dirX[pd] || 0) * 10
                    var ly1 = g[1] - (root.dirY[pd] || 0) * 10
                    var lx2 = g[0] + (root.dirX[pd] || 0) * 14
                    var ly2 = g[1] + (root.dirY[pd] || 0) * 14
                    ctx.strokeStyle = "#5cf0ff"
                    ctx.lineWidth = 3
                    ctx.globalAlpha = 0.95
                    ctx.beginPath(); ctx.moveTo(lx1, ly1); ctx.lineTo(lx2, ly2); ctx.stroke()
                    ctx.strokeStyle = "#e8ffff"
                    ctx.lineWidth = 1.2
                    ctx.stroke()
                    ctx.globalAlpha = 1
                } else {
                    ctx.fillStyle = root.cPing
                    ctx.beginPath(); ctx.arc(g[0], g[1], Math.max(2, g[2] * 0.7), 0, Math.PI * 2); ctx.fill()
                }
            }

            var me = f.me
            if (me) {
                var mx = me.x, my = me.y, mr = me.r
                if (me.iframes) {
                    ctx.strokeStyle = "#ffffff"
                    ctx.globalAlpha = 0.5
                    ctx.lineWidth = 3
                    ctx.beginPath(); ctx.arc(mx, my, mr + 8, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                if (me.dash) {
                    ctx.strokeStyle = root.cPing
                    ctx.globalAlpha = 0.7
                    ctx.lineWidth = 2
                    ctx.beginPath(); ctx.arc(mx, my, mr + 12, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                drawHuman(mx, my, mr, me.dir || 0, !!me.moving, tick, false, 0, me.aim || me.dir || 0, me.wep === undefined ? 0 : me.wep)
                if (me.trace > 0) {
                    ctx.strokeStyle = root.cTrace
                    ctx.globalAlpha = Math.min(0.8, me.trace / 80)
                    ctx.lineWidth = 2
                    ctx.beginPath(); ctx.arc(mx, my, mr + 16, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * me.trace / 80)
                    ctx.stroke()
                    ctx.globalAlpha = 1
                }
            }
        }
    }

    Rectangle {
        visible: root.fr !== null && (root.screen === "play" || root.screen === "checking")
        anchors { left: parent.left; top: parent.top; margins: 14 }
        width: 280; height: hud.implicitHeight + 20; radius: 10
        color: root.cSurface; opacity: 0.92; border.color: root.cLine
        ColumnLayout {
            id: hud
            anchors { fill: parent; margins: 10 }
            spacing: 5
            Text { color: root.cText; font.pixelSize: 15; font.bold: true
                text: root.fr ? ("Score " + root.fr.score + "  ·  hits " + (root.fr.hits || 0) + "  ·  kills " + (root.fr.kills || 0)) : "" }
            Text { color: root.cSub; font.pixelSize: 12
                text: root.fr ? ("L" + root.fr.level + "  ·  wave " + root.fr.wave) : "" }
            Rectangle { Layout.fillWidth: true; height: 7; radius: 4; color: root.cRaised
                Rectangle { height: parent.height; radius: 4; color: root.cAccent
                    width: root.fr && root.fr.need ? parent.width * Math.min(1, root.fr.xp / root.fr.need) : 0 } }
            Text { color: root.cSub; font.pixelSize: 12
                text: root.fr ? ((root.wepName[root.fr.me && root.fr.me.wep ? root.fr.me.wep : 0] || "Pistol")
                    + "  ·  Packets " + root.fr.packetsGot + (root.fr.endless ? "" : " / " + root.fr.goal) + "  ·  " + root.fr.seconds + " s") : "" }
            Text { color: root.cSub; font.pixelSize: 12
                text: root.fr && root.fr.me ? ("HP " + root.fr.me.hp + "/" + root.fr.me.maxHp + (root.fr.me.dashCd > 0 ? "  ·  dash " + root.fr.me.dashCd : "  ·  dash ready")) : "" }
            Text { color: root.fr && root.fr.me && root.fr.me.trace > 24 ? root.cTrace : root.cFaint; font.pixelSize: 12
                text: root.fr && root.fr.me && root.fr.me.trace > 8 ? ("Trace " + Math.round(root.fr.me.trace) + " — keep moving") : "Walk over weapons and boosts" }
        }
    }
    Text {
        visible: root.screen === "play"
        anchors { right: parent.right; top: parent.top; margins: 14 }
        color: root.cFaint; font.pixelSize: 12
        text: "WASD / arrows  ·  Space dash  ·  1–3 pick  ·  R restart  ·  Esc end  ·  P pause"
    }

    Rectangle {
        visible: root.paused && root.screen === "play"
        anchors.fill: parent
        color: "#a0081018"
        Column {
            anchors.centerIn: parent; spacing: 8
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: root.cText; font.pixelSize: 30; font.bold: true; text: "Paused" }
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: root.cSub; font.pixelSize: 14; text: "The cops wait. Press P." }
        }
        MouseArea { anchors.fill: parent; onClicked: root.paused = false }
    }

    Rectangle {
        visible: root.fr && root.fr.choosing && root.screen === "play"
        anchors.fill: parent
        color: "#b0081018"
        Column {
            anchors.centerIn: parent
            spacing: 16
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: root.cText; font.pixelSize: 22; font.bold: true; text: "Level " + (root.fr ? root.fr.level : "") + " — pick a route" }
            Row {
                spacing: 12
                Repeater {
                    model: root.fr && root.fr.offered ? root.fr.offered.length : 0
                    delegate: Rectangle {
                        required property int index
                        width: 200; height: 148; radius: 12
                        color: root.cSurface; border.color: root.cAccent; border.width: 1
                        Column {
                            anchors.fill: parent; anchors.margins: 14; spacing: 8
                            Text { color: root.cFaint; font.pixelSize: 12; text: (index + 1) + "" }
                            Text { color: root.cAccent; font.pixelSize: 16; font.bold: true; wrapMode: Text.Wrap; width: parent.width
                                text: root.upName[root.fr.offered[index]] }
                            Text { color: root.cSub; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width
                                text: root.upBlurb[root.fr.offered[index]] }
                        }
                        MouseArea { anchors.fill: parent; onClicked: root.pick = index + 1 }
                    }
                }
            }
        }
    }

    Rectangle {
        visible: root.screen !== "play"
        anchors.fill: parent
        color: root.screen === "start" || root.screen === "starting" ? root.cBg : "#a0081018"
        Rectangle {
            id: cardBox
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.boardBeside ? -143 : 0
            width: Math.min(560, parent.width - 48 - (root.boardBeside ? 286 : 0)); height: card.implicitHeight + 48; radius: 14
            color: root.cSurface; border.color: root.cLine
            ColumnLayout {
                id: card
                anchors { fill: parent; margins: 24 }
                spacing: 14
                Text { Layout.fillWidth: true; color: root.cText; font.pixelSize: 26; font.bold: true; wrapMode: Text.Wrap
                    text: root.screen === "scored" ? ("Score " + (root.fr ? root.fr.score : ""))
                        : root.screen === "won" ? "You got away."
                        : root.screen === "over" ? "Busted"
                        : root.screen === "checking" ? "Checking your run…"
                        : "Peer Swarm" }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap; textFormat: Text.StyledText
                    visible: root.screen === "start" || root.screen === "starting"
                    text: "A small runner in <font color='" + root.cAccent + "'>black sunglasses</font> on park grass. "
                        + "<b>WASD</b> or arrows move — you leave a line in the grass. <b>Space</b> or Shift dashes.<br><br>"
                        + "You start with a pistol. Walk over <b>shotgun, machine gun, dual guns, dual shotguns, laser, dual lasers</b>. "
                        + "A <b>shield</b> drop bursts around you. Police arrive in groups.<br><br>"
                        + "Score grows when you <b>hit</b> someone and when you <b>kill</b> them. Packets are XP: level up, pick <b>1 of 3</b>."
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "checking"
                    text: "Replaying " + (root.fr ? root.fr.seconds : 0) + " s and checking every proof of work."
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "scored" || root.screen === "won" || root.screen === "over"
                    readonly property var r: root.fr && root.fr.check ? root.fr.check.result : null
                    text: r && r.summary ? ("Score " + r.summary.score + " · " + r.summary.packets + " packets · " + r.summary.seconds + " s · L" + r.summary.level)
                        : (root.fr ? ("Score " + root.fr.score + " · " + root.fr.packetsGot + " packets") : "")
                }
                Text {
                    Layout.fillWidth: true; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "scored"
                    readonly property var p: root.posted
                    color: p.state === "done" ? root.cOk : p.state === "failed" ? root.cBad : root.cSub
                    text: p.state === "" ? "Post it to the leaderboard: every Peer Swarm that hears it replays the record first."
                        : p.state === "posting" ? "Posting…"
                        : p.state === "done" ? "Posted."
                        : ("Not posted: " + ((p.result && p.result.error) || "unknown error"))
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    visible: root.screen === "scored" && (root.posted.state === "" || root.posted.state === "failed")
                    Text { color: root.cSub; font.pixelSize: 14; text: "Your name" }
                    LogosTextField {
                        id: nameField
                        Layout.fillWidth: true
                        placeholderText: "up to 24 characters"
                        textInput.maximumLength: 24
                        textInput.onAccepted: root.publishScore()
                    }
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.message !== ""
                    text: root.message
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 10
                    LogosButton {
                        visible: root.screen === "scored" && (root.posted.state === "" || root.posted.state === "failed")
                        text: "Post score"
                        onClicked: root.publishScore()
                    }
                    LogosButton {
                        text: root.screen === "starting" ? "Starting…" : (root.screen === "start" ? "Play" : "Play again")
                        enabled: root.screen !== "starting"
                        onClicked: root.startGame(true)
                    }
                    LogosButton {
                        visible: root.screen === "start" || root.screen === "won" || root.screen === "scored"
                        text: "Play for a membership"
                        enabled: root.screen !== "starting"
                        onClicked: root.startGame(false)
                    }
                }
                Text { Layout.fillWidth: true; color: root.cFaint; font.pixelSize: 12
                    visible: root.screen === "over" || root.screen === "scored" || root.screen === "won" || root.screen === "checking"
                    text: "R or Enter restarts immediately." }
            }
        }
    }

    Rectangle {
        id: boardPanel
        readonly property bool compact: root.screen === "play" || !root.boardBeside
        readonly property int rows: compact ? 5 : 12
        x: compact ? parent.width - width - 16 : parent.width / 2 - 143 + cardBox.width / 2 + 16
        y: compact ? 40 : (parent.height - height) / 2
        width: compact ? 220 : 270; height: boardCol.implicitHeight + (compact ? 20 : 32); radius: compact ? 10 : 14
        color: root.cSurface; border.color: root.cLine; opacity: compact ? 0.92 : 1
        visible: root.scores.ok !== undefined || root.screen === "start"
        ColumnLayout {
            id: boardCol
            anchors { fill: parent; margins: boardPanel.compact ? 10 : 16 }
            spacing: boardPanel.compact ? 3 : 6
            Text { color: root.cText; font.pixelSize: boardPanel.compact ? 14 : 16; font.bold: true; text: "Leaderboard" }
            Text { Layout.fillWidth: true; color: root.cFaint; font.pixelSize: 11; wrapMode: Text.Wrap
                text: (root.scores.count || 0) + " checked" }
            Repeater {
                model: root.scores.entries || []
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true; spacing: 8
                    visible: modelData.rank <= boardPanel.rows
                    Text { Layout.preferredWidth: 28; color: root.cFaint; font.pixelSize: 13; text: "#" + modelData.rank }
                    Text { Layout.preferredWidth: 52; color: modelData.mine ? root.cAccent : root.cText; font.pixelSize: 14; font.bold: true; text: modelData.score }
                    Text { Layout.fillWidth: true; color: modelData.mine ? root.cAccent : root.cSub; font.pixelSize: 12
                        textFormat: Text.PlainText; elide: Text.ElideRight; maximumLineCount: 1
                        text: modelData.name ? modelData.name : "anonymous" }
                }
            }
            Text { visible: !(root.scores.entries && root.scores.entries.length); color: root.cSub; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap
                text: "No scores yet. Land hits. Take them down." }
        }
    }
}
