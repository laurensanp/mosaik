# Progress: feature round 2026-11-28 (PowerShell: branch `feat/niche-ideas`; Windhawk mod: was `feat/windhawk-niche`, merged in)

Work file so the round can be resumed in a new session. Delete it before merging into main.
Status per item: todo / doing / done (verified how) / blocked (why).

## Merge of the Windhawk branch (2026-11-28)

- `feat/windhawk-niche` (from `origin/windhawk-mod`, not in main: Windhawk mod in `windhawk/`, CI workflow, PowerShell fixes) merged
  into `feat/niche-ideas`. Kept from both: restore skips hidden/hung windows, real undo for Ctrl+Alt+R (undo file now
  `%TEMP%\mosaik-undo.txt`), Place returns Placed/TooBig/CannotMove (admin windows left out, rest laid out again), overflow
  minimized only once the layout is final, restore placement twice for mixed scaling, hotkeys need a modifier and must differ,
  CI workflow (helper exe name now MosaikHotkeys.exe); plus the five features, the preview's first pass = the shown plan, and
  the Mosaik rename.
- Worktree `C:\Users\laure\git\tile-windows-windhawk` removed after the merge (clean); branch `feat/windhawk-niche` kept.

## Left for the user's OK (nothing pushed yet)

1. GitHub repo rename laurensanp/tile-windows -> laurensanp/mosaik, **before pushing** (the install line, README links, the
   mod's homepage and screenshot URL point at mosaik; the old raw URL keeps working through GitHub's redirect).
2. Push `feat/niche-ideas` and merge to main (it also brings origin/windhawk-mod's commits and the CI workflow into main).
   Delete this file before the merge.
3. Social preview: upload `.github/assets/social-preview.png` by hand (repo Settings, Social preview).
4. Windhawk submission: copy `windhawk/mosaik.wh.cpp` to the fork laurensanp/windhawk-mods as `mods/mosaik.wh.cpp` (remove
   `mods/tile-windows.wh.cpp` there), retitle PR ramensoftware/windhawk-mods#7987 to Mosaik (new id `mosaik`, version 2.0).
5. Hand tests: every "Live test by hand" item below (PowerShell: learned weights, pairs, preview, dock memory, screen-share
   guard incl. the capture record with Discord/Teams, Ctrl+Alt+R undo, migration from %LOCALAPPDATA%\TileWindows; Windhawk:
   all five features, installing `mosaik` next to / instead of `tile-windows`).

## PowerShell version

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

### 1. Learned weights: done, live test open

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

### 5. Pairs: done, live test open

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

### 2. Preview: done, live test open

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

### 4. Dock memory: done, live test open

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

### 3. Screen-share guard: done with limits, live test open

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
- Not detectable by windows alone (limits; Discord and Teams are now covered by the capture record below): Discord Go Live and OBS (no window shows the share; StreamApps lists them only for a ShareWindows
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
- Capture record (2026-11-28, ported from the Windhawk mod): when no indicator window is found, the helper also reads
  (only reads) `HKCU\...\CapabilityAccessManager\ConsentStore\graphicsCaptureProgrammatic` and `...\graphicsCaptureWithoutBorder`
  (package keys and `NonPackaged` exe paths with `#` for `\`): a StreamApps app with LastUsedTimeStart set and no
  LastUsedTimeStop after it (desktop apps must still run) shares. Then it runs `Share-Guard.ps1 -App <name>`: shared monitor =
  the main one (Windows doesn't say which), the guard runs until the helper sets the named event `MosaikShareEnd` (record
  ended) or the helper is gone. The window rule stays first (it knows the monitor); one guard at a time. `MSTeams` (new
  Teams' package) added to the StreamApps defaults. This should cover Discord and Teams shares, which the window rule missed (Go Live not checked).
- Verified: Test.ps1 (record names for a Discord path, MSTeams and ScreenSketch packages; capturing rule on fake values:
  started/stopped/never/equal times, not a stream app, desktop app not running, packaged app; one read-only `SharingApp` on the
  real registry); read-only run on this PC: 32 Discord records (WithoutBorder, NonPackaged) and ScreenSketch, all stopped, so
  no share now; dry run of `Share-Guard.ps1 -App Zoom` with the stub Tiler (private app = Brave, on the main monitor): moved
  to the other monitor, back after the event was set; event already set: ends at once, nothing moved.
- Live test by hand: Update; WhatsApp on the main monitor; Discord screen share (any screen; also try Go Live): within ~2-4 s
  WhatsApp moves to the second monitor; stop: it comes back. Same with new Teams. Close Discord during a share: guard ends.

### Rename to Mosaik: done (this repo), rest open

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
- Windhawk mod rename and the merge of the windhawk-mod branch: done (see the top and "Windhawk mod").

### Notes

- Name chosen 2026-11-28: Mosaik (renamed after the features, see above). The Windhawk mod got the same features on branch feat/windhawk-niche (merged here; its worktree C:\Users\laure\git\tile-windows-windhawk was removed 2026-11-28, the branch stays).

- PowerShell 5.1 + C# helper (`Hotkeys.cs`, built by Setup.ps1). No admin, nothing to install. Install line and menu stay as in the global rules.
- Test.ps1 checks settings and layout math; extend it for new logic. Moving the user's real windows is not done by agents without asking.
- Version: see the repo; new features = minor.


## Windhawk mod

The same five features as the PowerShell version (branch `feat/niche-ideas`, its PROGRESS.md has the specs and the user's decisions), in `windhawk/mosaik.wh.cpp` (was `tile-windows.wh.cpp`, renamed below). The mod is submitted as ramensoftware/windhawk-mods#7987 (open, from laurensanp/windhawk-mods branch `tile-windows`, file `mods/tile-windows.wh.cpp`): nothing gets pushed there without the user's OK.

Names chosen by the user (2026-11-28): tile-windows -> **Mosaik**, claude-github-panel -> **reposide**.

### Rename to Mosaik (done)

- `git mv windhawk/tile-windows.wh.cpp windhawk/mosaik.wh.cpp`; `@id mosaik`, `@name Mosaik`, `@version 2.0` (5 features + new id:
  Windhawk users install it as a new mod; the readme says to remove the old `tile-windows` mod, its settings and storage don't move
  over), `@homepage` and the PowerShell-version link -> github.com/laurensanp/mosaik, readme title/text, preview window class
  `MosaikPreview`, message box titles. Screenshot: `raw.githubusercontent.com/laurensanp/mosaik/95335922.../windhawk/screenshot.png`
  (commit already on GitHub; the same URL under tile-windows answers 200 now, the mosaik one only after the repo rename, then
  GitHub redirects the old one). Harness/stub `WH_MOD_ID`, harness include, settings_defaults.py, windhawk-real.ps1 (path, `mod show
  mosaik`, `local@mosaik`), windhawk-ui.ps1 comments, CI paths. The C++ function `TileWindows` keeps its name (it's a verb).
- Verified: compiles 64 + 32 bit (stub headers, -Wall -Werror) and with Windhawk's compile_flags.txt + real headers; harness
  `layout`: all checks ok. Not run: harness `live`, windhawk-real.ps1 (they move real windows / install Windhawk).

| # | Feature | Status |
|---|---|---|
| 1 | Learned weights (active time only, GetLastInputInfo; suggestions after enough data, applied only on confirm) | done (harness: storage round trip, suggestion math, accepted weights override, setting off; compiles 64/32 bit + real Windhawk headers). Live test open |
| 2 | Hold the hotkey = preview, release = arrange, Esc = cancel | done (harness: preview tiles = slots of the first apply pass incl. monitor offset, minimized list; compiles). Live test open (window drawing, key polling) |
| 3 | Screen-share guard (StreamApps / PrivateApps) | done (harness: defaults, capture record names, in-use rule, real registry read runs; compiles). Live test open (real share) |
| 4 | Dock memory (monitor set changes) | done (harness: set key, value name, stored layout round trip + other set ignored, window matching; compiles). Live test open (real dock/undock) |
| 5 | Pairs (setting + suggestions from switch counts) | done (harness: setting parse, accepted pairs, monitor groups, shared edge over 3 cases x 21 seeds, suggestions; compiles). Live test open |

### How it's built and checked (no live Windhawk test by agents)

- Compile check: Windhawk's own clang (`C:\Program Files\Windhawk\Compiler\bin\clang++.exe`) with `-fsyntax-only`, 64 and 32 bit against `test/stub` + `test/windhawk_api_stub.h` (as CI does) and once with Windhawk's `compile_flags.txt` + its real `include/windhawk_api.h`.
- Harness: `settings.txt` from the settings block (pyyaml isn't installed here and wasn't downloaded: same flattening done with a js-yaml already on disk), harness built with the same clang, `harness.exe settings.txt layout`.

### 1. Learned weights (done)

- Every 2 s on the hotkey thread (thread timer): counts the foreground app only if there was input in the last 60 s (GetLastInputInfo), the input desktop can be opened (not locked), the window isn't fullscreen (games, videos, desktop), the app isn't weight 0 / game folder / LockApp. Also counts switches between two apps (`a|b`, for pairs).
- Stored with `Wh_SetStringValue` as `usage0`..`usage13` (slot = day % 14, first line `day<TAB>n`, overwritten two weeks later, so no index or cleanup needed), saved every minute and on unload.
- Suggestions like the PS version: most-used app 5, others 1 + 4*sqrt(time/top), steps of 0.5, only changes >= 1, nothing before 5 active hours, weight-0 apps never.
- Confirmation (Windhawk has no prompt UI): after a tile hotkey press (you're at the desk; the hotkey gives the process the right to show a window in front), at most every 3 days and never over a fullscreen window, a Yes/No message box on its own thread lists `app: old -> new`; **No is the default button**. Yes stores them in `learnedWeights` and reloads settings; they win over the App weights list. Setting `learnWeights` (default on) off: no tracking, no questions, accepted weights ignored.
- Test by hand: use the PC normally with the mod on until 5+ active hours are collected, then press Ctrl+Alt+W: the question should come (only if some weight is off by 1 or more). No -> nothing changes, no question for 3 days. Yes -> the Windhawk log shows "Learned weights" and the next Ctrl+Alt+W uses them. Leave the PC idle / locked / in a fullscreen game for an hour: that hour must not show up (compare the usage values in the mod's storage before and after, if Windhawk shows them). Turn "Learn weights" off: the accepted weights stop counting.

### 5. Pairs (done)

- Setting `pairs`: entries like `Code + chrome` (or `Code, chrome`), lowercased; an app keeps its first pair; accepted suggestions are stored in `learnedPairs` (only used while Learn weights is on).
- Layout math: the first window of each app is linked to the first window of its partner (`LinkPairs`). `GetMonitorGroups` puts the partner on the monitor of the more important one (not next to a main screen app, which stays alone) and right after it in that group; `GetBestLayout` then prefers candidates where the two slots share an edge (`Touch`), but never shows fewer apps for it (if no layout of that size can, the pair is ignored for that press).
- Suggestions: switch counts from the tracker (feature 1), after 5 active hours, pairs with 50+ switches in 14 days, most first, at most 3, each app once, none that already has a partner or weight 0. Asked in the same Yes/No box as the weights.
- Harness also prints failing check names right now (`%ls`; `%s` printed only the first letter with this compiler).
- Test by hand: set Pairs to `Code + Spotify` (or two apps you have open, one weight 3+, one below), two monitors: Ctrl+Alt+W puts both on the main monitor, touching; press a few times: always touching. With one monitor and many apps: still touching unless that would minimize another app.

### 2. Preview (done)

- `TileWindows` split into `PlanTiling` (windows, weights, monitor groups, random seed per monitor; moves nothing) and `ApplyTiling` (undo snapshot, placement passes, minimizing). The preview draws `GetBestLayout` of the same request, which is exactly the first apply pass; later passes only differ if an app refuses its slot size (as before) or a window closed while holding.
- Hotkey: WM_HOTKEY (key down) makes the plan and starts a 30 ms thread timer that polls `GetAsyncKeyState`: key up before 300 ms = tap = apply at once; still held at 300 ms = preview; key up = apply the plan; Esc = cancel (no undo snapshot, no layout memory change); 20 s cap cancels. Restore hotkey while holding cancels first.
- Preview: one window per monitor work area, `WS_EX_LAYERED | TRANSPARENT | TOPMOST | TOOLWINDOW | NOACTIVATE`, `WM_NCHITTEST` -> HTTRANSPARENT, colour key black + 80% alpha: dark tiles with a blue edge and the process name, a "Minimized: ..." strip at the bottom. Drawn with GDI (`-lgdi32` added to `@compilerOptions`). The message loop now dispatches window messages.
- Limits: Esc also reaches the app in front (with Ctrl+Alt held, rarely does anything). If the foreground app runs as admin, `GetAsyncKeyState` might not see the key; then it acts like a tap (old behaviour). The suggestions question after a held press may open behind other windows (the foreground right from the hotkey can expire while holding).
- Test by hand: tap Ctrl+Alt+W: arranges at once, as before. Hold it: after ~0.3 s outlines with app names on every monitor, clicks go through, focus stays; let go: windows land exactly in the outlines. Hold, press Esc, let go: nothing moves, outlines gone. Hold over a fullscreen game: game keeps focus. Mixed scaling: outlines and text sized right on each monitor.

### 4. Dock memory (done)

- Polling instead of a hidden window for WM_DISPLAYCHANGE: the 2 s tick compares the monitor set key (sorted `rcMonitor` bounds, e.g. `-2560,-200,0,1240;0,0,1920,1080`, so resolution and arrangement changes count too). A new key has to stay the same for 4 s (settle), then it acts once.
- Acts only if setting `followMonitors` (default on) and the tile hotkey was used since the mod started (so the mod still never moves windows for someone who never pressed it), and not while the tile hotkey is held.
- Memory: every `ApplyTiling` stores the result for the current set as `layout<fnv32 of key>` (`set<TAB>key`, then `win<TAB>app<TAB>l<TAB>t<TAB>r<TAB>b<TAB>minimized`; the key inside guards against hash clashes). On a change: known set -> each open window takes the next saved place of its app (visible frame via PlaceWindow, or minimized); windows without a saved place stay; unknown set -> normal tiling (which then gets stored). Undo snapshot is taken first, so Ctrl+Alt+R still goes back to before.
- "Last layout" = the last tiling on that set, not later manual moves.
- Test by hand: two monitors, Ctrl+Alt+W. Unplug one (or undock): ~4-6 s later the windows are tiled on the remaining monitor. Ctrl+Alt+W once more there (to change it), plug back in: ~4-6 s later the two-monitor layout from before comes back (same apps in the same places). Turn "Follow monitor changes" off: nothing happens on plug/unplug. Restart Windhawk without pressing the hotkey: plug/unplug does nothing.

### 3. Screen-share guard (done)

- Detection rule (no admin): Windows keeps a record per app under `HKCU\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\graphicsCaptureProgrammatic` and `...\graphicsCaptureWithoutBorder` (store apps as package keys, desktop apps under `NonPackaged` with the exe path, `#` for `\`), values `LastUsedTimeStart` / `LastUsedTimeStop` (FILETIME). Capturing now = start set and stop < start. Seen on this PC (read only): Discord's past shares are there with start/stop about an hour apart, Teams (MSTeams package) and Snipping Tool have keys too. An app counts if its name (exe name, or the package name before `_`, after the last `.`, e.g. `msteams`) is in `streamApps`; desktop apps must also still be running (a crash never writes the stop time).
- Limits (in the readme): apps that don't use Windows.Graphics.Capture (older Zoom, OBS with DXGI/BitBlt display capture) leave no record; Windows doesn't say which monitor is shared, so the main monitor is assumed; browser meetings only if the browser is added (then any browser capture counts). Not used on purpose: microphone/camera records (a call isn't a share).
- Action every 2 s while sharing: windows of `privateApps` on the main monitor are remembered (placement) and moved to the second monitor (same size at most that monitor's work area, centred) or minimized with one monitor; ones that come back to the main monitor are moved again. When sharing ends (or the mod unloads) they get their old placement back (same code as the restore hotkey). Empty Private apps list = off.
- Settings: `streamApps` [Discord, ms-teams, msteams, Teams, Zoom, slack, obs64], `privateApps` [WhatsApp, WhatsApp.Root, Telegram, Signal, OUTLOOK, olk, thunderbird]. `@compilerOptions` gets `-ladvapi32` (registry).
- Test by hand: open WhatsApp/Telegram on the main monitor, start a Discord screen share (any screen): within ~2 s they jump to the other monitor (one monitor: minimized), the Windhawk log says "Screen sharing: discord". Drag one back: it leaves again. Stop sharing: they're back where they were (maximized ones maximized again), log "Screen sharing: ended". Same with Teams (new Teams = msteams package). Zoom: check whether it's noticed at all (limit). Close Discord during a share: guard ends.
