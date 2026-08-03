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

Write-Host "Validating the opening player-profile and LAN menu hierarchy..."
& $GodotPath --headless --path $projectPath --script res://tests/network_menu_layout_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Network menu layout test failed with exit code $LASTEXITCODE."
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

Write-Host "Validating animated characters and first-person game feel..."
& $GodotPath --headless --path $projectPath --script res://tests/character_presentation_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Character presentation test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating settings persistence, safe rebinding, and accessibility..."
& $GodotPath --headless --path $projectPath --script res://tests/settings_accessibility_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Settings and accessibility test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating production audio, fixed impact pooling, and UI cues..."
& $GodotPath --headless --path $projectPath --script res://tests/audio_presentation_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Final presentation-audio test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating family lobby readiness, presets, and server-owned bots..."
& $GodotPath --headless --path $projectPath --script res://tests/phase5_family_bots_test.gd -- --profile=phase5-family-bots
if ($LASTEXITCODE -ne 0) {
    throw "Phase 5 family/bot test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating private bot practice and teammate spectating..."
& $GodotPath --headless --path $projectPath --script res://tests/engagement_features_test.gd -- --profile=engagement-features
if ($LASTEXITCODE -ne 0) {
    throw "Engagement feature test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating server-owned pickups, temporary markers, and boosts..."
& $GodotPath --headless --path $projectPath --script res://tests/pickup_gameplay_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Pickup gameplay test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating packaged auto-updates and tagged Windows releases..."
& $GodotPath --headless --path $projectPath --script res://tests/update_manager_test.gd
if ($LASTEXITCODE -ne 0) {
    throw "Automatic update test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating server-owned Color Control objectives and presentation..."
& $GodotPath --headless --path $projectPath --script res://tests/phase6_color_control_test.gd -- --profile=phase6-color-control
if ($LASTEXITCODE -ne 0) {
    throw "Phase 6 Color Control test failed with exit code $LASTEXITCODE."
}

Write-Host "Validating one-life Last Team Standing rules, spectating, and lobby presentation..."
& $GodotPath --headless --path $projectPath --script res://tests/last_team_standing_test.gd -- --profile=last-team-standing
if ($LASTEXITCODE -ne 0) {
    throw "Last Team Standing test failed with exit code $LASTEXITCODE."
}

Write-Host "Booting the configured main scene..."
& $GodotPath --headless --path $projectPath --quit-after 120
if ($LASTEXITCODE -ne 0) {
    throw "Main scene boot smoke test failed with exit code $LASTEXITCODE."
}

Write-Host "All Phase 1 and content-presentation automated checks passed."
