import QtQuick

// Built-in Terminal used when qmltermwidget is not installed: one bash
// process on pipes (ShellProcess, C++). Commands run line by line; output is
// plain text. Full-screen programs (vim, top) need the real pty terminal.
FocusScope {
    id: view
    signal finished()
    property string transcript: ""
    readonly property int maxChars: 60000
    property var history: []
    property int historyIndex: 0

    function append(text) {
        let t = transcript + text
        if (t.length > maxChars) t = t.slice(t.length - maxChars)
        transcript = t
    }

    ShellProcess {
        id: shell
        onOutput: text => view.append(text)
        onFinished: view.finished()
        Component.onCompleted: start()
    }

    Flickable {
        id: scroller
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: inputRow.top; bottomMargin: 6 }
        contentWidth: width
        contentHeight: log.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: if (contentHeight > height) contentY = contentHeight - height
        TextEdit {
            id: log
            width: scroller.width
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            textFormat: TextEdit.PlainText
            color: "#e6e6e6"
            selectionColor: "#3d6fd6"
            font.family: "Monospace"
            font.pixelSize: 12
            text: view.transcript
        }
    }

    Row {
        id: inputRow
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 30
        spacing: 6
        Text {
            id: prompt
            anchors.verticalCenter: parent.verticalCenter
            text: (shell.busy ? "…" : shell.cwd) + " $"
            color: "#8ff0a4"
            font.family: "Monospace"
            font.pixelSize: 12
        }
        TextInput {
            id: input
            objectName: "terminalInput"
            width: parent.width - prompt.width - 6
            anchors.verticalCenter: parent.verticalCenter
            focus: true
            color: "#ffffff"
            selectionColor: "#3d6fd6"
            font.family: "Monospace"
            font.pixelSize: 12
            clip: true
            onAccepted: {
                const cmd = text
                text = ""
                view.append(shell.cwd + " $ " + cmd + "\n")
                if (cmd.trim() === "clear") { view.transcript = ""; return }
                if (cmd.trim() === "exit") { shell.stop(); return }
                if (cmd.trim().length) {
                    view.history.push(cmd)
                    view.historyIndex = view.history.length
                    shell.run(cmd)
                }
            }
            Keys.onUpPressed: if (view.historyIndex > 0) text = view.history[--view.historyIndex]
            Keys.onDownPressed: {
                if (view.historyIndex < view.history.length - 1) text = view.history[++view.historyIndex]
                else { view.historyIndex = view.history.length; text = "" }
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier) && !selectedText.length) {
                    shell.interrupt(); view.append("^C\n"); event.accepted = true
                } else if (event.key === Qt.Key_L && (event.modifiers & Qt.ControlModifier)) {
                    view.transcript = ""; event.accepted = true
                }
            }
        }
    }
    TapHandler { onTapped: input.forceActiveFocus() }
    // Loaded only when the Terminal app opens, so take the keyboard at once.
    Component.onCompleted: input.forceActiveFocus()
}
