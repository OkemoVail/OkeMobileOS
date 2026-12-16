import QtQuick
import QMLTermWidget

// Real terminal for the Terminal app: an interactive login shell in a pty,
// rendered by qmltermwidget (Arch package `qmltermwidget`, GPL-2.0). Loaded
// at runtime by Shell.qml, which shows install instructions if the module is
// missing, so the shell still builds and runs without it.
FocusScope {
    id: view
    signal finished()
    QMLTermWidget {
        id: terminal
        anchors.fill: parent
        focus: true
        font.family: "Monospace"
        font.pixelSize: 12
        colorScheme: "DarkPastels"
        smooth: true
        session: QMLTermSession {
            id: session
            initialWorkingDirectory: "$HOME"
            onFinished: view.finished()
        }
        Component.onCompleted: session.startShellProgram()
        QMLTermScrollbar {
            terminal: terminal
            width: 10
            Rectangle { anchors.fill: parent; anchors.margins: 3; radius: width / 2; color: "#ffffff"; opacity: 0.35 }
        }
    }
    Shortcut { sequence: "Ctrl+Shift+C"; enabled: view.activeFocus; onActivated: terminal.copyClipboard() }
    Shortcut { sequence: "Ctrl+Shift+V"; enabled: view.activeFocus; onActivated: terminal.pasteClipboard() }
}
