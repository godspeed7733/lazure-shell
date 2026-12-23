.pragma library
var styles = [
    { k: "classic", t: "Classic", f: "",               w: 600, dw: 600, s: 1.00, b: 0.062, body: 0.57 },
    { k: "rounded", t: "Rounded", f: "Nunito",         w: 800, dw: 800, s: 1.02, b: 0.066, body: 0.57 },
    { k: "serif",   t: "Serif",   f: "Source Serif 4", w: 600, dw: 600, s: 1.06, b: 0.052, body: 0.60 },
    { k: "thin",    t: "Thin",    f: "",               w: 200, dw: 500, s: 1.06, b: 0.024, body: 0.72 },
    { k: "tall",    t: "Tall",    f: "League Gothic",  w: 400, dw: 400, s: 1.14, b: 0.050, body: 0.56 },
    { k: "slab",    t: "Slab",    f: "Roboto Slab",    w: 700, dw: 700, s: 0.96, b: 0.058, body: 0.57 },
    { k: "mono",    t: "Mono",    f: "JetBrains Mono", w: 700, dw: 700, s: 0.94, b: 0.052, body: 0.58 },
    { k: "clear",   t: "Clear",   f: "",               w: 800, dw: 700, s: 1.04, b: 0.074, body: 0.14 }
]
function get(k) {
    for (var i = 0; i < styles.length; i++) if (styles[i].k === k) return styles[i]
    return styles[0]
}
