import QtQuick
import "slash.js" as Slash

// Whole-hand machete from the webcam. QtMultimedia is created at runtime so this
// file still loads in Basecamp (the QML sandbox refuses a static QtMultimedia import).
Item {
    id: root
    width: 176
    height: 156

    property string camStatus: "off"
    property string camDetail: ""
    property real nx: 0.5
    property real ny: 0.5
    property real angle: -0.65
    property real bladeScale: 1
    property bool hasPose: false
    property var prevGray: []
    property var session: null
    property real lastNx: -1
    property real lastNy: -1
    property real lostAt: 0

    function start() {
        if (root.camStatus === "unavailable") return
        if (!root.session) {
            try {
                root.session = Qt.createQmlObject(root.sessionQml(), root.mount, "FruitSlashCam")
            } catch (e) {
                root.camStatus = "unavailable"
                root.camDetail = "Basecamp does not expose a camera to this view. Drag the machete through fruit."
                return
            }
        }
        try {
            if (root.session.camera) root.session.camera.active = true
        } catch (e2) {
            root.fail("Camera unavailable. Drag the machete through fruit.")
            return
        }
        root.camStatus = "requesting"
        root.camDetail = ""
        root.hasPose = false
        root.lostAt = 0
    }

    function stop() {
        try { if (root.session && root.session.camera) root.session.camera.active = false } catch (e) {}
        root.camStatus = "off"
        root.hasPose = false
        root.prevGray = []
        root.lastNx = -1
    }

    function fail(msg) {
        root.camStatus = "error"
        root.camDetail = msg && msg.length ? msg : "Camera unavailable. Drag the machete through fruit."
        root.hasPose = false
        try { if (root.session && root.session.camera) root.session.camera.active = false } catch (e) {}
    }

    function onCamActive(active) {
        if (active && (root.camStatus === "requesting" || root.camStatus === "off"))
            root.camStatus = "nopointer"
        if (!active && root.camStatus !== "error" && root.camStatus !== "unavailable")
            root.camStatus = "off"
    }

    function sessionQml() {
        return ""
            + "import QtQuick\n"
            + "import QtMultimedia\n"
            + "Item {\n"
            + "    id: wrap\n"
            + "    anchors.fill: parent\n"
            + "    property alias camera: cam\n"
            + "    property alias finder: vo\n"
            + "    CaptureSession {\n"
            + "        camera: Camera {\n"
            + "            id: cam\n"
            + "            onErrorOccurred: function (err, str) { wrap.parent.fail(str) }\n"
            + "            onActiveChanged: wrap.parent.onCamActive(cam.active)\n"
            + "        }\n"
            + "        videoOutput: vo\n"
            + "    }\n"
            + "    VideoOutput {\n"
            + "        id: vo\n"
            + "        anchors.fill: parent\n"
            + "        fillMode: VideoOutput.PreserveAspectCrop\n"
            + "        transform: Scale { origin.x: vo.width / 2; xScale: -1 }\n"
            + "    }\n"
            + "}\n"
    }

    function trackImage(url) {
        sample.pending = url
        sample.requestPaint()
    }

    Rectangle {
        anchors.fill: parent
        color: "#1a1020"
        radius: 12
        border.width: 2
        border.color: root.camStatus === "live" ? "#7ee0ff" : "#c9a227"
        clip: true

        Item {
            id: mount
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height - 22
            clip: true
            function fail(msg) { root.fail(msg) }
            function onCamActive(active) { root.onCamActive(active) }
        }

        Text {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 4
            color: root.camStatus === "live" ? "#7ee0ff" : "#ffe9b0"
            font.pixelSize: 11
            font.bold: true
            text: root.camStatus === "live" ? "You  ·  hand = machete"
                : root.camStatus === "nopointer" ? "Show your whole hand"
                : root.camStatus === "requesting" ? "Starting camera…"
                : root.camStatus === "error" || root.camStatus === "unavailable" ? "Camera off"
                : "Mirror"
        }
    }

    Canvas {
        id: sample
        width: 96
        height: 72
        visible: false
        renderStrategy: Canvas.Immediate
        property var pending: null
        onPaint: {
            if (!pending) return
            var ctx = getContext("2d")
            try { ctx.drawImage(pending, 0, 0, width, height) } catch (e) { pending = null; return }
            pending = null
            var img = ctx.getImageData(0, 0, width, height)
            if (!img || !img.data) return
            var pose = Slash.fromPixels(img.data, img.width, img.height, root.prevGray)
            if (pose && pose.gray) root.prevGray = pose.gray
            var now = Date.now()
            if (!pose || !pose.ok) {
                if (root.hasPose && !root.lostAt) root.lostAt = now
                if (root.lostAt && now - root.lostAt > 280) {
                    root.hasPose = false
                    if (root.camStatus === "live") root.camStatus = "nopointer"
                }
                return
            }
            root.lostAt = 0
            root.camStatus = "live"
            root.hasPose = true
            var mx = 1 - pose.nx
            var my = pose.ny
            if (root.lastNx >= 0) {
                var dx = mx - root.lastNx, dy = my - root.lastNy
                if (dx * dx + dy * dy > 0.00004)
                    root.angle = Math.atan2(dy * root.height, dx * root.width)
            }
            root.lastNx = mx
            root.lastNy = my
            root.nx = mx
            root.ny = my
            root.bladeScale = pose.scale
        }
    }

    Timer {
        interval: 55
        repeat: true
        running: root.session !== null && (root.camStatus === "live" || root.camStatus === "nopointer" || root.camStatus === "requesting")
        onTriggered: {
            if (!root.session || !root.session.finder) return
            try {
                root.session.finder.grabToImage(function (result) {
                    if (result && result.url) root.trackImage(result.url)
                }, Qt.size(96, 72))
            } catch (e) {}
        }
    }
}
