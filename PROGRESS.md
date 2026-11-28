# Progress: Windhawk mod feature round 2026-11-28 (branch `feat/windhawk-niche`, worktree `C:\Users\laure\git\tile-windows-windhawk`, from `origin/windhawk-mod`)

Work file so the round can be resumed in a new session. Delete it before merging. Status per item: todo / doing / done (verified how) / blocked (why).

The same five features as the PowerShell version (branch `feat/niche-ideas`, its PROGRESS.md has the specs and the user's decisions), in `windhawk/tile-windows.wh.cpp`. The mod is submitted as ramensoftware/windhawk-mods#7987 (open, from laurensanp/windhawk-mods branch `tile-windows`, file `mods/tile-windows.wh.cpp`): nothing gets pushed there without the user's OK.

Names chosen by the user (2026-11-28): tile-windows -> **Mosaik**, claude-github-panel -> **reposide**. Rename after the features are in.

| # | Feature | Status |
|---|---|---|
| 1 | Learned weights (active time only, GetLastInputInfo; suggestions after enough data, applied only on confirm) | done (harness: storage round trip, suggestion math, accepted weights override, setting off; compiles 64/32 bit + real Windhawk headers). Live test open |
| 2 | Hold the hotkey = preview, release = arrange, Esc = cancel | todo |
| 3 | Screen-share guard (StreamApps / PrivateApps) | todo |
| 4 | Dock memory (monitor set changes) | todo |
| 5 | Pairs (setting + suggestions from switch counts) | todo |

## How it's built and checked (no live Windhawk test by agents)

- Compile check: Windhawk's own clang (`C:\Program Files\Windhawk\Compilerin\clang++.exe`) with `-fsyntax-only`, 64 and 32 bit against `test/stub` + `test/windhawk_api_stub.h` (as CI does) and once with Windhawk's `compile_flags.txt` + its real `include/windhawk_api.h`.
- Harness: `settings.txt` from the settings block (pyyaml isn't installed here and wasn't downloaded: same flattening done with a js-yaml already on disk), harness built with the same clang, `harness.exe settings.txt layout`.

## 1. Learned weights (done)

- Every 2 s on the hotkey thread (thread timer): counts the foreground app only if there was input in the last 60 s (GetLastInputInfo), the input desktop can be opened (not locked), the window isn't fullscreen (games, videos, desktop), the app isn't weight 0 / game folder / LockApp. Also counts switches between two apps (`a|b`, for pairs).
- Stored with `Wh_SetStringValue` as `usage0`..`usage13` (slot = day % 14, first line `day<TAB>n`, overwritten two weeks later, so no index or cleanup needed), saved every minute and on unload.
- Suggestions like the PS version: most-used app 5, others 1 + 4*sqrt(time/top), steps of 0.5, only changes >= 1, nothing before 5 active hours, weight-0 apps never.
- Confirmation (Windhawk has no prompt UI): after a tile hotkey press (you're at the desk; the hotkey gives the process the right to show a window in front), at most every 3 days and never over a fullscreen window, a Yes/No message box on its own thread lists `app: old -> new`; **No is the default button**. Yes stores them in `learnedWeights` and reloads settings; they win over the App weights list. Setting `learnWeights` (default on) off: no tracking, no questions, accepted weights ignored.
- Test by hand: use the PC normally for 5+ active hours with the mod on (or: in Windhawk's mod storage... not editable, so just wait), press Ctrl+Alt+W, the question should come; No -> nothing changes, asked again after 3 days; Yes -> next Ctrl+Alt+W uses the new weights (log shows "Learned weights"). Lock the screen / play fullscreen for a while: that time must not count (check the log line list after Yes, or compare numbers).
