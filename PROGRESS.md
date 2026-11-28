# Progress: feature round 2026-11-28 (branch `feat/niche-ideas`)

Work file so the round can be resumed in a new session. Delete it before merging into main.
Status per item: todo / doing / done (verified how) / blocked (why).

User's decisions (2026-11-28). Renamed to Mosaik after the features (see "Rename to Mosaik").

| # | Feature | Status |
|---|---|---|
| 1 | Learned weights: the hotkey helper measures foreground time per app and suggests weights. User's concern: you may not be actively doing anything, so wrong data. So: only count while there was keyboard/mouse input in the last ~60 s (GetLastInputInfo), and not while the screen is locked or a fullscreen video/game runs; suggestions only after enough data (e.g. 5 active hours), shown in the install menu / a toast, applied only on confirmation. Data stays local | done, live test open (see below) |
| 2 | Preview: holding the tile hotkey shows the layout (outlines on every monitor), releasing arranges. Esc while holding cancels | done, live test open (see below) |
| 3 | Screen-share guard: when a streaming/call app shares a screen (Discord, Teams, Zoom, Slack huddles, Google Meet in the browser, OBS, etc.), private apps (WhatsApp, Telegram, Signal, Discord chat when not the one sharing, Outlook...) move off the shared monitor; old layout comes back after. Lists `StreamApps` and `PrivateApps` in settings.json with defaults | done with limits, live test open (see below) |
| 4 | Dock memory: when the number/arrangement of monitors changes (dock/undock), re-arrange automatically, or restore the last layout used with that monitor set | done, live test open (see below) |
| 5 | Pairs: apps that belong together stay side by side. User asked how it is decided: `Pairs` list in settings.json, plus suggestions from the usage tracker (apps you switch between most often) | done, live test open (see below) |

Checks after every feature: `powershell -NoProfile -ExecutionPolicy Bypass -File Test.ps1`, and a compile of Hotkeys.cs exactly
like Setup.ps1 (`Add-Type -TypeDefinition ... -OutputAssembly <temp>\TileWindowsHotkeys.exe -OutputType WindowsApplication`) plus
`Add-Type -Path Native.cs`, with helper internals called by reflection (never Main, so no hotkeys get registered).

## 1. Learned weights: done, live test open

- Helper (`Hotkeys.cs`, background thread, every 2 s): counts 2 s for the foreground app only if there was input in the last 60 s
  (GetLastInputInfo), the input desktop can be opened (not locked), the foreground window doesn't cover a whole monitor
  (fullscreen game/video), it isn't LockApp, not in the `"0"` weight group and not from a GameFolders path. It reads settings.json
  (fallback settings.default.json) once a minute with a regex for flat lists. Also counts switches between two apps ("A|B",
  sorted) for feature 5. Saves `usage\<yyyy-MM-dd>.json` next to the exe once a minute, reloads today's file after a restart,
  deletes files older than 14 days. `usage/` is gitignored; uninstall removes it with the folder.
- Suggestions: decided on a separate script `Suggest-Weights.ps1`, Start-menu entry "Tile Windows suggestions" (console window):
  active hours, a table Now/Suggested, applied only on `y` (rewrites the Weights block, drops those apps from New). Simplest
  option; the install menu stays as it is. Rule (`Get-WeightSuggestions`): nothing before 5 active hours; top app = 5, others
  1 + 4*sqrt(time/top time) in 0.5 steps; weight-0 apps never; only changes of 1 or more.
- Verified: Test.ps1 (usage sum, rule, 5 h minimum, weight 0, rewritten Weights read back); compile + reflection
  (Save/Load round trip, List with fallback, Monitors, ActiveApp returned the app in front).
- Live test by hand: Update, use the PC; `%LOCALAPPDATA%\Mosaik\usage\<today>.json` grows only while you type/move the
  mouse (not while idle > 1 min, locked, or in a fullscreen game). After 5 h open the Start-menu entry, answer n (nothing
  changes), then y (Weights rewritten; Test.ps1 still passes).
- Left out: no toast when suggestions are ready (you open the Start-menu entry yourself).

## 5. Pairs: done, live test open

- `Pairs` in settings (default `[]`; an older settings.json without it gets the default via Read-TileSettings).
- `Get-MonitorGroups`: the less important app of a pair moves to the monitor of the more important one, right after it in the
  order (so a weight-2 terminal paired with Code goes to the main monitor). Skipped when either is a MainScreenApp.
- `Get-BestLayout $together`: index i means slots i and i+1 must share an edge; layouts where they don't are skipped. If that
  would show fewer apps than without the pair, the layout without the constraint is used (pairs never cost a visible app).
  Chains (A+B and A+C) only keep the last-added partner next to A.
- Suggestions: Suggest-Weights.ps1 lists up to 3 app pairs you switched between at least 20 times (helper's switch counts)
  that aren't pairs yet; `y` adds them (`Set-Pairs`, also inserts the key into an old settings.json).
- Verified: Test.ps1 (monitor/order, pair indexes, 30 random 6-app layouts touch while without the pair they don't always,
  seed 0, pair suggestions, Set-Pairs with and without an existing key read back, a single pair read back from JSON).
- Live test by hand: set `"Pairs": [["Code", "WindowsTerminal"]]` (or two apps you have open), open both plus 3-4 others,
  press the tile hotkey several times: the two always touch on the same monitor.

## 2. Preview: done, live test open

- No helper change: Tile-Windows.ps1 now computes all monitors' layouts first (`Get-Plan`, same math), then checks with
  GetAsyncKeyState whether a key of `Hotkey` is still down (`Get-HotkeyKeys`). If so it shows one WinForms form per monitor
  (borderless, topmost, magenta colour key = see-through, opacity 0.85, ex style NOACTIVATE|TOOLWINDOW|TRANSPARENT via
  `Tiler.ShowPassive`, shown with SW_SHOWNOACTIVATE: no focus change, clicks go through) with a box + app name per window and
  "Minimized: ..." for apps that don't fit. When all hotkey keys are up it applies the same plans (first pass reuses them;
  only an app refusing its slot makes a second pass, as before). Esc while holding: nothing changes. A tap: keys are already
  up when the plan is ready, so it applies at once. The sign-in event is now set only when the layout is really applied.
- Verified: Test.ps1 (`Get-HotkeyKeys`); a passive form far off-screen: Paint ran, foreground window unchanged; Write-Preview
  rendered to a PNG with a real layout (boxes, names, "Minimized:" line look right); full dry run of Tile-Windows.ps1 with a
  stub `Tiler` that logs instead of moving (real windows, 2 monitors): plans + apply path run, ~0.5 s.
- Live test by hand: hold Ctrl+Alt+W ~1-2 s (the preview appears after PowerShell has started and worked out the layout):
  boxes on every monitor, mouse clicks pass through, the app you were in keeps focus; let go: windows go exactly into the
  boxes. Hold again, press Esc, let go: nothing moves. Tap: arranges as before. Also in a fullscreen game: holding shows the
  boxes over it without leaving fullscreen (not checked; Esc also reaches the app in front).
- Limits: preview shows ~1 s after the press (PowerShell start + Add-Type); an app with a minimum size bigger than its box can
  still end up differently (second pass), as before.

## 4. Dock memory: done, live test open

- Helper: every 2 s builds a key of the sorted monitor bounds (EnumDisplayMonitors; polling, no hidden window for
  WM_DISPLAYCHANGE needed). When it differs from the last handled set and has stayed the same for 3 samples (~6-8 s), it runs
  `Tile-Windows.ps1 -Dock` (new arg pair `"DOCK" "<Tile-Windows.ps1>"`, added by Setup.ps1).
- Tile-Windows.ps1: after every arrangement saves `docks.json` next to settings (gitignored): key = `Get-MonitorKey` (sorted
  "x,y,w,h" of the monitors) -> per window H, Name, R (visible rect, null = minimized). With -Dock and a known key,
  `Get-DockRestore` matches every open window to a saved one (same handle, else same app); if all match they go back to the
  saved rects (minimized ones minimized), else a fresh arrangement (which is then saved for this set).
- Verified: Test.ps1 (key independent of order, match by handle then by name, two windows of one app, unknown app = arrange
  anew); compile + `MonitorKey` by reflection on this PC (2 monitors); dry run with the stub Tiler: `-Dock` twice, the second
  run placed every window exactly at its docks.json rect.
- Live test by hand: Update; arrange with 2 monitors; unplug one: ~6-8 s later everything is arranged on the remaining one;
  plug it back: ~6-8 s later the 2-monitor layout from before comes back. Also: monitors that turn off in standby can count
  as unplugged (then the same happens on wake, which should look right).
- Limits: only arrangements made by the tool are remembered (not windows you moved by hand afterwards).

## 3. Screen-share guard: done with limits, live test open

- What Windows allows without admin: there is no API that says "this screen is being captured" (the Graphics Capture yellow
  border is drawn by DWM, not a window; the privacy indicators only cover camera/mic). So detection = a window that the
  sharing app shows only while sharing. Detection rule (helper `FindIndicator`, every 2 s while no share is known): a visible
  window of a `StreamApps` process whose title or class matches a `ShareWindows` pattern (wildcards), or a browser share bar:
  class `Chrome_WidgetWin_1`, topmost, unowned, titled, at most 150 px high. The second rule is from Chromium's source
  (`screen_capture_notification_ui_views.cc`: its own top-level widget, floating z-order, title = the notification text), so it
  works in any UI language; the English title patterns are a second way for Chromium.
- Defaults: StreamApps Discord, Teams, ms-teams, Zoom, slack, obs64, chrome, msedge, brave, firefox, opera, vivaldi; PrivateApps
  WhatsApp, WhatsApp.Root, Telegram, Signal, OUTLOOK, olk, thunderbird, Discord; ShareWindows `ZPFloatToolbarClass` (Zoom's
  floating toolbar class, from a public Zoom automation script; that it shows only while sharing is not verified),
  `* is sharing your screen*`, `* is sharing a window*`, `*Sharing Indicator*` (Firefox, English, not verified).
- On a hit the helper runs `Share-Guard.ps1 -Indicator <hwnd>` (arg pair `"SHARE"`, added by Setup.ps1). Shared monitor = the
  one the indicator window is on. While the indicator exists (checked every 2 s), PrivateApps windows on that monitor, except
  the sharing app's own (Discord sharing keeps Discord), are moved centered onto another monitor (same size, capped) or
  minimized with one monitor; new ones that open during the share too. When it closes, each goes back to its old rect
  (maximized ones maximized again). Focus stays where it was. Old settings.json without the lists get the defaults.
- Not detectable (limits): Discord Go Live and OBS (no window shows the share; StreamApps lists them only for a ShareWindows
  pattern you add), Slack huddles, Teams (new Teams' sharing bar is not verified: may hit the Chromium rule or need a
  pattern), a browser bar the user hid with "Hide", the shared monitor when Chrome shares a different screen than the one
  its bar is on. A wrong match only moves private apps and puts them back.
- Verified: Test.ps1 (defaults for older settings); compile + reflection: `Like`, `FindIndicator` finds a fake share bar
  (off-screen, titled "meet.google.com is sharing your screen.", process added to StreamApps) and finds nothing on this PC
  without it (Brave, Discord, Spotify, WhatsApp open; enumerated: no topmost unowned titled window but the taskbars);
  dry run of Share-Guard.ps1 with the stub Tiler (indicator = Brave's window, 2 monitors): the private app on Brave's monitor
  moved to the other monitor and back after the indicator closed, the private app on the other monitor and Brave stayed.
- Live test by hand: Update. Open WhatsApp on the main monitor. (1) Google Meet in Chrome/Brave/Edge, present "Entire
  screen": within ~2 s WhatsApp moves to the second monitor; stop presenting: it comes back. (2) Same with Zoom "Share
  screen"; also check whether Zoom's `ZPFloatToolbarClass` exists without sharing (e.g. meeting minimized): then remove that
  pattern. (3) New Teams share: if nothing happens, find the sharing bar's title/class (e.g. with a window spy) and add it to
  ShareWindows. (4) With one monitor: WhatsApp minimizes and comes back.

## Rename to Mosaik: done (this repo), rest open

- Names: README (icon `.github/assets/mosaik-icon.png`, tagline), install URL `laurensanp/mosaik`, folder `%LOCALAPPDATA%\Mosaik`,
  Start menu "Mosaik", "Mosaik restore", "Mosaik suggestions", autostart "Mosaik hotkeys", helper `MosaikHotkeys.exe` (mutex
  too), event `MosaikTiled`, notification and message box titles, preview form title "Mosaik preview". Script file names stay.
- Migration (`Move-OldInstall` in Layout.ps1, called by Setup.ps1 before settings.json is created): an old
  `%LOCALAPPDATA%\TileWindows` gives settings.json, usage\ and docks.json (never over existing files), its Start-menu and
  autostart entries are removed, its helper and powershell processes started from it are stopped, the folder is deleted.
  Old installs reach it through the old raw URL (GitHub redirects after the repo rename) -> new install.ps1 -> fresh install
  into Mosaik -> Setup migrates.
- Version: there is no version number in the repo, none added.
- Verified: Test.ps1 (fake old folder + fake menu/startup folders in the scratchpad: copies, no overwrite, shortcuts gone,
  other shortcut kept, folder deleted, second run finds nothing); Hotkeys.cs compiled like Setup.ps1 into a temp folder,
  Native.cs loads, all scripts parse. Not run: install.ps1/Setup.ps1 against the real system.
- Left, each after the user's OK: Windhawk mod rename, merge of the windhawk-mod branch, GitHub repo rename
  laurensanp/tile-windows -> laurensanp/mosaik (must happen before the new install line works), push, social preview upload
  by hand (repo Settings, `.github/assets/social-preview.png`).

## Notes

- Name chosen 2026-11-28: Mosaik (renamed after the features, see above). The Windhawk mod gets the same features in worktree C:\Users\laure\git\tile-windows-windhawk (branch feat/windhawk-niche), another agent.

- PowerShell 5.1 + C# helper (`Hotkeys.cs`, built by Setup.ps1). No admin, nothing to install. Install line and menu stay as in the global rules.
- Test.ps1 checks settings and layout math; extend it for new logic. Moving the user's real windows is not done by agents without asking.
- Version: see the repo; new features = minor.
