# Links this repo's Wanderlist folder into the game's AddOns folder, so edits show
# up in game after /reload. Uses a directory junction (no admin rights needed).
# Safe to run any number of times.
#
# It also finishes the rename from "Errands" (once, when needed):
#   - removes the old AddOns\Errands link, so the old copy doesn't load too;
#   - copies saved tasks and settings from SavedVariables\Errands.lua to
#     Wanderlist.lua for every account, renaming ErrandsDB/ErrandsSettings.
#     Errands.lua stays as a backup. This waits until the game is closed,
#     because the game rewrites those files when you log out.
#
#   powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1
#   powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1 -WowPath 'D:\Games\World of Warcraft'
param(
    [string]$WowPath = 'C:\Program Files (x86)\World of Warcraft',
    [string]$Flavor = '_forever_'
)
$ErrorActionPreference = 'Stop'

$source = (Resolve-Path (Join-Path $PSScriptRoot '..\Wanderlist')).Path
$game = Join-Path $WowPath $Flavor
$addons = Join-Path $game 'Interface\AddOns'
if (-not (Test-Path $addons)) {
    throw "AddOns folder not found: $addons. Pass -WowPath (and -Flavor if needed)."
}

# The old name's link. rmdir removes a junction without touching its target.
$old = Join-Path $addons 'Errands'
if (Test-Path $old) {
    $item = Get-Item $old -Force
    if ($item.LinkType -eq 'Junction') {
        cmd /c rmdir "$old"
        Write-Host "Removed the old link: $old"
    } else {
        Write-Warning "$old is a real folder, not a link. Delete it yourself so Errands and Wanderlist don't both load."
    }
}

$target = Join-Path $addons 'Wanderlist'
$item = Get-Item $target -Force -ErrorAction SilentlyContinue
if ($item -and $item.LinkType -ne 'Junction') {
    throw "$target already exists and is not a link. Move it aside first."
}
# Re-point a link left over from where the project used to live.
if ($item -and (@($item.Target)[0].TrimEnd('\') -ne $source.TrimEnd('\'))) {
    cmd /c rmdir "$target"
    $item = $null
}
if ($item) {
    Write-Host "Linked: $target -> $source"
} else {
    New-Item -ItemType Junction -Path $target -Target $source | Out-Null
    Write-Host "Linked $target -> $source"
}

# Carry saved data over from the old name.
$accounts = Join-Path $game 'WTF\Account'
if (-not (Test-Path $accounts)) { return }
$pending = @()
foreach ($account in Get-ChildItem $accounts -Directory) {
    $saved = Join-Path $account.FullName 'SavedVariables'
    $from = Join-Path $saved 'Errands.lua'
    $to = Join-Path $saved 'Wanderlist.lua'
    if ((Test-Path $from) -and -not (Test-Path $to)) { $pending += , @($from, $to) }
}
if ($pending.Count -eq 0) { return }

$running = Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessName -like 'Wow*' -and $_.ProcessName -ne 'WowVoiceProxy' }
if ($running) {
    Write-Warning 'Your Errands tasks will be copied to Wanderlist once the game is closed. Quit WoW, then run this again.'
    return
}
$utf8 = New-Object System.Text.UTF8Encoding $false
foreach ($pair in $pending) {
    $text = [IO.File]::ReadAllText($pair[0])
    $text = $text -replace '(?m)^ErrandsDB = ', 'WanderlistDB = ' -replace '(?m)^ErrandsSettings = ', 'WanderlistSettings = '
    [IO.File]::WriteAllText($pair[1], $text, $utf8)
    Write-Host "Copied saved tasks and settings: $($pair[0]) -> $($pair[1])"
}
