# Window Cycle Snap Cycle

[中文](README.zh-CN.md)

| Steps | Settings |
|---|---|
| ![Steps](screenshot-steps.webp) | ![Settings](screenshot-settings.webp) |

A very fast window-placement KWin script. Horizontal placement only — the
vertical space is always fully used.

Bind shortcuts, and each press snaps the focused window to the next preset
position/width, cycling through the list.

This script was originally made to quickly place a 16:9 window on an ultrawide
monitor. In many cases a half-height window is simply wasted space — using the
full vertical extent is more useful.

Note: after changing settings, it is best to **uncheck** the script in KWin
Scripts, click **Apply** (bottom-right), then **re-check** it and **Apply**
again, to make sure the new settings take effect.

## Install

From source:

```bash
kpackagetool6 --type KWin/Script --install .
```

Then enable it under **System Settings → Window Management → KWin Scripts**.

## Configure

Select the script in **KWin Scripts** and click the ⚙️ button.

Four step lists are configured as one step per line:

- **Left** — one width per line; window is flush left (`X=0`)
- **Center** — one width per line, or `startX:width`
- **Right** — one width per line; window is flush right (`X=screen−width`)
- **State** — one state per line: `NO_BORDER`, `MAXIMIZED`, `RESTORE`, or a
  combination like `NO_BORDER+MAXIMIZED`

All geometry steps keep the full screen height (Y=0). Lines starting with `#`
and blank lines are ignored.

### Step syntax

| Line | Meaning |
|---|---|
| `1920` | width 1920 physical px |
| `25%` | width = 25% of basis width |
| `1920:3840` | explicit X=1920 px, width=3840 px |
| `25%:50%` | X = 25% of basis, width = 50% of basis |

Both X and width accept percentages in the two-value form. Physical pixels are
converted to logical pixels automatically using the screen's `devicePixelRatio`.

**Percentage basis** (`SizeBasis`) can be full screen (default) or work area
(`clientArea`, avoids panels).

### Other options

| Option | Default | Meaning |
|---|---|---|
| Wrap around | on | last step loops back to first |
| Delay after NO_BORDER | 100 ms | settle time before applying geometry |
| Geometry read-back retries | 6 | re-apply if geometry does not match |
| Re-apply for N seconds | 0 | keep geometry for stubborn apps (0=off) |
| Duplicate-press guard | 0 (off) | drop double-fired shortcut presses |
| Scale override | 0 (auto) | manual scale if auto detection is wrong |
| Debug logging | off | `console.log` to journal |

After changing settings, **disable and re-enable the script** (KWin scripts do
not hot-reload config).

## Shortcuts

Four actions are registered under **System Settings → Shortcuts → KWin Scripts**
(search for "Snap Cycle"). Defaults:

| Action | Default key |
|---|---|
| Left | `Ctrl+Alt+1` |
| Center | `Ctrl+Alt+2` |
| Right | `Ctrl+Alt+3` |
| State | `Meta+Shift+Up` |

Assign whatever you like there.

## Notes

- Geometry steps first un-maximize the window, then apply `frameGeometry`.
- State steps write `noBorder` and call `setMaximize(v, h)`.
- Cycle positions are **in-memory only** (KWin script API has no `writeConfig`);
  after a KWin restart each group starts from step 0.
- Height always fills the whole basis rectangle; this script only manages
  horizontal placement.

## Uninstall

```bash
kpackagetool6 --type KWin/Script --remove window-cycle-snap-cycle
```
