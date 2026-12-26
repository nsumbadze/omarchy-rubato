pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import QtQuick.Effects
import qs.Commons

// An original equalizer tile. Never pass player-provided artwork URLs to Qt.
Rectangle {
  id: tile
  required property var artwork
  readonly property string source: artwork?.image ?? ""
  property bool motion: true
  // The bar's disc layout shows the cover as a record, not as a small tile.
  property bool circle: false
  // Degrees for the cover image to turn. The mask stays still: rotating an
  // already-masked layer resamples its antialiased edge every frame, and the
  // circle's rim crawls and stair-steps.
  property real angle: 0
  property color accent: Commons.Color.accent
  readonly property bool ready: coverImage.status === Image.Ready
  readonly property real aspect: ready && coverImage.sourceSize.height > 0
    ? coverImage.sourceSize.width / coverImage.sourceSize.height : 1
  // Qt can reload the image while walking the item tree for a scale change.
  // Defer creating or removing the mask layers until that walk finishes.
  property bool rounded
  Binding on rounded {
    delayed: true
    value: tile.ready && tile.radius > 0 && tile.visible && tile.GraphicsInfo.api !== GraphicsInfo.Software
  }
  // A layer rasterizes at logical pixels unless told otherwise, and a 20px
  // circle drawn that way stair-steps on a scaled display. Both the mask and
  // the masked image are rendered at device resolution instead.
  readonly property size texture: Qt.size(Math.ceil(width * Screen.devicePixelRatio),
    Math.ceil(height * Screen.devicePixelRatio))
  Rectangle {
    id: mask
    anchors.fill: parent
    visible: false
    antialiasing: true
    layer.enabled: tile.rounded
    layer.textureSize: tile.texture
    layer.smooth: true
    radius: tile.radius
    color: "white"
  }
  // A static frame owns the mask; the cover turns inside it. Rotating the
  // masked layer instead would resample its antialiased rim every frame and
  // make the circle crawl.
  Item {
    id: frame
    anchors.fill: parent
    layer.enabled: tile.rounded
    layer.textureSize: tile.texture
    layer.smooth: true
    layer.effect: MultiEffect {
      // The same cut the shell's own round avatar uses: everything below half
      // coverage is dropped, everything above kept, with the mask's own
      // antialiased rim as the transition.
      maskEnabled: true
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
      maskSource: mask
    }
    Image {
      id: coverImage
      // The helper limits both dimensions to 512px. The panel gives landscape
      // covers a tile with their own ratio. Small square tiles crop to fill.
      anchors.fill: parent
      // The square covers its own incircle at every angle, so the mask never
      // reveals a gap behind the turn.
      rotation: tile.angle
      source: tile.source
      asynchronous: true
      onStatusChanged: {
        if (status !== Image.Ready && status !== Image.Error) return
        const owner = tile.artwork
        if (!owner || !tile.source) return
        const ticket = owner.generation
        const path = tile.source
        const ok = status === Image.Ready
        Qt.callLater(function() { owner?.reportDecode(ticket, path, ok) })
      }
      cache: false
      mipmap: true
      fillMode: Image.PreserveAspectCrop
      opacity: tile.ready ? 1 : 0
      // Enabled without waiting for `ready`: the value it animates is the one
      // `ready` flips, and a Behavior armed by the same change never runs.
      Behavior on opacity {
        enabled: tile.motion && tile.visible
        NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
      }
    }
  }
  radius: circle ? width / 2 : width * 0.12
  color: "transparent"

  Rectangle {
    anchors.fill: parent
    radius: tile.radius
    // A rounded Rectangle is aliased unless it asks for smoothing, which a
    // 20px circle shows at once.
    antialiasing: true
    visible: !tile.ready
    color: Qt.alpha(tile.accent,0.16)
    Glyph {
      // On a wide banner the mark moves right, clear of the title.
      x: tile.width > tile.height*1.6 ? tile.width-width-tile.height*0.2 : (tile.width-width)/2
      y: tile.width > tile.height*1.6 ? tile.height*0.16 : (tile.height-height)/2
      // The tile itself stays put; on the disc the mark turns instead, so a
      // track with no cover still reads as playing.
      rotation: tile.angle
      width: Math.min(parent.width,parent.height) * 0.52; height: width; name: "wave"; ink: tile.accent }
  }
  Rectangle {
    anchors.fill: parent
    radius: tile.radius
    antialiasing: true
    color: "transparent"
    border.width: tile.width > 30 ? 1 : 0
    border.color: "#14ffffff"
  }
}
