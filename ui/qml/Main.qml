// Fruit Slash on gamekit: fruit_slash_core is a gk::Host. This view draws the picture and
// sends the pointer (the machete). Rules, record, proof of work, check and claim live in the core.
//
// The blade follows a smoothed pointer. Drag (mouse or touch) to slash. If this Basecamp
// build exposes a camera, C / "Use my hand" tracks the whole hand as the machete (mouse still
// wins while you drag). P pauses · Esc ends an endless run (the score counts).

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Logos.Theme
import Logos.Controls
import "slash.js" as Slash

Item {
    id: root
    width: 960
    height: 640
    focus: true

    function tok(v, fb) { return (v === undefined || v === null) ? fb : v }
    readonly property var pal: (typeof Theme !== "undefined" && Theme.palette) ? Theme.palette : ({})
    readonly property color cBg: tok(pal.background, "#140c22")
    readonly property color cSurface: tok(pal.surface, "#1c1428")
    readonly property color cRaised: tok(pal.surfaceRaised, "#2a2038")
    readonly property color cText: tok(pal.text, "#f4eef8")
    readonly property color cSub: tok(pal.textSecondary, "#b8a8c8")
    readonly property color cFaint: tok(pal.textTertiary, "#7a6a88")
    readonly property color cLine: tok(pal.borderHairline, "#3a2e48")
    readonly property color cAccent: tok(pal.primary, "#ffb347")
    readonly property color cOk: tok(pal.success, "#5fbf7f")
    readonly property color cBad: tok(pal.error, "#ef6f6c")
    readonly property var fruitFill: ["#e23d2e", "#f08a16", "#f5d031", "#8bc34a", "#7b3fa1", "#ff9a6b", "#6d4c41", "#2e7d32", "#1a1a1a"]
    readonly property var fruitInner: ["#ff8a70", "#ffd08a", "#fff4a8", "#e8f5a8", "#d7a0ef", "#ffe0c2", "#efebe9", "#c62828", "#3d0000"]

    readonly property string coreName: "fruit_slash_core"
    function _deliver(cb, raw) { if (cb) { try { cb(raw === undefined || raw === null ? "" : raw) } catch (e) { console.warn("fruit slash view: " + e) } } }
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
    property bool slashing: false
    property var claim: ({ state: "", result: null })
    property bool claimable: false
    property bool paused: false
    property var scores: ({})
    property string nickname: ""
    property bool nameLoaded: false
    property var posted: ({ state: "", result: null })
    property bool endless: true
    property string boardStatus: ""
    readonly property bool playing: root.screen === "play" || root.screen === "checking"
    readonly property bool activeNow: Qt.application.state === Qt.ApplicationActive && root.visible
    readonly property bool boardBeside: root.width >= 760
    readonly property bool postable: root.claimable && root.boardStatus.indexOf("error") !== 0

    property var trail: Slash.createTrail()
    property var euroX: Slash.createEuro(0.55, 0.05, 1)
    property var euroY: Slash.createEuro(0.55, 0.05, 1)
    property var euroA: Slash.createEuro(0.8, 0.05, 1)
    property real targetX: -1
    property real targetY: -1
    property real targetA: -0.65
    property real bladeX: -1
    property real bladeY: -1
    property real bladeA: -0.65
    property real bladeScale: 1
    property real lastTick: 0
    property real lastSpeed: 0
    property bool dragging: false
    property string pointerFrom: "none"
    property string camStatus: "off"
    property string camDetail: ""
    property bool camFailed: false
    readonly property bool camOn: root.camStatus === "live" || root.camStatus === "nopointer" || root.camStatus === "requesting"

    function resetBlade() {
        Slash.resetEuro(root.euroX); Slash.resetEuro(root.euroY); Slash.resetEuro(root.euroA)
        root.trail = Slash.createTrail()
        root.targetX = -1; root.targetY = -1; root.targetA = -0.65
        root.bladeX = -1; root.bladeY = -1; root.bladeA = -0.65
        root.bladeScale = 1; root.lastTick = 0; root.lastSpeed = 0
        root.dragging = false; root.slashing = false; root.pointerFrom = "none"
    }

    function setTarget(x, y, from, ang, sc) {
        if (root.bladeX >= 0) {
            var dx = x - root.bladeX, dy = y - root.bladeY
            if (dx * dx + dy * dy > 9) root.targetA = Math.atan2(dy, dx)
        }
        if (ang !== undefined && ang !== null) root.targetA = ang
        root.targetX = x; root.targetY = y; root.pointerFrom = from
        if (sc) root.bladeScale = sc
    }

    function glide() {
        var t = Date.now()
        var dt = root.lastTick ? Math.min(0.05, (t - root.lastTick) / 1000) : 0.016
        root.lastTick = t
        root.applyHand()
        if (root.targetX < 0) { Slash.pruneTrail(root.trail, t); return }
        if (root.pointerFrom === "mouse") {
            root.bladeX = root.targetX
            root.bladeY = root.targetY
            root.bladeA = Slash.filterAngle(root.euroA, root.targetA, dt)
        } else {
            root.bladeX = Slash.filterEuro(root.euroX, root.targetX, dt)
            root.bladeY = Slash.filterEuro(root.euroY, root.targetY, dt)
            root.bladeA = Slash.filterAngle(root.euroA, root.targetA, dt)
        }
        var cutting = root.dragging || (root.pointerFrom === "hand" && root.camStatus === "live")
        if (cutting) {
            root.lastSpeed = Slash.addPoint(root.trail, root.bladeX, root.bladeY, t)
            if (root.dragging) root.slashing = true
            else root.slashing = root.lastSpeed >= Slash.MIN_SLASH_SPEED
        } else {
            Slash.pruneTrail(root.trail, t)
            root.slashing = false
            root.lastSpeed = 0
        }
        board.requestPaint()
    }

    function applyHand() {
        if (root.dragging) return
        var it = camBox.item
        if (!it || !it.hasPose) {
            if (root.pointerFrom === "hand") {
                root.pointerFrom = "none"
                if (!root.dragging) root.slashing = false
            }
            root.syncCamStatus()
            return
        }
        root.setTarget(it.nx * board.width, it.ny * board.height, "hand", it.angle, it.bladeScale)
        root.syncCamStatus()
    }

    function syncCamStatus() {
        if (root.camFailed) {
            if (root.camStatus !== "unavailable") {
                root.camStatus = "unavailable"
                if (!root.camDetail) root.camDetail = "Basecamp does not expose a camera to this view. Drag the machete through fruit."
            }
            return
        }
        var it = camBox.item
        if (!it) return
        root.camStatus = it.camStatus
        root.camDetail = it.camDetail
    }

    function startCamera() {
        if (root.camFailed) return
        if (!camBox.source || camBox.source.toString() === "") {
            camBox.source = Qt.resolvedUrl("CameraHand.qml")
            return
        }
        if (camBox.status === Loader.Error) { root.markCamFailed(); return }
        if (camBox.item && camBox.item.start) camBox.item.start()
    }

    function stopCamera() {
        if (camBox.item && camBox.item.stop) camBox.item.stop()
        root.camStatus = "off"
        if (root.pointerFrom === "hand") { root.pointerFrom = "none"; root.slashing = false }
    }

    function toggleCamera() {
        if (root.camOn) root.stopCamera()
        else root.startCamera()
    }

    function markCamFailed() {
        root.camFailed = true
        root.camStatus = "unavailable"
        root.camDetail = "Basecamp does not expose a camera to this view. Drag the machete through fruit."
        camBox.source = ""
    }

    function startGame(endless) {
        root.forceActiveFocus()
        root.screen = "starting"; root.message = ""; root.fr = null
        root.claim = { state: "", result: null }; root.posted = { state: "", result: null }; root.paused = false
        root.endless = !!endless
        root.resetBlade()
        callVia("newGame", [root.endless ? "{\"scored\":true}" : "{}"], function (raw) {
            var r = root.parse(raw)
            if (!r || !r.ok) { root.screen = "start"; root.message = (r && r.error) || "fruit_slash_core did not answer."; return }
            root.info = r
            root.endless = !!r.scored
            root.claimable = !!r.claimable
            root.screen = "play"
            root.forceActiveFocus()
        })
    }

    function giveUp() {
        if (!root.info || root.screen !== "play") return
        if (root.endless) {
            callVia("frame", [root.info.gameId, JSON.stringify({ giveUp: true })], function (raw) {
                const r = root.parse(raw)
                if (!(r && r.ok)) root.message = "Couldn't end the game: " + ((r && r.error) || "fruit_slash_core did not answer")
            })
            return
        }
        callVia("abandon", [root.info.gameId], null)
        root.screen = "over"; root.message = "You stopped this game."
    }
    function togglePause() {
        if (root.screen !== "play") return
        root.paused = !root.paused
    }
    function claimMembership() {
        if (!root.info) return
        root.claim = { state: "asking", result: null }
        callVia("claim", [root.info.gameId], function (raw) {
            const r = root.parse(raw)
            root.claim = r && r.ok ? { state: r.state || "asking", result: r } : { state: "failed", result: { error: r && r.error ? r.error : "the claim could not start" } }
        })
    }
    function pollClaim() {
        if (!root.info) return
        callVia("claimStatus", [root.info.gameId], function (raw) {
            const r = root.parse(raw)
            if (r && r.ok && r.state) root.claim = { state: r.state, result: r }
        })
    }
    Timer { interval: 2000; repeat: true; running: root.screen === "won" && (root.claim.state === "asking" || root.claim.state === "pending") && root.activeNow; onTriggered: root.pollClaim() }

    function publishScore() {
        if (!root.info) return
        root.posted = { state: "posting", result: null }
        const gameId = root.info.gameId
        callVia("setNickname", [nameField.text], function (rawName) {
            const n = root.parse(rawName)
            if (n && n.ok) { root.nickname = n.name; nameField.text = n.name }
            callVia("postScore", [gameId], function (raw) {
                const r = root.parse(raw)
                root.posted = r && r.ok ? { state: "done", result: r } : { state: "failed", result: { error: r && r.error ? r.error : "fruit_slash_core did not answer" } }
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
                if (r.status !== undefined) root.boardStatus = r.status
            }
        })
    }
    Timer { interval: root.screen === "play" ? 15000 : 5000; repeat: true; triggeredOnStart: true; running: root.activeNow; onTriggered: root.pollBoard() }

    function pump() {
        if (root.inFlight >= 3 || !root.info) return
        var x = root.bladeX, y = root.bladeY
        if (x < 0) { x = board.width / 2; y = board.height / 2 }
        root.inFlight++
        var gid = root.info.gameId
        callVia("frame", [gid, JSON.stringify({ x: Math.round(x), y: Math.round(y), slash: root.slashing, w: Math.round(board.width), h: Math.round(board.height) })], function (raw) {
            root.inFlight = Math.max(0, root.inFlight - 1)
            var f = root.parse(raw)
            if (!f || !f.ok) return
            if (!root.info || root.info.gameId !== gid) return
            if (root.fr && f.tick < root.fr.tick) return
            root.fr = f
            if (f.endless) root.endless = true
            board.requestPaint()
            if (f.over && root.screen === "play") {
                if (f.won || root.endless) root.screen = "checking"
                else { root.screen = "over"; root.message = f.why === "time" ? "Out of time." : ("The game stopped: " + f.why) }
            }
            if (root.screen === "checking" && f.check && f.check.state === "done") {
                root.screen = f.check.result && f.check.result.ok ? (root.endless ? "scored" : "won") : "over"
                if (!(f.check.result && f.check.result.ok)) root.message = "The check refused the game: " + ((f.check.result && f.check.result.reason) || "no reason given")
            }
        })
    }
    Timer { interval: 16; repeat: true; running: root.playing && root.activeNow && !root.paused; onTriggered: root.glide() }
    Timer { interval: 33; repeat: true; running: root.playing && root.activeNow && !root.paused; onTriggered: root.pump() }

    Keys.onPressed: function (e) {
        if (e.key === Qt.Key_Escape) { if (root.paused) root.togglePause(); root.giveUp(); e.accepted = true; return }
        if (e.key === Qt.Key_P) { root.togglePause(); e.accepted = true; return }
        if (e.key === Qt.Key_C) { root.toggleCamera(); e.accepted = true; return }
        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && root.screen !== "play" && root.screen !== "starting" && root.screen !== "checking") {
            root.startGame(true); e.accepted = true
        }
    }

    function camHint() {
        if (root.camStatus === "live") return "Your hand is the machete  ·  swipe through fruit"
        if (root.camStatus === "nopointer") return "Hold up your whole hand — it is the machete"
        if (root.camStatus === "requesting") return "Starting camera…"
        if (root.camStatus === "error" || root.camStatus === "unavailable")
            return root.camDetail || "Camera off — drag the machete through fruit"
        return "Drag the machete through fruit  ·  C uses the camera if this Basecamp allows it"
    }

    function roundRect(ctx, x, y, w, h, r) {
        var rr = Math.min(r, w / 2, h / 2)
        ctx.beginPath()
        ctx.moveTo(x + rr, y)
        ctx.arcTo(x + w, y, x + w, y + h, rr)
        ctx.arcTo(x + w, y + h, x, y + h, rr)
        ctx.arcTo(x, y + h, x, y, rr)
        ctx.arcTo(x, y, x + w, y, rr)
        ctx.closePath()
    }
    function drawTrail(ctx, now) {
        var pts = root.trail.points
        if (!pts || pts.length < 2) return
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        for (var i = 1; i < pts.length; i++) {
            var a = pts[i - 1], b = pts[i]
            if (b.t - a.t > Slash.GAP_MS) continue
            var age = 1 - (now - b.t) / Slash.TRAIL_MS
            if (age <= 0) continue
            var slash = Math.max(a.speed || 0, b.speed || 0) >= Slash.MIN_SLASH_SPEED
            var width = (slash ? 8 : 3.5) + Math.min(26, (b.speed || 0) / 200) * age
            ctx.shadowColor = slash ? "#9ad8ff" : "rgba(255,250,220,0.4)"
            ctx.shadowBlur = slash ? 22 : 8
            ctx.strokeStyle = "rgba(255, 252, 235, " + (0.22 + 0.75 * age) + ")"
            ctx.lineWidth = width
            ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.stroke()
            if (slash) {
                ctx.shadowBlur = 10
                ctx.strokeStyle = "rgba(210, 240, 255, " + (0.55 * age) + ")"
                ctx.lineWidth = Math.max(2, width * 0.35)
                ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.stroke()
            }
            ctx.shadowBlur = 0
        }
    }
    function drawMachete(ctx, x, y, angle, scale) {
        var s = (scale == null ? 1 : scale) * Slash.BLADE_SCALE
        ctx.save()
        ctx.translate(x, y)
        ctx.rotate(angle)
        ctx.scale(s, s)
        ctx.shadowColor = "rgba(210, 235, 255, 0.85)"
        ctx.shadowBlur = 18
        ctx.beginPath()
        ctx.moveTo(-22, -8)
        ctx.lineTo(54, -13)
        ctx.lineTo(78, -2)
        ctx.quadraticCurveTo(80, 4, 62, 14)
        ctx.quadraticCurveTo(18, 18, -22, 9)
        ctx.closePath()
        ctx.fillStyle = "#d7e2ef"
        ctx.fill()
        ctx.shadowBlur = 0
        ctx.strokeStyle = "#6f7c8c"
        ctx.lineWidth = 1.4
        ctx.stroke()
        ctx.beginPath()
        ctx.moveTo(-18, -5)
        ctx.lineTo(56, -10)
        ctx.strokeStyle = "rgba(255,255,255,0.78)"
        ctx.lineWidth = 2.2
        ctx.stroke()
        ctx.fillStyle = "#4a2a14"
        root.roundRect(ctx, -58, -9, 38, 18, 4)
        ctx.fill()
        ctx.fillStyle = "#7a4a24"
        root.roundRect(ctx, -54, -6, 30, 12, 3)
        ctx.fill()
        ctx.fillStyle = "#c9a227"
        ctx.fillRect(-24, -10, 7, 20)
        ctx.restore()
    }
    function drawFruit(ctx, b) {
        var k = b.kind | 0
        var fill = root.fruitFill[k] || "#e23d2e"
        var inner = root.fruitInner[k] || "#ff8a70"
        ctx.save()
        ctx.translate(b.x, b.y)
        ctx.rotate((b.rot || 0) * Math.PI / 180)
        if (b.sliced) ctx.globalAlpha = 0.45
        if (k === 8) {
            ctx.fillStyle = fill
            ctx.beginPath(); ctx.arc(0, 0, b.r, 0, Math.PI * 2); ctx.fill()
            ctx.fillStyle = "#ff6d00"
            ctx.fillRect(-3, -b.r - 10, 6, 12)
            ctx.strokeStyle = "#c9a227"
            ctx.lineWidth = 2
            ctx.beginPath(); ctx.arc(0, 0, b.r * 0.55, 0, Math.PI * 2); ctx.stroke()
        } else {
            ctx.fillStyle = fill
            ctx.beginPath(); ctx.arc(0, 0, b.r, 0, Math.PI * 2); ctx.fill()
            ctx.fillStyle = inner
            ctx.globalAlpha = b.sliced ? 0.35 : 0.55
            ctx.beginPath(); ctx.arc(-b.r * 0.18, -b.r * 0.18, b.r * 0.42, 0, Math.PI * 2); ctx.fill()
            ctx.globalAlpha = b.sliced ? 0.45 : 1
            ctx.fillStyle = "#3a9a3a"
            ctx.beginPath()
            ctx.moveTo(0, -b.r)
            ctx.quadraticCurveTo(b.r * 0.45, -b.r * 1.25, b.r * 0.15, -b.r * 0.55)
            ctx.closePath()
            ctx.fill()
        }
        ctx.restore()
    }

    Rectangle { anchors.fill: parent; color: root.cBg }

    Canvas {
        id: board
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        onPaint: {
            var ctx = getContext("2d")
            ctx.fillStyle = root.cBg
            ctx.fillRect(0, 0, width, height)
            ctx.fillStyle = "#1a1230"
            ctx.fillRect(0, height * 0.78, width, height * 0.22)
            var f = root.fr
            if (f) {
                var bodies = f.bodies || []
                for (var i = 0; i < bodies.length; i++) root.drawFruit(ctx, bodies[i])
            }
            root.drawTrail(ctx, Date.now())
            var px = root.bladeX >= 0 ? root.bladeX : width / 2
            var py = root.bladeY >= 0 ? root.bladeY : height / 2
            if (root.playing || root.bladeX >= 0) {
                ctx.save()
                ctx.globalAlpha = 0.35
                ctx.strokeStyle = root.pointerFrom === "hand" ? "rgba(126,224,255,0.9)" : "rgba(255,236,160,0.8)"
                ctx.lineWidth = 2
                ctx.beginPath(); ctx.arc(px, py, 34, 0, Math.PI * 2); ctx.stroke()
                ctx.restore()
                root.drawMachete(ctx, px, py, root.bladeA, root.bladeScale)
            }
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            onPositionChanged: function (m) {
                if (pressed || root.camStatus !== "live") root.setTarget(m.x, m.y, "mouse")
                if (pressed) { root.dragging = true; root.slashing = true }
            }
            onPressed: function (m) {
                root.setTarget(m.x, m.y, "mouse")
                root.dragging = true
                root.slashing = true
                root.forceActiveFocus()
            }
            onReleased: { root.dragging = false; if (root.camStatus !== "live") root.slashing = false }
            onExited: { if (!root.dragging && root.camStatus !== "live") { root.targetX = -1; root.pointerFrom = "none" } }
        }
        MultiPointTouchArea {
            anchors.fill: parent
            mouseEnabled: false
            maximumTouchPoints: 1
            onUpdated: function (points) {
                if (points.length > 0) {
                    root.setTarget(points[0].x, points[0].y, "mouse")
                    root.dragging = true
                    root.slashing = true
                }
            }
            onReleased: { root.dragging = false; root.slashing = false }
        }
    }

    Loader {
        id: camBox
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 16
        anchors.bottomMargin: root.screen === "play" || root.screen === "over" ? 62 : 18
        visible: status === Loader.Ready && item && item.camStatus !== "off" && item.camStatus !== "unavailable" && item.camStatus !== "error"
        onStatusChanged: {
            if (status === Loader.Error) root.markCamFailed()
            else if (status === Loader.Ready && item && item.start) item.start()
        }
        onLoaded: if (item && item.start) item.start()
    }
    Connections {
        target: camBox.item
        function onCamStatusChanged() {
            root.syncCamStatus()
            if (camBox.item && camBox.item.camStatus === "unavailable") root.camFailed = true
        }
        function onCamDetailChanged() { root.syncCamStatus() }
        function onHasPoseChanged() { root.applyHand() }
        function onNxChanged() { root.applyHand() }
        function onNyChanged() { root.applyHand() }
    }

    Rectangle {
        visible: root.fr !== null && (root.screen === "play" || root.screen === "checking")
        anchors { left: parent.left; top: parent.top; margins: 16 }
        width: 260; height: hud.implicitHeight + 24; radius: 10
        color: root.cSurface; opacity: 0.92; border.color: root.cLine
        ColumnLayout {
            id: hud
            anchors { fill: parent; margins: 12 }
            spacing: 6
            Text { color: root.cText; font.pixelSize: 16; font.bold: true
                text: root.fr ? ("Score " + root.fr.score + (root.fr.endless ? "  ·  endless" : ("  ·  " + root.fr.fruits + " / " + root.fr.goal))) : "" }
            Row {
                spacing: 6
                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        width: 14; height: 14; radius: 7
                        color: root.fr && index < root.fr.lives ? root.cBad : root.cRaised
                    }
                }
            }
            Text { color: root.cSub; font.pixelSize: 13; visible: root.fr && root.fr.combo > 1; text: root.fr ? ("Combo ×" + root.fr.combo) : "" }
            Text { color: root.cSub; font.pixelSize: 13
                text: root.fr && root.fr.proofs ? ("Proofs " + root.fr.proofs.found + (root.endless ? "" : " / " + root.fr.proofs.need)) : "" }
            Text { color: root.cFaint; font.pixelSize: 12
                text: root.fr ? (Math.floor(root.fr.seconds / 60) + ":" + ("0" + Math.floor(root.fr.seconds) % 60).slice(-2)) : "" }
        }
    }
    Text {
        visible: root.screen === "play"
        anchors { right: parent.right; top: parent.top; margins: 16 }
        width: Math.min(420, parent.width - 300)
        horizontalAlignment: Text.AlignRight
        wrapMode: Text.Wrap
        color: root.cFaint; font.pixelSize: 12
        text: root.camHint() + "  ·  Esc " + (root.endless ? "ends the run (score counts)" : "gives up") + "  ·  P pauses"
    }

    Rectangle {
        visible: root.paused && root.screen === "play"
        anchors.fill: parent
        color: "#a0101014"
        Column {
            anchors.centerIn: parent
            spacing: 8
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: root.cText; font.pixelSize: 30; font.bold: true; text: "Paused" }
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: root.cSub; font.pixelSize: 14; text: "P to go on." }
        }
        MouseArea { anchors.fill: parent; onClicked: root.togglePause() }
    }

    Rectangle {
        visible: root.screen !== "play"
        anchors.fill: parent
        color: root.screen === "start" || root.screen === "starting" ? root.cBg : "#a0101014"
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
                        : root.screen === "won" ? "You made it!" : root.screen === "over" ? "Game over" : root.screen === "checking" ? "Checking your game…" : "Fruit Slash" }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "start" || root.screen === "starting"
                    text: "Your whole hand — or the mouse — is a machete. Swipe it through fruit. Miss a fruit or hit a bomb and you lose a life. Three lives ends the run.\n\nPlay endless for the leaderboard. Or slice twenty fruits, every five a proof of work, and claim an RLN membership."
                }
                Text {
                    Layout.fillWidth: true; color: root.camStatus === "error" || root.camStatus === "unavailable" ? root.cBad : root.cFaint
                    font.pixelSize: 13; wrapMode: Text.Wrap
                    visible: (root.screen === "start" || root.screen === "starting") && root.camStatus !== "off"
                    text: root.camStatus === "live" ? "Camera on — your hand is the machete."
                        : root.camStatus === "nopointer" ? "Camera on — hold up your whole hand."
                        : root.camStatus === "requesting" ? "Starting camera…"
                        : (root.camDetail || "Camera off — drag still works.")
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "checking"
                    text: "Replaying your " + (root.fr ? Math.round(root.fr.seconds) : 0) + " s game and checking every proof of work."
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "won"
                    readonly property var r: root.fr && root.fr.check ? root.fr.check.result : null
                    text: r && r.summary ? ("Sliced " + r.summary.fruits + " in " + Math.round(r.ticks / 30) + " s, " + r.chunks + " proofs, all checked.") : ""
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "scored"
                    readonly property var r: root.fr && root.fr.check ? root.fr.check.result : null
                    text: r && r.summary ? ("Score " + r.summary.score + " after " + Math.round(r.ticks / 30) + " s (" + (r.why || "over") + "). " + r.chunks + " proofs, all checked.") : ""
                }
                Text {
                    Layout.fillWidth: true; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "scored"
                    readonly property var p: root.posted
                    color: p.state === "done" ? root.cOk : p.state === "failed" ? root.cBad : root.cSub
                    text: p.state === "" ? "Post it to the leaderboard: every Fruit Slash that receives it replays the game first."
                        : p.state === "posting" ? "Posting…"
                        : p.state === "done" ? "Posted."
                        : ("Not posted: " + ((p.result && p.result.error) || "unknown error"))
                }
                Text {
                    Layout.fillWidth: true; font.pixelSize: 14; wrapMode: Text.Wrap; textFormat: Text.StyledText
                    visible: root.screen === "won"
                    readonly property var c: root.claim
                    readonly property var res: c.result || ({})
                    color: c.state === "active" ? root.cOk : c.state === "failed" ? root.cBad : root.cSub
                    text: !root.claimable ? "This was a practice game, so it can't be claimed."
                        : c.state === "" ? "Claim your <b>RLN membership</b>: the gifter replays your game and registers your node."
                        : c.state === "asking" ? "Asking the gifter…"
                        : c.state === "pending" ? "Waiting for the chain to confirm it."
                        : c.state === "active" ? "Your <b>RLN membership</b> is active. Restart Basecamp to start using it."
                        : (res.message || res.error || "The claim failed.")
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
                    Layout.fillWidth: true; color: root.screen === "over" ? root.cSub : root.cBad; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.message !== ""
                    text: root.message
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 10
                    LogosButton {
                        visible: root.screen === "won" && root.claimable && root.claim.state !== "active"
                        text: root.claim.state === "asking" || root.claim.state === "pending" ? "Claiming…" : root.claim.state === "" ? "Claim membership" : "Try again"
                        enabled: root.claim.state === "" || root.claim.state === "failed"
                        onClicked: root.claimMembership()
                    }
                    LogosButton {
                        visible: root.screen === "scored" && (root.posted.state === "" || root.posted.state === "failed")
                        text: "Post score"
                        onClicked: root.publishScore()
                    }
                    LogosButton {
                        visible: root.screen !== "checking"
                        text: root.screen === "scored" || root.screen === "over" || root.screen === "won" ? "Play endless again" : "Play"
                        enabled: root.screen !== "starting"
                        onClicked: root.startGame(true)
                    }
                    LogosButton {
                        visible: root.screen === "start" || root.screen === "starting"
                        text: root.camOn ? "Camera on — hand is machete" : "Use my hand (camera)"
                        enabled: root.screen !== "starting" && !root.camFailed
                        onClicked: root.toggleCamera()
                    }
                    LogosButton {
                        visible: root.screen !== "checking"
                        text: "Play for a membership"
                        enabled: root.screen !== "starting"
                        onClicked: root.startGame(false)
                    }
                }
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
        visible: root.screen !== "starting"
        ColumnLayout {
            id: boardCol
            anchors { fill: parent; margins: boardPanel.compact ? 10 : 16 }
            spacing: boardPanel.compact ? 3 : 6
            Text { color: root.cText; font.pixelSize: boardPanel.compact ? 14 : 16; font.bold: true; text: "Leaderboard" }
            Text { Layout.fillWidth: true; color: root.cFaint; font.pixelSize: 11; wrapMode: Text.Wrap
                text: (root.scores.count || 0) + " checked score" + ((root.scores.count || 0) === 1 ? "" : "s")
                    + (root.scores.status && root.scores.status !== "online" ? "  ·  " + root.scores.status : "") }
            Repeater {
                model: root.scores.entries || []
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true; spacing: 8
                    visible: modelData.rank <= boardPanel.rows
                    Text { Layout.preferredWidth: 28; color: root.cFaint; font.pixelSize: 13; text: "#" + modelData.rank }
                    Text { Layout.preferredWidth: 52; color: modelData.mine ? root.cAccent : root.cText; font.pixelSize: 14; font.bold: true; text: "" + modelData.score }
                    Text { Layout.fillWidth: true; color: modelData.mine ? root.cAccent : root.cSub; font.pixelSize: 12
                        textFormat: Text.PlainText; elide: Text.ElideRight; maximumLineCount: 1
                        text: modelData.name ? modelData.name : "anonymous" }
                }
            }
            Text { visible: !(root.scores.entries && root.scores.entries.length); color: root.cSub; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap
                text: "No scores yet." }
        }
    }
}
