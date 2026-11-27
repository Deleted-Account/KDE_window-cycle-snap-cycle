// snapcycle.mjs — pure parsing/geometry logic for Window Cycle Snap Cycle.
// Imported by ../ui/main.qml as `import "../code/snapcycle.mjs" as Logic`.
// No KWin API calls here: everything is a pure function for easy reasoning.

// ---------------------------------------------------------------------------
// Step line parsing
// ---------------------------------------------------------------------------

// Split the config textarea into meaningful lines (drop blanks and # comments).
export function lines(raw) {
    if (!raw) return [];
    return String(raw).split(/\r?\n/)
        .map(s => s.trim())
        .filter(s => s.length > 0 && s.charAt(0) !== "#");
}

// Parse a numeric-or-percent token.
//   "1920" -> {kind:"px",  value:1920}
//   "25%"  -> {kind:"pct", value:25}
// Returns null on failure.
function token(str) {
    const s = String(str).trim();
    if (/^\d+(\.\d+)?%$/.test(s)) {
        return {kind: "pct", value: parseFloat(s.slice(0, -1))};
    }
    if (/^\d+(\.\d+)?$/.test(s)) {
        return {kind: "px", value: parseFloat(s)};
    }
    return null;
}

// Parse one geometry step line.
//   one token  -> width only (X derived from group: left/center/right)
//   two tokens -> startX:width (explicit; group alignment ignored)
export function parseGeometry(line, group) {
    const parts = line.split(":");
    if (parts.length === 1) {
        const w = token(parts[0]);
        if (!w || w.value <= 0) return null;
        return {group: group, xSpec: null, wSpec: w, raw: line};
    }
    if (parts.length === 2) {
        const x = token(parts[0]);
        const w = token(parts[1]);
        if (!x || !w || w.value <= 0) return null;
        return {group: group, xSpec: x, wSpec: w, raw: line};
    }
    return null;
}

// Parse one state step line. Valid tokens (case-insensitive, + separated):
//   NO_BORDER, MAXIMIZED, RESTORE
// Combinations allowed, e.g. NO_BORDER+MAXIMIZED.
export function parseState(line) {
    const toks = String(line).toUpperCase().split("+").map(s => s.trim());
    let noBorder = false;
    let maximizeV = false;
    let maximizeH = false;
    let sawValid = false;
    for (const t of toks) {
        if (t === "NO_BORDER") {
            noBorder = true;
            sawValid = true;
        } else if (t === "MAXIMIZED") {
            maximizeV = true;
            maximizeH = true;
            sawValid = true;
        } else if (t === "RESTORE" || t === "NORMAL") {
            noBorder = false;
            maximizeV = false;
            maximizeH = false;
            sawValid = true;
        } else {
            return null;
        }
    }
    if (!sawValid) return null;
    return {noBorder: noBorder, maximizeV: maximizeV, maximizeH: maximizeH, raw: line};
}

// Build a step list for a geometry group from raw config text.
export function geometrySteps(raw, group) {
    const out = [];
    for (const line of lines(raw)) {
        const step = parseGeometry(line, group);
        if (step) out.push(step);
        else console.log("snap-cycle: skipping bad geometry line:", line);
    }
    return out;
}

// Build a step list for the state group from raw config text.
export function stateSteps(raw) {
    const out = [];
    for (const line of lines(raw)) {
        const step = parseState(line);
        if (step) out.push(step);
        else console.log("snap-cycle: skipping bad state line:", line);
    }
    return out;
}

// ---------------------------------------------------------------------------
// Geometry computation
// ---------------------------------------------------------------------------

function resolve(value, basis, scale) {
    // basis is in LOGICAL pixels; px values are PHYSICAL so divide by scale.
    if (value.kind === "pct") return Math.round(basis.width * value.value / 100);
    return Math.round(value.value / scale);
}

// Compute {x, y, w, h} in logical pixels for a geometry step.
//   rect: {x, y, width, height} basis rectangle (logical px)
//   scale: effective device pixel ratio
export function geometryFor(step, rect, scale) {
    const w = resolve(step.wSpec, rect, scale);
    let x;
    if (step.xSpec) {
        x = rect.x + resolve(step.xSpec, rect, scale);
    } else {
        switch (step.group) {
            case "left":   x = rect.x; break;
            case "right":  x = rect.x + rect.width - w; break;
            case "center": x = rect.x + Math.round((rect.width - w) / 2); break;
            default:       x = rect.x + Math.round((rect.width - w) / 2);
        }
    }
    // Clamp into the basis rectangle (no off-screen spill).
    let cw = Math.min(w, rect.width);
    let cx = Math.max(rect.x, Math.min(x, rect.x + rect.width - cw));
    return {x: cx, y: rect.y, w: cw, h: rect.height};
}

// Compare a window's geometry against a target (2px tolerance).
export function geometryMatches(client, target) {
    const g = client.frameGeometry;
    const tol = 2;
    return Math.abs(g.x - target.x) <= tol
        && Math.abs(g.y - target.y) <= tol
        && Math.abs(g.width - target.w) <= tol
        && Math.abs(g.height - target.h) <= tol;
}

// Find current step index; returns -1 when nothing matches (start position).
export function findIndex(steps, matcher) {
    for (let i = 0; i < steps.length; i++) {
        if (matcher(steps[i])) return i;
    }
    return -1;
}

// Advance an index with optional wrap-around.
export function nextIndex(current, count, wrap) {
    if (count <= 0) return -1;
    let next = current + 1;
    if (next >= count) next = wrap ? 0 : count - 1;
    return next;
}
