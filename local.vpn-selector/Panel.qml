import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui
Panel {
 id: root
 moduleName: "local.vpn-selector"
 manageIpc: false
 property var anchorItem: null
 property var hostWidget: null
 property var servers: []
 property var config: ({username:"",protocol:"udp",port:1194,favourites:[]})
 property string connection: "unknown"
 property string activeName: ""
 property bool guardActive: false
 property bool killArmed: false
 property bool killKnown: false
 property double observedSince: 0
 property double nowMs: Date.now()
 property string sortMode: "country"
 property string barMode: "text"
 property string lastServer: ""
 property string diagnosticText: ""
 function lastDestination() { return servers.find(s=>s.id===lastServer) }
 function displayServer() { return connection==="connected"?activeServer():lastDestination() }
 function elapsed() {
  if (!observedSince || connection !== "connected") return "—"
  var n=Math.max(0,Math.floor((nowMs-observedSince)/1000))
  return [Math.floor(n/3600),Math.floor(n/60)%60,n%60].map(v=>String(v).padStart(2,"0")).join(":")
 }
 Timer { interval:1000; running:root.opened; repeat:true; onTriggered:root.nowMs=Date.now() }
 component VButton: C.Button {
  id: control
  implicitHeight: 34
  padding: 8
  contentItem: Text {
   text:control.text; color:root.fg; opacity:control.enabled?1:0.4
   font.pixelSize:13; horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter
  }
  background: Rectangle {
   radius:8; color:control.down?root.edge:control.hovered?root.surface:"transparent"
   border.color:control.activeFocus?root.accent:root.edge
  }
 }
 component VField: C.TextField {
  id: field
  color:root.fg; placeholderTextColor:Qt.rgba(root.fg.r,root.fg.g,root.fg.b,0.55)
  font.pixelSize:13; padding:10; selectionColor:root.accent
  background: Rectangle { radius:9; color:root.surface; border.color:field.activeFocus?root.accent:root.edge }
 }
 readonly property color fg: Commons.Color.popups.text
 readonly property color accent: Commons.Color.accent
 readonly property color surface: Qt.tint(Commons.Color.popups.background, Qt.rgba(fg.r,fg.g,fg.b,0.07))
 readonly property color edge: Qt.tint(Commons.Color.popups.background, Qt.rgba(fg.r,fg.g,fg.b,0.18))
 function activeServer() { return servers.find(s=>activeName.indexOf("SDP-Managed-"+s.id+"-")===0 || (s.id==="Australia-Sydney_SMART" && activeName==="SDP-AU-Sydney-UDP1194-SMART")) }
 function flag(country) { return ({Australia:"🇦🇺", "New Zealand":"🇳🇿", "United Kingdom":"🇬🇧", "United States":"🇺🇸", Canada:"🇨🇦", France:"🇫🇷", Germany:"🇩🇪", Japan:"🇯🇵", Singapore:"🇸🇬", Austria:"🇦🇹", Brazil:"🇧🇷", Denmark:"🇩🇰", Greece:"🇬🇷", HongKong:"🇭🇰", India:"🇮🇳", Ireland:"🇮🇪", Italy:"🇮🇹", Netherlands:"🇳🇱", Norway:"🇳🇴", SouthAfrica:"🇿🇦", Spain:"🇪🇸", Sweden:"🇸🇪", Switzerland:"🇨🇭", Turkey:"🇹🇷", UAE:"🇦🇪"})[country] || "◉" }
 property string publicIp: "—"
 property string message: ""
 property string operation: ""
 property bool busy: proc.running
 property string barLabel: {
  if(busy && (operation==="connect" || operation==="disconnect")) return "VPN …"
  if(connection!=="connected") return connection==="disconnected"?"VPN OFF":"VPN ?"
  var s=activeServer()
  if(barMode==="flag" && s) return flag(s.country)
  if(barMode==="shield") return "⛨"
  return "VPN ON"
 }
 Component.onCompleted: launch("servers",[])
 function open() { settingsPage.visible = false; securityPage.visible = false; root.controller.show(); if (!busy) launch("servers",[]) }
 function close() { root.controller.hide() }
 function switchPanel(direction) { return root.bar && typeof root.bar.switchPanelFrom === "function" ? root.bar.switchPanelFrom(root.hostWidget || root,direction) : false }
 function launch(op,args) {
  if(busy) return;
  if(op==="connect" || op==="disconnect") publicIp="—"; operation=op; proc.command=["python3",Qt.resolvedUrl("ui_bridge.py").toString().replace(/^file:\/\//, ""),op].concat(args); proc.running=true
 }
 function selectServer(s) {
  if(!config.username) { message="Set VPN username first"; securityPage.visible=false; settingsPage.visible=true; return }
  message="Connecting to "+s.city+"…"; launch("connect",[s.id])
 }
 function saveFavourite(s) { var f=config.favourites.slice(); var i=f.indexOf(s.id); if(i<0) f.push(s.id); else f.splice(i,1); launch("settings",[config.username,config.protocol,String(config.port),JSON.stringify(f)]) }
 function visibleServers() {
  var q=search.text.toLowerCase()
  return servers.filter(s=>(s.country+" "+s.city+" "+s.type).toLowerCase().includes(q)).sort((a,b)=> {
   var fav=Number(config.favourites.includes(b.id))-Number(config.favourites.includes(a.id))
   if(fav) return fav
   return (sortMode==="city"?a.city.localeCompare(b.city):a.country.localeCompare(b.country)) || a.city.localeCompare(b.city) || a.id.localeCompare(b.id)
  })
 }
 function sectionAt(i, items) {
  if(i<0 || i>=items.length) return ""
  return config.favourites.includes(items[i].id)?"FAVOURITES":"ALL LOCATIONS"
 }
 Process {
  id: proc
  stdout: StdioCollector { id: output }
  stderr: StdioCollector { id: errors }
  onExited: function(code, exitStatus) {
   var op=root.operation
   try {
    var d=JSON.parse(output.text)
    if(d.error) throw Error(d.error)
    if(op==="servers") { root.servers=d.servers; root.config=d.config; root.lastServer=d.config.last_server || ""; root.barMode=d.config.bar_mode || "text"; root.sortMode=d.config.sort_mode || "country" }
    if(op==="settings" || op==="preferences" || op==="kill_mode") { root.config=d; root.message=op==="settings" && settingsPage.visible?"Settings saved":""; root.lastServer=d.last_server || root.lastServer; root.barMode=d.bar_mode || "text"; root.sortMode=d.sort_mode || "country" }
    if(op==="status" || op==="connect" || op==="disconnect") { var nextName=d.connections.length?d.connections[0].name:""; if(d.status==="connected" && (root.connection!=="connected" || root.activeName!==nextName)) { root.observedSince=Date.now(); root.nowMs=root.observedSince } else if(d.status!=="connected") root.observedSince=0; root.connection=d.status; root.guardActive=d.guard_active===true; root.activeName=d.connections.length?d.connections[0].name:""; if(op==="connect") { var selected=root.activeServer(); if(selected) root.lastServer=selected.id; root.message="" } else if(op==="disconnect") root.message="" }
    if(op==="status" || op==="disconnect" || op==="connect") {root.killArmed=d.kill_switch_armed===true; root.killKnown=true}
    if(op==="arm" || op==="disarm") {root.killArmed=d.armed===true; root.killKnown=true; root.message=""}
    if(op==="ipv6") {root.guardActive=d.ipv6_guard_present===true; root.message="IPv6 setting updated"}
    if(op==="ip") root.publicIp=d.ipv4
    if(op==="diagnostics") root.diagnosticText=d.summary
   } catch(e) { root.message=String(e); if(op==="diagnostics") root.diagnosticText=String(e); if(op==="status" || op==="connect" || op==="disconnect") {root.connection="unknown";root.guardActive=false;root.killKnown=false;root.activeName=""} }
   if(op==="servers" || op==="connect" || op==="disconnect" || op==="kill_mode") Qt.callLater(()=>root.launch("status",[]))
   if(op==="status" && root.opened) Qt.callLater(()=>root.launch("ip",[]))
  }
 }
 Timer { interval: 5000; running:true; repeat:true; triggeredOnStart:false; onTriggered: if(!root.busy) root.launch("status",[]) }
 KeyboardPanel {
  id: panel
  anchorItem: root.anchorItem; owner: root.hostWidget || root; bar: root.bar; open: root.opened
  focusTarget: catcher
  contentWidth: panel.fittedContentWidth(Commons.Style.space(440))
  contentHeight: panel.fittedContentHeight(body.implicitHeight)
  PanelKeyCatcher {
   id: catcher; anchors.fill: parent
   onCloseRequested: root.close()
   onTabRequested: function(direction) { root.switchPanel(direction) }
   ColumnLayout {
    id: body; width: parent.width; spacing: 8
    RowLayout {
     Layout.fillWidth: true
     Text { text:"VPN SELECTOR"; color:Commons.Color.popups.text; font.bold:true; font.pixelSize:16; Layout.fillWidth:true }
     VButton { text:securityPage.visible?"‹ Back":"⛨ Security"; onClicked: { settingsPage.visible=false; securityPage.visible=!securityPage.visible } }
     VButton { text:settingsPage.visible?"‹ Back":"⚙"; onClicked: {securityPage.visible=false; settingsPage.visible=!settingsPage.visible; if(settingsPage.visible){user.text=root.config.username; protocol.currentIndex=root.config.protocol==="udp"?0:1; port.currentIndex=port.model.indexOf(String(root.config.port))}} }
    }
    Rectangle {
     Layout.fillWidth:true; implicitHeight: summary.implicitHeight+24; radius:12; color:root.surface; border.color:root.edge
     ColumnLayout {
      id:summary; anchors.fill:parent; anchors.margins:12; spacing:7
      RowLayout {
       Layout.fillWidth:true
       Rectangle { width:8; height:8; radius:4; color:root.connection==="connected"?root.accent:root.fg; opacity:root.connection==="connected"?1:0.45 }
       Text { text:root.busy && root.operation==="connect"?"CONNECTING":root.connection.toUpperCase(); color:root.connection==="connected"?root.accent:root.fg; opacity:root.connection==="connected"?1:0.65; font.pixelSize:11; font.bold:true; font.letterSpacing:1; Layout.fillWidth:true }
       Text { text: { var m=root.activeName.match(/-(UDP|TCP)([0-9]+)(-SMART)?$/); return m?m[1]+" · "+m[2]:"OPENVPN" }
        color:root.fg; opacity:0.65; font.pixelSize:11 }
      }
      RowLayout {
       Layout.fillWidth:true; spacing:10
       Text { text: { var s=root.displayServer(); return s?root.flag(s.country):"◉" }
        color:root.accent; font.pixelSize:26 }
       ColumnLayout {
        Layout.fillWidth:true; spacing:2
        Text { Layout.fillWidth:true; text: { var s=root.displayServer(); return root.connection==="connected"?(s?s.city:root.activeName):(s?s.city:"Select a destination") }
         color:root.fg; font.pixelSize:20; font.bold:true; elide:Text.ElideRight }
        Text { Layout.fillWidth:true; text: { var s=root.displayServer(); return s?(root.connection==="connected"?s.country:"Last connected · "+s.country)+" · "+(s.type==="smartvpn"?"SmartVPN":"VPN"):"OpenVPN · SmartDNS" }
         color:root.fg; opacity:0.65; font.pixelSize:11; elide:Text.ElideRight }
       }
       VButton { text:root.connection==="connected"?"⏻":"Quick connect"; C.ToolTip.visible:hovered; C.ToolTip.text:root.connection==="connected"?"Disconnect":"Reconnect to last server"; visible:root.connection==="connected" || root.lastServer!==""; enabled:!root.busy; onClicked: { if(root.connection==="connected") root.launch("disconnect",[]); else { var s=root.servers.find(x=>x.id===root.lastServer); if(s) root.selectServer(s) } } }
      }
      Rectangle { Layout.fillWidth:true; height:1; color:root.edge }
      RowLayout {
       Layout.fillWidth:true
       ColumnLayout {
        Layout.fillWidth:true; Layout.preferredWidth:1; spacing:3
        Text { text:"PUBLIC IPv4"; color:root.fg; opacity:0.6; font.pixelSize:10 }
        Text { text:root.publicIp; color:root.accent; font.family:"monospace"; font.pixelSize:14 }
       }
       ColumnLayout {
        Layout.fillWidth:true; Layout.preferredWidth:1; spacing:3
        Text { text:"SESSION TIME*"; color:root.fg; opacity:0.6; font.pixelSize:10 }
        Text { text:root.elapsed(); color:root.fg; font.family:"monospace"; font.pixelSize:14 }
       }
      }
      RowLayout {
       Layout.fillWidth:true
       Text { Layout.fillWidth:true; text:root.guardActive?"● IPv6 guard active":"○ IPv6 guard inactive"; color:root.guardActive?root.accent:root.fg; font.pixelSize:11; wrapMode:Text.Wrap }
       Text { text:!root.killKnown?"△ Guard unknown":root.killArmed?"● IPv4 guard armed":"△ IPv4 guard off"; color:root.fg; opacity:0.7; font.pixelSize:11 }
      }
     }
    }
    ColumnLayout {
     id: settingsPage; visible:false; Layout.fillWidth:true
     Text { text:"VPN username (password is in GNOME Keyring)"; color:Commons.Color.popups.text }
     VField { id:user; Layout.fillWidth:true; placeholderText:"VPN username" }
     C.ComboBox { id:protocol; model:["UDP","TCP"]; Layout.fillWidth:true }
     C.ComboBox { id:port; model:["1194","1195","443","444","53","54","80","81"]; Layout.fillWidth:true }
     RowLayout {
      Text { text:"Bar display"; color:root.fg; Layout.fillWidth:true }
      VButton { text:root.barMode; enabled:!root.busy; onClicked:root.launch("preferences",[root.sortMode,root.barMode==="text"?"flag":root.barMode==="flag"?"shield":"text"]) }
     }
     VButton { Layout.fillWidth:true; text:"Security & Privacy ›"; onClicked: { settingsPage.visible=false; securityPage.visible=true } }
     VButton { text:"Save settings"; enabled:!root.busy; onClicked:root.launch("settings",[user.text,protocol.currentText.toLowerCase(),port.currentText,JSON.stringify(root.config.favourites)]) }
    }
    ColumnLayout {
     id: securityPage; visible:false; Layout.fillWidth:true; spacing:8
     Text { text:"SECURITY & PRIVACY"; color:root.accent; font.bold:true; font.pixelSize:15 }
     Text { Layout.fillWidth:true; text:!root.killKnown?"IPv4 guard status unavailable":root.killArmed?"IPv4 guard armed":"IPv4 guard off"; color:root.fg; font.bold:true; wrapMode:Text.Wrap }
     Text { Layout.fillWidth:true; text:"Automatic arms before VPN activation and keeps protection during switching. Manual mode retains the session controls. Manual disconnect releases protection."; color:root.fg; opacity:0.8; wrapMode:Text.Wrap; font.pixelSize:12 }
     RowLayout {
      Layout.fillWidth:true
      VButton { Layout.fillWidth:true; text:root.config.kill_mode==="automatic"?"Manual":"● Manual"; enabled:!root.busy; onClicked:root.launch("kill_mode",["manual"]) }
      VButton { Layout.fillWidth:true; text:root.config.kill_mode==="automatic"?"● Automatic":"Automatic"; enabled:!root.busy; onClicked:root.launch("kill_mode",["automatic"]) }
     }
     VButton { Layout.fillWidth:true; text:"Arm current VPN session"; enabled:!root.busy && root.killKnown && !root.killArmed && root.connection==="connected"; onClicked:root.launch("arm",[]) }
     VButton { Layout.fillWidth:true; text:"Emergency recovery / disarm"; enabled:!root.busy; onClicked:root.launch("disarm",[]) }
     VButton { Layout.fillWidth:true; text:root.guardActive?"Disable IPv6 guard (allows IPv6)":"Enable IPv6 guard"; enabled:!root.busy && root.killKnown && !root.killArmed && root.connection==="disconnected"; onClicked:root.launch("ipv6",[root.guardActive?"disable":"enable"]) }
     VButton { Layout.fillWidth:true; text:"Run security diagnostics"; enabled:!root.busy; onClicked: { root.diagnosticText="Checking local routes and DNS…"; root.launch("diagnostics",[]) } }
     C.ScrollView {
      Layout.fillWidth:true; Layout.preferredHeight:160; visible:root.diagnosticText.length>0; clip:true
      contentWidth:availableWidth
      C.TextArea { text:root.diagnosticText; readOnly:true; wrapMode:TextEdit.Wrap; color:root.fg; font.pixelSize:11; background:Rectangle {color:root.surface; radius:8} }
     }
    }
    RowLayout {
     visible:!settingsPage.visible && !securityPage.visible; Layout.fillWidth:true
     VField { id:search; Layout.fillWidth:true; placeholderText:"⌕  Find a location…" }
     VButton { text:root.sortMode==="country"?"Country ▾":"City ▾"; enabled:!root.busy; onClicked:root.launch("preferences",[root.sortMode==="country"?"city":"country",root.barMode]) }
    }
    ListView {
     id: locations; visible:!settingsPage.visible && !securityPage.visible; Layout.fillWidth:true; Layout.preferredHeight:320; clip:true
     model: root.visibleServers()
     C.ScrollBar.vertical: C.ScrollBar {}
     spacing:2
     delegate: Item {
      id: entry
      required property var modelData
      required property int index
      property string groupName:root.sectionAt(index,locations.model)
      property bool firstInGroup:index===0 || groupName!==root.sectionAt(index-1,locations.model)
      width:ListView.view.width-12; height:38+(firstInGroup?24:0)
      Text { visible:entry.firstInGroup; text:entry.groupName; color:root.fg; opacity:0.65; font.pixelSize:10; font.letterSpacing:1; y:4 }
      Rectangle {
      anchors.left:parent.left; anchors.right:parent.right; anchors.bottom:parent.bottom; height:38; radius:8
      color: rowMouse.containsMouse || (root.activeServer() && root.activeServer().id===modelData.id) ? root.surface : "transparent"
      border.color: root.activeServer() && root.activeServer().id===modelData.id ? root.accent : "transparent"
      MouseArea { id:rowMouse; anchors.fill:parent; hoverEnabled:true; enabled:!root.busy; onClicked:root.selectServer(modelData) }
      RowLayout {
       anchors.fill:parent; anchors.margins:5; spacing:8
       Text { text:root.flag(modelData.country); font.pixelSize:20 }
       ColumnLayout {
        Layout.fillWidth:true; spacing:2
        Text { Layout.fillWidth:true; text:modelData.city; color:root.fg; font.pixelSize:13; font.bold:false; elide:Text.ElideRight }
        Text { Layout.fillWidth:true; text:modelData.country+"  ·  "+(modelData.type==="smartvpn"?"SmartVPN":"VPN"); color:root.fg; opacity:0.65; font.pixelSize:11; elide:Text.ElideRight }
       }
       C.Button { id: starButton; text:root.config.favourites.includes(modelData.id)?"★":"☆"; enabled:!root.busy; onClicked:root.saveFavourite(modelData); implicitWidth:32; implicitHeight:30
        contentItem: Text { text:starButton.text; color:root.config.favourites.includes(modelData.id)?"#e0b85c":root.fg; font.pixelSize:17; horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter }
        background: Rectangle { radius:5; color:starButton.hovered?root.surface:"transparent"; border.color:starButton.activeFocus?root.accent:"transparent" }
       }
       Text { text:root.activeServer() && root.activeServer().id===modelData.id?"✓":"›"; color:root.accent; font.pixelSize:18 }
      }
      }
     }
    }
    Text { Layout.fillWidth:true; text:root.message; color:Commons.Color.popups.text; wrapMode:Text.Wrap; visible:text.length>0 }
    Text { visible:root.connection==="connected"; text:"* Time since widget detected connection"; color:root.fg; opacity:0.6; font.pixelSize:9 }
    Text { text:"SMARTDNS PROXY   /   "+root.servers.length+" servers   /   v0.5.0-RC1"; color:Commons.Color.popups.text; font.pixelSize:10; opacity:0.6 }
   }
  }
 }
}
