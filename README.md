<div align="center">

<img src=".github/assets/mosaik-icon.png" width="128" height="128" alt="Mosaik icon">

# Mosaik

**One hotkey, every window in its place.**

</div>

Arranges all your open app windows across all monitors with one hotkey, sized by how much you use each app. Press **Ctrl+Alt+W** to arrange (hold it to see the layout first), **Ctrl+Alt+R** to put every window back where it was before. Only a tiny hotkey helper (about 5 MB) runs in the background; after you sign in, apps open at a normal default size (centered, not tiled) until you press Ctrl+Alt+W; otherwise it only notes which app you are using (for weight suggestions) until you press a hotkey.

- **Main monitor** gets only the apps you work in directly (editor, browser…). Chat, music and tools go to the other monitors.
- **Best fit, not a fixed grid:** each monitor gets the mix of side-by-side columns and stacked rows that gives important apps the most room while every window stays readable.
- **Never unreadable:** windows don't get smaller than 500×300 (scaled with your display scaling). If too many apps are open, the least important ones are minimized.
- **Respects apps' own minimum sizes** (Discord, Steam, Spotify can't get very small) and works them into the layout.
- **Games are left alone** and **keep focus**: pressing either hotkey while in a game doesn't pull you out of it.
- **Real undo:** Ctrl+Alt+R puts each window back exactly as it was before the first Ctrl+Alt+W (size, position, maximized or minimized). Pressing Ctrl+Alt+W several times to try layouts doesn't lose that.
- **Screen-share guard:** while you share your screen (Discord, Teams, Zoom, Google Meet and other sites in Chrome/Edge/Brave...), chat and mail apps move off the shared monitor (or are minimized with one monitor) and come back when the share ends. When Windows only notes that an app captures the screen (Discord, Teams) and no share bar shows which monitor, the main monitor is cleared.
- **Docking:** when you plug in or remove a monitor, windows are re-arranged after a few seconds; with a monitor set you used before, the layout you had with it comes back.
- **Learns your weights** (opt-in, `"LearnWeights": true`): the helper notes which app you are in while you use keyboard or mouse (not when idle, locked or in a fullscreen game/video; stays on your PC, 14 days, deleted when you turn it off). After 5 active hours, Start menu → **Mosaik suggestions** shows better weights and applies them only if you say yes.
- **Preview:** hold Ctrl+Alt+W and every monitor shows boxes with the app names where the windows will go; let go to arrange, press Esc while holding to cancel. A short tap arranges right away.
- **Pairs stay together:** apps you list as a pair (say editor + terminal) always end up next to each other on the same monitor.
- **Reminds you about new apps:** apps it doesn't know yet are listed in `settings.json` with a notification, so you can give them a weight.
- Works with any number of monitors, resolutions and mixed display scaling.

## Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 (built in) — nothing to install

## Install

Paste this into PowerShell:

```powershell
irm https://raw.githubusercontent.com/laurensanp/mosaik/main/install.ps1 | iex
```

It installs to `%LOCALAPPDATA%\Mosaik` and adds the hotkeys **Ctrl+Alt+W** (arrange) and **Ctrl+Alt+R** (undo: windows back to their size, position and state from before).

Run the same line again for a menu: **Update** (keeps your settings), **Settings** (opens `settings.json`), **Uninstall**.

Renamed from Tile Windows: run the line once, your settings move over.

## Settings

Run the install command and choose **Settings**, or edit `settings.json` directly (created from `settings.default.json`; the `_help` block at the top explains every entry). Changes apply on the next keypress.

| Setting | Meaning |
|---|---|
| `New` | Filled in automatically with open apps that have no weight yet. Move each into a group under `Weights`. |
| `Hotkey`, `RestoreHotkey` | Shortcut keys, e.g. `"CTRL+ALT+W"`. After changing them, run the install command again and choose **Update**. |
| `Gap` | Space between windows and to the screen edge, in px at 100% scaling. |
| `MinWidth`, `MinHeight` | Smallest readable window, in px at 100% scaling. |
| `Weights` | Process names (Task Manager → Details, without `.exe`) grouped by how much you use them. |
| `WideApps` | Apps that need width (videos, websites). They get wide slots (~1280 px) instead of narrow columns when possible. |
| `MainScreenApps` | Apps that get the whole main monitor to themselves when open; everything else moves to the other monitors. Optional. |
| `LearnWeights` | `false` (default): nothing is recorded. `true`: the helper notes how long you actively use each app (`usage\` folder, 14 days) for Mosaik suggestions. Set back to `false` and the folder is deleted. |
| `Pairs` | Apps that belong together, e.g. `[["Code", "WindowsTerminal"]]`: same monitor, side by side or stacked, touching. Mosaik suggestions proposes the apps you switch between most. |
| `StreamApps` | Apps that can share your screen. A share is noticed by their share toolbar, the browser's "... is sharing your screen" bar, or Windows' own record that the app is capturing the screen (then the main monitor counts as shared). Empty = guard off. |
| `PrivateApps` | Apps moved off the shared monitor during a share and put back afterwards (not the app that shares). During a share the hotkeys, undo and docking leave them where they are. |
| `ShareWindows` | Window titles or class names (`*` = anything) that mean a share is running, e.g. Zoom's `ZPFloatToolbarClass`. |
| `AtSignIn` | After you sign in, apps open at a plain default size until you press the tile hotkey. `Maximized` apps open maximized instead, `Minimized` apps stay minimized. Optional. |
| `GameFolders` | Anything started from these folders counts as a game and is never touched. |

### Weights

| Weight | Meaning |
|---|---|
| 3 and up | You work in it directly → main monitor. Higher = more space. |
| below 3 | Second monitor (or main, if you have one monitor). Not listed = 1. |
| 0 | Never touch (games, overlays). |

Any number works as a group, e.g. `"4.5": ["Obsidian"]`. Higher weight = more space and minimized later; with equal weights, the app you used most recently stays visible.

## Files

| File | Purpose |
|---|---|
| `install.ps1` | One-line install / update from GitHub |
| `Setup.ps1` | Builds and starts the hotkey helper, adds Start-menu entries, creates your `settings.json` |
| `Hotkeys.cs` | Source of the hotkey helper (built on your PC by Setup, starts with Windows) |
| `Tile-Windows.ps1` | What Ctrl+Alt+W runs |
| `Restore-Windows.ps1` | What Ctrl+Alt+R runs |
| `Share-Guard.ps1` | Started by the helper when a screen share begins: moves private apps off the shared monitor until it ends |
| `Suggest-Weights.ps1` | Start menu → Mosaik suggestions: weights from your usage (`usage\` folder), applied after you confirm |
| `Layout.ps1` | Settings loading and layout math |
| `docks.json` | Created on your PC: the last layout per monitor set (for docking) |
| `minsizes.json` | Created on your PC: the smallest size each app accepted, so the preview matches the result |
| `Native.cs` | Windows calls: find, move, minimize windows |
| `settings.default.json` | Default settings, copied to `settings.json` on first run |
| `Test.ps1` | Checks the settings and the layout math without moving windows |

## Troubleshooting

- **Hotkey does nothing:** run `& "$env:LOCALAPPDATA\Mosaik\Test.ps1"`. A typo in `settings.json` (missing comma, a `\` that isn't doubled) shows up there. Another program may also use the same key combination; pick another one in `settings.json`, then run the install command again and choose **Update**.
- **An app is never arranged:** it may run as administrator (Windows doesn't let normal programs move those), or it has weight 0 / is in a game folder.
- **A closed app opens in its old tiled size:** apps remember their own last size. Press Ctrl+Alt+R before closing them, or maximize them once.

## License

[MIT](LICENSE)
