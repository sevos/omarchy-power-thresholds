.pragma library

// Power profile rules by battery level, kept as plain functions so they can be
// tested in Node and shared by the service and the bar widget.
//
// Rules: { base: { ac, battery }, below: { "<N>": { ac?, battery? } } }
// A threshold N (1-99) applies while the rounded battery level is below N; the
// lowest matching threshold wins. A threshold without a profile for a source
// takes it from the next higher threshold that has one, then from base.
// Bands are numbers: 0 is base, any other value is the threshold N.

var PROFILES = ["power-saver", "balanced", "performance"]
var SOURCES = ["ac", "battery"]

function isProfile(value) {
  return PROFILES.indexOf(String(value)) !== -1
}

function isThreshold(value) {
  var n = Number(value)
  return Number.isInteger(n) && n >= 1 && n <= 99 && String(n) === String(value)
}

// Parses rules JSON text; returns null when it is not usable at all. Invalid
// thresholds and profiles inside otherwise valid rules are dropped.
function parse(text) {
  var raw
  try {
    raw = JSON.parse(String(text || ""))
  } catch (e) {
    return null
  }
  return normalize(raw)
}

function normalize(raw) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null
  var base = raw.base
  if (!base || typeof base !== "object" || !isProfile(base.ac) || !isProfile(base.battery)) return null

  var below = {}
  var source = raw.below && typeof raw.below === "object" && !Array.isArray(raw.below) ? raw.below : {}
  for (var key in source) {
    if (!isThreshold(key)) continue
    var entry = source[key]
    if (!entry || typeof entry !== "object") continue
    var clean = {}
    for (var i = 0; i < SOURCES.length; i++)
      if (isProfile(entry[SOURCES[i]])) clean[SOURCES[i]] = entry[SOURCES[i]]
    if (Object.keys(clean).length > 0) below[key] = clean
  }
  return { base: { ac: base.ac, battery: base.battery }, below: below }
}

function serialize(rules) {
  var below = {}
  var keys = thresholds(rules)
  for (var i = 0; i < keys.length; i++) {
    var entry = rules.below[String(keys[i])]
    var clean = {}
    for (var j = 0; j < SOURCES.length; j++)
      if (entry[SOURCES[j]] !== undefined) clean[SOURCES[j]] = entry[SOURCES[j]]
    below[String(keys[i])] = clean
  }
  return JSON.stringify({ base: { ac: rules.base.ac, battery: rules.base.battery }, below: below }, null, 2) + "\n"
}

// Ascending threshold numbers.
function thresholds(rules) {
  if (!rules || !rules.below) return []
  return Object.keys(rules.below).map(Number).sort(function(a, b) { return a - b })
}

// The level as Omarchy rounds it, or -1 when unknown.
function levelOf(present, fraction) {
  var n = Number(fraction)
  if (!present || !isFinite(n) || n <= 0) return -1
  return Math.round(n * 100)
}

// The band for a level: the lowest threshold above it, 0 for base, or -1 when
// the level is unknown.
function bandFor(level, rules) {
  if (!rules || typeof level !== "number" || level < 0) return -1
  var keys = thresholds(rules)
  for (var i = 0; i < keys.length; i++)
    if (level < keys[i]) return keys[i]
  return 0
}

// Whether a band still exists in the rules.
function hasBand(rules, band) {
  return band === 0 || thresholds(rules).indexOf(band) !== -1
}

// The profile a source gets in a band, and the band that supplies it.
function resolve(rules, band, source) {
  var keys = thresholds(rules)
  for (var i = 0; i < keys.length; i++) {
    if (band === 0 || keys[i] < band) continue
    var entry = rules.below[String(keys[i])]
    if (entry[source] !== undefined) return { profile: entry[source], from: keys[i] }
  }
  return { profile: rules.base[source], from: 0 }
}

function profilesFor(rules, band) {
  return { ac: resolve(rules, band, "ac").profile, battery: resolve(rules, band, "battery").profile }
}

function copy(rules) {
  return normalize(JSON.parse(JSON.stringify(rules)))
}

// Rules with a profile picked by hand while in a band: the rule that supplied
// the source's profile there takes the pick. Returns null when nothing changes.
function withPick(rules, band, source, profile) {
  if (!rules || SOURCES.indexOf(source) === -1 || !isProfile(profile) || !hasBand(rules, band)) return null
  var supplier = resolve(rules, band, source)
  if (supplier.profile === profile) return null
  var next = copy(rules)
  if (supplier.from === 0) next.base[source] = profile
  else next.below[String(supplier.from)][source] = profile
  return next
}

// Table rows from the highest band down, each with its level range and the
// profiles it resolves to.
function rows(rules, currentBand) {
  if (!rules) return []
  var keys = thresholds(rules)
  var out = []
  var bands = [0].concat(keys.slice().reverse())
  for (var i = 0; i < bands.length; i++) {
    var band = bands[i]
    var lowerIndex = band === 0 ? keys.length - 1 : keys.indexOf(band) - 1
    var from = lowerIndex >= 0 ? keys[lowerIndex] : 0
    var to = band === 0 ? 100 : band - 1
    var profiles = profilesFor(rules, band)
    out.push({ band: band, from: from, to: to, ac: profiles.ac, battery: profiles.battery, current: band === currentBand })
  }
  return out
}

function profileIcon(name) {
  if (name === "power-saver") return "\u{F032A}"
  if (name === "balanced") return "\u{F029A}"
  if (name === "performance") return "\u{F04C5}"
  return "\u{F0084}"
}
