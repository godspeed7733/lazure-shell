.pragma library

const DIM = {
    length: { m: 1, km: 1000, cm: 0.01, mm: 0.001, um: 1e-6, nm: 1e-9, mi: 1609.344, yd: 0.9144, ft: 0.3048, "in": 0.0254, nmi: 1852 },
    mass: { kg: 1, g: 0.001, mg: 1e-6, t: 1000, lb: 0.45359237, oz: 0.028349523125, st: 6.35029318 },
    volume: { l: 1, ml: 0.001, cl: 0.01, dl: 0.1, m3: 1000, gal: 3.785411784, qt: 0.946352946, pt: 0.473176473, cup: 0.2365882365,
              floz: 0.0295735295625, tbsp: 0.01478676478125, tsp: 0.00492892159375 },
    area: { m2: 1, km2: 1e6, cm2: 1e-4, ha: 1e4, acre: 4046.8564224, ft2: 0.09290304, mi2: 2589988.110336 },
    time: { s: 1, ms: 0.001, min: 60, h: 3600, day: 86400, week: 604800, month: 2629800, year: 31557600 },
    speed: { "m/s": 1, "km/h": 1 / 3.6, mph: 0.44704, kn: 0.514444 },
    data: { B: 1, KB: 1e3, MB: 1e6, GB: 1e9, TB: 1e12, KiB: 1024, MiB: 1048576, GiB: 1073741824, TiB: 1099511627776,
            bit: 0.125, kbit: 125, Mbit: 125000, Gbit: 1.25e8 },
    energy: { J: 1, kJ: 1000, cal: 4.184, kcal: 4184, Wh: 3600, kWh: 3.6e6 },
    pressure: { Pa: 1, kPa: 1000, bar: 1e5, psi: 6894.757293168, atm: 101325 },
    power: { W: 1, kW: 1000, hp: 745.69987158227 },
    temp: { C: 1, F: 1, K: 1 }
}
const ALIAS = {
    m: "m", meter: "m", meters: "m", metre: "m", metres: "m", "méter": "m",
    km: "km", kilometer: "km", kilometers: "km", "kilométer": "km", kilometre: "km",
    cm: "cm", centimeter: "cm", "centiméter": "cm", mm: "mm", millimeter: "mm", "milliméter": "mm", um: "um", "µm": "um", nm: "nm",
    mi: "mi", mile: "mi", miles: "mi", "mérföld": "mi", yd: "yd", yard: "yd", yards: "yd",
    ft: "ft", foot: "ft", feet: "ft", "láb": "ft", "'": "ft", "in": "in", inch: "in", inches: "in", "hüvelyk": "in", col: "in", "\"": "in", nmi: "nmi",
    kg: "kg", kilo: "kg", kilogram: "kg", kilograms: "kg", "kilogramm": "kg", g: "g", gram: "g", grams: "g", gramm: "g", mg: "mg",
    t: "t", ton: "t", tonne: "t", tonna: "t", lb: "lb", lbs: "lb", pound: "lb", pounds: "lb", oz: "oz", ounce: "oz", ounces: "oz", "uncia": "oz", st: "st", stone: "st",
    l: "l", liter: "l", liters: "l", litre: "l", ml: "ml", cl: "cl", dl: "dl", m3: "m3", "m³": "m3",
    gal: "gal", gallon: "gal", gallons: "gal", qt: "qt", quart: "qt", pt: "pt", pint: "pt", cup: "cup", cups: "cup", "bögre": "cup",
    floz: "floz", tbsp: "tbsp", "evőkanál": "tbsp", tsp: "tsp", "teáskanál": "tsp",
    m2: "m2", "m²": "m2", km2: "km2", "km²": "km2", cm2: "cm2", ha: "ha", hectare: "ha", "hektár": "ha", acre: "acre", acres: "acre", ft2: "ft2", sqft: "ft2", mi2: "mi2",
    s: "s", sec: "s", second: "s", seconds: "s", mp: "s", "másodperc": "s", ms: "ms",
    min: "min", mins: "min", minute: "min", minutes: "min", perc: "min", h: "h", hr: "h", hrs: "h", hour: "h", hours: "h", "óra": "h", ora: "h",
    d: "day", day: "day", days: "day", nap: "day", week: "week", weeks: "week", "hét": "week", month: "month", months: "month", "hónap": "month",
    y: "year", yr: "year", year: "year", years: "year", "év": "year",
    "m/s": "m/s", mps: "m/s", "km/h": "km/h", kmh: "km/h", kph: "km/h", mph: "mph", kn: "kn", knot: "kn", knots: "kn", csomó: "kn",
    b: "B", byte: "B", bytes: "B", kb: "KB", mb: "MB", gb: "GB", tb: "TB", kib: "KiB", mib: "MiB", gib: "GiB", tib: "TiB",
    bit: "bit", bits: "bit", kbit: "kbit", mbit: "Mbit", gbit: "Gbit",
    j: "J", joule: "J", kj: "kJ", cal: "cal", kcal: "kcal", wh: "Wh", kwh: "kWh",
    pa: "Pa", kpa: "kPa", bar: "bar", psi: "psi", atm: "atm",
    w: "W", watt: "W", kw: "kW", hp: "hp", "lóerő": "hp", le: "hp",
    c: "C", "°c": "C", celsius: "C", f: "F", "°f": "F", fahrenheit: "F", k: "K", kelvin: "K"
}
const CUR_ALIAS = {
    "€": "EUR", eur: "EUR", euro: "EUR", euros: "EUR", "$": "USD", usd: "USD", dollar: "USD", dollars: "USD", "dollár": "USD",
    "£": "GBP", gbp: "GBP", "¥": "JPY", jpy: "JPY", yen: "JPY", ft: null, huf: "HUF", forint: "HUF", "₣": "CHF", chf: "CHF", frank: "CHF",
    pln: "PLN", "zł": "PLN", "złoty": "PLN", czk: "CZK", "kč": "CZK", "korona": "CZK", ron: "RON", lej: "RON", sek: "SEK", nok: "NOK", dkk: "DKK",
    cad: "CAD", aud: "AUD", cny: "CNY", yuan: "CNY", "₹": "INR", inr: "INR", "₩": "KRW", krw: "KRW", try: "TRY", "₺": "TRY", brl: "BRL", mxn: "MXN"
}
const DEF_TARGETS = {
    km: ["mi"], mi: ["km"], m: ["ft", "yd"], cm: ["in"], mm: ["in"], ft: ["m", "cm"], "in": ["cm"], yd: ["m"],
    kg: ["lb"], lb: ["kg"], g: ["oz"], oz: ["g"], t: ["lb"], st: ["kg"],
    l: ["gal"], gal: ["l"], ml: ["floz"], floz: ["ml"], cup: ["ml"], dl: ["ml"],
    m2: ["ft2"], ft2: ["m2"], ha: ["acre"], acre: ["ha"], km2: ["mi2"], mi2: ["km2"],
    s: ["min"], min: ["h", "s"], h: ["min"], day: ["h"], week: ["day"], year: ["day"],
    "km/h": ["mph", "m/s"], mph: ["km/h"], "m/s": ["km/h"], kn: ["km/h"],
    B: ["KB"], KB: ["MB", "KiB"], MB: ["GB", "MiB"], GB: ["MB", "GiB"], TB: ["GB", "TiB"], GiB: ["GB"], MiB: ["MB"], Mbit: ["MB"], Gbit: ["GB"],
    kcal: ["kJ"], kJ: ["kcal"], kWh: ["J"], hp: ["kW"], kW: ["hp"], W: ["hp"], bar: ["psi"], psi: ["bar"], atm: ["bar"],
    C: ["F", "K"], F: ["C"], K: ["C"]
}

function unitOf(w) {
    if (w === undefined || w === null) return null
    const k = ALIAS[w.toLowerCase()]
    if (!k) return null
    for (const d in DIM) if (DIM[d][k] !== undefined) return { u: k, d: d }
    return null
}
function curOf(w, rates) {
    if (!w || !rates) return null
    const lw = w.toLowerCase()
    if (lw === "ft") return "HUF"
    if (CUR_ALIAS[lw] !== undefined && CUR_ALIAS[lw] !== null) return CUR_ALIAS[lw]
    const up = w.toUpperCase()
    return up.length === 3 && rates[up] !== undefined ? up : null
}
function toTemp(v, from, to) {
    let c = from === "C" ? v : from === "F" ? (v - 32) * 5 / 9 : v - 273.15
    return to === "C" ? c : to === "F" ? c * 9 / 5 + 32 : c + 273.15
}
function nice(v, cur) {
    if (cur) return Math.round(v * 100) / 100
    if (v === 0) return 0
    const a = Math.abs(v)
    if (a >= 1e15 || a < 1e-6) return Number(v.toPrecision(6))
    return Number(v.toPrecision(a >= 1000 ? 10 : 6))
}
function fmtNum(v, loc, cur) {
    const n = nice(v, cur)
    const dec = cur ? 2 : (Math.abs(n) >= 1000 ? Math.min(2, decimals(n)) : decimals(n))
    try { return Number(n).toLocaleString(loc, "f", dec) } catch (e) { return String(n) }
}
function decimals(n) { const s = String(n); const i = s.indexOf("."); return i < 0 || s.indexOf("e") >= 0 ? 0 : Math.min(6, s.length - i - 1) }

function parse(raw, rates, loc) {
    let s = raw.trim()
    if (s === "") return []
    let pre = null
    const pm = /^([€$£¥₹₩₺])\s*(.*)$/.exec(s)
    if (pm) { pre = pm[1]; s = pm[2] }
    const m = /^(-?\d+(?:[.,]\d+)?(?:e[+-]?\d+)?)\s*(.*)$/i.exec(s)
    if (!m) return []
    const v = parseFloat(m[1].replace(",", "."))
    if (!isFinite(v)) return []
    let rest = m[2].trim()
    const known = x => ALIAS[x.toLowerCase()] !== undefined || CUR_ALIAS[x.toLowerCase()] !== undefined || (rates && rates[x.toUpperCase()] !== undefined)
    const tok = rest.split(/\s+/).filter(x => x !== "").map(x => known(x) ? x : x.replace(/-?(?:ban|ben|ba|be|ra|re|ról|ről)$/i, ""))
    const conn = /^(?:to|into|in|->|→|=|ba|be|ra|re|átváltva)$/i
    let fromW = pre !== null ? pre : tok[0]
    const restT = (pre !== null ? tok : tok.slice(1)).filter(x => !conn.test(x))
    let toW = restT[0]
    if (fromW === undefined) return []

    if (fromW.toLowerCase() === "ft" && pre === null) {
        const ut = toW !== undefined ? unitOf(toW) : null
        if (ut && ut.d === "length") return units(v, { u: "ft", d: "length" }, [ut.u], loc)
        if (toW === undefined) return parse(v + " HUF", rates, loc).slice(0, 1).concat(units(v, { u: "ft", d: "length" }, DEF_TARGETS.ft, loc))
    }

    const cf = curOf(fromW, rates)
    if (cf) {
        const targets = toW !== undefined ? [curOf(toW, rates)] : ["HUF", "EUR", "USD", "GBP"].filter(c => c !== cf).slice(0, 3)
        const out = []
        for (const ct of targets) {
            if (!ct || rates[cf] === undefined || rates[ct] === undefined) continue
            const r = v / rates[cf] * rates[ct]
            out.push({ title: fmtNum(v, loc, true) + " " + cf + " = " + fmtNum(r, loc, true) + " " + ct, value: String(nice(r, true)), cur: ct,
                       sub: "1 " + cf + " = " + fmtNum(rates[ct] / rates[cf], loc, false) + " " + ct })
        }
        return out
    }
    const uf = unitOf(fromW)
    if (!uf) return []
    let targets
    if (toW !== undefined) {
        const ut = unitOf(toW)
        if (!ut || ut.d !== uf.d || ut.u === uf.u) return []
        targets = [ut.u]
    } else targets = DEF_TARGETS[uf.u] || []
    return units(v, uf, targets, loc)
}
function units(v, uf, targets, loc) {
    const out = []
    for (const t of targets) {
        const r = uf.d === "temp" ? toTemp(v, uf.u, t) : v * DIM[uf.d][uf.u] / DIM[uf.d][t]
        const lab = u => uf.d === "temp" && u !== "K" ? "°" + u : u
        out.push({ title: fmtNum(v, loc, false) + " " + lab(uf.u) + " = " + fmtNum(r, loc, false) + " " + lab(t), value: String(nice(r, false)), cur: "" })
    }
    return out
}

function strip(h) { return (h || "").replace(/<[^>]+>/g, "").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&quot;/g, "\"").replace(/&#39;/g, "'").replace(/\s+/g, " ").trim() }
function dict(word, json, prefer) {
    let o
    try { o = JSON.parse(json) } catch (e) { return [] }
    if (!o || typeof o !== "object" || o.title === "Not found.") return []
    const langs = Object.keys(o)
    langs.sort((a, b) => (prefer.indexOf(a) < 0 ? 99 : prefer.indexOf(a)) - (prefer.indexOf(b) < 0 ? 99 : prefer.indexOf(b)))
    const out = []
    for (const l of langs) {
        if (!Array.isArray(o[l])) continue
        for (const g of o[l]) {
            for (const d of (g.definitions || [])) {
                const t = strip(d.definition)
                if (t === "") continue
                out.push({ title: t, sub: word + " · " + (g.partOfSpeech || "").toLowerCase() + " · " + (g.language || l), lang: l })
                break
            }
            if (out.length >= 4) return out
        }
    }
    return out
}
