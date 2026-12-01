import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "semir.aws-vpn"
  ipcTarget: "semir.aws-vpn"
  manageIpc: false
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var profiles: []
  property bool connected: false
  property bool available: false
  property string statusError: ""
  property string actionError: ""
  readonly property string errorCode: actionError || statusError
  property string pendingProfile: ""
  property string pendingAction: ""
  property int cursorIndex: 0
  readonly property string helper: Qt.resolvedUrl("backend.py").toString().replace(/^file:\/\//, "")
  readonly property color foreground: Commons.Color.popups.text
  readonly property color connectedColor: "#98bb6c"
  readonly property color disconnectedColor: "#85858f"
  readonly property color pendingColor: "#d8ad67"
  readonly property color statusColor: connected ? connectedColor : disconnectedColor

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function refresh() {
    if (!poll.running) poll.running = true
  }

  function perform(action, profile) {
    if (operation.running) return
    actionError = ""
    pendingProfile = profile
    pendingAction = action
    operation.command = ["python3", helper, action, profile]
    operation.running = true
  }

  function toggleProfile(profile) {
    if (!available || profile.state === "waiting" || profile.state === "connecting") return
    perform(profile.state === "connected" ? "disconnect" : "connect", profile.name)
  }

  function togglePrimary() {
    if (profiles.length > 0) toggleProfile(profiles[0])
  }

  Component.onCompleted: refresh()
  onOpenedChanged: if (opened) refresh()

  Timer {
    interval: Math.max(5, Math.min(60, Number(root.setting("refreshIntervalSec", 5)))) * 1000
    repeat: true
    running: true
    onTriggered: root.refresh()
  }

  Process {
    id: poll
    command: ["python3", root.helper, "status"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          root.available = data.ok === true
          root.connected = root.available && data.connected === true
          root.profiles = root.available ? data.profiles : []
          root.statusError = root.available ? "" : (data.error || "command")
          root.cursorIndex = Math.max(0, Math.min(root.cursorIndex, root.profiles.length - 1))
        } catch (e) {
          root.available = false
          root.connected = false
          root.statusError = "command"
        }
      }
    }
  }

  Process {
    id: operation
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.ok !== true) root.actionError = data.error || "command"
        } catch (e) { root.actionError = "command" }
      }
    }
    onExited: {
      root.pendingProfile = ""
      root.pendingAction = ""
      root.refresh()
    }
  }

  Process {
    id: gui
    command: ["python3", root.helper, "gui"]
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
    function connect(profile: string): void { root.perform("connect", profile) }
    function disconnect(profile: string): void { root.perform("disconnect", profile) }
    function status(): string {
      return JSON.stringify({available: root.available, connected: root.connected, profiles: root.profiles, error: root.errorCode})
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰒃"
    foreground: root.statusColor
    dimmed: false
    tooltipText: "AWS VPN"
    Behavior on foreground { ColorAnimation { duration: Style.duration(120) } }
    onPressed: function(b) {
      if (b === Qt.RightButton) root.togglePrimary()
      else if (b === Qt.MiddleButton) root.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: popup
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: popup.loadedContent
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(popup.loadedContentHeight, Style.space(500))
    content: PanelKeyCatcher {
      id: keys
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        root.cursorIndex = Math.max(0, Math.min(root.profiles.length - 1, root.cursorIndex + dy))
        var row = profileList.itemAt(root.cursorIndex)
        if (row) {
          var top = row.mapToItem(column, 0, 0).y
          if (top < scroller.contentY) scroller.contentY = top
          else if (top + row.height > scroller.contentY + scroller.height)
            scroller.contentY = top + row.height - scroller.height
        }
      }
      onActivateRequested: if (root.profiles.length) root.toggleProfile(root.profiles[root.cursorIndex])
      onTextKey: function(t) { if (t === "r") root.refresh() }

      Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }

        ColumnLayout {
          id: column
          width: scroller.width
          spacing: Style.space(16)

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(12)

            Rectangle {
              implicitWidth: Style.space(42)
              implicitHeight: Style.space(42)
              radius: Style.cornerRadius
              color: Util.alpha(root.disconnectedColor, 0.1)
              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "󰒃"
                color: root.disconnectedColor
                font.family: Style.font.family
                font.pixelSize: Style.font.display
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(3)
              Text {
                textFormat: Text.PlainText
                text: strings.t("title")
                color: root.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.heading
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: strings.t("sso")
                color: root.foreground
                opacity: 0.55
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            Button {
              Layout.preferredWidth: Style.space(28)
              Layout.maximumWidth: Style.space(28)
              iconText: ""
              tooltipText: strings.t("refresh")
              foreground: root.foreground
              enabled: !poll.running
              onClicked: root.refresh()
            }
          }

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Util.alpha(root.foreground, 0.12)
          }

          Repeater {
            id: profileList
            model: root.profiles
            delegate: Rectangle {
              id: profileRow
              required property var modelData
              required property int index
              readonly property bool isConnected: modelData.state === "connected"
              readonly property bool isPending: (operation.running && root.pendingProfile === modelData.name)
                || modelData.state === "waiting" || modelData.state === "connecting"
              readonly property color indicatorColor: isPending ? root.pendingColor
                : isConnected ? root.connectedColor : root.disconnectedColor
              Layout.fillWidth: true
              implicitHeight: Math.max(Style.space(70), profileContent.implicitHeight + Style.space(24))
              radius: Style.cornerRadius
              color: Util.alpha(root.foreground, 0.035)
              border.width: 1
              border.color: Util.alpha(root.foreground, 0.1)

              RowLayout {
                id: profileContent
                anchors.fill: parent
                anchors.margins: Style.space(12)
                spacing: Style.space(12)

                Text {
                  textFormat: Text.PlainText
                  text: ""
                  color: root.foreground
                  opacity: 0.6
                  font.family: Style.font.family
                  font.pixelSize: Style.font.iconLarge
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(5)
                  Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: modelData.name
                    elide: Text.ElideRight
                    color: root.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.subtitle
                    font.bold: true
                  }
                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(6)
                    Rectangle {
                      implicitWidth: Style.space(6)
                      implicitHeight: Style.space(6)
                      radius: width / 2
                      color: profileRow.indicatorColor
                    }
                    Text {
                      Layout.fillWidth: true
                      textFormat: Text.PlainText
                      text: operation.running && root.pendingProfile === modelData.name
                        ? strings.t(root.pendingAction === "connect" ? "waiting" : "disconnecting")
                        : strings.t(modelData.state)
                      wrapMode: Text.Wrap
                      color: profileRow.indicatorColor
                      font.family: Style.font.family
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }

                ToggleSwitch {
                  checked: profileRow.isConnected
                  busy: operation.running || profileRow.isPending || !root.available
                  hasCursor: root.cursorIndex === index
                  foreground: profileRow.isConnected ? root.connectedColor : root.disconnectedColor
                  accent: root.connectedColor
                  trackHeight: Style.space(20)
                  Accessible.name: strings.t(profileRow.isConnected ? "disconnect" : "connect")
                  onToggled: root.toggleProfile(modelData)
                }
              }
            }
          }

          Text {
            Layout.fillWidth: true
            visible: root.profiles.length === 0 || root.errorCode !== ""
            textFormat: Text.PlainText
            text: strings.t(root.errorCode === "missing" ? "missing" : root.errorCode !== "" ? "error" : "empty")
            color: root.errorCode !== "" ? root.pendingColor : root.foreground
            wrapMode: Text.Wrap
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)
            Text {
              Layout.alignment: Qt.AlignTop
              textFormat: Text.PlainText
              text: ""
              color: root.foreground
              opacity: 0.45
              font.family: Style.font.family
              font.pixelSize: Style.font.iconSmall
            }
            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: strings.t("hint")
              color: root.foreground
              opacity: 0.55
              wrapMode: Text.Wrap
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Util.alpha(root.foreground, 0.12)
          }

          Button {
            Layout.fillWidth: true
            iconText: ""
            text: strings.t("gui")
            foreground: Util.alpha(root.foreground, 0.75)
            fontSize: Style.font.bodySmall
            verticalPadding: Style.space(4)
            onClicked: { root.close(); if (!gui.running) gui.running = true }
          }
        }
      }
    }
  }
}
