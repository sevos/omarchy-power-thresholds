import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import "Model.js" as Model

// Keeps Omarchy's saved AC and battery profiles on the ones the rules give for
// the battery's level. Omarchy's own battery service applies them on plug and
// unplug, its login autodetect on login, and its menu and panel picks still
// land in the same files; this only rewrites them when the band changes, and
// copies a pick back into the rule it came from.
//
// Nothing here polls: the band follows UPower's percentage signal, and the
// rules and saved profiles are watched files. A process runs only to apply a
// profile after a band change.
Item {
  id: root

  property var shell: null
  property string omarchyPath: ""

  readonly property string home: Quickshell.env("HOME")
  readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"
  readonly property string rulesPath: configHome + "/power-thresholds/rules.json"
  readonly property string bandPath: stateHome + "/power-thresholds/band"
  readonly property string profilesDir: stateHome + "/omarchy/powerprofiles"

  readonly property var device: UPower.displayDevice
  readonly property int level: Model.levelOf(!!device && device.isPresent, device ? device.percentage : 0)

  readonly property string rulesText: rulesFile.text.trim()
  readonly property var rules: Model.parse(rulesText)
  readonly property bool rulesInvalid: rulesText !== "" && rules === null
  readonly property int band: Model.bandFor(level, rules)
  readonly property var tableRows: Model.rows(rules, band)
  readonly property bool hasThresholds: Model.thresholds(rules).length > 0

  readonly property string acText: acFile.text.trim()
  readonly property string batteryText: batteryFile.text.trim()
  readonly property string bandText: bandFile.text.trim()

  // The saved profiles as last seen or written here, so a change made by
  // anyone else reads as a pick
  property var synced: ({ ac: "", battery: "" })
  property bool started: false
  property bool reportedInvalid: false
  property bool applyPending: false

  onLevelChanged: schedule()
  onRulesTextChanged: schedule()
  onAcTextChanged: schedule()
  onBatteryTextChanged: schedule()

  function schedule() {
    if (started) Qt.callLater(reconcile)
  }

  function savedProfile(source) {
    return source === "ac" ? acText : batteryText
  }

  function reconcile() {
    if (rulesText === "") {
      createRules()
      return
    }
    if (!rules) {
      if (!reportedInvalid) console.warn("[power-thresholds] ignoring invalid rules in " + rulesPath)
      reportedInvalid = true
      return
    }
    reportedInvalid = false

    var marker = parseInt(bandText, 10)
    if (isNaN(marker)) marker = 0

    // A saved profile changed since it was synced: a pick from the menu, the
    // panel or `omarchy powerprofiles set`. It belongs to the band the files
    // were written for, so it goes into the rule that supplied that profile.
    var current = rules
    if (Model.hasBand(current, marker)) {
      var sources = ["ac", "battery"]
      for (var i = 0; i < sources.length; i++) {
        var value = savedProfile(sources[i])
        if (value === "" || value === synced[sources[i]]) continue
        var next = Model.withPick(current, marker, sources[i], value)
        if (next) {
          console.log("[power-thresholds] " + sources[i] + " " + value + " picked in band " + marker)
          current = next
        }
      }
    }
    synced = { ac: acText, battery: batteryText }
    if (current !== rules) write(rulesWriter, rulesFile, Model.serialize(current))

    var target = Model.bandFor(level, current)
    if (target < 0) return

    var desired = Model.profilesFor(current, target)
    var changed = false
    if (acText !== desired.ac) {
      write(acWriter, acFile, desired.ac + "\n")
      changed = true
    }
    if (batteryText !== desired.battery) {
      write(batteryWriter, batteryFile, desired.battery + "\n")
      changed = true
    }
    if (bandText !== String(target)) write(bandWriter, bandFile, String(target) + "\n")
    synced = { ac: desired.ac, battery: desired.battery }

    if (changed) {
      console.log("[power-thresholds] battery " + level + "%, band " + target + ": ac " + desired.ac + ", battery " + desired.battery)
      apply()
    }
  }

  // Starts from Omarchy's saved profiles with no thresholds, so nothing
  // changes until a threshold is added
  function createRules() {
    var base = {
      ac: Model.isProfile(acText) ? acText : "performance",
      battery: Model.isProfile(batteryText) ? batteryText : "balanced"
    }
    write(rulesWriter, rulesFile, Model.serialize({ base: base, below: {} }))
  }

  // Written synchronously and read back at once: a WatchedFile whose file did
  // not exist when it started is not watched until it reads the file again
  function write(writer, watched, text) {
    writer.setText(text)
    watched.reread()
  }

  function apply() {
    if (applyProcess.running) {
      applyPending = true
      return
    }
    applyProcess.running = true
  }

  Process {
    id: applyProcess
    command: ["omarchy-powerprofiles-set", "autodetect"]
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("[power-thresholds] omarchy-powerprofiles-set exited with " + exitCode)
      if (root.applyPending) {
        root.applyPending = false
        Qt.callLater(root.apply)
      }
    }
  }

  WatchedFile { id: rulesFile; path: root.rulesPath }
  WatchedFile { id: bandFile; path: root.bandPath }
  WatchedFile { id: acFile; path: root.profilesDir + "/ac" }
  WatchedFile { id: batteryFile; path: root.profilesDir + "/battery" }

  FileView { id: rulesWriter; path: root.rulesPath; preload: false; atomicWrites: true; blockWrites: true }
  FileView { id: bandWriter; path: root.bandPath; preload: false; atomicWrites: true; blockWrites: true }
  FileView { id: acWriter; path: root.profilesDir + "/ac"; preload: false; atomicWrites: true; blockWrites: true }
  FileView { id: batteryWriter; path: root.profilesDir + "/battery"; preload: false; atomicWrites: true; blockWrites: true }

  Component.onCompleted: {
    // The rules decide at start: whatever the files hold now is not a pick
    synced = { ac: acText, battery: batteryText }
    started = true
    reconcile()
  }
}
