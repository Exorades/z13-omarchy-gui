.pragma library

var stockProfiles = ["quiet", "balanced", "performance"]
var powerPresets = {
  eco: { profile: "eco-15w", pl1: 15, pl2: 15, pl3: 15 },
  daily: { profile: "daily-40w", pl1: 40, pl2: 40, pl3: 40 },
  performance: { profile: "performance", stock: true }
}
var lightingModes = ["static", "breathe", "cycle", "rainbow", "strobe"]
var lightingSpeeds = ["slow", "normal", "fast"]
var colorPresets = [
  { name: "Red", value: "FF0000" },
  { name: "Orange", value: "FF8000" },
  { name: "Gold", value: "FFD700" },
  { name: "Green", value: "00FF00" },
  { name: "Cyan", value: "00FFFF" },
  { name: "Blue", value: "0000FF" },
  { name: "Purple", value: "8000FF" },
  { name: "Pink", value: "FF1493" },
  { name: "White", value: "FFFFFF" }
]

var highTdpFanFloor = [
  { temp: 30, pwm: 127 },
  { temp: 40, pwm: 127 },
  { temp: 50, pwm: 140 },
  { temp: 60, pwm: 165 },
  { temp: 65, pwm: 190 },
  { temp: 70, pwm: 215 },
  { temp: 75, pwm: 235 },
  { temp: 80, pwm: 255 }
]

function parseJson(value, fallback) {
  try {
    var parsed = JSON.parse(String(value || ""))
    return parsed === null || parsed === undefined ? fallback : parsed
  } catch (_) {
    return fallback
  }
}

function powerPreset(value) {
  var key = String(value || "").toLowerCase()
  return powerPresets[key] || null
}

function powerPresetForProfile(profile) {
  var name = String(profile || "")
  for (var key in powerPresets) {
    if (powerPresets[key].profile === name) return powerPresets[key]
  }
  return null
}

function clampInt(value, minimum, maximum, fallback) {
  var parsed = Number(value)
  if (!isFinite(parsed)) parsed = fallback
  parsed = Math.round(parsed)
  return Math.max(minimum, Math.min(maximum, parsed))
}

function title(value) {
  var text = String(value || "")
  if (text === "") return "Unknown"
  return text.charAt(0).toUpperCase() + text.slice(1)
}

function profileLabel(value) {
  var profile = String(value || "")
  if (profile === "quiet") return "Quiet"
  if (profile === "balanced") return "Balanced"
  if (profile === "performance") return "Performance"
  if (profile === "custom") return "Custom"
  if (profile === "eco-15w") return "Eco · 15 W"
  if (profile === "daily-40w") return "Daily · 40 W"
  return profile === "" ? "Unknown" : profile
}

function profileIcon(value) {
  var profile = String(value || "")
  if (profile === "quiet") return "󰌪"
  if (profile === "balanced") return "󰾆"
  if (profile === "performance") return "󰓅"
  if (profile !== "") return "󰒓"
  return "󰋼"
}

function brightnessLabel(value) {
  var level = clampInt(value, 0, 3, 3)
  return ["Off", "Low", "Medium", "High"][level]
}

function normalizeColor(value, fallback) {
  var raw = String(value || "").trim().replace(/^#/, "").toUpperCase()
  if (/^[0-9A-F]{6}$/.test(raw)) return raw
  return fallback || "FF0000"
}

function normalizeMode(value) {
  var mode = String(value || "").toLowerCase()
  return lightingModes.indexOf(mode) >= 0 ? mode : "static"
}

function normalizeSpeed(value) {
  var speed = String(value || "").toLowerCase()
  return lightingSpeeds.indexOf(speed) >= 0 ? speed : "normal"
}

function modeUsesColor(mode) {
  var value = normalizeMode(mode)
  return value === "static" || value === "breathe" || value === "strobe"
}

function modeUsesColor2(mode) {
  return normalizeMode(mode) === "breathe"
}

function modeUsesSpeed(mode) {
  return normalizeMode(mode) !== "static"
}

function parseDevices(raw) {
  var text = String(raw || "")
  return {
    keyboard: /^\/dev\/hidraw\d+\s+keyboard\s+\[Aura\/0x5d confirmed\]/m.test(text),
    lightbar: /^\/dev\/hidraw\d+\s+lightbar\s+\[Aura\/0x5d confirmed\]/m.test(text),
    permissionDenied: /permission denied|can't open/i.test(text)
  }
}

function normalizeCurve(points) {
  var source = Array.isArray(points) ? points : []
  var result = []
  for (var i = 0; i < 8; i++) {
    var fallbackTemp = 42 + i * 5
    var fallbackPwm = 30 + i * 18
    var point = source[i] || {}
    var minTemp = i === 0 ? 35 : result[i - 1].temp + 1
    var temp = clampInt(point.temp, minTemp, 105 - (7 - i), fallbackTemp)
    var minPwm = i === 0 ? 0 : result[i - 1].pwm
    var pwm = clampInt(point.pwm, minPwm, 255, fallbackPwm)
    result.push({ temp: temp, pwm: pwm })
  }
  return result
}

function fanFloorPwmAt(temp) {
  var value = Number(temp)
  if (!isFinite(value) || value <= highTdpFanFloor[0].temp) return highTdpFanFloor[0].pwm
  for (var i = 1; i < highTdpFanFloor.length; i++) {
    var high = highTdpFanFloor[i]
    if (value > high.temp) continue
    var low = highTdpFanFloor[i - 1]
    var span = high.temp - low.temp
    if (span <= 0) return high.pwm
    return low.pwm + Math.floor((high.pwm - low.pwm) * (value - low.temp) / span)
  }
  return highTdpFanFloor[highTdpFanFloor.length - 1].pwm
}

function applyFanFloor(points) {
  var result = normalizeCurve(points)
  for (var i = 0; i < result.length; i++) {
    result[i] = {
      temp: result[i].temp,
      pwm: Math.max(result[i].pwm, fanFloorPwmAt(result[i].temp))
    }
  }
  return result
}

function curveString(points) {
  return normalizeCurve(points).map(function(point) {
    return String(point.temp) + ":" + String(point.pwm)
  }).join(",")
}

function curveValid(points) {
  if (!Array.isArray(points) || points.length !== 8) return false
  var previousTemp = 34
  var previousPwm = 0
  for (var i = 0; i < points.length; i++) {
    var temp = Number(points[i].temp)
    var pwm = Number(points[i].pwm)
    if (!isFinite(temp) || !isFinite(pwm)) return false
    if (temp < 35 || temp > 105 || temp <= previousTemp) return false
    if (pwm < 0 || pwm > 255 || pwm < previousPwm) return false
    previousTemp = temp
    previousPwm = pwm
  }
  return true
}

function pwmPercent(value) {
  return Math.round(clampInt(value, 0, 255, 0) * 100 / 255)
}

function profileOptions(customProfiles, includeUnchanged) {
  var options = []
  if (includeUnchanged) options.push({ value: "", label: "Leave unchanged" })
  for (var i = 0; i < stockProfiles.length; i++) {
    options.push({ value: stockProfiles[i], label: profileLabel(stockProfiles[i]) })
  }
  var custom = Array.isArray(customProfiles) ? customProfiles : []
  for (var j = 0; j < custom.length; j++) {
    var name = String(custom[j].name || "")
    if (name !== "" && stockProfiles.indexOf(name) < 0)
      options.push({ value: name, label: profileLabel(name) })
  }
  return options
}

function elide(value, maximum) {
  var text = String(value || "").replace(/\s+/g, " ").trim()
  var limit = maximum || 120
  return text.length > limit ? text.substring(0, limit - 1) + "…" : text
}
