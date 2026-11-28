# Progress: Windhawk mod feature round 2026-11-28 (branch `feat/windhawk-niche`, worktree `C:\Users\laure\git\tile-windows-windhawk`, from `origin/windhawk-mod`)

Work file so the round can be resumed in a new session. Delete it before merging. Status per item: todo / doing / done (verified how) / blocked (why).

The same five features as the PowerShell version (branch `feat/niche-ideas`, its PROGRESS.md has the specs and the user's decisions), in `windhawk/tile-windows.wh.cpp`. The mod is submitted as ramensoftware/windhawk-mods#7987 (open, from laurensanp/windhawk-mods branch `tile-windows`, file `mods/tile-windows.wh.cpp`): nothing gets pushed there without the user's OK.

Names chosen by the user (2026-11-28): tile-windows -> **Mosaik**, claude-github-panel -> **reposide**. Rename after the features are in.

| # | Feature | Status |
|---|---|---|
| 1 | Learned weights (active time only, GetLastInputInfo; suggestions after enough data, applied only on confirm) | done (harness: storage round trip, suggestion math, accepted weights override, setting off; compiles 64/32 bit + real Windhawk headers). Live test open |
| 2 | Hold the hotkey = preview, release = arrange, Esc = cancel | done (harness: preview tiles = slots of the first apply pass incl. monitor offset, minimized list; compiles). Live test open (window drawing, key polling) |
| 3 | Screen-share guard (StreamApps / PrivateApps) | done (harness: defaults, capture record names, in-use rule, real registry read runs; compiles). Live test open (real share) |
| 4 | Dock memory (monitor set changes) | done (harness: set key, value name, stored layout round trip + other set ignored, window matching; compiles). Live test open (real dock/undock) |
| 5 | Pairs (setting + suggestions from switch counts) | done (harness: setting parse, accepted pairs, monitor groups, shared edge over 3 cases x 21 seeds, suggestions; compiles). Live test open |

## How it's built and checked (no live Windhawk test by agents)

- Compile check: Windhawk's own clang (`C:\Program Files\Windhawk\Compiler\bin\clang++.exe`) with `-fsyntax-only`, 64 and 32 bit against `test/stub` + `test/windhawk_api_stub.h` (as CI does) and once with Windhawk's `compile_flags.txt` + its real `include/windhawk_api.h`.
- Harness: `settings.txt` from the settings block (pyyaml isn't installed here and wasn't downloaded: same flattening done with a js-yaml already on disk), harness built with the same clang, `harness.exe settings.txt layout`.

## 1. Learned weights (done)

- Every 2 s on the hotkey thread (thread timer): counts the foreground app only if there was input in the last 60 s (GetLastInputInfo), the input desktop can be opened (not locked), the window isn't fullscreen (games, videos, desktop), the app isn't weight 0 / game folder / LockApp. Also counts switches between two apps (`a|b`, for pairs).
- Stored with `Wh_SetStringValue` as `usage0`..`usage13` (slot = day % 14, first line `day<TAB>n`, overwritten two weeks later, so no index or cleanup needed), saved every minute and on unload.
- Suggestions like the PS version: most-used app 5, others 1 + 4*sqrt(time/top), steps of 0.5, only changes >= 1, nothing before 5 active hours, weight-0 apps never.
- Confirmation (Windhawk has no prompt UI): after a tile hotkey press (you're at the desk; the hotkey gives the process the right to show a window in front), at most every 3 days and never over a fullscreen window, a Yes/No message box on its own thread lists `app: old -> new`; **No is the default button**. Yes stores them in `learnedWeights` and reloads settings; they win over the App weights list. Setting `learnWeights` (default on) off: no tracking, no questions, accepted weights ignored.
- Test by hand: use the PC normally with the mod on until 5+ active hours are collected, then press Ctrl+Alt+W: the question should come (only if some weight is off by 1 or more). No -> nothing changes, no question for 3 days. Yes -> the Windhawk log shows "Learned weights" and the next Ctrl+Alt+W uses them. Leave the PC idle / locked / in a fullscreen game for an hour: that hour must not show up (compare the usage values in the mod's storage before and after, if Windhawk shows them). Turn "Learn weights" off: the accepted weights stop counting.

## 5. Pairs (done)

- Setting `pairs`: entries like `Code + chrome` (or `Code, chrome`), lowercased; an app keeps its first pair; accepted suggestions are stored in `learnedPairs` (only used while Learn weights is on).
- Layout math: the first window of each app is linked to the first window of its partner (`LinkPairs`). `GetMonitorGroups` puts the partner on the monitor of the more important one (not next to a main screen app, which stays alone) and right after it in that group; `GetBestLayout` then prefers candidates where the two slots share an edge (`Touch`), but never shows fewer apps for it (if no layout of that size can, the pair is ignored for that press).
- Suggestions: switch counts from the tracker (feature 1), after 5 active hours, pairs with 50+ switches in 14 days, most first, at most 3, each app once, none that already has a partner or weight 0. Asked in the same Yes/No box as the weights.
- Harness also prints failing check names right now (`%ls`; `%s` printed only the first letter with this compiler).
- Test by hand: set Pairs to `Code + Spotify` (or two apps you have open, one weight 3+, one below), two monitors: Ctrl+Alt+W puts both on the main monitor, touching; press a few times: always touching. With one monitor and many apps: still touching unless that would minimize another app.

## 2. Preview (done)

- `TileWindows` split into `PlanTiling` (windows, weights, monitor groups, random seed per monitor; moves nothing) and `ApplyTiling` (undo snapshot, placement passes, minimizing). The preview draws `GetBestLayout` of the same request, which is exactly the first apply pass; later passes only differ if an app refuses its slot size (as before) or a window closed while holding.
- Hotkey: WM_HOTKEY (key down) makes the plan and starts a 30 ms thread timer that polls `GetAsyncKeyState`: key up before 300 ms = tap = apply at once; still held at 300 ms = preview; key up = apply the plan; Esc = cancel (no undo snapshot, no layout memory change); 20 s cap cancels. Restore hotkey while holding cancels first.
- Preview: one window per monitor work area, `WS_EX_LAYERED | TRANSPARENT | TOPMOST | TOOLWINDOW | NOACTIVATE`, `WM_NCHITTEST` -> HTTRANSPARENT, colour key black + 80% alpha: dark tiles with a blue edge and the process name, a "Minimized: ..." strip at the bottom. Drawn with GDI (`-lgdi32` added to `@compilerOptions`). The message loop now dispatches window messages.
- Limits: Esc also reaches the app in front (with Ctrl+Alt held, rarely does anything). If the foreground app runs as admin, `GetAsyncKeyState` might not see the key; then it acts like a tap (old behaviour). The suggestions question after a held press may open behind other windows (the foreground right from the hotkey can expire while holding).
- Test by hand: tap Ctrl+Alt+W: arranges at once, as before. Hold it: after ~0.3 s outlines with app names on every monitor, clicks go through, focus stays; let go: windows land exactly in the outlines. Hold, press Esc, let go: nothing moves, outlines gone. Hold over a fullscreen game: game keeps focus. Mixed scaling: outlines and text sized right on each monitor.

## 4. Dock memory (done)

- Polling instead of a hidden window for WM_DISPLAYCHANGE: the 2 s tick compares the monitor set key (sorted `rcMonitor` bounds, e.g. `-2560,-200,0,1240;0,0,1920,1080`, so resolution and arrangement changes count too). A new key has to stay the same for 4 s (settle), then it acts once.
- Acts only if setting `followMonitors` (default on) and the tile hotkey was used since the mod started (so the mod still never moves windows for someone who never pressed it), and not while the tile hotkey is held.
- Memory: every `ApplyTiling` stores the result for the current set as `layout<fnv32 of key>` (`set<TAB>key`, then `win<TAB>app<TAB>l<TAB>t<TAB>r<TAB>b<TAB>minimized`; the key inside guards against hash clashes). On a change: known set -> each open window takes the next saved place of its app (visible frame via PlaceWindow, or minimized); windows without a saved place stay; unknown set -> normal tiling (which then gets stored). Undo snapshot is taken first, so Ctrl+Alt+R still goes back to before.
- "Last layout" = the last tiling on that set, not later manual moves.
- Test by hand: two monitors, Ctrl+Alt+W. Unplug one (or undock): ~4-6 s later the windows are tiled on the remaining monitor. Ctrl+Alt+W once more there (to change it), plug back in: ~4-6 s later the two-monitor layout from before comes back (same apps in the same places). Turn "Follow monitor changes" off: nothing happens on plug/unplug. Restart Windhawk without pressing the hotkey: plug/unplug does nothing.

## 3. Screen-share guard (done)

- Detection rule (no admin): Windows keeps a record per app under `HKCU\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\graphicsCaptureProgrammatic` and `...\graphicsCaptureWithoutBorder` (store apps as package keys, desktop apps under `NonPackaged` with the exe path, `#` for `\`), values `LastUsedTimeStart` / `LastUsedTimeStop` (FILETIME). Capturing now = start set and stop < start. Seen on this PC (read only): Discord's past shares are there with start/stop about an hour apart, Teams (MSTeams package) and Snipping Tool have keys too. An app counts if its name (exe name, or the package name before `_`, after the last `.`, e.g. `msteams`) is in `streamApps`; desktop apps must also still be running (a crash never writes the stop time).
- Limits (in the readme): apps that don't use Windows.Graphics.Capture (older Zoom, OBS with DXGI/BitBlt display capture) leave no record; Windows doesn't say which monitor is shared, so the main monitor is assumed; browser meetings only if the browser is added (then any browser capture counts). Not used on purpose: microphone/camera records (a call isn't a share).
- Action every 2 s while sharing: windows of `privateApps` on the main monitor are remembered (placement) and moved to the second monitor (same size at most that monitor's work area, centred) or minimized with one monitor; ones that come back to the main monitor are moved again. When sharing ends (or the mod unloads) they get their old placement back (same code as the restore hotkey). Empty Private apps list = off.
- Settings: `streamApps` [Discord, ms-teams, msteams, Teams, Zoom, slack, obs64], `privateApps` [WhatsApp, WhatsApp.Root, Telegram, Signal, OUTLOOK, olk, thunderbird]. `@compilerOptions` gets `-ladvapi32` (registry).
- Test by hand: open WhatsApp/Telegram on the main monitor, start a Discord screen share (any screen): within ~2 s they jump to the other monitor (one monitor: minimized), the Windhawk log says "Screen sharing: discord". Drag one back: it leaves again. Stop sharing: they're back where they were (maximized ones maximized again), log "Screen sharing: ended". Same with Teams (new Teams = msteams package). Zoom: check whether it's noticed at all (limit). Close Discord during a share: guard ends.
