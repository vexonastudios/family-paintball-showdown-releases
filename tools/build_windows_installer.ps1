param(
    [string]$ExecutablePath = "",
    [string]$OutputRoot = "",
    [string]$InnoCompilerPath = ""
)

$ErrorActionPreference = "Stop"
$projectPath = Split-Path -Parent $PSScriptRoot
$projectFile = Join-Path $projectPath "project.godot"
$versionLine = Select-String -LiteralPath $projectFile -Pattern '^config/version="([^"]+)"$' | Select-Object -First 1
if ($null -eq $versionLine) { throw "Could not read application config/version from project.godot." }
$version = $versionLine.Matches[0].Groups[1].Value
$versionParts = @($version.Split('-')[0].Split('.'))
while ($versionParts.Count -lt 4) { $versionParts += '0' }
$fileVersion = ($versionParts[0..3] -join '.')

if ([string]::IsNullOrWhiteSpace($OutputRoot)) { $OutputRoot = Join-Path $projectPath "builds" }
$OutputRoot = [System.IO.Path]::GetFullPath($OutputRoot)
if ([string]::IsNullOrWhiteSpace($ExecutablePath)) {
    $ExecutablePath = Join-Path $OutputRoot "PaintballPartyLAN-$version-windows-x86_64\PaintballPartyLAN.exe"
}
$ExecutablePath = [System.IO.Path]::GetFullPath($ExecutablePath)
if (-not (Test-Path -LiteralPath $ExecutablePath)) {
    throw "Packaged game executable not found: $ExecutablePath"
}

if ([string]::IsNullOrWhiteSpace($InnoCompilerPath)) {
    $command = Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -First 1
    $candidates = @(
        $command,
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe"
    )
    $InnoCompilerPath = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
if ([string]::IsNullOrWhiteSpace($InnoCompilerPath) -or -not (Test-Path -LiteralPath $InnoCompilerPath)) {
    throw "Inno Setup 6 compiler not found. Install JRSoftware.InnoSetup or pass -InnoCompilerPath."
}

New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null
$setupIconPath = Join-Path $OutputRoot "FamilyPaintballShowdown.ico"
Add-Type -AssemblyName System.Drawing
$setupIcon = [System.Drawing.Icon]::ExtractAssociatedIcon($ExecutablePath)
if ($null -eq $setupIcon) { throw "Could not extract the game icon from: $ExecutablePath" }
try {
    $iconStream = [System.IO.File]::Create($setupIconPath)
    try { $setupIcon.Save($iconStream) } finally { $iconStream.Dispose() }
} finally {
    $setupIcon.Dispose()
}
$installerScript = Join-Path $projectPath "installer\family_paintball_showdown.iss"
$arguments = @(
    "/Qp",
    "/DMyAppVersion=$version",
    "/DMyAppFileVersion=$fileVersion",
    "/DMySourceExe=$ExecutablePath",
    "/DMyOutputDir=$OutputRoot",
    "/DMySetupIcon=$setupIconPath",
    $installerScript
)
Write-Host "Building Family Paintball Showdown installer $version..."
& $InnoCompilerPath @arguments
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE." }

$installerPath = Join-Path $OutputRoot "FamilyPaintballShowdown-Setup-$version.exe"
if (-not (Test-Path -LiteralPath $installerPath)) { throw "Installer output was not created: $installerPath" }
$checksumPath = "$installerPath.sha256"
$hash = (Get-FileHash -LiteralPath $installerPath -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath $checksumPath -Value "$hash  $([System.IO.Path]::GetFileName($installerPath))" -Encoding ASCII
Write-Host "Installer: $installerPath"
Write-Host "Installer SHA-256: $hash"
