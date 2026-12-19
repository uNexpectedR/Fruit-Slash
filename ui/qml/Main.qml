// Peer Swarm on gamekit: peer_swarm_core is a gk::Host. This view draws the grid and
// sends keys. Rules, record, proof of work, check and claim live in the core.
//
// WASD / arrows move. Space or Shift dashes (i-frames). Pistol auto-fires. Cops chase in groups.
// Park grass, Jensen-style sunglass runner, cops in groups. Score is hits plus kills. R / Enter restarts.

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
    readonly property color cGrass: "#3d9a4a"
    readonly property color cGrassDark: "#2e7a38"
    readonly property color cGrassLite: "#54b05a"
    readonly property color cPacket: "#8cff6a"
    readonly property color cTrace: "#ff6b4a"
    readonly property color cSkin: "#c9a07a"
    readonly property color cGold: "#c9a227"
    readonly property color cHud: "#ffffff"
    readonly property var upName: ["Relay", "Onion Routing", "ZK Shield", "Mesh Burst", "Bandwidth Boost"]
    readonly property var upBlurb: [
        "Shots fire faster and hit harder.",
        "Shots pierce. At two stacks they split.",
        "Another hit before you drop.",
        "Each shot pulses damage around you.",
        "Move quicker. Dash comes back sooner."
    ]
    readonly property var wepName: ["Pistol", "Machine gun", "Shotgun", "Dual guns", "Dual shotguns", "Laser", "Dual lasers", "Dual MG"]
    readonly property var boostName: ["Speed", "Shield", "Dash", "Trigger"]
    readonly property var boostShort: ["Relay", "Onion", "ZK", "Mesh", "Band"]
    function gunCell(id) {
        if (id === 3) return 0
        if (id === 4) return 2
        if (id === 7) return 1
        if (id < 0 || id > 7) return 0
        return id
    }
    function gunDual(id) { return id === 3 || id === 4 || id === 6 || id === 7 }
    function gunArt(cell) {
        // Tight crop of the photo in each 140x72 cell, plus where the HANDLE is
        // inside that crop. Barrels face right. Empty padding is not drawn.
        var base = cell * 140
        if (cell === 0) return { sx: base + 4, sy: 3, sw: 81, sh: 66, gx: 0.18, gy: 0.78 }
        if (cell === 1) return { sx: base + 4, sy: 3, sw: 87, sh: 66, gx: 0.38, gy: 0.62 }
        if (cell === 2) return { sx: base + 7, sy: 14, sw: 127, sh: 46, gx: 0.16, gy: 0.80 }
        if (cell === 5) return { sx: base + 4, sy: 17, sw: 132, sh: 37, gx: 0.18, gy: 0.80 }
        if (cell === 6) return { sx: base + 6, sy: 3, sw: 65, sh: 25, gx: 0.22, gy: 0.70 }
        return { sx: base + 4, sy: 3, sw: 90, sh: 66, gx: 0.20, gy: 0.60 }
    }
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
    property bool duoMode: false
    property string duoRoom: ""
    readonly property bool playing: root.screen === "play" || root.screen === "checking"
    readonly property bool activeNow: Qt.application.state === Qt.ApplicationActive && root.visible
    readonly property real xpFrac: {
        if (!root.fr || !root.fr.need) return 0
        var x = root.fr.xp || 0
        var n = root.fr.need
        if (x < 0) x = 0
        if (x > n) x = n
        return n > 0 ? x / n : 0
    }
    readonly property var boostChips: {
        var out = []
        if (!root.fr) return out
        var ups = root.fr.upgrades || []
        for (var i = 0; i < ups.length && i < root.boostShort.length; i++) {
            if (ups[i] > 0) out.push({ icon: i, name: root.boostShort[i] + " ×" + ups[i] })
        }
        if (root.fr.me && root.fr.me.maxHp > 2) out.push({ icon: 6, name: "Shield" })
        if ((root.fr.speedBoost || 0) > 0) out.push({ icon: 5, name: "Speed" })
        if ((root.fr.triggerBoost || 0) > 0) out.push({ icon: 7, name: "Trigger" })
        return out
    }
    readonly property int heldWep: (root.fr && root.fr.me && root.fr.me.wep) ? root.fr.me.wep : 0
    readonly property int heldWepLv: (root.fr && root.fr.me && root.fr.me.wepLv) ? root.fr.me.wepLv : 1

    function startGame(scored) {
        root.forceActiveFocus()
        if (root.duoMode) callVia("duoStop", [], null)
        if (root.info && !root.duoMode) callVia("abandon", [root.info.gameId], null)
        root.duoMode = false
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

    function startDuoHost() {
        root.forceActiveFocus()
        if (root.info && !root.duoMode) callVia("abandon", [root.info.gameId], null)
        callVia("duoStop", [], null)
        root.duoMode = true
        root.endless = true
        root.claimable = false
        root.screen = "starting"; root.message = ""; root.fr = null
        root.posted = { state: "", result: null }; root.paused = false
        root.pick = 0; root.dashKey = false
        root.duoRoom = ""
        callVia("duoHost", ["{}"], function (raw) {
            var r = root.parse(raw)
            if (!r || !r.ok) { root.duoMode = false; root.screen = "start"; root.message = (r && r.error) || "could not host duo"; return }
            root.info = { gameId: "duo" }
            root.duoRoom = r.room || ""
            root.screen = "play"
            root.message = root.duoRoom ? ("Room " + root.duoRoom + " — waiting for player 2") : "Waiting for player 2"
            root.forceActiveFocus()
        })
    }

    function startDuoJoin() {
        root.forceActiveFocus()
        if (root.info && !root.duoMode) callVia("abandon", [root.info.gameId], null)
        callVia("duoStop", [], null)
        var room = (joinRoomField.text || "").trim().toUpperCase()
        root.duoRoom = room
        root.duoMode = true
        root.endless = true
        root.claimable = false
        root.screen = "starting"; root.message = ""; root.fr = null
        root.posted = { state: "", result: null }; root.paused = false
        root.pick = 0; root.dashKey = false
        callVia("duoJoin", [JSON.stringify({ room: room })], function (raw) {
            var r = root.parse(raw)
            if (!r || !r.ok) { root.duoMode = false; root.screen = "start"; root.message = (r && r.error) || "could not join duo"; return }
            root.info = { gameId: "duo" }
            root.duoRoom = r.room || room
            root.screen = "play"
            root.message = "Joining room " + root.duoRoom
            root.forceActiveFocus()
        })
    }

    function restartNow() {
        if (root.duoMode) { root.duoMode = false; callVia("duoStop", [], null); root.screen = "start"; root.message = ""; return }
        root.startGame(root.endless)
    }

    function giveUp() {
        if (!root.info || root.screen !== "play") return
        if (root.duoMode) {
            callVia("duoStop", [], null)
            root.duoMode = false
            root.screen = "over"
            root.message = "You ran."
            return
        }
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
    Timer {
        interval: 5000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pollBoard()
        running: root.activeNow && root.screen !== "play" && root.screen !== "checking"
    }

    property real aimX: 480
    property real aimY: 320

    function inputObj() {
        return {
            up: !!root.keys.up, down: !!root.keys.down, left: !!root.keys.left, right: !!root.keys.right,
            dash: root.dashKey, pick: root.pick,
            aimX: Math.round(root.aimX), aimY: Math.round(root.aimY),
            gameId: root.info ? root.info.gameId : "",
            w: Math.round(board.width), h: Math.round(board.height)
        }
    }

    function pump() {
        if (root.inFlight >= 1 || !root.info) return
        root.inFlight++
        const sentPick = root.pick
        const duo = root.duoMode
        const args = duo ? [JSON.stringify(root.inputObj())] : [root.info.gameId, JSON.stringify(root.inputObj())]
        callVia(duo ? "duoFrame" : "frame", args, function (raw) {
            root.inFlight = Math.max(0, root.inFlight - 1)
            if (sentPick && root.pick === sentPick) root.pick = 0
            var f = root.parse(raw)
            if (!f || !f.ok) return
            if (!duo && root.fr && f.tick <= root.fr.tick && !f.over) return
            root.fr = f
            if (duo && f.waiting) {
                var room = f.room || root.duoRoom
                var net = (f.net && f.net !== "connected") ? (" (" + f.net + ")") : ""
                root.message = f.hosting
                    ? ("Room " + room + " — waiting for player 2" + net)
                    : ("Joining room " + room + "…" + net)
            } else if (duo && root.message.indexOf("Room ") === 0) root.message = ""
            else if (duo && root.message.indexOf("Joining") === 0) root.message = ""
            board.requestPaint()
            if (f.over && root.screen === "play") {
                if (duo) {
                    root.screen = "over"
                    root.message = "The cops got you."
                    callVia("duoStop", [], null)
                    root.duoMode = false
                } else if (f.won || root.endless) root.screen = "checking"
                else { root.screen = "over"; root.message = f.why === "time" ? "Out of time." : ("The cops got you.") }
            }
            if (root.screen === "checking" && f.check && f.check.state === "done") {
                root.screen = f.check.result && f.check.result.ok ? (root.endless ? "scored" : "won") : "over"
                if (!(f.check.result && f.check.result.ok)) root.message = "The check refused the game: " + ((f.check.result && f.check.result.reason) || "no reason given")
            }
        })
    }
    Timer { interval: 33; repeat: true; running: root.playing && root.activeNow && !root.paused; onTriggered: root.pump() }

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

    Rectangle { anchors.fill: parent; color: root.fr !== null ? root.cGrass : root.cBg }

    Item {
        id: playField
        anchors.fill: parent
        visible: root.fr !== null
        clip: true
        Image {
            id: grassFloor
            // World-sized tile sheet, translated with the camera. Size stays put so
            // Qt does not retile; walking moves x/y and the ground moves with you.
            x: (root.fr && root.fr.world) ? root.fr.world.x : 0
            y: (root.fr && root.fr.world) ? root.fr.world.y : 0
            width: (root.fr && root.fr.world && root.fr.world.s) ? root.fr.world.s : 1800
            height: width
            fillMode: Image.Tile
            source: "sprites/grass.png"
            cache: true
            smooth: false
            asynchronous: false
        }
        Canvas {
        id: board
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        readonly property string sprPlayer: Qt.resolvedUrl("sprites/player.png").toString()
        readonly property string sprCop: Qt.resolvedUrl("sprites/cop.png").toString()
        readonly property string sprCopArmor: Qt.resolvedUrl("sprites/cop-armor.png").toString()
        readonly property string sprCopShield: Qt.resolvedUrl("sprites/cop-shield.png").toString()
        readonly property string sprPlayerWalk: Qt.resolvedUrl("sprites/player-walk.png").toString()
        readonly property string sprCopWalk: Qt.resolvedUrl("sprites/cop-walk.png").toString()
        readonly property string sprCopArmorWalk: Qt.resolvedUrl("sprites/cop-armor-walk.png").toString()
        readonly property string sprCopShieldWalk: Qt.resolvedUrl("sprites/cop-shield-walk.png").toString()
        readonly property string sprGuns: Qt.resolvedUrl("sprites/guns.png").toString()
        readonly property int walkFw: 200
        readonly property int walkFh: 320
        readonly property int walkN: 4
        readonly property int gunFw: 140
        readonly property int gunFh: 72
        function bootArt() {
            loadImage(sprPlayer)
            loadImage(sprCop)
            loadImage(sprCopArmor)
            loadImage(sprCopShield)
            loadImage(sprPlayerWalk)
            loadImage(sprCopWalk)
            loadImage(sprCopArmorWalk)
            loadImage(sprCopShieldWalk)
            loadImage(sprGuns)
        }
        Component.onCompleted: bootArt()
        onImageLoaded: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            var w = width, h = height
            if (w < 1 || h < 1) return
            ctx.clearRect(0, 0, w, h)
            var f = root.fr
            if (!f) return
            var world = f.world || { x: 0, y: 0, s: w, grid: 40 }
            var wx = world.x, wy = world.y, ws = world.s
            var hedge = Math.max(16, ws * 0.01)
            ctx.fillStyle = "#163a18"
            ctx.fillRect(wx, wy, ws, hedge)
            ctx.fillRect(wx, wy + ws - hedge, ws, hedge)
            ctx.fillRect(wx, wy, hedge, ws)
            ctx.fillRect(wx + ws - hedge, wy, hedge, ws)
            ctx.strokeStyle = "#7cb85a"
            ctx.lineWidth = 3
            ctx.strokeRect(wx + hedge * 0.4, wy + hedge * 0.4, ws - hedge * 0.8, ws - hedge * 0.8)
            ctx.strokeStyle = "#0c2410"
            ctx.lineWidth = 6
            ctx.strokeRect(wx, wy, ws, ws)

            var tick = f.t || 0
            var burst = f.burst
            if (burst && burst.on) {
                var maxL = burst.max > 0 ? burst.max : 36
                var u = 1 - (burst.life / maxL)
                if (u < 0) u = 0
                if (u > 1) u = 1
                var ease = 1 - (1 - u) * (1 - u)
                var R = Math.max(36, (burst.r || 80) * (0.18 + 0.82 * ease))
                var fade = Math.pow(1 - u, 1.25)
                ctx.fillStyle = "rgba(255,210,90," + (0.22 * fade).toFixed(3) + ")"
                ctx.beginPath(); ctx.arc(burst.x, burst.y, R, 0, Math.PI * 2); ctx.fill()
                ctx.fillStyle = "rgba(255,248,210," + (0.4 * fade).toFixed(3) + ")"
                ctx.beginPath(); ctx.arc(burst.x, burst.y, R * 0.28, 0, Math.PI * 2); ctx.fill()
                ctx.lineCap = "round"
                ctx.strokeStyle = "#ffe27a"
                ctx.globalAlpha = 0.85 * fade
                ctx.lineWidth = 7
                ctx.beginPath(); ctx.arc(burst.x, burst.y, R * 0.92, 0, Math.PI * 2); ctx.stroke()
                ctx.strokeStyle = "#fff8d0"
                ctx.lineWidth = 2.5
                ctx.globalAlpha = 0.7 * fade
                ctx.beginPath(); ctx.arc(burst.x, burst.y, R * 0.55, 0, Math.PI * 2); ctx.stroke()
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
                var lx = L[0], ly = L[1] + Math.sin(tick * 0.22 + li) * 5
                var lr = Math.max(10, L[2])
                var isWep = L[3] === 0
                var isWepUp = L[3] === 2
                var lid = L[4] || 0
                var laserDrop = isWep && (lid === 5 || lid === 6)
                var shieldDrop = L[3] === 1
                var beat = 0.75 + 0.25 * Math.sin(tick * 0.32 + li)
                ctx.globalAlpha = 0.38 * beat
                ctx.fillStyle = isWepUp ? "#8cff6a" : (shieldDrop ? "#ffe27a" : (laserDrop ? "#5cf0ff" : "#f0c040"))
                ctx.beginPath(); ctx.arc(lx, ly, lr * 3.4, 0, Math.PI * 2); ctx.fill()
                ctx.globalAlpha = 0.18
                ctx.fillStyle = "#ffffff"
                ctx.beginPath(); ctx.arc(lx, ly, lr * 1.8, 0, Math.PI * 2); ctx.fill()
                ctx.globalAlpha = 1
                ctx.strokeStyle = isWepUp ? "#b8ff90" : (shieldDrop ? "#fff0a8" : (laserDrop ? "#a8f6ff" : "#ffe27a"))
                ctx.lineWidth = 5
                ctx.beginPath(); ctx.arc(lx, ly, lr * 2.2 * beat, 0, Math.PI * 2); ctx.stroke()
                ctx.strokeStyle = "#ffffff"
                ctx.lineWidth = 2
                ctx.beginPath(); ctx.arc(lx, ly, lr * 2.55 * beat, 0, Math.PI * 2); ctx.stroke()
                if ((isWep || isWepUp) && isImageLoaded(board.sprGuns)) {
                    if (isWepUp) lid = root.heldWep
                    var cell = root.gunCell(lid)
                    var two = root.gunDual(lid)
                    var art = root.gunArt(cell)
                    // One readable size for every drop — not loot-radius scaled, not a 20px stamp.
                    var boxW = two ? 38 : 72
                    var boxH = 36
                    var s = Math.min(boxW / art.sw, boxH / art.sh)
                    var iw = Math.max(24, art.sw * s)
                    var ih = Math.max(16, art.sh * s)
                    ctx.fillStyle = "rgba(8,12,10,0.55)"
                    ctx.beginPath(); ctx.arc(lx, ly, Math.max(iw, ih) * 0.72 + 6, 0, Math.PI * 2); ctx.fill()
                    if (two) {
                        ctx.drawImage(board.sprGuns, art.sx, art.sy, art.sw, art.sh,
                                      lx - iw - 4, ly - ih / 2, iw, ih)
                        ctx.drawImage(board.sprGuns, art.sx, art.sy, art.sw, art.sh,
                                      lx + 4, ly - ih / 2, iw, ih)
                    } else {
                        ctx.drawImage(board.sprGuns, art.sx, art.sy, art.sw, art.sh,
                                      lx - iw / 2, ly - ih / 2, iw, ih)
                    }
                    if (isWepUp) {
                        ctx.fillStyle = "#8cff6a"
                        ctx.beginPath(); ctx.arc(lx + iw * 0.42, ly - ih * 0.42, 11, 0, Math.PI * 2); ctx.fill()
                        ctx.strokeStyle = "#102010"
                        ctx.lineWidth = 2
                        ctx.stroke()
                        ctx.fillStyle = "#102010"
                        ctx.font = "bold 16px sans-serif"
                        ctx.textAlign = "center"
                        ctx.textBaseline = "middle"
                        ctx.fillText("+", lx + iw * 0.42, ly - ih * 0.42 + 1)
                        ctx.textBaseline = "alphabetic"
                        ctx.font = "bold 16px sans-serif"
                        ctx.fillStyle = "#102010"
                        ctx.fillText("LV+", lx + 1, ly + ih / 2 + 18)
                        ctx.fillStyle = "#b8ff90"
                        ctx.fillText("LV+", lx, ly + ih / 2 + 17)
                    } else {
                        ctx.font = "bold 14px sans-serif"
                        ctx.textAlign = "center"
                        ctx.fillStyle = "#101820"
                        ctx.fillText(root.wepName[lid] || "Gun", lx + 1, ly + ih / 2 + 18)
                        ctx.fillStyle = "#fff6c8"
                        ctx.fillText(root.wepName[lid] || "Gun", lx, ly + ih / 2 + 17)
                    }
                    ctx.textAlign = "start"
                } else if (shieldDrop) {
                    ctx.fillStyle = "#7a5a10"
                    ctx.beginPath(); ctx.arc(lx, ly, lr * 1.15, 0, Math.PI * 2); ctx.fill()
                    ctx.strokeStyle = "#ffe27a"
                    ctx.lineWidth = 3
                    ctx.beginPath()
                    ctx.arc(lx, ly, lr * 0.5, 0, Math.PI * 2)
                    ctx.moveTo(lx, ly - lr * 0.85)
                    ctx.lineTo(lx, ly + lr * 0.85)
                    ctx.moveTo(lx - lr * 0.85, ly)
                    ctx.lineTo(lx + lr * 0.85, ly)
                    ctx.stroke()
                    ctx.font = "bold 12px sans-serif"
                    ctx.textAlign = "center"
                    ctx.fillStyle = "#fff6c8"
                    ctx.fillText("Shield", lx, ly + lr * 2.2)
                    ctx.textAlign = "start"
                }
            }

            function bodySize(r, cop, kind) {
                var mul = cop ? (kind === 2 ? 4.6 : kind === 1 ? 4.4 : 4.2) : 5.3
                var sh = cop ? Math.max(72, r * mul) : Math.max(90, r * mul)
                return { sh: sh, sw: sh * (board.walkFw / board.walkFh) }
            }
            function copIdle(kind) {
                if (kind === 1) return board.sprCopArmor
                if (kind === 2) return board.sprCopShield
                return board.sprCop
            }
            function copWalk(kind) {
                if (kind === 1) return board.sprCopArmorWalk
                if (kind === 2) return board.sprCopShieldWalk
                return board.sprCopWalk
            }
            function gunPitch(x, y) {
                var dx = root.aimX - x
                var dy = root.aimY - y
                var adx = Math.abs(dx) < 1 ? 1 : Math.abs(dx)
                return Math.atan2(dy, adx)
            }
            function drawHeldGun(x, y, r, sw, destY, sh, lookLeft, gun) {
                if (gun < 0 || !isImageLoaded(board.sprGuns)) return
                var cell = root.gunCell(gun)
                var two = root.gunDual(gun)
                var art = root.gunArt(cell)
                var pitch = gunPitch(x, y)
                // Realistic vs the player (~r*3.3 wide): pistol small, SMG, shotgun, laser rifle longest.
                var mul = 2.1
                if (cell === 0) mul = 1.85
                else if (cell === 1) mul = 2.55
                else if (cell === 2) mul = 3.15
                else if (cell === 5) mul = 3.70
                else if (cell === 6) mul = 1.95
                var gw = Math.max(26, r * mul)
                var gh = gw * (art.sh / art.sw)
                var hanging = (cell === 2 || cell === 5)
                var handY = y + destY + sh * (hanging ? 0.60 : 0.54)
                var screenRight = x + sw * (hanging ? 0.22 : 0.20)
                var rhx = hanging ? (x + sw * 0.22) : (x + sw * 0.20)
                var lhx = x - sw * 0.20
                var spots = two ? [rhx, lhx] : [screenRight]
                for (var hi = 0; hi < spots.length; hi++) {
                    var hx = spots[hi]
                    var hy = handY + (two && hi === 1 ? 3 : 0)
                    ctx.save()
                    ctx.translate(hx, hy)
                    // Pitch only — never a 360 spin. Sheet barrels face right, so
                    // mirror when aiming left. Stays right-side-up, seated on the handle.
                    if (lookLeft) ctx.scale(-1, 1)
                    ctx.rotate(pitch)
                    ctx.drawImage(board.sprGuns, art.sx, art.sy, art.sw, art.sh,
                                  -gw * art.gx, -gh * art.gy, gw, gh)
                    ctx.restore()
                }
            }
            function drawSprite(x, y, r, dir, moving, tick, cop, kind, aim, gun, faceAim) {
                var d = dir || 0
                if (d < 0 || d > 8) d = 0
                // One sprite. Right half of the map = unflipped (player-on-grass).
                // Left half = that sprite mirrored. Gun stays on the screen-right hand.
                var aimLeft = ((aim & 255) > 64) && ((aim & 255) < 192)
                var lookLeft = cop ? ((root.dirX[d] || 0) < 0) : (faceAim ? aimLeft : (root.aimX < x))
                var sz = bodySize(r, cop, kind)
                var sh = sz.sh, sw = sz.sw
                var idle = cop ? copIdle(kind) : board.sprPlayer
                var walk = cop ? copWalk(kind) : board.sprPlayerWalk
                var fr = moving ? (Math.floor(tick / 6) % board.walkN) : 0
                var destY = -sh + r * 0.92
                ctx.save()
                ctx.translate(x, y)
                ctx.save()
                ctx.scale(1, 0.34)
                ctx.fillStyle = "rgba(6,14,4,0.5)"
                ctx.beginPath()
                ctx.arc(0, (r * 0.9) / 0.34, sw * 0.27, 0, Math.PI * 2)
                ctx.fill()
                ctx.restore()
                if (lookLeft) ctx.scale(-1, 1)
                if (moving && isImageLoaded(walk)) {
                    ctx.drawImage(walk, fr * board.walkFw, 0, board.walkFw, board.walkFh, -sw / 2, destY, sw, sh)
                } else if (isImageLoaded(idle)) {
                    ctx.drawImage(idle, -sw / 2, destY, sw, sh)
                }
                ctx.restore()
                if (!cop) drawHeldGun(x, y, r, sw, destY, sh, lookLeft, gun)
            }

            var ens = f.enemies || []
            for (var j = 0; j < ens.length; j++) {
                var e = ens[j]
                ctx.globalAlpha = e[6] ? 0.7 : 1
                drawSprite(e[0], e[1], e[2], e[7] || 0, true, tick + j * 3, true, e[3], e[7] || 0, -1)
                ctx.globalAlpha = 1
                if (e[5] > 0) {
                    var eh = bodySize(e[2], true, e[3]).sh
                    var ey = e[1] - eh + e[2] * 0.25
                    var ew = Math.max(18, e[2] * 2)
                    ctx.fillStyle = "rgba(10,8,8,0.9)"
                    ctx.fillRect(e[0] - ew / 2 - 1, ey - 1, ew + 2, 6)
                    ctx.fillStyle = "#1a1010"
                    ctx.fillRect(e[0] - ew / 2, ey, ew, 4)
                    ctx.fillStyle = root.cBad
                    ctx.fillRect(e[0] - ew / 2, ey, ew * Math.max(0, e[4] / e[5]), 4)
                }
            }

            var pings = f.pings || []
            ctx.lineCap = "round"
            for (var n = 0; n < pings.length; n++) {
                var g = pings[n]
                var pang = ((g[4] || 0) & 255) * Math.PI / 128
                var pdx = Math.cos(pang), pdy = Math.sin(pang)
                var wep = (g.length > 5) ? g[5] : ((g[3] === 1) ? 5 : 0)
                var px = g[0], py = g[1], pr = Math.max(3, g[2] || 4)
                if (wep === 5 || wep === 6) {
                    var glow = wep === 6 ? "#c45cff" : "#148a9a"
                    var core = wep === 6 ? "#ffa8ff" : "#5cf0ff"
                    var tip = wep === 6 ? "#fff0ff" : "#e8ffff"
                    var lx1 = px - pdx * (wep === 6 ? 26 : 22)
                    var ly1 = py - pdy * (wep === 6 ? 26 : 22)
                    var lx2 = px + pdx * (wep === 6 ? 34 : 28)
                    var ly2 = py + pdy * (wep === 6 ? 34 : 28)
                    ctx.strokeStyle = glow
                    ctx.lineWidth = wep === 6 ? 11 : 9
                    ctx.globalAlpha = 0.4
                    ctx.beginPath(); ctx.moveTo(lx1, ly1); ctx.lineTo(lx2, ly2); ctx.stroke()
                    ctx.strokeStyle = core
                    ctx.lineWidth = wep === 6 ? 5.5 : 4.5
                    ctx.globalAlpha = 1
                    ctx.stroke()
                    ctx.strokeStyle = tip
                    ctx.lineWidth = 1.8
                    ctx.stroke()
                } else if (wep === 1 || wep === 7) {
                    ctx.strokeStyle = "rgba(255,120,40,0.85)"
                    ctx.lineWidth = 2.2
                    ctx.beginPath()
                    ctx.moveTo(px - pdx * 26, py - pdy * 26)
                    ctx.lineTo(px + pdx * 10, py + pdy * 10)
                    ctx.stroke()
                    ctx.fillStyle = "#ff7a28"
                    ctx.beginPath(); ctx.arc(px, py, Math.max(2.4, pr * 0.55), 0, Math.PI * 2); ctx.fill()
                    ctx.fillStyle = "#ffe0b0"
                    ctx.beginPath(); ctx.arc(px, py, 1.4, 0, Math.PI * 2); ctx.fill()
                } else if (wep === 2 || wep === 4) {
                    var pellet = wep === 4 ? "#d08040" : "#c45a18"
                    var halo = wep === 4 ? "rgba(255,170,80,0.45)" : "rgba(255,140,50,0.4)"
                    ctx.fillStyle = halo
                    ctx.beginPath(); ctx.arc(px, py, Math.max(10, pr * 2.2), 0, Math.PI * 2); ctx.fill()
                    ctx.fillStyle = pellet
                    ctx.beginPath(); ctx.arc(px, py, Math.max(6, pr * 1.35), 0, Math.PI * 2); ctx.fill()
                    ctx.fillStyle = "#ffe8c0"
                    ctx.beginPath(); ctx.arc(px - 1.5, py - 1.5, Math.max(2, pr * 0.4), 0, Math.PI * 2); ctx.fill()
                } else if (wep === 3) {
                    ctx.strokeStyle = "rgba(220,230,255,0.75)"
                    ctx.lineWidth = 2.4
                    ctx.beginPath()
                    ctx.moveTo(px - pdx * 16, py - pdy * 16)
                    ctx.lineTo(px + pdx * 8, py + pdy * 8)
                    ctx.stroke()
                    ctx.fillStyle = "#d8e4ff"
                    ctx.beginPath(); ctx.arc(px, py, Math.max(3.5, pr * 0.85), 0, Math.PI * 2); ctx.fill()
                    ctx.fillStyle = "#ffffff"
                    ctx.beginPath(); ctx.arc(px, py, 1.6, 0, Math.PI * 2); ctx.fill()
                } else {
                    ctx.strokeStyle = "rgba(255,210,90,0.7)"
                    ctx.lineWidth = 3.4
                    ctx.beginPath()
                    ctx.moveTo(px - pdx * 18, py - pdy * 18)
                    ctx.lineTo(px + pdx * 6, py + pdy * 6)
                    ctx.stroke()
                    ctx.fillStyle = "rgba(255,210,80,0.5)"
                    ctx.beginPath(); ctx.arc(px, py, Math.max(6, pr * 1.5), 0, Math.PI * 2); ctx.fill()
                    ctx.fillStyle = root.cPing
                    ctx.beginPath(); ctx.arc(px, py, Math.max(4, pr * 1.0), 0, Math.PI * 2); ctx.fill()
                    ctx.fillStyle = "#fff6c8"
                    ctx.beginPath(); ctx.arc(px, py, Math.max(2, pr * 0.4), 0, Math.PI * 2); ctx.fill()
                }
            }
            ctx.globalAlpha = 1

            var mate = f.mate
            if (mate) {
                drawSprite(mate.x, mate.y, mate.r, mate.dir || 0, !!mate.moving, tick, false, 0,
                           (mate.aim !== undefined && mate.aim !== null) ? mate.aim : 0,
                           mate.wep === undefined ? 0 : mate.wep, true)
                var msz = bodySize(mate.r, false, 0)
                var mh = Math.max(0, mate.hp || 0)
                var mm = Math.max(1, mate.maxHp || 1)
                var mhf = Math.min(1, mh / mm)
                var mHeadY = mate.y - msz.sh + mate.r * 0.92 - 14
                var mHeadW = Math.max(36, msz.sw * 0.7)
                ctx.fillStyle = "rgba(10,8,8,0.9)"
                ctx.fillRect(mate.x - mHeadW / 2 - 1, mHeadY - 1, mHeadW + 2, 8)
                ctx.fillStyle = "#2a1212"
                ctx.fillRect(mate.x - mHeadW / 2, mHeadY, mHeadW, 6)
                ctx.fillStyle = mhf > 0.35 ? "#5fbf7f" : root.cBad
                ctx.fillRect(mate.x - mHeadW / 2, mHeadY, mHeadW * mhf, 6)
                ctx.strokeStyle = "#f4f7f6"
                ctx.lineWidth = 1
                ctx.strokeRect(mate.x - mHeadW / 2, mHeadY, mHeadW, 6)
            }

            var me = f.me
            if (me) {
                var mx = me.x, my = me.y, mr = me.r
                if (me.maxHp > 2) {
                    var dome = mr * 2.9 + 6 * Math.sin(tick * 0.22)
                    ctx.fillStyle = "rgba(255,210,80,0.16)"
                    ctx.beginPath(); ctx.arc(mx, my, dome, 0, Math.PI * 2); ctx.fill()
                    ctx.strokeStyle = "#ffe27a"
                    ctx.lineWidth = 6
                    ctx.globalAlpha = 0.8
                    ctx.beginPath(); ctx.arc(mx, my, dome, 0, Math.PI * 2); ctx.stroke()
                    ctx.strokeStyle = "#fff8d0"
                    ctx.lineWidth = 2.5
                    ctx.beginPath(); ctx.arc(mx, my, dome * 0.78, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                if (me.iframes) {
                    ctx.strokeStyle = "#ffffff"
                    ctx.globalAlpha = 0.75
                    ctx.lineWidth = 5
                    ctx.beginPath(); ctx.arc(mx, my, mr + 28, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                if (me.dash) {
                    ctx.strokeStyle = root.cPing
                    ctx.globalAlpha = 0.85
                    ctx.lineWidth = 4
                    ctx.beginPath(); ctx.arc(mx, my, mr + 36, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                var mesh = f.mesh || {}
                var meshStacks = mesh.stacks || 0
                if (meshStacks > 0) {
                    // Slow standing aura only — no per-shot ring (that blinked on every fire).
                    var breathe = 0.5 + 0.5 * Math.sin(tick * 0.035)
                    var aura = mr * (4.4 + 0.4 * meshStacks) + 5 * breathe
                    ctx.fillStyle = "rgba(70,200,180," + (0.07 + 0.03 * breathe).toFixed(3) + ")"
                    ctx.beginPath(); ctx.arc(mx, my, aura, 0, Math.PI * 2); ctx.fill()
                    ctx.strokeStyle = "#7ae0c8"
                    ctx.globalAlpha = 0.16 + 0.05 * breathe
                    ctx.lineWidth = 2.5
                    ctx.beginPath(); ctx.arc(mx, my, aura, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                drawSprite(mx, my, mr, me.dir || 0, !!me.moving, tick, false, 0,
                           (me.aim !== undefined && me.aim !== null) ? me.aim : 0,
                           me.wep === undefined ? 0 : me.wep)
                var psz = bodySize(mr, false, 0)
                var psh = psz.sh, psw = psz.sw
                var hp = Math.max(0, me.hp || 0)
                var maxHp = Math.max(1, me.maxHp || 1)
                var hpFrac = Math.min(1, hp / maxHp)
                var hpCol = hpFrac > 0.35 ? "#5fbf7f" : root.cBad
                var headY = my - psh + mr * 0.92 - 14
                var headW = Math.max(36, psw * 0.7)
                ctx.fillStyle = "rgba(10,8,8,0.9)"
                ctx.fillRect(mx - headW / 2 - 1, headY - 1, headW + 2, 8)
                ctx.fillStyle = "#2a1212"
                ctx.fillRect(mx - headW / 2, headY, headW, 6)
                ctx.fillStyle = hpCol
                ctx.fillRect(mx - headW / 2, headY, headW * hpFrac, 6)
                ctx.strokeStyle = "#f4f7f6"
                ctx.lineWidth = 1
                ctx.strokeRect(mx - headW / 2, headY, headW, 6)
                if (me.trace > 0) {
                    ctx.strokeStyle = root.cTrace
                    ctx.globalAlpha = Math.min(0.8, me.trace / 80)
                    ctx.lineWidth = 3
                    ctx.beginPath(); ctx.arc(mx, my, mr + 40, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * me.trace / 80)
                    ctx.stroke()
                    ctx.globalAlpha = 1
                }
            }

            var cx = root.aimX, cy = root.aimY
            ctx.strokeStyle = "#ffe27a"
            ctx.lineWidth = 2
            ctx.globalAlpha = 0.9
            ctx.beginPath(); ctx.moveTo(cx - 10, cy); ctx.lineTo(cx - 3, cy); ctx.moveTo(cx + 3, cy); ctx.lineTo(cx + 10, cy)
            ctx.moveTo(cx, cy - 10); ctx.lineTo(cx, cy - 3); ctx.moveTo(cx, cy + 3); ctx.lineTo(cx, cy + 10)
            ctx.stroke()
            ctx.beginPath(); ctx.arc(cx, cy, 7, 0, Math.PI * 2); ctx.stroke()
            ctx.globalAlpha = 1
        }
        }
    }

    MouseArea {
        anchors.fill: playField
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.CrossCursor
        onPositionChanged: function (m) { root.aimX = m.x; root.aimY = m.y }
    }

    Rectangle {
        id: topBar
        visible: root.fr !== null && (root.screen === "play" || root.screen === "checking")
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 68
        color: "#e0101820"
        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 12
            Rectangle {
                radius: 8
                color: "#55201808"
                border.color: "#ffe27a"
                border.width: 1
                Layout.preferredHeight: 50
                Layout.preferredWidth: 210
                implicitWidth: 210
                implicitHeight: 50
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 8; rightPadding: 10
                    spacing: 8
                    Item {
                        width: 70; height: 36; anchors.verticalCenter: parent.verticalCenter; clip: true
                        Image {
                            source: "sprites/guns.png"
                            // Sheet is 7×140. Keep aspect so the pistol is not a squashed crop.
                            x: -root.gunCell(root.heldWep) * 70
                            width: 490; height: 36
                            smooth: true
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0
                        Text {
                            color: "#fff6c8"; font.pixelSize: 16; font.bold: true
                            text: root.wepName[root.heldWep] || "Pistol"
                        }
                        Text {
                            color: root.cGold; font.pixelSize: 12; font.bold: true
                            text: "Lv " + root.heldWepLv
                        }
                    }
                }
            }
            Column {
                spacing: 3
                Text {
                    color: root.cText; font.pixelSize: 11; font.bold: true
                    text: root.fr ? ("LEVEL " + root.fr.level) : ""
                }
                Rectangle {
                    width: 72; height: 4; radius: 2; color: root.cRaised
                    Rectangle {
                        height: parent.height; radius: 2; color: root.cAccent
                        width: parent.width * root.xpFrac
                    }
                }
                Text {
                    color: root.cHud; font.pixelSize: 9
                    text: root.fr ? ((root.fr.xp || 0) + "/" + root.fr.need + "  w" + root.fr.wave) : ""
                }
            }
            Row {
                spacing: 12
                Repeater {
                    model: root.boostChips
                    delegate: Column {
                        spacing: 2
                        Item {
                            width: 36; height: 36; anchors.horizontalCenter: parent.horizontalCenter; clip: true
                            Image {
                                source: "sprites/hud-icons.png"
                                x: -(modelData.icon || 0) * 36
                                width: 288; height: 36
                                smooth: true
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: root.cGold; font.pixelSize: 11
                            text: modelData.name || ""
                        }
                    }
                }
                Text {
                    visible: root.boostChips.length === 0
                    color: root.cHud; font.pixelSize: 12
                    text: "No boosts"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            Item { Layout.fillWidth: true }
            Text {
                color: root.cText; font.pixelSize: 13
                text: root.fr ? ("Score " + root.fr.score) : ""
            }
        }
    }
    Text {
        visible: root.screen === "play"
        anchors { left: parent.left; top: topBar.bottom; margins: 10 }
        color: root.fr && root.fr.me && root.fr.me.trace > 24 ? root.cTrace : root.cHud
        font.pixelSize: 12
        text: (root.fr && root.fr.waiting)
              ? (root.fr.hosting
                 ? ("Waiting for player 2 — room " + (root.fr.room || root.duoRoom))
                 : ("Joining room " + (root.fr.room || root.duoRoom) + "…"))
              : (root.fr && root.fr.me && root.fr.me.trace > 8
              ? ("Trace " + Math.round(root.fr.me.trace) + " — keep moving")
              : (root.fr ? ("Hits " + (root.fr.hits || 0) + "  ·  kills " + (root.fr.kills || 0)
                            + "  ·  packets " + root.fr.packetsGot
                            + (root.fr.endless ? "" : " / " + root.fr.goal)
                            + "  ·  " + root.fr.seconds + " s") : ""))
    }
    Text {
        id: controlsHint
        visible: root.screen === "play"
        anchors { right: parent.right; top: topBar.bottom; margins: 10 }
        color: root.cHud; font.pixelSize: 12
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
                        width: 210; height: 216; radius: 12
                        color: root.cSurface; border.color: root.cAccent; border.width: 1
                        Text {
                            anchors { top: parent.top; right: parent.right; topMargin: 8; rightMargin: 12 }
                            color: root.cHud
                            font.pixelSize: 22
                            font.bold: true
                            text: (index + 1) + ""
                        }
                        Column {
                            anchors.fill: parent
                            anchors.margins: 16
                            anchors.topMargin: 20
                            spacing: 8
                            Item {
                                width: 56; height: 56
                                anchors.horizontalCenter: parent.horizontalCenter
                                clip: true
                                Image {
                                    source: "sprites/hud-icons.png"
                                    x: -((root.fr && root.fr.offered) ? root.fr.offered[index] : 0) * 56
                                    width: 448; height: 56
                                    smooth: true
                                }
                            }
                            Text {
                                color: root.cAccent; font.pixelSize: 16; font.bold: true
                                wrapMode: Text.Wrap; width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: root.upName[root.fr.offered[index]]
                            }
                            Text {
                                color: root.cGold; font.pixelSize: 13; font.bold: true
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: {
                                    var id = (root.fr && root.fr.offered) ? root.fr.offered[index] : -1
                                    var ups = (root.fr && root.fr.upgrades) ? root.fr.upgrades : []
                                    var lv = (id >= 0 && id < ups.length) ? (ups[id] || 0) : 0
                                    return "Lv " + lv
                                }
                            }
                            Text {
                                color: root.cHud; font.pixelSize: 13
                                wrapMode: Text.Wrap; width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: root.upBlurb[root.fr.offered[index]]
                            }
                        }
                        MouseArea { anchors.fill: parent; onClicked: root.pick = index + 1 }
                    }
                }
            }
        }
    }

    Image {
        visible: root.screen === "start" || root.screen === "starting"
        anchors.fill: parent
        source: "sprites/grass.png"
        fillMode: Image.Tile
    }

    Rectangle {
        visible: root.screen !== "play"
        anchors.fill: parent
        color: root.screen === "start" || root.screen === "starting" ? "#99081018" : "#a0081018"
        Rectangle {
            id: cardBox
            readonly property bool titleScreen: root.screen === "start" || root.screen === "starting"
            anchors.centerIn: parent
            width: Math.min(cardBox.titleScreen ? 720 : 520, parent.width - 40)
            height: card.implicitHeight + 48; radius: 16
            color: root.cSurface
            border.color: cardBox.titleScreen ? root.cGold : root.cLine
            border.width: cardBox.titleScreen ? 2 : 1
            ColumnLayout {
                id: card
                anchors { fill: parent; margins: 24 }
                spacing: 14
                RowLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 22
                    visible: cardBox.titleScreen
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 10
                        Image {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 78
                            Layout.preferredHeight: 124
                            source: "sprites/player.png"
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                        Text {
                            Layout.fillWidth: true
                            color: root.cGold
                            font.pixelSize: 32
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            text: "Peer Swarm"
                        }
                        Text {
                            Layout.fillWidth: true
                            color: root.cHud
                            font.pixelSize: 14
                            wrapMode: Text.Wrap
                            textFormat: Text.StyledText
                            horizontalAlignment: Text.AlignHCenter
                            text: "Sunglass tactical on park grass.<br>"
                                + "<b>WASD</b> move · <b>Mouse</b> aim · <b>Space</b> dash.<br>"
                                + "Pick up the same gun or an <b>LV+</b> to upgrade. Duals fill both hands. Hits and kills score."
                        }
                    }
                    Rectangle {
                        visible: root.width >= 620
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignTop
                        color: root.cLine
                    }
                    ColumnLayout {
                        visible: root.width >= 620
                        Layout.preferredWidth: 240
                        Layout.maximumWidth: 260
                        Layout.alignment: Qt.AlignTop
                        Layout.fillHeight: true
                        spacing: 6
                        Text { color: root.cText; font.pixelSize: 16; font.bold: true; text: "Leaderboard" }
                        Text {
                            Layout.fillWidth: true
                            color: root.cFaint
                            font.pixelSize: 11
                            text: (root.scores.count || 0) + " checked"
                        }
                        Repeater {
                            model: root.scores.entries || []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8
                                visible: modelData.rank <= 8
                                Text { Layout.preferredWidth: 28; color: root.cFaint; font.pixelSize: 13; text: "#" + modelData.rank }
                                Text { Layout.preferredWidth: 52; color: modelData.mine ? root.cAccent : root.cText; font.pixelSize: 14; font.bold: true; text: modelData.score }
                                Text {
                                    Layout.fillWidth: true
                                    color: modelData.mine ? root.cAccent : root.cSub
                                    font.pixelSize: 12
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    text: modelData.name ? modelData.name : "anonymous"
                                }
                            }
                        }
                        Text {
                            visible: !(root.scores.entries && root.scores.entries.length)
                            color: root.cSub
                            font.pixelSize: 13
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: "No scores yet. Land hits. Take them down."
                        }
                    }
                }
                Text {
                    visible: !cardBox.titleScreen
                    Layout.fillWidth: true
                    color: root.cText
                    font.pixelSize: 26
                    font.bold: true
                    wrapMode: Text.Wrap
                    text: root.screen === "scored" ? ("Score " + (root.fr ? root.fr.score : ""))
                        : root.screen === "won" ? "You got away."
                        : root.screen === "over" ? "Busted"
                        : root.screen === "checking" ? "Checking your run…"
                        : "Peer Swarm"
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
                    Layout.alignment: Qt.AlignHCenter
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
                    LogosButton {
                        visible: root.screen === "start"
                        text: "Host duo"
                        enabled: root.screen !== "starting"
                        onClicked: root.startDuoHost()
                    }
                    LogosButton {
                        visible: root.screen === "start"
                        text: "Join duo"
                        enabled: root.screen !== "starting"
                        onClicked: root.startDuoJoin()
                    }
                }
                LogosTextField {
                    id: joinRoomField
                    visible: root.screen === "start"
                    Layout.fillWidth: true
                    placeholderText: "Room code from Host duo"
                    text: ""
                    textInput.maximumLength: 8
                    textInput.onAccepted: root.startDuoJoin()
                }
                Text { Layout.fillWidth: true; color: root.cFaint; font.pixelSize: 12
                    visible: root.screen === "over" || root.screen === "scored" || root.screen === "won" || root.screen === "checking"
                    text: "R or Enter restarts immediately." }
            }
        }
    }

    Rectangle {
        id: boardPanel
        x: parent.width - width - 14
        y: controlsHint.y + controlsHint.height + 8
        width: 220
        height: boardCol.implicitHeight + 20
        radius: 10
        color: root.cSurface
        border.color: root.cLine
        opacity: 0.92
        visible: root.screen === "play"
        ColumnLayout {
            id: boardCol
            anchors { fill: parent; margins: 10 }
            spacing: 3
            Text { color: root.cText; font.pixelSize: 14; font.bold: true; text: "Leaderboard" }
            Text { Layout.fillWidth: true; color: root.cHud; font.pixelSize: 11; wrapMode: Text.Wrap
                text: (root.scores.count || 0) + " checked" }
            Repeater {
                model: root.scores.entries || []
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true; spacing: 8
                    visible: modelData.rank <= 5
                    Text { Layout.preferredWidth: 28; color: root.cHud; font.pixelSize: 13; text: "#" + modelData.rank }
                    Text { Layout.preferredWidth: 52; color: modelData.mine ? root.cAccent : root.cText; font.pixelSize: 14; font.bold: true; text: modelData.score }
                    Text { Layout.fillWidth: true; color: modelData.mine ? root.cAccent : root.cHud; font.pixelSize: 12
                        textFormat: Text.PlainText; elide: Text.ElideRight; maximumLineCount: 1
                        text: modelData.name ? modelData.name : "anonymous" }
                }
            }
            Text { visible: !(root.scores.entries && root.scores.entries.length); color: root.cHud; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap
                text: "No scores yet. Land hits. Take them down." }
        }
    }
}
