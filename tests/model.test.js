const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const test = require("node:test")
const vm = require("node:vm")

const source = fs
  .readFileSync(path.join(__dirname, "..", "Model.js"), "utf8")
  .replace(/^\.pragma library\s*/, "")
const model = { console, isFinite, JSON, Math, Number, String, Array, RegExp }
vm.createContext(model)
vm.runInContext(source, model, { filename: "Model.js" })

test("normalizes RGB values without accepting command text", () => {
  assert.equal(model.normalizeColor("#00ffAA", "FF0000"), "00FFAA")
  assert.equal(model.normalizeColor("red; reboot", "112233"), "112233")
})

test("recognizes only confirmed Aura interfaces", () => {
  const devices = model.parseDevices([
    "/dev/hidraw0      keyboard    [Aura/0x5d confirmed]",
    "/dev/hidraw1      keyboard    [no Aura report]",
    "/dev/hidraw5      lightbar    [Aura/0x5d confirmed]"
  ].join("\n"))
  assert.equal(devices.keyboard, true)
  assert.equal(devices.lightbar, true)
  assert.equal(devices.permissionDenied, false)
})

test("repairs fan curves to strict temperature and monotonic PWM invariants", () => {
  const curve = model.normalizeCurve([
    { temp: 60, pwm: 80 },
    { temp: 50, pwm: 20 },
    { temp: 50, pwm: 10 },
    { temp: 120, pwm: 300 }
  ])
  assert.equal(curve.length, 8)
  assert.equal(model.curveValid(curve), true)
  for (let index = 1; index < curve.length; index++) {
    assert.ok(curve[index].temp > curve[index - 1].temp)
    assert.ok(curve[index].pwm >= curve[index - 1].pwm)
  }
})

test("mirrors the z13ctl 1.3 high-TDP interpolated fan floor", () => {
  assert.equal(model.fanFloorPwmAt(20), 127)
  assert.equal(model.fanFloorPwmAt(40), 127)
  assert.equal(model.fanFloorPwmAt(55), 152)
  assert.equal(model.fanFloorPwmAt(80), 255)
  assert.equal(model.fanFloorPwmAt(100), 255)
})

test("raises every high-TDP curve point to the required floor", () => {
  const sourceCurve = [
    { temp: 35, pwm: 0 },
    { temp: 45, pwm: 25 },
    { temp: 50, pwm: 50 },
    { temp: 60, pwm: 80 },
    { temp: 70, pwm: 120 },
    { temp: 80, pwm: 170 },
    { temp: 90, pwm: 220 },
    { temp: 100, pwm: 255 }
  ]
  const floored = model.applyFanFloor(sourceCurve)
  assert.equal(model.curveValid(floored), true)
  for (const point of floored)
    assert.ok(point.pwm >= model.fanFloorPwmAt(point.temp))
})

test("serializes an exact eight-point fan curve", () => {
  const curve = model.normalizeCurve([])
  const serialized = model.curveString(curve)
  assert.equal(serialized.split(",").length, 8)
  assert.match(serialized, /^\d+:\d+(,\d+:\d+){7}$/)
})

test("builds profile choices without duplicating firmware profiles", () => {
  const options = model.profileOptions([
    { name: "custom" },
    { name: "battery-uv" },
    { name: "balanced" }
  ], true)
  assert.deepEqual(
    Array.from(options, option => option.value),
    ["", "quiet", "balanced", "performance", "custom", "battery-uv"]
  )
})

test("defines battery-oriented presets below firmware quiet power", () => {
  assert.deepEqual(
    { ...model.powerPreset("eco") },
    { profile: "eco-15w", pl1: 15, pl2: 15, pl3: 15 }
  )
  assert.deepEqual(
    { ...model.powerPreset("daily") },
    { profile: "daily-40w", pl1: 40, pl2: 40, pl3: 40 }
  )
  assert.equal(model.powerPreset("performance").stock, true)
  assert.equal(model.powerPreset("unknown"), null)
  assert.equal(model.powerPresetForProfile("eco-15w").pl1, 15)
  assert.equal(model.powerPresetForProfile("daily-40w").pl1, 40)
  assert.equal(model.powerPresetForProfile("unknown"), null)
})
