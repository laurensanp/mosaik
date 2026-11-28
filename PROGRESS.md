# Progress: feature round 2026-11-28 (branch `feat/niche-ideas`)

Work file so the round can be resumed in a new session. Delete it before merging into main.
Status per item: todo / doing / done (verified how) / blocked (why).

User's decisions (2026-11-28). Rename and new GitHub presentation come later, after the user picks a design (no rename yet).

| # | Feature | Status |
|---|---|---|
| 1 | Learned weights: the hotkey helper measures foreground time per app and suggests weights. User's concern: you may not be actively doing anything, so wrong data. So: only count while there was keyboard/mouse input in the last ~60 s (GetLastInputInfo), and not while the screen is locked or a fullscreen video/game runs; suggestions only after enough data (e.g. 5 active hours), shown in the install menu / a toast, applied only on confirmation. Data stays local | todo |
| 2 | Preview: holding the tile hotkey shows the layout (outlines on every monitor), releasing arranges. Esc while holding cancels | todo |
| 3 | Screen-share guard: when a streaming/call app shares a screen (Discord, Teams, Zoom, Slack huddles, Google Meet in the browser, OBS, etc.), private apps (WhatsApp, Telegram, Signal, Discord chat when not the one sharing, Outlook...) move off the shared monitor; old layout comes back after. Lists `StreamApps` and `PrivateApps` in settings.json with defaults | todo |
| 4 | Dock memory: when the number/arrangement of monitors changes (dock/undock), re-arrange automatically, or restore the last layout used with that monitor set | todo |
| 5 | Pairs: apps that belong together stay side by side. User asked how it is decided: `Pairs` list in settings.json, plus suggestions from the usage tracker (apps you switch between most often) | todo |

## Notes

- PowerShell 5.1 + C# helper (`Hotkeys.cs`, built by Setup.ps1). No admin, nothing to install. Install line and menu stay as in the global rules.
- Test.ps1 checks settings and layout math; extend it for new logic. Moving the user's real windows is not done by agents without asking.
- Version: see the repo; new features = minor.
