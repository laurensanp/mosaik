# Settings and layout math shared by the scripts. Only Get-AppInfo and Move-OldInstall touch Windows, so Test.ps1 can check the rest on its own.

# Your settings live in settings.json (not in git). On first run it is created from settings.default.json.
function Get-SettingsFile([string]$root) {
    $file = Join-Path $root 'settings.json'
    if (-not (Test-Path $file)) { Copy-Item (Join-Path $root 'settings.default.json') $file }
    $file
}

# Tile Windows was renamed Mosaik. If $old holds an install: settings.json, usage\, docks.json and minsizes.json are copied to $new (never
# over what is there), its Start-menu/autostart entries ($menu, $startup) and anything still running from it are removed,
# then the folder is deleted. $true if there was one.
function Move-OldInstall([string]$old, [string]$new, [string]$menu, [string]$startup) {
    if (-not (Test-Path "$old\Setup.ps1") -or (Resolve-Path $old).Path -eq (Resolve-Path $new).Path) { return $false }
    foreach ($n in 'settings.json', 'usage', 'docks.json', 'minsizes.json') { if ((Test-Path "$old\$n") -and -not (Test-Path "$new\$n")) { Copy-Item "$old\$n" $new -Recurse } }
    Remove-Item "$menu\Tile Windows.lnk", "$menu\Restore Windows.lnk", "$menu\Tile Windows suggestions.lnk", "$startup\Tile Windows Hotkeys.lnk" -ErrorAction SilentlyContinue
    # the old helper and its sign-in script (Restore-Windows.ps1 -Startup waits for the old helper's event forever)
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'TileWindowsHotkeys.exe'" | Where-Object { $_.CommandLine -like "*$old\*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 300
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue   # if a file is still in use, the copies above are done anyway
    $true
}

# Reads settings.json. Weights come grouped as { "3": ["Code", ...] } and are turned into a lookup: name -> weight
# (case-insensitive, like process names). Throws on missing keys or an app listed in two groups.
function Read-TileSettings([string]$path) {
    $cfg = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($k in 'Hotkey', 'RestoreHotkey', 'Gap', 'MinWidth', 'MinHeight', 'Weights', 'GameFolders') { if ($null -eq $cfg.$k) { throw "settings.json is missing $k" } }
    $lookup = @{}
    foreach ($grp in $cfg.Weights.PSObject.Properties) {
        $w = [double]::Parse($grp.Name, [Globalization.CultureInfo]::InvariantCulture)
        foreach ($app in $grp.Value) { if ($lookup.ContainsKey($app)) { throw "$app is in two weight groups" }; $lookup[$app] = $w }
    }
    $cfg.Weights = $lookup
    $def = Join-Path (Split-Path $path) 'settings.default.json'   # settings added later: an older settings.json gets the defaults
    foreach ($k in 'Pairs', 'StreamApps', 'PrivateApps', 'ShareWindows', 'LearnWeights') { if ($null -eq $cfg.$k -and (Test-Path $def)) { $cfg | Add-Member $k (Get-Content $def -Raw -Encoding UTF8 | ConvertFrom-Json).$k } }
    $cfg
}

# While Share-Guard.ps1 runs (it holds the MosaikSharing event), apps in PrivateApps are left out of tiling, dock restore
# and undo, so they don't come back onto the shared monitor. shortcut: also the app that shares, if it is in PrivateApps.
function Test-Sharing { try { [Threading.EventWaitHandle]::OpenExisting('MosaikSharing').Dispose(); $true } catch { $false } }
function Test-HeldByGuard([string]$name, $cfg, [bool]$sharing) { $sharing -and @($cfg.PrivateApps) -contains $name }

# Process name and weight of a window. Weight 0 for anything from a game folder; Known = has an entry in Weights.
function Get-AppInfo([IntPtr]$hwnd, $cfg) {
    $p = 0; [void][Tiler]::GetWindowThreadProcessId($hwnd, [ref]$p)
    $proc = Get-Process -Id $p -ErrorAction SilentlyContinue; $name = "$($proc.ProcessName)"; $path = "$($proc.Path)"
    $known = $cfg.Weights.ContainsKey($name)
    $w = if ($known) { [double]$cfg.Weights[$name] } else { 1.0 }
    if ($cfg.GameFolders | Where-Object { $path -like "*$_*" }) { $w = 0; $known = $true }
    [pscustomobject]@{ Name = $name; W = $w; Known = $known }
}

# Monitor set as text (sorted bounds), the key for the layout remembered per monitor set. $bounds: rectangles.
function Get-MonitorKey($bounds) { (@($bounds | ForEach-Object { "$($_.X),$($_.Y),$($_.Width),$($_.Height)" }) | Sort-Object) -join ';' }

# Saved positions for the open windows ($items with .H and .Name), from $saved (entries H, Name, R = @(x,y,w,h) or $null =
# minimized): same window first, else a saved window of the same app. $null if any open window has no saved place.
function Get-DockRestore($items, $saved) {
    $used = @{}; $out = @()
    foreach ($it in $items) {
        $e = @($saved | Where-Object { [long]$_.H -eq [long]$it.H -and $_.Name -eq $it.Name -and -not $used.ContainsKey($_) })[0]
        if (-not $e) { $e = @($saved | Where-Object { $_.Name -eq $it.Name -and -not $used.ContainsKey($_) })[0] }
        if (-not $e) { return $null }
        $used[$e] = 1; $out += , $e
    }
    , $out
}

# Virtual keys of a hotkey text like "CTRL+ALT+W" (to see whether it is still held). WIN: both Windows keys.
function Get-HotkeyKeys([string]$text) {
    [int[]]@(foreach ($p in $text.ToUpperInvariant().Split('+')) { $p = $p.Trim()
        switch -regex ($p) { '^(CTRL|CONTROL)$' { 0x11 } '^ALT$' { 0x12 } '^SHIFT$' { 0x10 } '^WIN$' { 0x5B; 0x5C } '^F(\d+)$' { 0x6F + [int]$matches[1] } '^[A-Z0-9]$' { [int][char]$p } } })
}

# Apps seen without a weight are kept in "New" in settings.json until you move them into a weight group.
# Returns settings text with "New" set to $names (an app that now has a weight is dropped). Rest of the file stays as is.
function Set-NewApps([string]$text, [string[]]$names) {
    $list = ($names | ForEach-Object { '"' + $_ + '"' }) -join ', '
    $text -replace '"New"\s*:\s*\[[^\]]*\]', ('"New": [' + $list + ']')
}

# Splits $length into parts by weight; a part whose app needs more ($need) keeps that minimum and the others
# share what's left (if even that can't work, plain weights). Returns the cut positions 0..$length (Count+1 values).
function Split-Length([int]$length, [double[]]$weight, [int[]]$need) {
    $n = $weight.Count; $total = 0.0; foreach ($v in $weight) { $total += $v }
    $fixedL = 0; $freeT = 0.0; $isFixed = New-Object bool[] $n
    for ($i = 0; $i -lt $n; $i++) { if ($need[$i] -gt $length * $weight[$i] / $total) { $isFixed[$i] = $true; $fixedL += $need[$i] } else { $freeT += $weight[$i] } }
    if ($fixedL -ge $length -or $freeT -le 0) { $isFixed = New-Object bool[] $n; $fixedL = 0; $freeT = $total }
    $cuts = New-Object int[] ($n + 1); $acc = 0.0
    for ($i = 0; $i -lt $n; $i++) {
        $acc += $(if ($isFixed[$i]) { $need[$i] } else { ($length - $fixedL) * $weight[$i] / $freeT })
        $cuts[$i + 1] = if ($i -eq $n - 1) { $length } else { [int][math]::Floor($acc + 0.0001) }
    }
    , $cuts
}

# Slots for given columns. $cols: index arrays in screen order (left to right), each one column stacked top to bottom.
# Column width by weight (its biggest app + a quarter of the rest), row height by weight, both respecting each app's
# own minimum size ($needW/$needH). Returns @(x,y,w,h) per window index ($null = not placed).
function Get-ColumnSlots($cols, [double[]]$w, [int[]]$needW, [int[]]$needH, [int]$x, [int]$y, [int]$width, [int]$height) {
    $nc = $cols.Count; $cw = New-Object double[] $nc; $cn = New-Object int[] $nc
    for ($c = 0; $c -lt $nc; $c++) { $max = 0.0; $sum = 0.0
        foreach ($i in $cols[$c]) { $sum += $w[$i]; if ($w[$i] -gt $max) { $max = $w[$i] }; if ($i -lt $needW.Count -and $needW[$i] -gt $cn[$c]) { $cn[$c] = $needW[$i] } }
        $cw[$c] = $max + 0.25 * ($sum - $max) }
    $xc = Split-Length $width $cw $cn
    $slots = New-Object object[] $w.Count
    for ($c = 0; $c -lt $nc; $c++) {
        $rows = @($cols[$c]); $rw = [double[]]@($rows | ForEach-Object { $w[$_] }); $rn = [int[]]@($rows | ForEach-Object { if ($_ -lt $needH.Count) { $needH[$_] } else { 0 } })
        $yc = Split-Length $height $rw $rn
        for ($r = 0; $r -lt $rows.Count; $r++) { $slots[$rows[$r]] = @(($x + $xc[$c]), ($y + $yc[$r]), ($xc[$c + 1] - $xc[$c]), ($yc[$r + 1] - $yc[$r])) }
    }
    , $slots
}

# Best arrangement for one monitor: columns side by side, apps stacked inside them, whatever fits best.
# $w: weights sorted most important first; $needW/$needH: each app's own minimum size (+gap, 0 = unknown).
# Tries every split of the first k apps into columns (most important in the first column) and keeps as many apps
# as can be shown readably (slot >= $minW x $minH). Among those it picks the highest score: important apps get more
# area, and slots below a comfortable size count less ($comfortW per app, ~800 or 1280 for WideApps, x $comfortH).
# $bigRight mirrors it so the first column faces the other monitor.
# $together: indexes i whose slots i and i+1 must touch (Pairs); if that would cost a shown app, it is dropped.
# $seed > 0: a random pick (same seed = same pick) among the layouts nearly as good as the best, also rows instead of
# columns and mirrored ones, but not $avoid (the Sig of the layout shown last). 0 = always the best one.
# Returns @{ Slots = per-index @(x,y,w,h); Count = how many of the first apps are shown; Sig = the layout as text }.
function Get-BestLayout([double[]]$w, [int[]]$needW, [int[]]$needH, [int]$x, [int]$y, [int]$width, [int]$height, [bool]$bigRight, [int]$gap, [int]$minW, [int]$minH, [int[]]$comfortW = @(), [int]$comfortH = 600, [int]$seed = 0, [string]$avoid = '', [int[]]$together = @()) {
    $free = if ($together.Count) { Get-BestLayout $w $needW $needH $x $y $width $height $bigRight $gap $minW $minH $comfortW $comfortH $seed $avoid }
    $maxCols = [math]::Max(1, [math]::Floor($width / ($minW + $gap))); $maxRows = [math]::Max(1, [math]::Floor($height / ($minH + $gap)))
    $styles = @(, @($false, $bigRight))   # (rows instead of columns, mirrored)
    if ($seed) { $styles = @(@($false, $false), @($false, $true), @($true, $false), @($true, $true)) }
    for ($k = [math]::Min($w.Count, $maxCols * $maxRows); $k -ge 1; $k--) {
        $best = $null; $bestScore = [double]::NegativeInfinity; $found = New-Object System.Collections.ArrayList
        foreach ($style in $styles) { $rows = $style[0]
        $nCols = if ($rows) { $maxRows } else { $maxCols }; $nRows = if ($rows) { $maxCols } else { $maxRows }
        for ($mask = 0; $mask -lt (1 -shl ($k - 1)); $mask++) {
            $cols = New-Object System.Collections.ArrayList; $cur = New-Object System.Collections.ArrayList; [void]$cur.Add(0)
            for ($i = 1; $i -lt $k; $i++) { if ($mask -band (1 -shl ($i - 1))) { [void]$cols.Add($cur.ToArray()); $cur = New-Object System.Collections.ArrayList }; [void]$cur.Add($i) }
            [void]$cols.Add($cur.ToArray())
            if ($cols.Count -gt $nCols) { continue }
            $tooTall = $false; foreach ($c in $cols) { if ($c.Count -gt $nRows) { $tooTall = $true } }; if ($tooTall) { continue }
            $order = $cols.ToArray(); if ($style[1]) { [array]::Reverse($order) }
            if ($rows) {   # same as columns with x and y swapped
                $slots = Get-ColumnSlots $order $w $needH $needW $y $x $height $width
                for ($i = 0; $i -lt $k; $i++) { $s = $slots[$i]; $slots[$i] = @($s[1], $s[0], $s[3], $s[2]) }
            } else { $slots = Get-ColumnSlots $order $w $needW $needH $x $y $width $height }
            $score = 0.0; $ok = $true
            for ($i = 0; $i -lt $k; $i++) { $s = $slots[$i]; $sw = $s[2] - $gap; $sh = $s[3] - $gap
                if ($s[2] -ge $width -and $s[3] * 2 -lt $height) { $ok = $false; break }   # no flat strip across the whole screen
                if ($sw -lt $minW -or $sh -lt $minH -or ($i -lt $needW.Count -and $needW[$i] -gt $s[2] + 1) -or ($i -lt $needH.Count -and $needH[$i] -gt $s[3] + 1)) { $ok = $false; break }
                # Below the comfortable size counts double, so very flat or very narrow windows lose against a balanced mix.
                $score += $w[$i] * ([math]::Log($sw * $sh) + 2 * [math]::Log([math]::Min(1.0, $sw / $(if ($i -lt $comfortW.Count -and $comfortW[$i]) { $comfortW[$i] } else { 800 }))) + 2 * [math]::Log([math]::Min(1.0, $sh / $comfortH))) }   # 1.0, not 1: Min(int,int) would round
            foreach ($i in $together) { if ($ok -and $i + 1 -lt $k -and -not (Test-Touch $slots[$i] $slots[$i + 1])) { $ok = $false } }
            if (-not $ok) { continue }
            if ($score -gt $bestScore) { $bestScore = $score; $best = $slots }
            [void]$found.Add(@{ Slots = $slots; Score = $score; Sig = (@($slots[0..($k - 1)] | ForEach-Object { $_ -join ',' }) -join ';') })
        } }
        if (-not $best) { if ($free -and $k -le $free.Count) { return $free }; continue }
        if (-not $seed) { return @{ Slots = $best; Count = $k; Sig = '' } }
        if ($k -eq 2) {   # two apps: only side by side (they just swap sides), unless that doesn't fit
            $side = @($found | Where-Object { $_.Slots[0][1] -eq $_.Slots[1][1] }); if ($side.Count) { $found = $side; $bestScore = [double]::NegativeInfinity; foreach ($f in $side) { if ($f.Score -gt $bestScore) { $bestScore = $f.Score } } } }
        $total = 0.0; for ($i = 0; $i -lt $k; $i++) { $total += $w[$i] }
        $good = @{}; foreach ($f in $found) { if ($f.Score -ge $bestScore - 0.5 * $total -and $f.Sig -ne $avoid) { $good[$f.Sig] = $f } }   # 0.5: about 40% less area or comfort at most
        if ($good.Count -eq 0) { foreach ($f in $found) { $good[$f.Sig] = $f } }
        $keys = @($good.Keys | Sort-Object); $pick = $good[$keys[(New-Object Random $seed).Next($keys.Count)]]
        return @{ Slots = $pick.Slots; Count = $k; Sig = $pick.Sig }
    }
    $one = New-Object object[] $w.Count; $one[0] = @($x, $y, $width, $height); @{ Slots = $one; Count = 1; Sig = '' }
}

# Do two slots @(x,y,w,h) share an edge?
function Test-Touch($a, $b) {
    (($a[0] + $a[2] -eq $b[0] -or $b[0] + $b[2] -eq $a[0]) -and $a[1] -lt $b[1] + $b[3] -and $b[1] -lt $a[1] + $a[3]) -or
    (($a[1] + $a[3] -eq $b[1] -or $b[1] + $b[3] -eq $a[1]) -and $a[0] -lt $b[0] + $b[2] -and $b[0] -lt $a[0] + $a[2])
}

# Pairs from settings.json: @(@("Code", "WindowsTerminal"), ...). Is a + b one of them (either order, any case)?
function Test-Pair($pairs, [string]$a, [string]$b) {
    foreach ($p in @($pairs)) { if (($p[0] -eq $a -and $p[1] -eq $b) -or ($p[0] -eq $b -and $p[1] -eq $a)) { return $true } }
    $false
}

# Indexes i in a monitor's list where items i and i+1 are a pair (for Get-BestLayout's $together).
function Get-PairIndexes($g, $pairs) { [int[]]@(for ($i = 0; $i + 1 -lt $g.Count; $i++) { if (Test-Pair $pairs $g[$i].Name $g[$i + 1].Name) { $i } }) }

# Which monitor each app goes to. $items: objects with .W (and .Name), sorted most-used first; $screenCount: monitors (0 = main).
# Main monitor gets the MainScreenApps alone if one is open, else only weight 3+ apps (or the most-used one if none); the rest spread over the other monitors by weight.
# $pairs: the less important app of a pair joins the other's monitor, right after it (so the layout can keep them side by side).
function Get-MonitorGroups($items, [int]$screenCount, $pairs = @()) {
    $groups = @(0..($screenCount - 1) | ForEach-Object { , (New-Object System.Collections.ArrayList) })
    $direct = @($items | Where-Object { $_.Solo })   # MainScreenApps: the main monitor is theirs alone
    if ($direct.Count -eq 0) { $direct = @($items | Where-Object { $_.W -ge 3 }) }
    if ($direct.Count -eq 0) { $direct = @($items[0]) }
    if ($screenCount -eq 1) { $direct = $items }
    foreach ($it in $direct) { [void]$groups[0].Add($it) }
    $load = @(0.0) * $screenCount
    foreach ($it in @($items | Where-Object { $direct -notcontains $_ })) {
        $m = 1; for ($j = 2; $j -lt $screenCount; $j++) { if ($load[$j] -lt $load[$m]) { $m = $j } }
        [void]$groups[$m].Add($it); $load[$m] += $it.W }
    foreach ($p in @($pairs)) {
        $a = @($items | Where-Object { $_.Name -eq $p[0] })[0]; $b = @($items | Where-Object { $_.Name -eq $p[1] })[0]
        if (-not $a -or -not $b -or $a.Solo -or $b.Solo) { continue }
        if ([array]::IndexOf($items, $b) -lt [array]::IndexOf($items, $a)) { $a, $b = $b, $a }
        foreach ($g in $groups) { $g.Remove($b) }
        foreach ($g in $groups) { if ($g.Contains($a)) { $g.Insert($g.IndexOf($a) + 1, $b) } }
    }
    , $groups
}

# Minimum sizes apps refused to shrink below, per process name, kept at 100% scaling: { "Discord": [w, h] } (minsizes.json).
function Read-MinSizes([string]$file) {
    $r = @{}
    if (Test-Path $file) { try { (Get-Content $file -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $r[$_.Name] = @([double]$_.Value[0], [double]$_.Value[1]) } } catch { } }
    $r
}
# Only grows. $minW/$minH are pixels on a monitor scaled by $sc; true if $sizes changed.
function Update-MinSizes($sizes, [string]$name, [int]$minW, [int]$minH, [double]$sc) {
    $o = if ($sizes.ContainsKey($name)) { $sizes[$name] } else { @(0.0, 0.0) }; $new = @($o[0], $o[1]); $changed = $false
    if ($minW -gt [Math]::Ceiling($o[0] * $sc)) { $new[0] = $minW / $sc; $changed = $true }   # compared in whole pixels, so reloading doesn't creep
    if ($minH -gt [Math]::Ceiling($o[1] * $sc)) { $new[1] = $minH / $sc; $changed = $true }
    if ($changed) { $sizes[$name] = $new }
    $changed
}

# Sums usage\*.json (written by the hotkey helper, last 14 days): Time = seconds you were active in each app,
# Switches = "A|B" -> how often you switched between the two. Mosaik's own helper (counted by older versions) is left out.
function Get-Usage([string]$dir) {
    $time = @{}; $switches = @{}
    foreach ($f in @(Get-ChildItem (Join-Path $dir 'usage') -Filter *.json -ErrorAction SilentlyContinue)) {
        try { $d = Get-Content $f.FullName -Raw | ConvertFrom-Json } catch { continue }   # a half-written file is skipped
        foreach ($p in $d.Time.PSObject.Properties) { if ($p.Name -eq 'MosaikHotkeys') { continue }; $time[$p.Name] = [int]$time[$p.Name] + $p.Value }
        foreach ($p in $d.Switches.PSObject.Properties) { if (@($p.Name -split '\|') -contains 'MosaikHotkeys') { continue }; $switches[$p.Name] = [int]$switches[$p.Name] + $p.Value }
    }
    @{ Time = $time; Switches = $switches }
}

# Weights from active time: the most-used app gets 5, the others 1 + 4 * sqrt(their time / its time), in steps of 0.5.
# Nothing before $minHours of active time; weight-0 apps stay; only changes of 1 or more are suggested.
function Get-WeightSuggestions($time, $weights, [double]$minHours = 5) {
    $total = 0.0; $top = 0.0; foreach ($v in $time.Values) { $total += $v; if ($v -gt $top) { $top = $v } }
    if ($total -lt $minHours * 3600) { return }
    foreach ($name in @($time.Keys | Sort-Object { - $time[$_] })) {
        $old = if ($weights.ContainsKey($name)) { [double]$weights[$name] } else { 1.0 }
        if ($old -eq 0) { continue }
        $new = [math]::Round((1 + 4 * [math]::Sqrt($time[$name] / $top)) * 2) / 2
        if ([math]::Abs($new - $old) -ge 1) { [pscustomobject]@{ Name = $name; Old = $old; New = $new } }
    }
}

# Pairs you switched between at least $min times (most first, at most $count) that aren't in $pairs yet.
function Get-PairSuggestions($switches, $pairs, [int]$count = 3, [int]$min = 20) {
    @($switches.Keys | Where-Object { $ab = $_ -split '\|'; $switches[$_] -ge $min -and -not (Test-Pair $pairs $ab[0] $ab[1]) } |
        Sort-Object { - $switches[$_] } | Select-Object -First $count | ForEach-Object { , ($_ -split '\|') })
}

# Returns settings text with "Pairs" set to $pairs (added before GameFolders if the file has no Pairs yet).
function Set-Pairs([string]$text, $pairs) {
    $list = ('"Pairs": [' + ((@($pairs) | ForEach-Object { '["' + ($_ -join '", "') + '"]' }) -join ', ') + ']').Replace('$', '$$')
    if ($text -match '"Pairs"\s*:\s*\[') { return $text -replace '"Pairs"\s*:\s*\[(\s*\[[^\]]*\]\s*,?)*\s*\]', $list }
    $text -replace '(\s*)"GameFolders"(\s*:\s*\[)', ('$1' + $list + ',$1"GameFolders"$2')
}

# Returns settings text with the Weights block rebuilt from $weights (name -> weight): one line per group, highest first.
function Set-Weights([string]$text, $weights) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $groups = @($weights.Keys | Group-Object { ([double]$weights[$_]).ToString($inv) } | Sort-Object { - [double]::Parse($_.Name, $inv) })
    $lines = foreach ($g in $groups) { '        "' + $g.Name + '": [' + ((@($g.Group | Sort-Object) | ForEach-Object { '"' + $_ + '"' }) -join ', ') + ']' }
    $text -replace '"Weights"\s*:\s*\{[^{}]*\}', ("`"Weights`": {`n" + ($lines -join ",`n") + "`n    }").Replace('$', '$$')
}
