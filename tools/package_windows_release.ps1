param(
    [string]$GodotPath = "",
    [string]$OutputRoot = "",
    [switch]$SkipTests
)

$ErrorActionPreference = "Stop"
$projectPath = Split-Path -Parent $PSScriptRoot
$projectFile = Join-Path $projectPath "project.godot"

if ([string]::IsNullOrWhiteSpace($GodotPath)) {
    $candidates = @(
        (Get-Command godot -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -First 1),
        "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe",
        "C:\Projects\apps\godot-mario\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
    )
    $GodotPath = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}

if ([string]::IsNullOrWhiteSpace($GodotPath) -or -not (Test-Path -LiteralPath $GodotPath)) {
    throw "Godot console executable not found. Pass -GodotPath 'C:\path\to\Godot_console.exe'."
}

$versionLine = Select-String -LiteralPath $projectFile -Pattern '^config/version="([^"]+)"$' | Select-Object -First 1
if ($null -eq $versionLine) { throw "Could not read application config/version from project.godot." }
$version = $versionLine.Matches[0].Groups[1].Value
$safeVersion = $version -replace '[^A-Za-z0-9._-]', '-'

if ([string]::IsNullOrWhiteSpace($OutputRoot)) { $OutputRoot = Join-Path $projectPath "builds" }
$OutputRoot = [System.IO.Path]::GetFullPath($OutputRoot)
$releaseDirectory = Join-Path $OutputRoot "PaintballPartyLAN-$safeVersion-windows-x86_64"
$executablePath = Join-Path $releaseDirectory "PaintballPartyLAN.exe"
$executableChecksumPath = "$executablePath.sha256"
$zipPath = "$releaseDirectory.zip"
$checksumPath = "$zipPath.sha256"
New-Item -ItemType Directory -Force -Path $releaseDirectory | Out-Null

if (-not $SkipTests) {
    & (Join-Path $projectPath "tests\run_phase1_tests.ps1") -GodotPath $GodotPath
    if ($LASTEXITCODE -ne 0) { throw "Automated checks failed with exit code $LASTEXITCODE." }
}

Write-Host "Exporting Family Paintball Showdown $version..."
& $GodotPath --headless --path $projectPath --export-release "Windows Desktop" $executablePath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $executablePath)) {
    throw "Windows export failed. Install matching templates via Editor > Manage Export Templates, then retry."
}
$executableHash = (Get-FileHash -LiteralPath $executablePath -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath $executableChecksumPath -Value "$executableHash  $([System.IO.Path]::GetFileName($executablePath))" -Encoding ASCII

$releaseNotes = @"
Family Paintball Showdown $version — portable edition

1. Extract this ZIP on every Windows PC.
2. Run PaintballPartyLAN.exe.
3. Allow the game on Private networks when Windows Firewall asks.
4. Use this same ZIP on every PC. No internet account is required.

The Windows installer is the recommended download because it adds Start Menu and
uninstall entries. This portable edition also supports in-game updates. Open
Settings > Updates to check manually. Internet is never required for LAN play.

LAN gameplay: UDP 27840
LAN discovery: UDP 27841
"@
Set-Content -LiteralPath (Join-Path $releaseDirectory "START_HERE.txt") -Value $releaseNotes -Encoding UTF8

if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
Compress-Archive -LiteralPath $releaseDirectory -DestinationPath $zipPath -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath $checksumPath -Value "$hash  $([System.IO.Path]::GetFileName($zipPath))" -Encoding ASCII
Write-Host "Release package: $zipPath"
Write-Host "EXE SHA-256: $executableHash"
Write-Host "SHA-256: $hash"
