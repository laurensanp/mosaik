# Checks the settings files and the layout math without moving any window. Prints "all tests ok" or throws.
$ErrorActionPreference = 'Stop'   # any error fails the test run
. "$PSScriptRoot\Layout.ps1"

$cfg = Read-TileSettings "$PSScriptRoot\settings.default.json"
if ($cfg.Weights['code'] -lt 3 -or $cfg.Weights['Discord'] -ne 2.5 -or @($cfg.WideApps) -notcontains 'chrome') { throw "weights not read from settings.default.json" }
if (Test-Path "$PSScriptRoot\settings.json") { $null = Read-TileSettings "$PSScriptRoot\settings.json" }   # your own settings must load too

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("tw-test-" + [guid]::NewGuid()); New-Item -ItemType Directory $tmp | Out-Null
Copy-Item "$PSScriptRoot\settings.default.json" $tmp
try { if (-not (Test-Path (Get-SettingsFile $tmp))) { throw "settings.json not created from defaults" } } finally { Remove-Item $tmp -Recurse }

# Checks a layout: shown slots inside the area, readable, no two overlapping.
function Assert-Layout($L, [int]$n, [string]$what) {
    $shown = @(0..($L.Count - 1) | ForEach-Object { , $L.Slots[$_] })
    if ($L.Count -lt 1 -or $L.Count -gt $n) { throw "$what : shows $($L.Count) of $n" }
    foreach ($s in $shown) { if ($s[0] -lt 0 -or $s[1] -lt 0 -or $s[0] + $s[2] -gt 1896 -or $s[1] + $s[3] -gt 1014) { throw "$what : slot outside screen $s" }
        if ($L.Count -gt 1 -and ($s[2] - 12 -lt 500 -or $s[3] - 12 -lt 300)) { throw "$what : unreadable slot $s" } }
    for ($i = 0; $i -lt $shown.Count; $i++) { for ($j = $i + 1; $j -lt $shown.Count; $j++) { $a = $shown[$i]; $b = $shown[$j]
        if ($a[0] -lt $b[0] + $b[2] -and $b[0] -lt $a[0] + $a[2] -and $a[1] -lt $b[1] + $b[3] -and $b[1] -lt $a[1] + $a[3]) { throw "$what : slots overlap" } } }
}
function Get-L([double[]]$w, [int[]]$nw = @(), [int[]]$nh = @(), [bool]$right = $false) { Get-BestLayout $w $nw $nh 0 0 1896 1014 $right 12 500 300 }

foreach ($case in @(@(5), @(5, 4, 4), @(2.5, 2, 2, 1.5), @(1, 1, 1, 1, 1, 1), @(3, 3, 3, 3), @(2, 1))) { $L = Get-L $case; Assert-Layout $L $case.Count "$case" }
$L = Get-L @(5, 4, 4); if ($L.Count -ne 3) { throw "3 main apps should all fit" }
if ($L.Slots[0][2] * $L.Slots[0][3] -le $L.Slots[1][2] * $L.Slots[1][3]) { throw "most important app should get the most area" }
$L = Get-L @(1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1); Assert-Layout $L 12 "12 apps"; if ($L.Count -gt 9) { throw "12 apps can't all be readable" }
$L = Get-L @(2.5, 2, 2) @(952, 0, 0); Assert-Layout $L 3 "Discord min width"; if ($L.Slots[0][2] -lt 952) { throw "Discord's minimum width ignored" }
$L = Get-L @(2, 2) @(1200, 1200); if ($L.Count -ne 2 -or $L.Slots[0][0] -ne $L.Slots[1][0]) { throw "two wide apps should stack" }
$L = Get-L @(2, 2) @(1200, 1200) @(800, 800); if ($L.Count -ne 1) { throw "two big apps (1200x800) cannot share one screen" }
$L = Get-L @(2, 2) @() @(800, 800); if ($L.Count -ne 2 -or $L.Slots[0][1] -ne $L.Slots[1][1]) { throw "two tall apps should go side by side" }
$L = Get-BestLayout ([double[]]@(5, 5, 4)) ([int[]]@(0, 0, 614)) @() 0 0 1896 1014 $false 12 500 300 ([int[]]@(800, 1280, 800)); Assert-Layout $L 3 "wide Brave"; if ($L.Slots[1][2] -lt 1000) { throw "a wide app should get a wide slot" }
$L = Get-L @(2.5, 2, 2, 1.5) @(814, 812, 0, 0) @(0, 612, 0, 0); Assert-Layout $L 4 "Discord+Spotify"; if ($L.Count -lt 3) { throw "Discord, Spotify and one more should fit (Spotify stacked)" }
$L = Get-L @(5, 5, 4.5) @(0, 0, 614); if ($L.Slots[0][0] -eq $L.Slots[1][0] -and $L.Slots[1][0] -eq $L.Slots[2][0]) { throw "three flat full-width rows should lose against a mix (comfort scoring broken?)" }
$L = Get-L @(3, 2) @() @(800, 800) $true; if ($L.Count -ne 2 -or $L.Slots[0][0] -le $L.Slots[1][0]) { throw "mirrored layout should put the main app on the right" }

$seen = @{}; foreach ($s in 1..30) { $L = Get-BestLayout ([double[]]@(5, 4.5, 2.5)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 $s ''; Assert-Layout $L 3 "random $s"; $seen[$L.Sig] = 1 }
if ($seen.Count -lt 3) { throw "random layouts should vary" }
$a = Get-BestLayout ([double[]]@(5, 4.5)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 7 ''; $b = Get-BestLayout ([double[]]@(5, 4.5)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 7 $a.Sig
if ($a.Sig -eq $b.Sig) { throw "random layout should not repeat the last one" }
foreach ($s in 0..40) { $L = Get-BestLayout ([double[]]@(5, 4.5, 2.5, 2)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 $s ''
    for ($i = 0; $i -lt $L.Count; $i++) { if ($L.Slots[$i][2] -ge 1896 -and $L.Slots[$i][3] * 2 -lt 1014) { throw "full-width tile less than half the screen tall (seed $s)" } } }
foreach ($s in 1..20) { $L = Get-BestLayout ([double[]]@(5, 2)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 $s ''; if ($L.Slots[0][1] -ne $L.Slots[1][1]) { throw "two apps should always be side by side" } }
$it = @(3, 3, 2, 1, 1) | ForEach-Object { [pscustomobject]@{ W = $_ } }
$g = Get-MonitorGroups $it 2; if ($g[0].Count -ne 2 -or $g[1].Count -ne 3) { throw "main monitor should get only weight-3 apps" }
$g = Get-MonitorGroups @($it[3], $it[4]) 2; if ($g[0].Count -ne 1) { throw "main monitor should get the top app when none is weight 3" }
$solo = @($it) + [pscustomobject]@{ W = 2; Solo = $true }
$g = Get-MonitorGroups $solo 2; if ($g[0].Count -ne 1 -or -not $g[0][0].Solo -or $g[1].Count -ne 5) { throw "a MainScreenApp should get the main monitor alone" }
$g = Get-MonitorGroups $it 1; if ($g[0].Count -ne 5) { throw "single monitor should get everything" }

$t = Set-NewApps "{`n    `"New`": [`"a`"],`n    `"Gap`": 12`n}" @('a', 'b'); if ($t -notmatch '"New": \["a", "b"\],\s+"Gap": 12') { throw "New list not written: $t" }
$t = Set-NewApps '{ "New": ["a", "b"] }' @(); if ($t -ne '{ "New": [] }') { throw "New list not cleared: $t" }
# Learned weights: usage files summed, suggestions only after 5 active hours, Weights block rewritten and still readable.
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("tw-test-" + [guid]::NewGuid()); New-Item -ItemType Directory "$tmp\usage" | Out-Null
try {
    Set-Content "$tmp\usage\2026-11-27.json" '{"Time":{"Code":10000,"Spotify":900},"Switches":{"Code|chrome":30}}'
    Set-Content "$tmp\usage\2026-11-28.json" '{"Time":{"code":5000,"chrome":3000,"NewApp":4000,"MosaikHotkeys":2},"Switches":{"Code|chrome":5,"Code|MosaikHotkeys":1}}'
    $u = Get-Usage $tmp
} finally { Remove-Item $tmp -Recurse }
if ($u.Time['Code'] -ne 15000 -or $u.Switches['Code|chrome'] -ne 35) { throw "usage files not summed: $($u.Time['Code'])" }
if ($u.Time.ContainsKey('MosaikHotkeys') -or $u.Switches.Count -ne 1) { throw "Mosaik's own helper should not count as app use" }
$w = @{ 'Code' = 5.0; 'Spotify' = 2.0; 'chrome' = 5.0; 'javaw' = 0.0 }
$by = @{}; foreach ($x in @(Get-WeightSuggestions $u.Time $w)) { $by[$x.Name] = $x.New }
if ($by.ContainsKey('Code') -or $by.ContainsKey('Spotify')) { throw "top app and weights that are close enough should not change" }
if ($by['chrome'] -ne 3 -or $by['NewApp'] -ne 3) { throw "suggested weights wrong: chrome $($by['chrome']), NewApp $($by['NewApp'])" }
if (@(Get-WeightSuggestions @{ 'Code' = 3600 } $w).Count) { throw "no suggestions before 5 active hours" }
if (@(Get-WeightSuggestions @{ 'javaw' = 99999; 'Code' = 50000 } $w | Where-Object { $_.Name -eq 'javaw' }).Count) { throw "weight-0 apps must stay" }
$text = Set-Weights ([IO.File]::ReadAllText("$PSScriptRoot\settings.default.json")) @{ 'Code' = 5.0; 'chrome' = 3.0; 'x y' = 2.5; 'javaw' = 0.0 }
$tmp = [IO.Path]::GetTempFileName(); try { [IO.File]::WriteAllText($tmp, $text); $c = Read-TileSettings $tmp } finally { Remove-Item $tmp }
if ($c.Weights['chrome'] -ne 3 -or $c.Weights['x y'] -ne 2.5 -or $c.Weights.Count -ne 4 -or $text -notmatch '"5": \["Code"\],\s+"3": \["chrome"\]') { throw "Weights not rewritten: $text" }
# Pairs: same monitor, right after the more important app, and touching slots in every random layout.
$pairs = @(, @('Code', 'WindowsTerminal'))
$it = @(@('Code', 5), @('chrome', 5), @('Spotify', 2), @('WindowsTerminal', 2), @('Discord', 2.5)) | ForEach-Object { [pscustomobject]@{ Name = $_[0]; W = $_[1] } }
$it = @($it | Sort-Object { - $_.W })
$g = Get-MonitorGroups $it 2 $pairs
$n = @($g[0] | ForEach-Object { $_.Name }); if ($g[0].Count -ne 3 -or $n[[array]::IndexOf($n, 'Code') + 1] -ne 'WindowsTerminal' -or $g[1].Count -ne 2) { throw "pair partner should follow Code to the main monitor: $($g[0].Name)" }
if ((Get-PairIndexes $g[0] $pairs) -join ',' -ne [array]::IndexOf($n, 'Code') -or (Get-PairIndexes $g[1] $pairs).Count) { throw "pair indexes wrong" }
if (-not (Test-Pair $pairs 'windowsterminal' 'code') -or (Test-Pair $pairs 'Code' 'chrome')) { throw "Test-Pair wrong" }
$apart = 0
foreach ($s in 1..30) {
    $free = Get-BestLayout ([double[]]@(1, 1, 1, 1, 1, 1)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 $s ''
    if (-not (Test-Touch $free.Slots[1] $free.Slots[2])) { $apart++ }
    $L = Get-BestLayout ([double[]]@(1, 1, 1, 1, 1, 1)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 $s '' @(1)
    Assert-Layout $L 6 "pair seed $s"; if ($L.Count -ne $free.Count -or -not (Test-Touch $L.Slots[1] $L.Slots[2])) { throw "paired apps 1 and 2 should touch (seed $s)" }
}
if (-not $apart) { throw "test is too weak: without the pair, 1 and 2 always touch" }
$L = Get-BestLayout ([double[]]@(5, 4, 3)) @() @() 0 0 1896 1014 $false 12 500 300 @() 600 0 '' @(0); if (-not (Test-Touch $L.Slots[0] $L.Slots[1])) { throw "pair with seed 0" }
$sw = @{ 'Code|WindowsTerminal' = 50; 'Code|chrome' = 80; 'Discord|Spotify' = 5 }
$ps = @(Get-PairSuggestions $sw $pairs); if ($ps.Count -ne 1 -or $ps[0][0] -ne 'Code' -or $ps[0][1] -ne 'chrome') { throw "pair suggestions wrong: $($ps | % { $_ -join '+' })" }
$text = [IO.File]::ReadAllText("$PSScriptRoot\settings.default.json")
foreach ($t in @((Set-Pairs $text (@($pairs) + $ps)), (Set-Pairs ($text -replace '\s*"Pairs": \[\],', '') (@($pairs) + $ps)))) {
    $tmp = [IO.Path]::GetTempFileName(); try { [IO.File]::WriteAllText($tmp, $t); $c = Read-TileSettings $tmp } finally { Remove-Item $tmp }
    if (@($c.Pairs).Count -ne 2 -or -not (Test-Pair $c.Pairs 'chrome' 'code') -or -not (Test-Pair $c.Pairs 'Code' 'WindowsTerminal')) { throw "Pairs not written: $t" }
    $t2 = Set-Pairs $t @(, @('a', 'b')); $tmp = [IO.Path]::GetTempFileName(); try { [IO.File]::WriteAllText($tmp, $t2); $c = Read-TileSettings $tmp } finally { Remove-Item $tmp }
    if (@($c.Pairs).Count -ne 1 -or -not (Test-Pair $c.Pairs 'a' 'b')) { throw "one pair not read back: $(@($c.Pairs).Count)" }
}
# Preview: the keys checked while the hotkey is held.
if ((Get-HotkeyKeys 'CTRL+ALT+W') -join ',' -ne '17,18,87' -or (Get-HotkeyKeys 'win+shift+F2') -join ',' -ne '91,92,16,113') { throw "hotkey keys wrong: $(Get-HotkeyKeys 'win+shift+F2')" }
# Dock memory: monitor set key ignores order; saved places match the same window, else the same app; unknown window = no restore.
$r = { param($x, $y, $w, $h) [pscustomobject]@{ X = $x; Y = $y; Width = $w; Height = $h } }
$k1 = Get-MonitorKey @((& $r 0 0 1920 1080), (& $r -1920 0 1920 1080)); $k2 = Get-MonitorKey @((& $r -1920 0 1920 1080), (& $r 0 0 1920 1080))
if ($k1 -ne $k2 -or $k1 -eq (Get-MonitorKey @(& $r 0 0 1920 1080))) { throw "monitor key wrong: $k1 / $k2" }
$saved = @('{"H":11,"Name":"Code","R":[0,0,900,1000]}', '{"H":12,"Name":"chrome","R":[900,0,900,1000]}', '{"H":13,"Name":"chrome","R":null}') | ConvertFrom-Json
$open = @([pscustomobject]@{ H = [IntPtr]13; Name = 'chrome' }, [pscustomobject]@{ H = [IntPtr]99; Name = 'Code' })
$b = Get-DockRestore $open $saved; if ($b.Count -ne 2 -or $null -ne $b[0].R -or $b[1].R[2] -ne 900) { throw "dock restore should match window 13 and Code by name" }
$b = Get-DockRestore @([pscustomobject]@{ H = [IntPtr]14; Name = 'chrome' }, [pscustomobject]@{ H = [IntPtr]15; Name = 'chrome' }) $saved; if ($b.Count -ne 2 -or $b[0] -eq $b[1]) { throw "two chrome windows need two saved places" }
if ($null -ne (Get-DockRestore @([pscustomobject]@{ H = [IntPtr]1; Name = 'Spotify' }) $saved)) { throw "an unknown app means: arrange anew" }
# Learned minimum sizes: stored at 100%, only grow, survive a save/load, scale back up on a scaled monitor.
$ms = @{}; $mf = Join-Path ([IO.Path]::GetTempPath()) ("tw-min-" + [guid]::NewGuid() + ".json")
try {
    if (-not (Update-MinSizes $ms 'Discord' 900 500 1.5) -or $ms['Discord'][0] -ne 600) { throw "min size not stored at 100%" }
    if (Update-MinSizes $ms 'discord' 800 400 1.5) { throw "a smaller or equal minimum must not change anything" }
    if (-not (Update-MinSizes $ms 'Discord' 1000 100 1.0) -or $ms['Discord'][0] -ne 1000 -or $ms['Discord'][1] -ne 500 / 1.5) { throw "min size should only grow" }
    [IO.File]::WriteAllText($mf, ($ms | ConvertTo-Json -Depth 3)); $back = Read-MinSizes $mf
    $w = [int][Math]::Ceiling($back['DISCORD'][0] * 1.5); $h = [int][Math]::Ceiling($back['Discord'][1] * 1.5)
    if ($w -ne 1500 -or $h -ne 500 -or (Update-MinSizes $back 'Discord' $w $h 1.5)) { throw "min size load/scale wrong or creeps: $w x $h" }
    if ((Read-MinSizes "$mf.missing").Count) { throw "missing file should give an empty table" }
} finally { Remove-Item $mf -ErrorAction SilentlyContinue }
# Screen-share guard: an older settings.json without the newer lists gets them from settings.default.json.
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("tw-test-" + [guid]::NewGuid()); New-Item -ItemType Directory $tmp | Out-Null
try {
    Copy-Item "$PSScriptRoot\settings.default.json" $tmp
    $old = [IO.File]::ReadAllText("$PSScriptRoot\settings.default.json") -replace '\s*"(StreamApps|PrivateApps|ShareWindows|Pairs)": \[[^\]]*\],', ''
    if ($old -match '"PrivateApps": \[') { throw "test setup: lists not removed" }
    [IO.File]::WriteAllText("$tmp\settings.json", $old); $c = Read-TileSettings "$tmp\settings.json"
} finally { Remove-Item $tmp -Recurse }
if (@($c.PrivateApps) -notcontains 'WhatsApp' -or @($c.StreamApps) -notcontains 'Zoom' -or @($c.ShareWindows) -notcontains 'ZPFloatToolbarClass' -or $null -eq $c.Pairs) { throw "defaults for newer settings missing" }
# Screen-share guard, capture record (helper, Hotkeys.cs compiled in memory, called by reflection; Main never runs): app names
# from registry key names, "capturing" = started, not stopped since, a StreamApps app, a desktop app still running.
$hk = Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\Hotkeys.cs" -Raw) -PassThru -WarningAction SilentlyContinue | Where-Object Name -eq 'Hotkeys'
function Invoke-Helper($name, [object[]]$a) { $hk.GetMethod($name, [Reflection.BindingFlags]'NonPublic,Static').Invoke($null, $a) }
foreach ($t in @(@('C:#Users#me#AppData#Local#Discord#app-1.0.9#Discord.exe', $false, 'Discord'), @('MSTeams_8wekyb3d8bbwe', $true, 'MSTeams'), @('Microsoft.ScreenSketch_8wekyb3d8bbwe', $true, 'ScreenSketch'))) {
    $got = Invoke-Helper 'CaptureApp' @($t[0], $t[1]); if ($got -ne $t[2]) { throw "capture record $($t[0]) gave $got" } }
$stream = [string[]]@('Discord', 'msteams'); $run = [Func[string, bool]] { param($n) $n -eq 'Discord' }
foreach ($t in @(@('Discord', $false, 200, 100, $true), @('discord', $false, 200, 0, $true), @('Discord', $false, 200, 300, $false), @('Discord', $false, 0, 0, $false),
        @('Discord', $false, 200, 200, $false), @('Zoom', $false, 200, 100, $false), @('MSTeams', $true, 200, 100, $true), @('Spotify', $true, 200, 100, $false), @('msteams', $false, 200, 100, $false))) {
    $got = Invoke-Helper 'Capturing' @($t[0], $t[1], [long]$t[2], [long]$t[3], $stream, $run); if ($got -ne $t[4]) { throw "capturing $($t -join ' ') gave $got" } }
# Usage tracking leaves Mosaik out: the helper's own process (here: this PowerShell) and Mosaik's script windows.
foreach ($t in @(@([uint32]$PID, 'anything', $true), @([uint32]0, 'Mosaik preview', $true), @([uint32]0, 'Mosaik suggestions', $true), @([uint32]0, 'Code', $false), @([uint32]0, 'Mosaik - Google Chrome', $false))) {
    $got = Invoke-Helper 'IsMosaik' @($t[0], $t[1]); if ($got -ne $t[2]) { throw "IsMosaik $($t[0]) '$($t[1])' gave $got" } }
$null = Invoke-Helper 'SharingApp' @(, [string[]]@('Discord', 'MSTeams', 'chrome'))   # real registry, read only: must not throw
# Learning is opt-in: off by default, the helper reads the flag from settings.json before settings.default.json.
if ($cfg.LearnWeights -ne $false -or $c.LearnWeights -ne $false) { throw "LearnWeights should default to false" }
$f = [Reflection.BindingFlags]'NonPublic,Static'
foreach ($t in @(@('', '{"LearnWeights": false}', $false), @('{"LearnWeights": true}', '{"LearnWeights": false}', $true), @('{"_help": {"LearnWeights": "true: ..."}, "LearnWeights": false}', '', $false), @('', '', $false))) {
    $hk.GetField('settings', $f).SetValue($null, $t[0]); $hk.GetField('defaults', $f).SetValue($null, $t[1])
    $got = Invoke-Helper 'Flag' @(, 'LearnWeights'); if ($got -ne $t[2]) { throw "Flag LearnWeights '$($t[0])' / '$($t[1])' gave $got" } }
# Screen-share guard: while its MosaikSharing event exists, private apps are held (left out of tiling, dock restore, undo).
if (Test-Sharing) { throw "a guard is running: close the share before testing" }
if (Test-HeldByGuard 'WhatsApp' $cfg (Test-Sharing)) { throw "not sharing: nothing held" }
$ev = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'MosaikSharing')
try { if (-not (Test-Sharing) -or -not (Test-HeldByGuard 'WhatsApp' $cfg $true) -or (Test-HeldByGuard 'Code' $cfg $true)) { throw "sharing: private apps should be held, others not" } } finally { $ev.Dispose() }
# Rename: an old Tile Windows folder moves over (settings, usage, docks, minsizes; nothing already there is overwritten), its shortcuts go.
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("tw-test-" + [guid]::NewGuid()); $o = "$tmp\TileWindows"; $n = "$tmp\Mosaik"
New-Item -ItemType Directory "$o\usage", $n, "$tmp\menu", "$tmp\startup" | Out-Null
try {
    'x' | Set-Content "$o\Setup.ps1"; '{"mine":1}' | Set-Content "$o\settings.json"; '{}' | Set-Content "$o\docks.json"; '{"A":[1,2]}' | Set-Content "$o\minsizes.json"; '{}' | Set-Content "$o\usage\2026-11-28.json"
    '{"new":1}' | Set-Content "$n\docks.json"
    foreach ($f in 'menu\Tile Windows.lnk', 'menu\Restore Windows.lnk', 'menu\Tile Windows suggestions.lnk', 'startup\Tile Windows Hotkeys.lnk', 'menu\Other.lnk') { 'x' | Set-Content "$tmp\$f" }
    if (-not (Move-OldInstall $o $n "$tmp\menu" "$tmp\startup")) { throw "old install not found" }
    if ((Test-Path $o) -or (Get-Content "$n\settings.json") -ne '{"mine":1}' -or -not (Test-Path "$n\usage\2026-11-28.json") -or -not (Test-Path "$n\minsizes.json") -or (Get-Content "$n\docks.json") -ne '{"new":1}') { throw "old install not moved over" }
    if (@(Get-ChildItem "$tmp\menu", "$tmp\startup").Name -join ',' -ne 'Other.lnk') { throw "old shortcuts not removed: $(@(Get-ChildItem "$tmp\menu", "$tmp\startup").Name)" }
    if (Move-OldInstall $o $n "$tmp\menu" "$tmp\startup") { throw "second run should find nothing" }
} finally { Remove-Item $tmp -Recurse -Force }
"all tests ok"
