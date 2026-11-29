# Tiles every open app window across all monitors, weighted by how much you use each app (see settings.json).
# Runs on demand from the Start-menu shortcut (Setup.ps1 creates it with the hotkey).
# Hotkey still held when the layout is worked out: it is shown first (boxes with app names on every monitor) and applied
# when you let go; Esc while holding cancels. A short tap applies it right away.
# -Dock (run by the hotkey helper after the monitors changed): the layout last used with these monitors comes back if every
# open window has a place in it, else everything is arranged anew. Each arrangement is remembered per monitor set (docks.json); minimum sizes apps refused to shrink below are kept in minsizes.json.
param([switch]$Dock)
. "$PSScriptRoot\Layout.ps1"
$settingsFile = Get-SettingsFile $PSScriptRoot
$cfg = Read-TileSettings $settingsFile
if (-not ('Tiler' -as [type])) { Add-Type -Path "$PSScriptRoot\Native.cs" }

[Tiler]::MakeDpiAware()                    # real pixels on every monitor, also with mixed display scaling
$focus = [Tiler]::GetForegroundWindow()   # the window (or game) you were in keeps focus
Add-Type -AssemblyName System.Windows.Forms
$screens = @([System.Windows.Forms.Screen]::AllScreens | Sort-Object { -[int]$_.Primary }, { $_.Bounds.X })
$mainX = $screens[0].Bounds.X

# Weigh each open window; weight 0 and anything from a game folder is left alone.
# While a screen share is guarded, private apps stay where the guard put them.
$z = 0; $unknown = New-Object System.Collections.ArrayList; $sharing = Test-Sharing
$items = @([Tiler]::AppWindows([uint32]$PID) | ForEach-Object { $app = Get-AppInfo $_ $cfg
    if ($app.Name -and -not $app.Known) { [void]$unknown.Add($app.Name) }
    if (Test-HeldByGuard $app.Name $cfg $sharing) { $app.W = 0 }
    $comfort = if (@($cfg.WideApps) -contains $app.Name) { 1280 } else { 800 }   # wide apps (videos, websites) prefer wide slots
    if ($app.W -gt 0) { [pscustomobject]@{ H = $_; Name = $app.Name; W = $app.W; Z = $z; Solo = @($cfg.MainScreenApps) -contains $app.Name; MinW = 0; MinH = 0; ComfortW = $comfort } }; $z++ })

# Reminder: open apps without a weight go into "New" in settings.json and a notification asks you to sort them.
$pending = @(@($cfg.New) + @($unknown) | Where-Object { $_ -and -not $cfg.Weights.ContainsKey($_) } | Sort-Object -Unique)
if ((@($cfg.New) -join '|') -ne ($pending -join '|')) {
    [IO.File]::WriteAllText($settingsFile, (Set-NewApps ([IO.File]::ReadAllText($settingsFile)) $pending))
}
if ($pending.Count) {
    $tip = New-Object System.Windows.Forms.NotifyIcon
    $tip.Icon = [System.Drawing.SystemIcons]::Information; $tip.Visible = $true
    $open = $settingsFile; $tip.add_BalloonTipClicked({ Start-Process $open }.GetNewClosure())
    $tip.ShowBalloonTip(8000, 'Mosaik: apps without a weight', ($pending -join ', ') + "`nClick to open settings.json and add them to a weight group.", 'Info')
    $showUntil = (Get-Date).AddSeconds(8)   # keep running briefly so a click on the notification still works
}
if ($items.Count -eq 0) { return }

# Remember how each window looked before the first tiling, so Ctrl+Alt+R (Restore-Windows.ps1) can put it back.
# Pressing Ctrl+Alt+W again keeps what was saved first; closed windows are dropped.
$undoFile = Join-Path $env:TEMP 'mosaik-undo.txt'
$undo = [ordered]@{}
if (Test-Path $undoFile) { foreach ($line in Get-Content $undoFile) { $k, $v = $line -split "`t", 2; if ($v -and [Tiler]::IsWindow([IntPtr][long]$k)) { $undo[$k] = $v } } }
foreach ($it in $items) { $k = [string][long]$it.H; if (-not $undo.Contains($k)) { $p = [Tiler]::SavePlacement($it.H); if ($p) { $undo[$k] = $p } } }
Set-Content $undoFile @($undo.Keys | ForEach-Object { "$_`t$($undo[$_])" })
# Most-used first; ties keep z-order (PS 5.1 Sort-Object isn't stable, hence Z).
$items = @($items | Sort-Object -Property @{ e = 'W'; Descending = $true }, @{ e = 'Z' })

$dockFile = Join-Path $PSScriptRoot 'docks.json'; $monKey = Get-MonitorKey @($screens | ForEach-Object { $_.Bounds }); $docks = @{}
if (Test-Path $dockFile) { try { (Get-Content $dockFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $docks[$_.Name] = @($_.Value) } } catch { } }
if ($Dock -and $docks.ContainsKey($monKey)) {
    $back = Get-DockRestore $items $docks[$monKey]
    if ($back) {
        for ($i = 0; $i -lt $items.Count; $i++) { $r = $back[$i].R; if ($r) { [void][Tiler]::Place($items[$i].H, $r[0], $r[1], $r[2], $r[3]) } else { [Tiler]::Minimize($items[$i].H) } }
        [Tiler]::Refocus($focus); return
    }
}
$groups = Get-MonitorGroups $items $screens.Count $cfg.Pairs

# Each press picks another good layout at random (columns, rows, mirrored...), never the one shown last on that monitor.
$lastFile = Join-Path $env:TEMP 'mosaik-last.txt'
$last = @(if (Test-Path $lastFile) { Get-Content $lastFile }); $sigs = New-Object string[] $screens.Count
$mons = @(for ($m = 0; $m -lt $screens.Count; $m++) { $a = $screens[$m].WorkingArea
    # Sizes in settings are at 100% scaling; this monitor may be scaled (e.g. 150% on a 4K laptop).
    $sc = [Tiler]::ScaleAt($a.X + $a.Width / 2, $a.Y + $a.Height / 2); $h = [int]([int]($cfg.Gap * $sc) / 2)
    [pscustomobject]@{ A = $a; Sc = $sc; H = $h; Gap = 2 * $h; Seed = (Get-Random -Minimum 1 -Maximum ([int]::MaxValue)); Avoid = $(if ($m -lt $last.Count) { $last[$m] } else { '' }) } })
# Minimum sizes learned from earlier presses (minsizes.json): the first press with an app not seen before may still differ
# from the preview once; from then on the preview already knows what the app needs.
$minFile = Join-Path $PSScriptRoot 'minsizes.json'; $minSizes = Read-MinSizes $minFile
for ($m = 0; $m -lt $screens.Count; $m++) { foreach ($it in $groups[$m]) { $k = $minSizes[$it.Name]
    if ($k) { $it.MinW = [int][Math]::Ceiling($k[0] * $mons[$m].Sc); $it.MinH = [int][Math]::Ceiling($k[1] * $mons[$m].Sc) } } }
# Pick the best mix of columns and stacked rows; apps that don't fit readably are minimized (least important first).
function Get-Plan($p, $g) {
    $a = $p.A; $sc = $p.Sc; $h = $p.H; $gap = $p.Gap
    Get-BestLayout ([double[]]@($g | ForEach-Object { $_.W })) ([int[]]@($g | ForEach-Object { $_.MinW })) ([int[]]@($g | ForEach-Object { $_.MinH })) `
        ($a.X + $h) ($a.Y + $h) ($a.Width - $gap) ($a.Height - $gap) ($a.X -lt $mainX) $gap ([int]($cfg.MinWidth * $sc)) ([int]($cfg.MinHeight * $sc)) `
        ([int[]]@($g | ForEach-Object { [int]($_.ComfortW * $sc) })) ([int](600 * $sc)) $p.Seed $p.Avoid (Get-PairIndexes $g $cfg.Pairs)
}
$plans = @(for ($m = 0; $m -lt $screens.Count; $m++) { if ($groups[$m].Count) { Get-Plan $mons[$m] $groups[$m] } else { $null } })

# Preview: one see-through, click-through, topmost form per monitor that never takes focus; a box with the app name per window.
function Show-Preview {
    for ($m = 0; $m -lt $screens.Count; $m++) { $b = $screens[$m].Bounds; $p = $mons[$m]; $L = $plans[$m]; $g = $groups[$m]
        $f = New-Object Windows.Forms.Form
        $f.Text = 'Mosaik preview'; $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.Bounds = $b; $f.TopMost = $true; $f.ShowInTaskbar = $false; $f.AutoScaleMode = 'None'
        $f.BackColor = [Drawing.Color]::Magenta; $f.TransparencyKey = $f.BackColor; $f.Opacity = 0.85   # magenta = fully see-through
        $boxes = @(if ($L) { for ($j = 0; $j -lt $L.Count; $j++) { $s = $L.Slots[$j]
            @{ R = New-Object Drawing.Rectangle ($s[0] + $p.H - $b.X), ($s[1] + $p.H - $b.Y), ($s[2] - $p.Gap), ($s[3] - $p.Gap); Name = $g[$j].Name } } })
        $hidden = @(if ($L) { for ($j = $L.Count; $j -lt $g.Count; $j++) { $g[$j].Name } })
        $f.Tag = @{ Boxes = $boxes; Hidden = $hidden; Font = New-Object Drawing.Font 'Segoe UI', ([float](22 * $p.Sc)), ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel) }
        $f.add_Paint({ param($s, $e) Write-Preview $e.Graphics $s.Tag })
        [Tiler]::ShowPassive($f.Handle)
        $f
    }
}
function Write-Preview($gr, $t) {
    $fill = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(30, 58, 95)); $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(110, 170, 255)), 4
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
    foreach ($x in $t.Boxes) { $r = $x.R; $gr.FillRectangle($fill, $r); $gr.DrawRectangle($pen, $r.X + 2, $r.Y + 2, $r.Width - 4, $r.Height - 4)
        $gr.DrawString($x.Name, $t.Font, [Drawing.Brushes]::White, [Drawing.RectangleF]$r, $mid) }
    if ($t.Hidden.Count -and $t.Boxes.Count) { $r = $t.Boxes[$t.Boxes.Count - 1].R
        $gr.DrawString('Minimized: ' + ($t.Hidden -join ', '), $t.Font, [Drawing.Brushes]::White, [float]($r.X + 10), [float]($r.Bottom - $t.Font.Height - 10)) }
}

$keys = Get-HotkeyKeys $cfg.Hotkey
# An app run as administrator in front hides the key state from us: then the hotkey helper's MosaikHeld event says it is held.
$fpid = 0; [void][Tiler]::GetWindowThreadProcessId($focus, [ref]$fpid)
$held = $null; if (-not [Tiler]::CanMove($fpid)) { try { $held = [Threading.EventWaitHandle]::OpenExisting('MosaikHeld') } catch { } }
function Test-Held { if ($held) { return $held.WaitOne(0) }; foreach ($k in $keys) { if ([Tiler]::KeyDown($k)) { return $true } }; $false }
if (Test-Held) {
    $forms = @(Show-Preview)
    $mods = 0; foreach ($k in $keys) { $mods = $mods -bor [int]@{ 0x11 = 2; 0x12 = 1; 0x10 = 4; 0x5B = 8 }[$k] }   # the held hotkey's MOD_ flags
    [Tiler]::GrabEsc($mods, $true)
    while (-not ($cancel = [Tiler]::PumpEsc()) -and (Test-Held)) { Start-Sleep -Milliseconds 20 }   # Esc checked once more after the release
    [Tiler]::GrabEsc(0, $false)
    foreach ($f in $forms) { $f.Dispose() }
    if ($cancel) { if ($tip) { $tip.Dispose() }; return }
}

try { [Threading.EventWaitHandle]::OpenExisting('MosaikTiled').Set() } catch { }   # ends the sign-in default sizing (Restore-Windows.ps1 -Startup)
for ($m = 0; $m -lt $screens.Count; $m++) { $g = $groups[$m]; $h = $mons[$m].H; $gap = $mons[$m].Gap
    # If an app refuses to get as small as its slot, its real size is remembered and the layout is worked out again.
    $count = 0
    for ($pass = 0; $pass -lt 8 -and $g.Count; $pass++) {
        $layout = if ($pass -eq 0) { $plans[$m] } else { Get-Plan $mons[$m] $g }   # first pass: exactly what the preview showed
        $sigs[$m] = $layout.Sig; $count = $layout.Count
        $again = $false; $cannotMove = @()
        for ($j = 0; $j -lt $count; $j++) { $s = $layout.Slots[$j]; $it = $g[$j]
            $placed = [Tiler]::Place($it.H, $s[0] + $h, $s[1] + $h, $s[2] - $gap, $s[3] - $gap)
            if ($placed -eq [Tiler]::Placed) { continue }
            $again = $true
            if ($placed -eq [Tiler]::CannotMove) { $cannotMove += $it; continue }   # e.g. an app running as administrator: leave it, lay out the rest again
            $v = [Tiler]::Visible($it.H)
            if ($v.R - $v.L -gt $s[2] - $gap + 2) { $it.MinW = $v.R - $v.L + $gap }
            if ($v.B - $v.T -gt $s[3] - $gap + 2) { $it.MinH = $v.B - $v.T + $gap }
        }
        foreach ($it in $cannotMove) { $g.Remove($it) }
        $count -= $cannotMove.Count   # they were all among the first $count
        if (-not $again) { break }
    }
    # Minimized only now that the layout is final: a slot freed by a window that can't be moved goes to the next app.
    for ($j = $count; $j -lt $g.Count; $j++) { [Tiler]::Minimize($g[$j].H) }
}

Set-Content $lastFile $sigs
$grown = $false
for ($m = 0; $m -lt $screens.Count; $m++) { foreach ($it in $groups[$m]) { if ($it.MinW -or $it.MinH) { if (Update-MinSizes $minSizes $it.Name $it.MinW $it.MinH $mons[$m].Sc) { $grown = $true } } } }
if ($grown) { try { [IO.File]::WriteAllText($minFile, ($minSizes | ConvertTo-Json -Depth 3)) } catch { } }
$docks[$monKey] = @($items | ForEach-Object { $v = [Tiler]::Visible($_.H)
    @{ H = [long]$_.H; Name = $_.Name; R = $(if ([Tiler]::IsIconic($_.H)) { $null } else { @($v.L, $v.T, ($v.R - $v.L), ($v.B - $v.T)) }) } })
try { [IO.File]::WriteAllText($dockFile, ($docks | ConvertTo-Json -Depth 5)) } catch { }
[Tiler]::Refocus($focus)   # in case Windows moved focus anyway

if ($tip) { while ((Get-Date) -lt $showUntil) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }; $tip.Dispose() }
