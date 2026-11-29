# Sets up Mosaik in this folder (run by install.ps1; run again after moving the folder or changing a hotkey):
#   - moves an old Tile Windows install (%LOCALAPPDATA%\TileWindows) over: settings, usage, dock layouts; then removes it
#   - creates settings.json from settings.default.json on first run
#   - removes files of older versions (Share-Guard.ps1)
#   - builds the small hotkey helper (Hotkeys.cs -> MosaikHotkeys.exe), starts it and starts it with Windows
#   - adds "Mosaik", "Mosaik restore" and "Mosaik suggestions" to the Start menu (click to run, no hotkey on the shortcut itself)
# -Uninstall stops the helper and removes the shortcuts and the autostart entry.
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$menu = [Environment]::GetFolderPath('Programs')
$startup = [Environment]::GetFolderPath('Startup')
$exe = Join-Path $PSScriptRoot 'MosaikHotkeys.exe'

# Stop a running helper so it can be replaced or the folder removed.
Get-Process MosaikHotkeys -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 300

if ($Uninstall) {
    Remove-Item "$menu\Mosaik.lnk", "$menu\Mosaik restore.lnk", "$menu\Mosaik suggestions.lnk", "$startup\Mosaik hotkeys.lnk" -ErrorAction SilentlyContinue
    'Mosaik hotkeys and shortcuts removed.'; return
}

. "$PSScriptRoot\Layout.ps1"
$shell = New-Object -ComObject WScript.Shell
# Older versions put the hotkeys on the Start-menu shortcuts; Explorer keeps those keys taken until it restarts.
$oldHotkeys = @("$menu\Tile Windows.lnk", "$menu\Restore Windows.lnk" | Where-Object { (Test-Path $_) -and $shell.CreateShortcut($_).Hotkey })
[void](Move-OldInstall (Join-Path $env:LOCALAPPDATA 'TileWindows') $PSScriptRoot $menu $startup)   # before settings.json is created
$cfg = Read-TileSettings (Get-SettingsFile $PSScriptRoot)
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$tile = Join-Path $PSScriptRoot 'Tile-Windows.ps1'; $restore = Join-Path $PSScriptRoot 'Restore-Windows.ps1'

Remove-Item (Join-Path $PSScriptRoot 'Share-Guard.ps1') -ErrorAction SilentlyContinue   # the screen-share guard of older versions

# Build the hotkey helper on this PC (no download of an .exe needed).
Remove-Item $exe -ErrorAction SilentlyContinue
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'Hotkeys.cs') -Raw) -OutputAssembly $exe -OutputType WindowsApplication

function New-Shortcut($path, $target, $arguments, $icon, $style = 7) {
    Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue   # fresh file: an old one could still carry a hotkey that blocks the helper's
    $s = $shell.CreateShortcut($path); $s.TargetPath = $target; $s.Arguments = $arguments; $s.WorkingDirectory = $PSScriptRoot; $s.Hotkey = ''
    $s.WindowStyle = $style; $s.IconLocation = "$env:SystemRoot\System32\imageres.dll,$icon"; $s.Save()
}
New-Shortcut "$menu\Mosaik.lnk" $ps "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$tile`"" 174
New-Shortcut "$menu\Mosaik restore.lnk" $ps "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$restore`"" 15
New-Shortcut "$menu\Mosaik suggestions.lnk" $ps "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Suggest-Weights.ps1')`"" 174 1   # a window: it asks before changing anything
$helperArgs = "`"$($cfg.Hotkey)`" `"$tile`" `"$($cfg.RestoreHotkey)`" `"$restore`" `"DOCK`" `"$tile`""   # DOCK: re-arrange after the monitors change
New-Shortcut "$startup\Mosaik hotkeys.lnk" $exe "$helperArgs `"START`" `"$restore`"" 174   # at sign-in also maximizes apps that reopen in their old tile
Start-Process $exe $helperArgs

"Hotkeys ready: $($cfg.Hotkey) arranges, $($cfg.RestoreHotkey) puts the windows back."
if ($oldHotkeys.Count) { 'One-time step after updating from an older version: sign out and back in (or restart the PC) so Windows releases the old hotkeys.' }
"Settings: $PSScriptRoot\settings.json"
