import QtQuick
import org.kde.kwin
import "../code/snapcycle.mjs" as Logic

Item {
    id: root

    // ---- configuration (mirrors config/main.xml defaults) ----
    property var cfg: ({})
    property var stepsLeft: []
    property var stepsCenter: []
    property var stepsRight: []
    property var stepsState: []

    // ---- timers / pending state ----
    property var pendingClient: null
    property var pendingState: null
    property int verifyLeft: 0
    property var verifyTarget: null
    property var watchClient: null
    property var watchTarget: null
    property real lastPressMs: 0
    // In-memory cycle positions (no writeConfig in KWin script API).
    // Keyed by group name; reset on script reload / KWin restart.
    property var stateIndex: -1

    Component.onCompleted: {
        loadConfig();
        const c = Workspace.activeWindow;
        const out = c && c.output ? c.output : (Workspace.activeScreen || Workspace.screens[0]);
        console.log("snap-cycle: loaded. scale=" + effectiveScale(c)
                    + " screen=" + (out ? out.geometry.width + "x" + out.geometry.height : "?")
                    + " steps L/C/R/S=" + stepsLeft.length + "/" + stepsCenter.length + "/"
                    + stepsRight.length + "/" + stepsState.length);
    }

    function log(msg) {
        if (cfg.debugLogging) console.log("snap-cycle: " + msg);
    }

    function loadConfig() {
        cfg = {
            left: KWin.readConfig("leftSteps", "25%\n1280\n2560\n50%"),
            center: KWin.readConfig("centerSteps", "50%\n2560"),
            right: KWin.readConfig("rightSteps", "25%\n1280\n2560\n50%"),
            state: KWin.readConfig("stateSteps", "NO_BORDER\nMAXIMIZED\nRESTORE"),
            sizeBasis: KWin.readConfig("sizeBasis", 0),
            wrapAround: KWin.readConfig("wrapAround", true),
            applyDelayMs: KWin.readConfig("applyDelayMs", 100),
            verifyRetries: KWin.readConfig("verifyRetries", 6),
            watchSeconds: KWin.readConfig("watchSeconds", 0),
            minGapMs: KWin.readConfig("minGapMs", 0),
            scaleOverride: KWin.readConfig("scaleOverride", 0),
            debugLogging: KWin.readConfig("debugLogging", false)
        };
        stepsLeft = Logic.geometrySteps(cfg.left, "left");
        stepsCenter = Logic.geometrySteps(cfg.center, "center");
        stepsRight = Logic.geometrySteps(cfg.right, "right");
        stepsState = Logic.stateSteps(cfg.state);
    }

    function effectiveScale(client) {
        const override = Number(cfg.scaleOverride || 0);
        if (override > 0) return override;
        const out = (client && client.output) || Workspace.activeScreen || Workspace.screens[0];
        const dpr = out ? out.devicePixelRatio : 1;
        return dpr && dpr > 0 ? dpr : 1;
    }

    function basisRect(client) {
        const out = (client && client.output) || Workspace.activeScreen || Workspace.screens[0];
        if (!out) return Workspace.virtualScreenGeometry;
        if (cfg.sizeBasis === 1) {
            const area = Workspace.clientArea(KWin.MaximizeArea, out, Workspace.currentDesktop);
            if (area && area.width > 0 && area.height > 0) return area;
        }
        return out.geometry;
    }

    function guarded() {
        const gap = Number(cfg.minGapMs || 0);
        if (gap <= 0) return false;
        const now = new Date().getTime();
        if (lastPressMs > 0 && (now - lastPressMs) < gap) return true;
        lastPressMs = now;
        return false;
    }

    function stopWatch() {
        watchTimer.stop();
        watchClient = null;
        watchTarget = null;
    }

    function applyGeometryNow(client, target) {
        try {
            client.setMaximize(false, false);
            client.frameGeometry = Qt.rect(target.x, target.y, target.w, target.h);
        } catch (e) {
            log("applyGeometry failed: " + e);
        }
    }

    function runGeometry(group, steps) {
        if (guarded()) return;
        const client = Workspace.activeWindow;
        if (!client) { log("no active window"); return; }
        if (steps.length === 0) { log(group + ": no valid steps"); return; }

        const rect = basisRect(client);
        const scale = effectiveScale(client);
        const targets = steps.map(s => Logic.geometryFor(s, rect, scale));
        const idx = Logic.findIndex(steps, s => Logic.geometryMatches(client, Logic.geometryFor(s, rect, scale)));
        const next = Logic.nextIndex(idx, steps.length, cfg.wrapAround);
        const target = targets[next];

        log(group + ": step " + idx + " -> " + next + " geom="
            + target.x + "," + target.y + " " + target.w + "x" + target.h
            + " basis=" + rect.width + "x" + rect.height + " scale=" + scale);

        stopWatch();
        applyGeometryNow(client, target);

        verifyTarget = target;
        verifyLeft = Number(cfg.verifyRetries || 0);
        if (verifyLeft > 0) verifyTimer.start();

        const secs = Number(cfg.watchSeconds || 0);
        if (secs > 0) {
            watchClient = client;
            watchTarget = target;
            watchTimer.interval = 1000;
            watchTimer.repeat = true;
            watchTimer.start();
        }
    }

    function applyStateNow(client, step) {
        try {
            client.noBorder = step.noBorder;
            client.setMaximize(step.maximizeV, step.maximizeH);
        } catch (e) {
            log("applyState failed: " + e);
        }
    }

    function runState() {
        if (guarded()) return;
        const client = Workspace.activeWindow;
        if (!client) { log("no active window"); return; }
        if (stepsState.length === 0) { log("state: no valid steps"); return; }

        const idx = root.stateIndex;
        const next = Logic.nextIndex(idx, stepsState.length, cfg.wrapAround);
        const step = stepsState[next];
        root.stateIndex = next;

        log("state: step " + idx + " -> " + next + " raw=" + step.raw);
        stopWatch();

        if (client.noBorder !== step.noBorder && Number(cfg.applyDelayMs || 0) > 0) {
            pendingClient = client;
            pendingState = step;
            stateTimer.interval = Number(cfg.applyDelayMs);
            stateTimer.start();
        } else {
            applyStateNow(client, step);
        }
    }

    Timer {
        id: stateTimer
        onTriggered: {
            if (root.pendingClient && root.pendingState) {
                root.applyStateNow(root.pendingClient, root.pendingState);
            }
            root.pendingClient = null;
            root.pendingState = null;
        }
    }

    Timer {
        id: verifyTimer
        interval: 60
        repeat: true
        onTriggered: {
            const client = Workspace.activeWindow;
            if (!client || !root.verifyTarget) {
                verifyTimer.stop();
                return;
            }
            if (Logic.geometryMatches(client, root.verifyTarget)) {
                verifyTimer.stop();
                return;
            }
            root.applyGeometryNow(client, root.verifyTarget);
            root.verifyLeft--;
            if (root.verifyLeft <= 0) {
                verifyTimer.stop();
                log("verify: gave up after retries");
            }
        }
    }

    Timer {
        id: watchTimer
        onTriggered: {
            if (!root.watchClient || !root.watchTarget) {
                watchTimer.stop();
                return;
            }
            let alive = false;
            for (const w of Workspace.stackingOrder) {
                if (w === root.watchClient) { alive = true; break; }
            }
            if (!alive) {
                root.stopWatch();
                return;
            }
            if (!Logic.geometryMatches(root.watchClient, root.watchTarget)) {
                root.applyGeometryNow(root.watchClient, root.watchTarget);
            }
        }
    }

    // ---- shortcuts (assign real keys in System Settings → Shortcuts → KWin Scripts) ----
    ShortcutHandler {
        name: "Window Cycle Snap Cycle: Left"
        text: "Snap Cycle: next LEFT step"
        sequence: "Ctrl+Alt+1"
        onActivated: root.runGeometry("left", root.stepsLeft)
    }
    ShortcutHandler {
        name: "Window Cycle Snap Cycle: Center"
        text: "Snap Cycle: next CENTER step"
        sequence: "Ctrl+Alt+2"
        onActivated: root.runGeometry("center", root.stepsCenter)
    }
    ShortcutHandler {
        name: "Window Cycle Snap Cycle: Right"
        text: "Snap Cycle: next RIGHT step"
        sequence: "Ctrl+Alt+3"
        onActivated: root.runGeometry("right", root.stepsRight)
    }
    ShortcutHandler {
        name: "Window Cycle Snap Cycle: State"
        text: "Snap Cycle: next STATE step"
        sequence: "Meta+Shift+Up"
        onActivated: root.runState()
    }
}
