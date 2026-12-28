import QtQuick
import "media/SessionModel.js" as Model
import "policy/HistoryQueue.js" as HistoryQueue

Item {
  id: root
  required property var service
  readonly property var privacy: service.prefs.privacy
  readonly property bool recording: privacy.historyEnabled && !service.locked
  readonly property bool local: privacy.historyScope === "local"
  readonly property var eligible: recording ? service.sessions.filter(row =>
    row.playing && row.title && row.track != null && !(privacy.excludeBrowsers && row.browser)
    && !privacy.excludedApplications.includes(row.app)) : []
  property var rows: []
  property var queue: []
  property bool failed: false
  property int generation: 0

  function enqueue(operation, extra) {
    const request = Object.assign({operation, days: privacy.retentionDays, generation}, extra || {})
    const next = HistoryQueue.add(queue, request)
    if (!next) { failed = true; return }
    queue = next
    pump()
  }
  function pump() {
    if (worker.request || !queue.length) return
    worker.start(queue[0])
    queue = queue.slice(1)
  }
  PrivateJob {
    id: worker
    onFinishedRequest: (input, result) => {
      root.failed = !Array.isArray(result)
      if (input?.generation === root.generation && root.local && root.recording && !root.failed)
        root.rows = result
      Qt.callLater(root.pump)
    }
  }
  function clear(app) {
    // An older read or append may still complete before deletion reaches disk.
    generation++
    rows = app ? rows.filter(r => r.app !== app) : []
    // Session scope can still have a file from an earlier choice.
    enqueue(app ? "remove" : "clear", {remove: app || ""})
  }
  function reset() {
    generation++
    rows = []
    queue = queue.filter(r => r.operation === "clear" || r.operation === "remove")
    if (local && recording) enqueue("read")
  }
  readonly property string policyKey: JSON.stringify([recording, local, privacy.retentionDays,
    privacy.excludeBrowsers, privacy.excludedApplications])
  onPolicyKeyChanged: Qt.callLater(reset)

  // Keep timers by live instance and track, independent of metadata updates.
  property var observed: ({})
  onEligibleChanged: Qt.callLater(check)
  Timer { id: wake; onTriggered: root.check() }
  function check() {
    const now = Date.now()
    const next = {}
    let due = Infinity
    for (const r of eligible) {
      const key = r.id + "/" + r.track
      const end = observed[key] ?? now + 30000
      next[key] = end
      if (end > now) due = Math.min(due, end)
      else if (end !== 0) {
        const item = {at: Math.floor(now / 60000) * 60, app: r.app,
          title: Model.truncate(r.title, 256), artist: Model.truncate(r.artist, 256)}
        if (local) enqueue("append", {add: item})
        else rows = rows.concat([item]).slice(-50)
        next[key] = 0
      }
    }
    // Pausing must not record the same playback again.
    for (const r of service.sessions) {
      const key = r.id + "/" + r.track
      if (observed[key] === 0) next[key] = 0
    }
    observed = next
    wake.stop()
    if (Number.isFinite(due)) { wake.interval = Math.max(1, due - now); wake.start() }
  }
}
