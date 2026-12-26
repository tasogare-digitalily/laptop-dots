// Peek: a small live copy of a window, for keeping an eye on a video from another workspace.
// SUPER + Y runs toggle.sh, which starts this or asks it to leave. It quits once it has slid
// away, so it costs nothing while closed.
//
//   drag           move it; it slides in and out on whichever side it was left
//   drag a corner  resize, as does scrolling
//   right click    show the next window
//   double click   go to the window
//
// A browser doesn't draw a tab in the background. Firefox can pop its video out by itself then
// (Settings, "Keep playing videos in Picture-in-Picture when switching tabs"), and when its
// window is out of sight (about:config, media.videocontrols.picture-in-picture.
// enable-when-occluded.enabled). hyprland.lua keeps the popped out window hidden and it's
// shown here instead, until the tab is back.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Quickshell.Widgets

ShellRoot {
  id: root

  property bool open: false
  property Toplevel target: null
  readonly property var windows: ToplevelManager.toplevels.values.filter(w => w.appId !== "xwaylandvideobridge")

  // Firefox's popped out video
  readonly property Toplevel popout: windows.find(w => w.title === "Picture-in-Picture") ?? null
  onPopoutChanged: if (popout && open) show(popout)

  // Firefox takes itself to be in sight for as long as it's being copied. So when its workspace
  // is left while it's shown here, the picture stands still a moment, for it to pop the video out.
  readonly property bool firefoxLeft: target !== null && target !== popout && target.appId === "firefox"
    && Hyprland.toplevels.values.find(h => h.wayland === target)?.workspace?.active === false
  onFirefoxLeftChanged: { if (firefoxLeft && open) hold.restart(); else hold.stop() }
  Timer { id: hold; interval: 4000 }

  // The window of what's playing. Not Spotify, there's nothing to see.
  function playing() {
    if (popout) return popout
    for (const p of Mpris.players.values) {
      if (!p.isPlaying || p.desktopEntry.toLowerCase() === "spotify" || p.identity === "Spotify") continue
      const app = (p.desktopEntry || p.identity).toLowerCase()
      const byTitle = p.trackTitle ? windows.find(w => w.title.includes(p.trackTitle)) : null
      const found = byTitle ?? windows.find(w => app && w.appId.toLowerCase().includes(app))
      if (found) return found
    }
    return null
  }

  // or what was shown last, or whatever has focus
  function other() {
    return windows.find(w => w.appId === saved.app) ?? ToplevelManager.activeToplevel ?? windows[0] ?? null
  }

  function show(w) {
    target = w
    if (w) { saved.app = w.appId; saveSoon.restart() }
  }

  function next() {
    if (windows.length) show(windows[(windows.indexOf(target) + 1) % windows.length])
  }

  function leave() {
    if (open) open = false
    else Qt.quit()
  }

  // its window was closed: the video may be back in its tab
  onTargetChanged: if (!target && open) Qt.callLater(() => {
    if (target) return
    const video = playing()
    if (video) show(video)
    else leave()
  })

  function visit() {
    const w = target === popout ? windows.find(w => w !== popout && w.appId === popout.appId) : target
    if (w) w.activate()
  }

  // The lists of windows and players fill in just after the start, so give a video a moment to turn up.
  Timer {
    property int tries: 0
    interval: 50; repeat: true; running: true
    onTriggered: {
      const video = root.playing()
      if (!video && ++tries < 10) return
      stop()
      root.show(video ?? root.other())
      if (!root.target) Qt.quit()
    }
  }

  IpcHandler {
    target: "peek"
    function toggle(): void { if (root.open) root.leave(); else root.open = true }
    function next(): void { root.next() }
  }

  // one write at a time, or the last of a quick few is lost
  Timer { id: saveSoon; interval: 150; onTriggered: stateFile.writeAdapter() }

  FileView {
    id: stateFile
    path: Quickshell.env("HOME") + "/.local/state/peek.json"
    blockLoading: true
    printErrors: false
    JsonAdapter {
      id: saved
      property real x: -1 // of the middle, as a part of the screen, so another screen works too
      property real y: 0.8
      property real width: 440
      property string app: ""
    }
  }

  FileView { // written by Noctalia from the wallpaper, see noctalia/config.toml
    path: Quickshell.env("HOME") + "/.cache/peek/colors.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    JsonAdapter {
      id: colors
      property string surface: "#1c1c1c"
      property string text: "#eeeeee"
      property string accent: "#8ab4f8"
    }
  }

  PanelWindow {
    id: panel
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay // above fullscreen windows
    WlrLayershell.namespace: "peek"
    color: "transparent"
    mask: Region { item: frame } // clicks go through everywhere else

    Item {
      id: frame
      readonly property real ratio: view.hasContent && view.sourceSize.width > 0 ? view.sourceSize.height / view.sourceSize.width : 0.6
      readonly property bool onRight: spotX + width / 2 > panel.width / 2
      property real spotX: 0 // where it rests
      property real spotY: 0
      property real size: 440 // its width, before narrow
      property real slide: root.open ? 0 : 1 // 1 is off the screen

      readonly property real narrow: Math.min(1, 0.65 / ratio) // for tall windows
      width: Math.round(size * narrow)
      height: Math.round(width * ratio)
      x: Math.round(spotX + slide * (onRight ? panel.width - spotX + 8 : -spotX - width - 8))
      y: Math.round(spotY)

      Behavior on slide {
        enabled: frame.placed
        NumberAnimation {
          duration: 320
          easing.type: root.open ? Easing.OutCubic : Easing.InCubic
          onRunningChanged: if (!running && !root.open) Qt.quit()
        }
      }

      property bool placed: false
      function keepOnScreen() {
        spotX = Math.max(8, Math.min(panel.width - width - 8, spotX))
        spotY = Math.max(8, Math.min(panel.height - height - 8, spotY))
      }
      function place() {
        size = saved.width
        spotX = (saved.x < 0 ? 1 : saved.x) * panel.width - width / 2
        spotY = saved.y * panel.height - height / 2
        keepOnScreen()
      }
      function remember() {
        saved.width = Math.round(size)
        saved.x = (spotX + width / 2) / panel.width
        saved.y = (spotY + height / 2) / panel.height
        saveSoon.restart()
      }
      onHeightChanged: if (placed) keepOnScreen()

      // waits for the first picture, so it slides in already filled and the right shape
      function start() {
        if (placed || !view.hasContent || panel.width < 100) return
        place()
        placed = true
        root.open = true
      }

      ClippingRectangle {
        anchors.fill: parent
        radius: 10
        color: colors.surface
        border { width: 2; color: hover.hovered ? colors.accent : Qt.alpha(colors.accent, 0.45) }

        ScreencopyView {
          id: view
          anchors.fill: parent
          live: !hold.running
          captureSource: root.target
          onHasContentChanged: frame.start()
        }
        // a window that has only just opened can't be copied yet, and it won't try again by itself
        Timer {
          interval: 200; repeat: true
          running: root.target && !view.hasContent
          onTriggered: { view.captureSource = null; view.captureSource = Qt.binding(() => root.target) }
        }

        Rectangle { // what it is, while the pointer is on it
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
          height: 26
          color: Qt.alpha(colors.surface, 0.85)
          opacity: hover.hovered && !mouse.moving ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 120 } }
          Text {
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: root.target?.title ?? ""
            color: colors.text
            font { family: "CozetteVector"; pixelSize: 13 }
          }
        }
      }

      HoverHandler { id: hover }

      MouseArea {
        id: mouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: moving ? Qt.ClosedHandCursor
          : corner.x * corner.y > 0 ? Qt.SizeFDiagCursor
          : corner.x * corner.y < 0 ? Qt.SizeBDiagCursor : Qt.ArrowCursor
        property bool moving: false
        property point grab
        property point corner: Qt.point(0, 0) // the one the pointer is at: -1 or 1 each way, or 0, 0
        property point fixed // the opposite one, which stays where it is

        function cornerAt(x, y) {
          const size = 28
          const h = x < size ? -1 : x > width - size ? 1 : 0, v = y < size ? -1 : y > height - size ? 1 : 0
          return h && v ? Qt.point(h, v) : Qt.point(0, 0)
        }
        function resize(p) {
          // whichever way the pointer went further
          const wide = Math.max((p.x - fixed.x) * corner.x, (p.y - fixed.y) * corner.y / frame.ratio)
          const room = Math.min(corner.x > 0 ? panel.width - 8 - fixed.x : fixed.x - 8,
            (corner.y > 0 ? panel.height - 8 - fixed.y : fixed.y - 8) / frame.ratio)
          frame.size = Math.max(200, Math.min(room, wide)) / frame.narrow
          frame.spotX = corner.x > 0 ? fixed.x : fixed.x - frame.width
          frame.spotY = corner.y > 0 ? fixed.y : fixed.y - frame.height
        }

        onPressed: e => {
          grab = Qt.point(e.x, e.y)
          corner = cornerAt(e.x, e.y)
          fixed = Qt.point(frame.spotX + (corner.x > 0 ? 0 : frame.width), frame.spotY + (corner.y > 0 ? 0 : frame.height))
        }
        onPositionChanged: e => {
          if (!(pressedButtons & Qt.LeftButton)) { corner = cornerAt(e.x, e.y); return }
          if (corner.x) { resize(mapToItem(panel.contentItem, e.x, e.y)); return }
          if (!moving && Math.abs(e.x - grab.x) + Math.abs(e.y - grab.y) < 6) return
          moving = true
          const p = mapToItem(panel.contentItem, e.x, e.y)
          frame.spotX = p.x - grab.x
          frame.spotY = p.y - grab.y
          frame.keepOnScreen()
        }
        onReleased: { if (moving || corner.x) frame.remember(); moving = false }
        onClicked: e => { if (e.button === Qt.RightButton) root.next() }
        onDoubleClicked: e => { if (e.button === Qt.LeftButton) root.visit() }
        onWheel: e => {
          const middleX = frame.spotX + frame.width / 2, middleY = frame.spotY + frame.height / 2
          frame.size = Math.max(200, Math.min(panel.width * 0.8, frame.size * Math.pow(1.08, e.angleDelta.y / 120)))
          frame.spotX = middleX - frame.width / 2
          frame.spotY = middleY - frame.height / 2
          frame.keepOnScreen()
          frame.remember()
        }
      }
    }
  }

  // nothing to show after all
  Timer { interval: 3000; running: true; onTriggered: if (!frame.placed) Qt.quit() }
}
