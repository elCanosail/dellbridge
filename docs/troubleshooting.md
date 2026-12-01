# Troubleshooting — the keys stopped working

Almost every "DellBridge stopped working" report so far had nothing to do with
DDC. Work through this in order; each step takes seconds and rules out one whole
class of cause.

## 0. Is the app running?

```bash
pgrep -fl DellBridge || echo "not running"
```

DellBridge is a menu bar app with no Dock icon, so a reboot is invisible: the
monitor keeps working, the menu extra is simply not there. A macOS update
always reboots, which is why "it broke after the update" is usually "it was
never started again".

Launch it, then install the login item so this cannot happen again:

```bash
open /Applications/DellBridge.app
bash scripts/install-login-item.sh /Applications/DellBridge.app
```

The script writes `~/Library/LaunchAgents/es.elcanosail.dellbridge.plist` with
`RunAtLoad` and `KeepAlive` only for failing exits: it starts at login and comes
back if it crashes, but stays closed if you quit it from the menu. Undo with
`--uninstall`.

### Two icons in the menu bar

Two processes. The LaunchAgent runs the binary and `open` runs the bundle, and
each one adds its own status item. Since 0.2.0 the app keeps a single instance
(lowest PID wins) and `LSMultipleInstancesProhibited` stops LaunchServices from
opening a second copy of the bundle, but a binary launched twice by hand still
needs cleaning:

```bash
launchctl bootout "gui/$(id -u)/es.elcanosail.dellbridge" 2>/dev/null
pkill -f "DellBridge.app/Contents/MacOS/DellBridge"
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/es.elcanosail.dellbridge.plist"
```

## 1. Read the app's own log

`MediaKeyMonitor` writes every relevant decision to `/tmp/dellbridge-media.log`:

| Line | Meaning |
| --- | --- |
| `start trusted=true` | Accessibility is granted. `false` → the tap cannot swallow keys. |
| `hid tap=true` / `hid tap=false` | Which tap level was obtained. Session-level is the documented fallback and still works. |
| `tap created hid=… enabled=true` | The tap is live. |
| `monitors skipped (tap active)` | Expected: NSEvent monitors are only a fallback. |
| `keyDown keycode=144` / `145` | Brightness up/down arriving as raw key events. |
| `keyDown keycode=72` / `73` / `74` | Volume up/down/mute. |
| `systemDefined key=… state=…` | The `NX_SYSDEFINED` path saw an auxiliary key. |
| `tap disabled type=…` | The system disabled the tap (timeout or user input); it re-enables itself. |

Press a key once **after** launching the app, then `tail -20` the file. The log
is append-only and survives restarts, so check the timestamp.

## 2. Sort the failure with the log

- **No new line after pressing a key** → the tap is not receiving events.
  Check `start trusted=`; if `false`, remove DellBridge from *Privacy & Security
  → Accessibility* and *Input Monitoring* and add it back.
- **`keyDown keycode=144` but the panel does not change** → the tap is fine and
  the failure is DDC. The app beeps on a thrown `DDCError`, so a beep confirms
  it. Continue below.
- **The keys do nothing but no beep and no log line** → the key is not reaching
  the machine at all (external keyboard without brightness keys, or Fn-lock
  mapping F1/F2 to function keys).

## 3. DDC failures after a macOS upgrade

The display→`IOAVService` resolution walks `IODisplayLocation` and matches the
`IOMobileFramebuffer` registry entry. Apple has moved pieces of that tree across
releases (`IODisplayConnect` is gone in recent versions), and third-party DDC
apps report native-key control breaking while their own sliders keep working.

Signals:

| `DDCError` | Meaning |
| --- | --- |
| `noExternalDisplay` | Resolution failed: no `DCPAVServiceProxy` matched the display. The display tree changed. |
| `ioKit(kIOReturn)` | The service was found but the I2C write/read was rejected. |
| `unsupported(…)` | The display reports no CoreDisplay info or no location. |

`kIOReturn 0xe0114000` on high-bandwidth modes (5K+ at high refresh) is a DCP
restriction reported against every user-space DDC tool; lowering the refresh
rate to 60 Hz is the workaround, not an app bug.

Run `scripts/diagnose.sh` to capture all of this in one block before opening an
issue: macOS version, signature, Gatekeeper verdict, running state, displays and
the log tail.

## 4. After a rebuild

An ad-hoc signature is keyed to the binary's CDHash, so `make app` can
invalidate an existing Accessibility grant. `scripts/build-app.sh` sets a stable
designated requirement, but ad-hoc codes are not a guarantee. If the keys go
quiet right after a rebuild, look for `start trusted=false` and re-grant.
