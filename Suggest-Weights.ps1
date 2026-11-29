# Suggests weights from how long you actively use each app (recorded by the hotkey helper, see usage\) and applies
# them only if you type y; also proposes Pairs from the apps you switch between most. Start menu: "Mosaik suggestions". Only settings.json is changed.
$Host.UI.RawUI.WindowTitle = 'Mosaik suggestions'   # the hotkey helper doesn't count this window as app use
. "$PSScriptRoot\Layout.ps1"
$file = Get-SettingsFile $PSScriptRoot
$cfg = Read-TileSettings $file
if (-not $cfg.LearnWeights) {
    Write-Host 'Learning is off, so nothing was recorded. To turn it on, set "LearnWeights": true in settings.json.'
    Read-Host 'Press Enter to close' | Out-Null; return
}
$use = Get-Usage $PSScriptRoot
$hours = 0.0; foreach ($v in $use.Time.Values) { $hours += $v / 3600 }
Write-Host ('Active time recorded in the last 14 days: {0:0.0} h' -f $hours)
$sug = @(Get-WeightSuggestions $use.Time $cfg.Weights)
if ($hours -lt 5) { Write-Host 'Weight suggestions start after 5 active hours.' }
elseif (-not $sug.Count) { Write-Host 'Your weights already match how you use your apps.' }
else {
    $sug | Format-Table Name, @{ n = 'Now'; e = { $_.Old } }, @{ n = 'Suggested'; e = { $_.New } } -AutoSize | Out-String | Write-Host
    if ((Read-Host 'Apply these weights? (y/n)') -eq 'y') {
        foreach ($s in $sug) { $cfg.Weights[$s.Name] = $s.New }
        $text = Set-Weights ([IO.File]::ReadAllText($file)) $cfg.Weights
        [IO.File]::WriteAllText($file, (Set-NewApps $text @(@($cfg.New) | Where-Object { $_ -and -not $cfg.Weights.ContainsKey($_) })))
        Write-Host 'Saved. Applies on the next tile hotkey.'
    }
}
$pairs = @(Get-PairSuggestions $use.Switches $cfg.Pairs)
if ($pairs.Count) {
    Write-Host "`nApps you switch between most (as Pairs they stay side by side):"
    foreach ($p in $pairs) { Write-Host "  $($p[0]) + $($p[1])" }
    if ((Read-Host 'Add these pairs? (y/n)') -eq 'y') {
        [IO.File]::WriteAllText($file, (Set-Pairs ([IO.File]::ReadAllText($file)) (@($cfg.Pairs) + $pairs)))
        Write-Host 'Saved. Applies on the next tile hotkey.'
    }
}
Read-Host 'Press Enter to close' | Out-Null
