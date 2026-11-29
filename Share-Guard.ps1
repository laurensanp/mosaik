# Screen-share guard, started by the hotkey helper when a share begins. -Indicator: the window that shows it (Zoom's share
# toolbar, the browser's "... is sharing your screen" bar...); its monitor is the shared one, the guard runs while it is open.
# -App: a share only Windows' capture record shows (Discord, Teams...): Windows doesn't say which monitor, so the main one is
# taken; the guard runs until the helper sets the MosaikShareEnd event (or the helper is gone).
# Meanwhile apps in PrivateApps (except the app that shares) are moved off the shared monitor: to another monitor, or
# minimized if there is only one. Afterwards they go back where they were. Settings: StreamApps, PrivateApps, ShareWindows.
param([long]$Indicator, [string]$App)
. "$PSScriptRoot\Layout.ps1"
$cfg = Read-TileSettings (Get-SettingsFile $PSScriptRoot)
if (-not ('Tiler' -as [type])) { Add-Type -Path "$PSScriptRoot\Native.cs" }
[Tiler]::MakeDpiAware(); Add-Type -AssemblyName System.Windows.Forms
if ($App) {
    $owner = $App; $shared = [Windows.Forms.Screen]::PrimaryScreen
    try { $end = [Threading.EventWaitHandle]::OpenExisting('MosaikShareEnd') } catch { return }
    $running = { -not $end.WaitOne(0) -and (Get-Process MosaikHotkeys -ErrorAction SilentlyContinue) }
} else {
    $ind = [IntPtr]$Indicator; $owner = (Get-AppInfo $ind $cfg).Name
    $shared = [Windows.Forms.Screen]::FromHandle($ind)   # shortcut: the shared monitor is taken to be the one showing the indicator
    $running = { [Tiler]::IsWindow($ind) -and [Tiler]::IsWindowVisible($ind) }
}
$other = @([Windows.Forms.Screen]::AllScreens | Where-Object { $_.DeviceName -ne $shared.DeviceName })[0]
$sharing = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'MosaikSharing')   # exists while a guard runs: Tile-Windows/Restore-Windows leave PrivateApps alone
$moved = @{}   # window -> where it was
while (& $running) {
    $focus = [Tiler]::GetForegroundWindow()
    foreach ($h in [Tiler]::AppWindows([uint32]$PID)) {
        if ($moved.ContainsKey($h) -or [Tiler]::IsIconic($h)) { continue }
        $name = (Get-AppInfo $h $cfg).Name
        if (@($cfg.PrivateApps) -notcontains $name -or $name -eq $owner -or [Windows.Forms.Screen]::FromHandle($h).DeviceName -ne $shared.DeviceName) { continue }
        $v = [Tiler]::Visible($h); $moved[$h] = @{ R = @($v.L, $v.T, ($v.R - $v.L), ($v.B - $v.T)); Max = [Tiler]::IsZoomed($h) }
        if ($other) { $a = $other.WorkingArea; $w = [math]::Min($v.R - $v.L, $a.Width); $hh = [math]::Min($v.B - $v.T, $a.Height)
            [void][Tiler]::Place($h, $a.X + [int](($a.Width - $w) / 2), $a.Y + [int](($a.Height - $hh) / 2), $w, $hh) }
        else { [Tiler]::Minimize($h) }
    }
    [Tiler]::Refocus($focus)
    Start-Sleep -Seconds 2
}
$focus = [Tiler]::GetForegroundWindow()
foreach ($h in $moved.Keys) { if (-not [Tiler]::IsWindow($h)) { continue }; $r = $moved[$h].R
    [void][Tiler]::Place($h, $r[0], $r[1], $r[2], $r[3]); if ($moved[$h].Max) { [void][Tiler]::ShowWindow($h, 3) } }
[Tiler]::Refocus($focus)
