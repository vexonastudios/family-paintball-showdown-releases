param(
    [string]$GodotPath = ""
)

$ErrorActionPreference = "Stop"
$projectPath = Split-Path -Parent $PSScriptRoot
$spawnedProcesses = [System.Collections.Generic.List[System.Diagnostics.Process]]::new()
$runRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("paintball-phase3-" + [guid]::NewGuid().ToString("N"))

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


function ConvertTo-NativeArgument {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value)
    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') {
        return $Value
    }
    return '"' + $Value.Replace('"', '\"') + '"'
}


function Start-Phase3Peer {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Directory,
        [Parameter(Mandatory = $true)][string]$AppDataDirectory,
        [Parameter(Mandatory = $true)][string[]]$UserArguments
    )

    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    New-Item -ItemType Directory -Path $AppDataDirectory -Force | Out-Null
    $logPath = Join-Path $Directory ($Label + ".log")
    $resultPath = Join-Path $Directory ($Label + ".json")
    $arguments = @(
        "--headless",
        "--no-header",
        "--path", $projectPath,
        "--log-file", $logPath,
        "--script", "res://tests/phase3_network_test.gd",
        "--"
    ) + $UserArguments + @("--result-file=$resultPath")

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $GodotPath
    $startInfo.WorkingDirectory = $projectPath
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.Arguments = ($arguments | ForEach-Object { ConvertTo-NativeArgument ([string]$_) }) -join " "
    $startInfo.EnvironmentVariables["APPDATA"] = $AppDataDirectory
    $startInfo.EnvironmentVariables["LOCALAPPDATA"] = $AppDataDirectory

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    if (-not $process.Start()) {
        throw "Could not start Godot process '$Label'."
    }
    $spawnedProcesses.Add($process)
    return [pscustomobject]@{
        Label = $Label
        Process = $process
        LogPath = $logPath
        ResultPath = $resultPath
    }
}


function Wait-ForMarker {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][object[]]$Records,
        [int]$TimeoutMilliseconds = 10000
    )
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt $TimeoutMilliseconds) {
        if (Test-Path -LiteralPath $Path) { return }
        foreach ($record in $Records) {
            if ($record.Process.HasExited) {
                throw "Process '$($record.Label)' exited before marker '$Path'. See $($record.LogPath)."
            }
        }
        Start-Sleep -Milliseconds 50
    }
    throw "Timed out after $TimeoutMilliseconds ms waiting for '$Path'."
}


function Wait-Phase3Peers {
    param(
        [Parameter(Mandatory = $true)][object[]]$Records,
        [int]$TimeoutMilliseconds = 30000
    )
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt $TimeoutMilliseconds) {
        if (@($Records | Where-Object { -not $_.Process.HasExited }).Count -eq 0) { break }
        Start-Sleep -Milliseconds 60
    }
    $running = @($Records | Where-Object { -not $_.Process.HasExited })
    if ($running.Count -gt 0) {
        throw "Timed out waiting for Phase 3 peers: $(($running | ForEach-Object Label) -join ', ')"
    }

    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($record in $Records) {
        if (-not (Test-Path -LiteralPath $record.ResultPath)) {
            throw "'$($record.Label)' produced no result JSON (exit $($record.Process.ExitCode)). Log: $($record.LogPath)"
        }
        $result = Get-Content -LiteralPath $record.ResultPath -Raw | ConvertFrom-Json
        $results.Add($result)
        if ($record.Process.ExitCode -ne 0 -or -not [bool]$result.passed) {
            $failures = @($result.failures) -join "; "
            $tail = (Get-Content -LiteralPath $record.LogPath -Tail 60) -join [Environment]::NewLine
            throw "'$($record.Label)' failed (exit $($record.Process.ExitCode)): $failures`n$tail"
        }
        $loggedErrors = @(Select-String -Path $record.LogPath -Pattern '^(SCRIPT ERROR|ERROR:)' | ForEach-Object Line)
        if ($loggedErrors.Count -gt 0) {
            throw "'$($record.Label)' logged unexpected errors:`n$($loggedErrors -join [Environment]::NewLine)`nLog: $($record.LogPath)"
        }
    }
    return $results.ToArray()
}


function Wait-ForGameplayPort {
    param([int]$TimeoutMilliseconds = 10000)
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt $TimeoutMilliseconds) {
        # Godot ENet can briefly retain a dual-stack UDP endpoint after its
        # console wrapper exits. An IPv4-only probe can miss that endpoint, so
        # require Windows to report the real port clear twice in succession.
        $owners = @(Get-NetUDPEndpoint -LocalPort 27840 -ErrorAction SilentlyContinue)
        if ($owners.Count -eq 0) {
            Start-Sleep -Milliseconds 150
            $owners = @(Get-NetUDPEndpoint -LocalPort 27840 -ErrorAction SilentlyContinue)
            if ($owners.Count -eq 0) { return }
        }
        Start-Sleep -Milliseconds 100
    }
    throw "UDP gameplay port 27840 remains in use; close any running game instance before testing."
}


function New-ScenarioDirectory {
    param([Parameter(Mandatory = $true)][string]$Name)
    $path = Join-Path $runRoot $Name
    New-Item -ItemType Directory -Path $path -Force | Out-Null
    return $path
}


function Run-DirectRules {
    Write-Host "Running deterministic authoritative match-rules tests..."
    $directory = New-ScenarioDirectory "rules"
    $peer = Start-Phase3Peer -Label "rules" -Directory $directory `
        -AppDataDirectory (Join-Path $directory "appdata") `
        -UserArguments @("--scenario=rules", "--role=single", "--profile=phase3-rules")
    $null = Wait-Phase3Peers -Records @($peer) -TimeoutMilliseconds 10000
    Write-Host "  PASS: teams, FFA, scoring, Out/respawn, protection, timer, rounds, results, and rematch"
}


function Run-SettingsPersistence {
    Write-Host "Running sanitized host-setting persistence across game launches..."
    Wait-ForGameplayPort
    $directory = New-ScenarioDirectory "settings"
    $appData = Join-Path $directory "appdata"
    $profile = "phase3-settings-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
    $writer = Start-Phase3Peer -Label "settings-write" -Directory $directory -AppDataDirectory $appData `
        -UserArguments @("--scenario=settings-write", "--role=single", "--profile=$profile")
    $null = Wait-Phase3Peers -Records @($writer) -TimeoutMilliseconds 10000
    Wait-ForGameplayPort
    $reader = Start-Phase3Peer -Label "settings-read" -Directory $directory -AppDataDirectory $appData `
        -UserArguments @("--scenario=settings-read", "--role=single", "--profile=$profile")
    $null = Wait-Phase3Peers -Records @($reader) -TimeoutMilliseconds 10000
    Write-Host "  PASS: invalid host input is sanitized and the preferred configuration is remembered"
}


function Run-LobbyAuthority {
    Write-Host "Running two-process Team/FFA lobby authority and replication..."
    Wait-ForGameplayPort
    $directory = New-ScenarioDirectory "lobby"
    $ready = Join-Path $directory "host.ready"
    $hostPeer = Start-Phase3Peer -Label "lobby-host" -Directory $directory `
        -AppDataDirectory (Join-Path $directory "appdata-host") `
        -UserArguments @("--scenario=lobby", "--role=host", "--name=Adult", "--ready-file=$ready", "--coord-dir=$directory", "--profile=phase3-lobby-host")
    Wait-ForMarker -Path $ready -Records @($hostPeer)
    $clientPeer = Start-Phase3Peer -Label "lobby-client" -Directory $directory `
        -AppDataDirectory (Join-Path $directory "appdata-client") `
        -UserArguments @("--scenario=lobby", "--role=client", "--name=River", "--address=127.0.0.1", "--coord-dir=$directory", "--profile=phase3-lobby-client")
    $results = @(Wait-Phase3Peers -Records @($hostPeer, $clientPeer) -TimeoutMilliseconds 25000)
    if ($results.Count -ne 2) { throw "Lobby scenario did not return two peer results." }
    Write-Host "  PASS: host-only settings/team moves replicate and clients cannot mutate authority"
}


function Run-AuthoritativeMatch {
    Write-Host "Running real two-process authoritative match, Out, respawn, scoring, and result flow..."
    Wait-ForGameplayPort
    $directory = New-ScenarioDirectory "match"
    $ready = Join-Path $directory "host.ready"
    $hostPeer = Start-Phase3Peer -Label "match-host" -Directory $directory `
        -AppDataDirectory (Join-Path $directory "appdata-host") `
        -UserArguments @("--scenario=match", "--role=host", "--name=Adult", "--ready-file=$ready", "--coord-dir=$directory", "--profile=phase3-match-host")
    Wait-ForMarker -Path $ready -Records @($hostPeer)
    $clientPeer = Start-Phase3Peer -Label "match-client" -Directory $directory `
        -AppDataDirectory (Join-Path $directory "appdata-client") `
        -UserArguments @("--scenario=match", "--role=client", "--name=River", "--address=127.0.0.1", "--coord-dir=$directory", "--profile=phase3-match-client")
    $results = @(Wait-Phase3Peers -Records @($hostPeer, $clientPeer) -TimeoutMilliseconds 35000)
    if ($results.Count -ne 2) { throw "Match scenario did not return two peer results." }
    Write-Host "  PASS: host and client converge on server-owned Out, respawn, score, and Match Over state"
}


New-Item -ItemType Directory -Path $runRoot -Force | Out-Null
$suiteTimer = [System.Diagnostics.Stopwatch]::StartNew()
try {
    Run-DirectRules
    Run-SettingsPersistence
    Run-LobbyAuthority
    Run-AuthoritativeMatch
    $suiteTimer.Stop()
    Write-Host "Phase 3 test suite passed in $([math]::Round($suiteTimer.Elapsed.TotalSeconds, 2)) seconds."
    Write-Host "Artifacts: $runRoot"
    exit 0
} catch {
    foreach ($process in $spawnedProcesses) {
        if (-not $process.HasExited) {
            try { $process.Kill($true) } catch { }
        }
    }
    Write-Error $_
    Write-Host "Artifacts: $runRoot"
    exit 1
}
