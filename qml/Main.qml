import QtQuick
import QtWebView

// QML shell for Basecamp. The game itself stays HTML/JS under qml/web/.
Item {
    id: root

    implicitWidth: 960
    implicitHeight: 640

    Rectangle {
        anchors.fill: parent
        color: "#140c22"
    }

    WebView {
        id: webView
        anchors.fill: parent
        url: Qt.resolvedUrl("web/index.html")
    }
}
