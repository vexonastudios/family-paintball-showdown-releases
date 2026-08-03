param(
    [string]$GodotPath = "",
    [string]$OutputPath = ""
)

$ErrorActionPreference = "Stop"
$projectPath = Split-Path -Parent $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($GodotPath)) {
    $candidates = @(
        "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe",
        "C:\Projects\apps\godot-mario\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
    )
    $GodotPath = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}

if ([string]::IsNullOrWhiteSpace($GodotPath) -or -not (Test-Path -LiteralPath $GodotPath)) {
    throw "Godot console executable not found. Pass -GodotPath with a Godot 4.6.3 console executable."
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $projectPath "builds\chromebook\FamilyPaintballShowdown-Chromebook.apk"
} elseif (-not [System.IO.Path]::IsPathRooted($OutputPath)) {
    $OutputPath = Join-Path $projectPath $OutputPath
}
$OutputPath = [System.IO.Path]::GetFullPath($OutputPath)
$outputDirectory = Split-Path -Parent $OutputPath
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null

Write-Host "Importing Chromebook ETC2/ASTC textures..."
& $GodotPath --headless --path $projectPath --editor --quit-after 30
if ($LASTEXITCODE -ne 0) {
    throw "Godot import validation failed with exit code $LASTEXITCODE."
}

Write-Host "Building isolated Chromebook APK..."
& $GodotPath --headless --path $projectPath --export-debug "Chromebook / Android" $OutputPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $OutputPath)) {
    throw "Chromebook export failed. Verify the Android SDK, Java SDK, export templates, and debug keystore in Godot Editor Settings."
}

$hash = (Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash.ToLowerInvariant()
$checksumPath = "$OutputPath.sha256"
"$hash  $([System.IO.Path]::GetFileName($OutputPath))" | Set-Content -LiteralPath $checksumPath -Encoding ascii

Write-Host "Chromebook APK: $OutputPath"
Write-Host "SHA-256: $hash"
Write-Host "Checksum: $checksumPath"
