// Run: node --test tests/
import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import assert from "node:assert/strict"
import test from "node:test"

// Model.js is a QML JavaScript library; drop the pragma and expose its functions.
const source = readFileSync(fileURLToPath(new URL("../Model.js", import.meta.url)), "utf8")
  .replace(".pragma library", "")
const M = new Function(`${source}; return { parse, normalize, serialize, thresholds, levelOf, bandFor, hasBand, resolve, profilesFor, withPick, rows }`)()

const rules = M.normalize({
  base: { ac: "performance", battery: "balanced" },
  below: { "50": { ac: "balanced", battery: "power-saver" }, "20": { battery: "power-saver" }, "10": { ac: "power-saver" } }
})

test("level is rounded like Omarchy and unknown without a battery", () => {
  assert.equal(M.levelOf(true, 0.495), 50)
  assert.equal(M.levelOf(true, 0.494), 49)
  assert.equal(M.levelOf(false, 0.5), -1)
  assert.equal(M.levelOf(true, 0), -1)
  assert.equal(M.levelOf(true, NaN), -1)
})

test("the lowest threshold above the level wins, and a level at a threshold is above it", () => {
  assert.equal(M.bandFor(100, rules), 0)
  assert.equal(M.bandFor(50, rules), 0)
  assert.equal(M.bandFor(49, rules), 50)
  assert.equal(M.bandFor(20, rules), 50)
  assert.equal(M.bandFor(19, rules), 20)
  assert.equal(M.bandFor(9, rules), 10)
  assert.equal(M.bandFor(-1, rules), -1)
  assert.equal(M.bandFor(30, null), -1)
})

test("a source missing from a threshold comes from the next higher one, then base", () => {
  assert.deepEqual(M.profilesFor(rules, 0), { ac: "performance", battery: "balanced" })
  assert.deepEqual(M.profilesFor(rules, 50), { ac: "balanced", battery: "power-saver" })
  assert.deepEqual(M.profilesFor(rules, 20), { ac: "balanced", battery: "power-saver" })
  assert.deepEqual(M.profilesFor(rules, 10), { ac: "power-saver", battery: "power-saver" })
  assert.deepEqual(M.resolve(rules, 20, "ac"), { profile: "balanced", from: 50 })
})

test("without thresholds everything is base", () => {
  const plain = M.normalize({ base: { ac: "performance", battery: "balanced" } })
  assert.equal(M.bandFor(5, plain), 0)
  assert.deepEqual(M.profilesFor(plain, 0), { ac: "performance", battery: "balanced" })
})

test("invalid rules are rejected and invalid entries dropped", () => {
  assert.equal(M.parse("not json"), null)
  assert.equal(M.parse("[]"), null)
  assert.equal(M.parse('{"base":{"ac":"turbo","battery":"balanced"}}'), null)
  const cleaned = M.normalize({
    base: { ac: "performance", battery: "balanced" },
    below: { "0": { ac: "balanced" }, "100": { ac: "balanced" }, "05": { ac: "balanced" }, "x": {}, "30": { ac: "turbo" }, "40": { battery: "power-saver", ac: "turbo" } }
  })
  assert.deepEqual(cleaned.below, { "40": { battery: "power-saver" } })
})

test("a pick goes to the rule that supplied the profile", () => {
  const atBase = M.withPick(rules, 0, "ac", "balanced")
  assert.equal(atBase.base.ac, "balanced")
  assert.equal(rules.base.ac, "performance", "the original rules are not changed")

  const inherited = M.withPick(rules, 20, "ac", "performance")
  assert.equal(inherited.below["50"].ac, "performance")
  assert.equal(inherited.below["20"].ac, undefined)

  const own = M.withPick(rules, 10, "ac", "balanced")
  assert.equal(own.below["10"].ac, "balanced")
})

test("a pick that changes nothing, or into a removed band, returns null", () => {
  assert.equal(M.withPick(rules, 50, "battery", "power-saver"), null)
  assert.equal(M.withPick(rules, 30, "ac", "balanced"), null)
  assert.equal(M.withPick(rules, 50, "ac", "turbo"), null)
  assert.equal(M.withPick(rules, 50, "dock", "balanced"), null)
})

test("rows list ranges from the top band down and mark the current one", () => {
  const table = M.rows(rules, 20)
  assert.deepEqual(table.map(r => [r.band, r.from, r.to, r.ac, r.battery, r.current]), [
    [0, 50, 100, "performance", "balanced", false],
    [50, 20, 49, "balanced", "power-saver", false],
    [20, 10, 19, "balanced", "power-saver", true],
    [10, 0, 9, "power-saver", "power-saver", false]
  ])
})

test("serialize round-trips and orders thresholds", () => {
  const text = M.serialize(rules)
  assert.deepEqual(M.parse(text), rules)
  assert.deepEqual(Object.keys(JSON.parse(text).below), ["10", "20", "50"])
})
