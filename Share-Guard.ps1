# Screen-share guard, started by the hotkey helper when a share begins. -Indicator: the window that shows it (Zoom's share
# toolbar, the browser's "... is sharing your screen" bar...). While that window is open, apps in PrivateApps (except the app
# that shares) are moved off the monitor it is on: to another monitor, or minimized if there is only one. When it closes,
# they go back where they were. Settings: StreamApps, PrivateApps, ShareWindows.
param([long]$Indicator)
. "$PSScriptRoot\Layout.ps1"
$cfg = Read-TileSettings (Get-SettingsFile $PSScriptRoot)
if (-not ('Tiler' -as [type])) { Add-Type -Path "$PSScriptRoot\Native.cs" }
[Tiler]::MakeDpiAware(); Add-Type -AssemblyName System.Windows.Forms
$ind = [IntPtr]$Indicator; $owner = (Get-AppInfo $ind $cfg).Name
$shared = [Windows.Forms.Screen]::FromHandle($ind)   # shortcut: the shared monitor is taken to be the one showing the indicator
$other = @([Windows.Forms.Screen]::AllScreens | Where-Object { $_.DeviceName -ne $shared.DeviceName })[0]
$moved = @{}   # window -> where it was
while ([Tiler]::IsWindow($ind) -and [Tiler]::IsWindowVisible($ind)) {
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
