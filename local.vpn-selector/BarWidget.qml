import QtQuick
import Quickshell
import qs.Ui
BarWidget {
 id: root
 moduleName: "local.vpn-selector"
 readonly property bool opened: loader.item ? loader.item.opened : false
 readonly property bool popoutSwitchClosing: loader.item ? loader.item.popoutSwitchClosing : false
 function open() { if(loader.item) loader.item.open() }
 function close() { if(loader.item) loader.item.close() }
 function toggle() { if(loader.item) loader.item.toggle() }
 function closeForPopoutSwitch() { if(loader.item) loader.item.closeForPopoutSwitch() }
 function injectPanel() { if(loader.item) { loader.item.bar = root.bar; loader.item.anchorItem = button; loader.item.hostWidget = root } }
 implicitWidth: button.implicitWidth
 implicitHeight: button.implicitHeight
 onBarChanged: injectPanel()
 Loader { id: loader; source: Qt.resolvedUrl("Panel.qml"); visible: false; onLoaded: { root.injectPanel(); Qt.callLater(root.injectPanel) } }
 WidgetButton {
  id: button; anchors.fill: parent; bar: root.bar; hasVisualContent: true
  text: loader.item ? loader.item.barLabel : "VPN ?"
  tooltipText: "VPN Selector — click to manage connection"
  onPressed: function(code) { if(code === Qt.LeftButton) root.toggle() }
 }
}
