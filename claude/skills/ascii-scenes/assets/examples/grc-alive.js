// grc-alive: the hero for "GRC Is Not Boring". A spreadsheet of controls gets
// ticked by hand, then a wave turns it into live evidence flowing in from cloud
// accounts. A control drifts and fails, an agent works out why and fixes it,
// and the whole thing folds back into the spreadsheet. Loops every 16 seconds.
// Follows the ascii.rest piece contract: https://github.com/bas3line/ascii

export const meta = {
    name: "grc alive",
    category: "ui",
    note: "a compliance spreadsheet that wakes up into live, self-checking evidence",
    cols: 64,
    rows: 18,
    fps: 20,
    loop: 16,
    still: 12.6,
};

const CONTROLS = [
    { id: "AC-2", what: "account management", from: "okta" },
    { id: "AU-6", what: "audit log review", from: "splunk" },
    { id: "CM-6", what: "config settings", from: "aws" },
    { id: "IA-5", what: "authenticators", from: "entra" },
    { id: "SC-7", what: "boundary protection", from: "gcp" },
    { id: "SI-4", what: "system monitoring", from: "github" },
];
const FAILING = 4; // SC-7

const LOOP = 16;
const SHEET_END = 5;    // the spreadsheet holds until here
const WAKE_END = 6.5;   // the wave has turned it into the live view
const FAIL_AT = 8.6;    // SC-7 drifts
const FIX_AT = 12.2;    // the agent's fix lands
const SLEEP_AT = 14;    // the wave folds it back into the spreadsheet

const SCRAMBLE = ".:-=+*#%";

// A stable 0..1 value per cell, so the wave front is ragged but doesn't shimmer.
const hash = (x, y, z = 0) => {
    let h = (x * 374761393 + y * 668265263 + z * 2147483647) | 0;
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};

export default function grcAlive() {
    const { cols, rows } = meta;

    const blank = () => Array.from({ length: rows }, () => new Array(cols).fill(" "));
    const put = (g, x, y, s) => {
        for (let i = 0; i < s.length; i++) {
            if (y >= 0 && y < rows && x + i >= 0 && x + i < cols) g[y][x + i] = s[i];
        }
    };

    // ---- act 1: the spreadsheet everyone pictures ----
    const W = [9, 23, 7, 8]; // column widths inside the borders
    const ruleRow = (l, m, r) => l + W.map((w) => "─".repeat(w)).join(m) + r;
    const cellRow = (cells) => "│" + cells.map((c, i) => (" " + c).padEnd(W[i])).join("│") + "│";
    const SHEET_X = Math.floor((cols - (W.reduce((a, b) => a + b) + W.length + 1)) / 2);

    function sheet(t) {
        const g = blank();
        let y = 2;
        put(g, SHEET_X, y++, ruleRow("┌", "┬", "┐"));
        put(g, SHEET_X, y++, cellRow(["control", "description", "owner", "status"]));
        put(g, SHEET_X, y++, ruleRow("├", "┼", "┤"));
        // one box ticked by hand every 0.7s, a cursor blinking on the next
        const ticked = Math.max(0, Math.min(CONTROLS.length, Math.floor((t - 0.6) / 0.7) + 1));
        CONTROLS.forEach((c, i) => {
            const box = i < ticked ? "[x]" : "[ ]";
            put(g, SHEET_X, y++, cellRow([c.id, c.what, "?", box]));
            if (i === ticked && Math.floor(t * 3) % 2 === 0) put(g, SHEET_X + W[0] + W[1] + W[2] + 4, y - 1, "▌");
        });
        put(g, SHEET_X, y++, ruleRow("└", "┴", "┘"));
        put(g, SHEET_X + 1, y + 1, "compliance_FINAL_v7 (2).xlsx · edited 94 days ago");
        return g;
    }

    // ---- act 2: the same controls, alive ----
    const LANE_X0 = 10, LANE_X1 = 37, BUS = [19, 28];
    const laneY = (i) => 2 + i * 2;
    const typed = (s, since, cps = 38) => s.slice(0, Math.max(0, Math.floor(since * cps)));

    function live(t) {
        const g = blank();
        const failing = t >= FAIL_AT && t < FIX_AT;
        const passing = CONTROLS.length - (failing ? 1 : 0);
        put(g, 2, 0, "live evidence");
        put(g, cols - 14, 0, `${passing}/${CONTROLS.length} passing`);

        CONTROLS.forEach((c, i) => {
            const y = laneY(i);
            const broken = failing && i === FAILING;
            put(g, 2, y, c.from.padEnd(7));
            for (let x = LANE_X0; x < LANE_X1; x++) g[y][x] = broken ? "╌" : "─";
            for (const bx of BUS) {
                g[y][bx] = i === 0 ? "┬" : i === CONTROLS.length - 1 ? "┴" : "┼";
                if (i < CONTROLS.length - 1) g[y + 1][bx] = "│";
            }
            g[y][LANE_X1] = "┤";
            // packets of evidence riding the lane; a broken lane carries nothing
            if (!broken) {
                const len = LANE_X1 - LANE_X0;
                for (let k = 0; k < 2; k++) {
                    const p = (t * (9 + i * 1.7) + k * len * 0.5 + i * 5) % len;
                    const x = LANE_X0 + Math.floor(p);
                    g[y][x] = "•";
                    if (x - 1 >= LANE_X0) g[y][x - 1] = "·";
                }
            }
            const status = broken ? (Math.floor(t * 4) % 2 ? "[!]" : "[ ]") : "[x]";
            put(g, LANE_X1 + 2, y, `${status} ${c.id} ${c.what.split(" ")[0]}`);
        });

        // the agent drops down the bus to the failing control while it works
        if (failing) {
            const u = Math.min(1, (t - FAIL_AT) / 1.6);
            const ay = Math.round(1 + u * (laneY(FAILING) - 1));
            g[ay][BUS[1]] = Math.floor(t * 6) % 2 ? "●" : "•";
        }

        // the agent's notes, typed as it works
        const LOG_Y = 15;
        if (t >= FAIL_AT + 0.4) put(g, 2, LOG_Y, "> " + typed("agent: SC-7 failing. sg-0a1f opened to 0.0.0.0/0", t - FAIL_AT - 0.4));
        if (t >= FAIL_AT + 2.2) put(g, 2, LOG_Y + 1, "> " + typed("agent: rule reverted, evidence re-collected, filed", t - FAIL_AT - 2.2));
        if (t >= FIX_AT && Math.floor(t * 3) % 2 === 0) put(g, 55, LOG_Y + 1, "[x]");
        return g;
    }

    // ---- the wave that turns one into the other ----
    // p runs 0..1; the front sweeps left to right, scrambling as it passes.
    function wave(a, b, p, t) {
        const g = blank();
        const tick = Math.floor(t * 20);
        for (let y = 0; y < rows; y++) {
            for (let x = 0; x < cols; x++) {
                const th = (x / cols) * 0.8 + hash(x, y) * 0.2;
                const ca = a[y][x], cb = b[y][x];
                if (p > th + 0.08) g[y][x] = cb;
                else if (p > th && (ca !== " " || cb !== " ")) g[y][x] = SCRAMBLE[Math.floor(hash(x, y, tick) * SCRAMBLE.length)];
                else g[y][x] = ca;
            }
        }
        return g;
    }

    const ease = (u) => u * u * (3 - 2 * u);

    return (time) => {
        const t = ((time % LOOP) + LOOP) % LOOP;
        let g;
        if (t < SHEET_END) g = sheet(t);
        else if (t < WAKE_END) g = wave(sheet(SHEET_END), live(t), ease((t - SHEET_END) / (WAKE_END - SHEET_END)), t);
        else if (t < SLEEP_AT) g = live(t);
        else g = wave(live(SLEEP_AT), sheet(0), ease((t - SLEEP_AT) / (LOOP - SLEEP_AT)), t);
        return g.map((r) => r.join("")).join("\n");
    };
}
