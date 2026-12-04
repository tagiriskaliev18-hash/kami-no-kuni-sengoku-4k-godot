param(
    [string]$Version = "1.2.3",
    [string]$Channel = "windows",
    [string]$ItchUser = "",
    [string]$ItchGame = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRemaster = Split-Path -Parent $scriptDir
$defaultRepoRemaster = "c:\Users\tagir\OneDrive\Desktop\AOE-like strategy game\godot_remaster"
$buildCandidates = @(
    (Join-Path $repoRemaster "build"),
    (Join-Path $repoRemaster "builds\windows"),
    (Join-Path $defaultRepoRemaster "builds\windows"),
    (Join-Path $defaultRepoRemaster "build")
)
$buildDir = $buildCandidates | Where-Object { Test-Path (Join-Path $_ "KamisOfSengoku_4K.exe") } | Select-Object -First 1
$butlerCandidates = @(
    (Join-Path $scriptDir "butler\butler.exe"),
    (Join-Path $repoRemaster "tools\butler\butler.exe"),
    (Join-Path $defaultRepoRemaster "tools\butler\butler.exe")
)
$chosenVerFile = Join-Path $env:APPDATA "itch\broth\butler\.chosen-version"
if (Test-Path $chosenVerFile) {
    $bv = (Get-Content $chosenVerFile -Raw).Trim()
    if (-not [string]::IsNullOrWhiteSpace($bv)) {
        $butlerCandidates += (Join-Path $env:APPDATA "itch\broth\butler\versions\$bv\butler.exe")
    }
}
$butlerExe = $butlerCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $butlerExe) {
    throw "butler.exe not found in $scriptDir\butler or tools\butler!"
}
if (-not $buildDir) {
    throw "Build not found! Checked: $($buildCandidates -join ', ')"
}

$cfgPath = Join-Path $scriptDir "itch_config.json"
if (Test-Path $cfgPath) {
    try {
        $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
        if ([string]::IsNullOrWhiteSpace($ItchUser)) { $ItchUser = $cfg.itch_user }
        if ([string]::IsNullOrWhiteSpace($ItchGame)) { $ItchGame = $cfg.itch_game }
    } catch {}
}

if ([string]::IsNullOrWhiteSpace($ItchUser)) {
    $ItchUser = Read-Host "Vvedite vash username na itch.io (naprimer, tagir)"
}
if ([string]::IsNullOrWhiteSpace($ItchGame)) {
    $ItchGame = Read-Host "Vvedite slug igry na itch.io (iz URL: https://$ItchUser.itch.io/SLUG, naprimer kami-no-kuni-sengoku-legends)"
}

$ItchUser = $ItchUser.Trim().ToLower()
$ItchGame = $ItchGame.Trim().ToLower()

@{
    itch_user = $ItchUser
    itch_game = $ItchGame
    last_version = $Version
} | ConvertTo-Json | Set-Content -Path $cfgPath -Encoding UTF8

Write-Host "=========================================================" -ForegroundColor Cyan
Write-Host "  Kami no Kuni: Sengoku Legends -> itch.io Butler Push" -ForegroundColor Cyan
Write-Host "  Target:  $ItchUser/$ItchGame`:$Channel" -ForegroundColor Yellow
Write-Host "  Version: $Version" -ForegroundColor Yellow
Write-Host "  Folder:  $buildDir" -ForegroundColor Gray
Write-Host "=========================================================" -ForegroundColor Cyan

# Check login status (interactive OAuth browser login if first time)
& $butlerExe status "$ItchUser/$ItchGame`:$Channel" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "`nPervyi zapusk: otkroetsya okno avtorizacii itch.io (butler login)..." -ForegroundColor Yellow
    & $butlerExe login
    if ($LASTEXITCODE -ne 0) { throw "butler login failed" }
}

Write-Host "`nZagruzka delta-patcha cherez itch.io Butler..." -ForegroundColor Green
& $butlerExe push $buildDir "$ItchUser/$ItchGame`:$Channel" --userversion $Version
if ($LASTEXITCODE -ne 0) { throw "butler push failed with exit code $LASTEXITCODE" }

# Copy matching patchnotes to clipboard and open Devlog composer if available
$patchFile = Join-Path $scriptDir ("PATCHNOTES_v{0}.md" -f $Version)
if (-not (Test-Path $patchFile)) {
    $patchFile = Get-ChildItem $scriptDir -Filter "PATCHNOTES_*.md" | Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object { $_.FullName }
}
if ($patchFile -and (Test-Path $patchFile)) {
    Get-Content $patchFile -Raw -Encoding UTF8 | Set-Clipboard
    Write-Host "`nGOTOVO! Patchnout v$Version skopirovan v bufer obmena (Ctrl+V)." -ForegroundColor Green
}

$devlogUrl = "https://itch.io/dashboard"
Write-Host "Otkryvaem Dashboard itch.io dlya publikacii Devlog (Novyi post -> Ctrl+V -> Publish)..." -ForegroundColor Cyan
Start-Process $devlogUrl
Read-Host "`nNazhmite Enter dlya zaversheniya"
