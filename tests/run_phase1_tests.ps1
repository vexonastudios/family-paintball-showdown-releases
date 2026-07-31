param(
    [string]$GodotPath = ""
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
    throw "Godot console executable not found. Pass -GodotPath 'C:\path\to\Godot_v4.x-stable_win64_console.exe'."
}

Write-Host "Using Godot: $GodotPath"
Write-Host "Importing and parsing the project..."
& $GodotPath --headless --path $projectPath --editor --quit
if ($LASTEXITCODE -ne 0) {
    throw "Godot editor/import validation failed with exit code $LASTEXITCODE."
}

Write-Host "Running Phase 1 integration smoke test..."
& $GodotPath --headless --path $projectPath --script res://tests/phase1_smoke_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Phase 1 integration smoke test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating selected CC0 model assets..."
& $GodotPath --headless --path $projectPath --script res://tests/model_asset_smoke_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Model asset smoke test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating map spawn contracts and content budgets..."
& $GodotPath --headless --path $projectPath --script res://tests/map_performance_smoke_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Map content-budget test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating family profiles, portraits, and crouching..."
& $GodotPath --headless --path $projectPath --script res://tests/family_gameplay_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Family gameplay test failed with exit code $LASTEXITCODE."
}

Write-Host "Booting the configured main scene..."
& $GodotPath --headless --path $projectPath --quit-after 120
if ($LASTEXITCODE -ne 0) {
    throw "Main scene boot smoke test failed with exit code $LASTEXITCODE."
}

Write-Host "All Phase 1 automated checks passed."
