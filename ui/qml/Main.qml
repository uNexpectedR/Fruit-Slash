// Peer Swarm on gamekit: peer_swarm_core is a gk::Host. This view draws the grid and
// sends keys. Rules, record, proof of work, check and claim live in the core.
//
// WASD / arrows move the node. Space or Shift dashes (i-frames). Auto Waku Relay
// pings the nearest host. Moving leaves a Relay Trail. Standing still builds Trace.
// Level up: pick 1 of 3. R / Enter restarts the instant a run ends.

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
    readonly property color cBg: tok(pal.background, "#070b12")
    readonly property color cSurface: tok(pal.surface, "#101820")
    readonly property color cRaised: tok(pal.surfaceRaised, "#18222c")
    readonly property color cText: tok(pal.text, "#e8f4f2")
    readonly property color cSub: tok(pal.textSecondary, "#8aa4a8")
    readonly property color cFaint: tok(pal.textTertiary, "#5a7074")
    readonly property color cLine: tok(pal.borderHairline, "#1a2a38")
    readonly property color cAccent: tok(pal.primary, "#3ee0c0")
    readonly property color cOk: tok(pal.success, "#5fbf7f")
    readonly property color cBad: tok(pal.error, "#ef6f6c")
    readonly property color cPing: "#7ef0ff"
    readonly property color cTrail: "#2aa8c8"
    readonly property color cPacket: "#8cff6a"
    readonly property color cTrace: "#ff6b4a"
    readonly property var kindFill: ["#e85d8c", "#d4a03c", "#ef5a4e"]
    readonly property var upName: ["Waku Relay", "Onion Routing", "ZK Shield", "Mesh Burst", "Bandwidth Boost"]
    readonly property var upBlurb: [
        "Pings fire faster and hit harder.",
        "Pings pierce. At two stacks they split.",
        "Another hit before you drop.",
        "Each ping pulses damage around you.",
        "Move quicker. Dash comes back sooner."
    ]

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
        root.screen = "over"; root.message = "You left the grid."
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
                else { root.screen = "over"; root.message = f.why === "time" ? "Out of time." : ("The swarm got you.") }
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
            ctx.fillStyle = root.cBg
            ctx.fillRect(0, 0, w, h)
            var f = root.fr
            if (!f) return
            var world = f.world || { x: 0, y: 0, s: w, grid: 40 }
            var step = Math.max(16, world.grid || 40)
            ctx.strokeStyle = root.cLine
            ctx.lineWidth = 1
            ctx.beginPath()
            var gx0 = world.x % step; if (gx0 > 0) gx0 -= step
            var gy0 = world.y % step; if (gy0 > 0) gy0 -= step
            for (var x = gx0; x <= w; x += step) { ctx.moveTo(x, 0); ctx.lineTo(x, h) }
            for (var y = gy0; y <= h; y += step) { ctx.moveTo(0, y); ctx.lineTo(w, y) }
            ctx.stroke()
            ctx.strokeStyle = "#243040"
            ctx.lineWidth = 2
            ctx.strokeRect(world.x, world.y, world.s, world.s)

            var tr = f.trail || []
            if (tr.length >= 4) {
                ctx.strokeStyle = root.cTrail
                ctx.lineWidth = 3
                ctx.globalAlpha = 0.55
                ctx.beginPath()
                ctx.moveTo(tr[0], tr[1])
                for (var i = 2; i < tr.length; i += 2) ctx.lineTo(tr[i], tr[i + 1])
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

            function diamond(cx, cy, r) {
                ctx.beginPath()
                ctx.moveTo(cx, cy - r); ctx.lineTo(cx + r, cy); ctx.lineTo(cx, cy + r); ctx.lineTo(cx - r, cy)
                ctx.closePath()
            }
            function square(cx, cy, r) {
                ctx.beginPath(); ctx.rect(cx - r, cy - r, r * 2, r * 2)
            }
            function hex(cx, cy, r) {
                ctx.beginPath()
                for (var k = 0; k < 6; k++) {
                    var a = Math.PI / 6 + k * Math.PI / 3
                    var hx = cx + r * Math.cos(a), hy = cy + r * Math.sin(a)
                    if (k === 0) ctx.moveTo(hx, hy); else ctx.lineTo(hx, hy)
                }
                ctx.closePath()
            }

            var ens = f.enemies || []
            for (var j = 0; j < ens.length; j++) {
                var e = ens[j]
                ctx.fillStyle = root.kindFill[e[3] % 3]
                ctx.globalAlpha = e[6] ? 0.55 : 0.9
                if (e[3] === 1) square(e[0], e[1], e[2])
                else if (e[3] === 2) hex(e[0], e[1], e[2])
                else diamond(e[0], e[1], e[2])
                ctx.fill()
                ctx.globalAlpha = 1
                ctx.strokeStyle = "rgba(255,255,255,0.2)"
                ctx.lineWidth = 1
                ctx.stroke()
                if (e[5] > 0) {
                    ctx.fillStyle = "#1a1010"
                    ctx.fillRect(e[0] - e[2], e[1] - e[2] - 5, e[2] * 2, 2)
                    ctx.fillStyle = root.cBad
                    ctx.fillRect(e[0] - e[2], e[1] - e[2] - 5, e[2] * 2 * Math.max(0, e[4] / e[5]), 2)
                }
            }

            var pings = f.pings || []
            ctx.fillStyle = root.cPing
            for (var n = 0; n < pings.length; n++) {
                var g = pings[n]
                ctx.beginPath(); ctx.arc(g[0], g[1], Math.max(2, g[2]), 0, Math.PI * 2); ctx.fill()
            }

            var me = f.me
            if (me) {
                var mx = me.x, my = me.y, mr = me.r
                if (me.iframes) {
                    ctx.strokeStyle = "#ffffff"
                    ctx.globalAlpha = 0.5
                    ctx.lineWidth = 3
                    ctx.beginPath(); ctx.arc(mx, my, mr + 6, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                if (me.dash) {
                    ctx.strokeStyle = root.cPing
                    ctx.globalAlpha = 0.7
                    ctx.lineWidth = 2
                    ctx.beginPath(); ctx.arc(mx, my, mr + 10, 0, Math.PI * 2); ctx.stroke()
                    ctx.globalAlpha = 1
                }
                ctx.fillStyle = me.trace > 40 ? "#2bb89a" : root.cAccent
                hex(mx, my, mr)
                ctx.fill()
                ctx.strokeStyle = "#dffff6"
                ctx.lineWidth = 1.5
                ctx.stroke()
                ctx.fillStyle = "#082018"
                ctx.beginPath(); ctx.arc(mx, my, Math.max(2, mr * 0.35), 0, Math.PI * 2); ctx.fill()
                if (me.trace > 0) {
                    ctx.strokeStyle = root.cTrace
                    ctx.globalAlpha = Math.min(0.8, me.trace / 80)
                    ctx.lineWidth = 2
                    ctx.beginPath(); ctx.arc(mx, my, mr + 14, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * me.trace / 80)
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
                text: root.fr ? ("Score " + root.fr.score + "  ·  L" + root.fr.level + "  ·  wave " + root.fr.wave) : "" }
            Rectangle { Layout.fillWidth: true; height: 7; radius: 4; color: root.cRaised
                Rectangle { height: parent.height; radius: 4; color: root.cAccent
                    width: root.fr && root.fr.need ? parent.width * Math.min(1, root.fr.xp / root.fr.need) : 0 } }
            Text { color: root.cSub; font.pixelSize: 12
                text: root.fr ? ("Packets " + root.fr.packetsGot + (root.fr.endless ? "" : " / " + root.fr.goal) + "  ·  " + root.fr.seconds + " s") : "" }
            Text { color: root.cSub; font.pixelSize: 12
                text: root.fr && root.fr.me ? ("Node HP " + root.fr.me.hp + "/" + root.fr.me.maxHp + (root.fr.me.dashCd > 0 ? "  ·  dash " + root.fr.me.dashCd : "  ·  dash ready")) : "" }
            Text { color: root.fr && root.fr.me && root.fr.me.trace > 24 ? root.cTrace : root.cFaint; font.pixelSize: 12
                text: root.fr && root.fr.me && root.fr.me.trace > 8 ? ("Trace " + Math.round(root.fr.me.trace) + " — keep moving") : "Relay Trail while you move" }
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
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: root.cSub; font.pixelSize: 14; text: "The swarm waits. Press P." }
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
                        : root.screen === "won" ? "You held the grid."
                        : root.screen === "over" ? "Swarmed"
                        : root.screen === "checking" ? "Checking your run…"
                        : "Peer Swarm" }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap; textFormat: Text.StyledText
                    visible: root.screen === "start" || root.screen === "starting"
                    text: "You are a <font color='" + root.cAccent + "'>node</font> on a hostile network. "
                        + "<b>WASD</b> or arrows move. <b>Space</b> or Shift dashes through hosts (i-frames, then a cooldown). "
                        + "Waku Relay pings the nearest enemy on its own.<br><br>"
                        + "Keep moving: your <font color='" + root.cTrail + "'>Relay Trail</font> damages and slows. Stand still and <font color='" + root.cTrace + "'>Trace</font> builds — the swarm speeds up.<br><br>"
                        + "Packets are XP. Level up, then pick <b>1 of 3</b> from Waku Relay, Onion Routing, ZK Shield, Mesh Burst, Bandwidth Boost. "
                        + "Score is survival plus packets."
                }
                Text {
                    Layout.fillWidth: true; color: root.cSub; font.pixelSize: 14; wrapMode: Text.Wrap
                    visible: root.screen === "checking"
                    text: "Replaying " + (root.fr ? root.fr.seconds : 0) + " s on the grid and checking every proof of work."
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
                text: "No scores yet. Hold the grid." }
        }
    }
}
