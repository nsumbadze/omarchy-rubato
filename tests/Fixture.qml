import QtQuick

QtObject {
  property string dbusName: "org.mpris.MediaPlayer2.fixture"
  property string desktopEntry: "fixture"
  property string identity: "Fixture"
  property string trackArtUrl: ""
  property string trackArtist: "Artist"
  property string trackTitle: "<img src='invalid'>"
  property int playbackState: 1
  property int uniqueId: 1
  property string trackAlbum: "Rubato"
  property bool canPlay: true
  property bool canPause: true
  property bool volumeSupported: true
  property real volume: 0.65
  property bool refuse: false
  property int playCalls: 0
  property int pauseCalls: 0
  function play() { playCalls++; if (!refuse) playbackState = 1 }
  function pause() { pauseCalls++; if (!refuse) playbackState = 2 }
  property bool canControl: true
  property bool canTogglePlaying: true
  property bool canGoNext: true
  property bool canGoPrevious: true
  property bool canSeek: true
  property bool shuffleSupported: true
  property bool shuffle: false
  property bool loopSupported: true
  property int loopState: 0
  property bool lengthSupported: true
  property bool positionSupported: true
  property real length: 243
  property real position: 86
  property int toggleCalls: 0
  function togglePlaying() { toggleCalls++; playbackState = playbackState === 1 ? 2 : 1 }
  function next() { uniqueId++ }
  function previous() { uniqueId-- }
}
