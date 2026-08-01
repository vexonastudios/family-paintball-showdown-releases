param(
    [string]$ApiKey = $env:ELEVENLABS_API_KEY,
    [string]$CueNames = ""
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$destination = Join-Path $repoRoot "assets/audio/elevenlabs/final"
$stageRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("paintball-elevenlabs-" + [guid]::NewGuid().ToString("N"))
$rawRoot = Join-Path $stageRoot "raw"
$processedRoot = Join-Path $stageRoot "final"
$secureKey = $null
$keyPointer = [IntPtr]::Zero

if ([string]::IsNullOrWhiteSpace($ApiKey)) {
    $secureKey = Read-Host "Paste the ElevenLabs API key (input is hidden)" -AsSecureString
    $keyPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureKey)
    $ApiKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($keyPointer)
}

if ([string]::IsNullOrWhiteSpace($ApiKey)) {
    throw "An ElevenLabs API key is required."
}
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    throw "ffmpeg is required to trim and encode the generated cues."
}

$cues = @(
    @{ Name="marker_pop_01"; Length=0.18; Prompt="Single close-miked modern recreational paintball marker shot, crisp compressed-air pop with a short mechanical bolt snap, outdoor tournament field, dry clean transient, no gunpowder, no firearm bang, no echo, no voices, no music, isolated one-shot." },
    @{ Name="marker_pop_02"; Length=0.19; Prompt="Single premium paintball marker discharge, slightly deeper compressed-air pop and compact bolt click, close microphone, dry outdoor field transient, no gunpowder, no firearm, no reverberation, no voices, no music, isolated one-shot." },
    @{ Name="paint_splat_01"; Length=0.34; Prompt="One gelatin paintball striking a plywood bunker at speed, satisfying wet colorful paint splat with a tiny shell crack, close microphone, short dry impact, no voices, no music, isolated one-shot." },
    @{ Name="paint_splat_02"; Length=0.36; Prompt="One paintball bursting against a soft inflatable tournament bunker, punchy wet paint splatter with a soft vinyl thump, close microphone, short clean transient, no voices, no music, isolated one-shot." },
    @{ Name="paint_splat_03"; Length=0.32; Prompt="One paintball bursting on painted warehouse metal, crisp shell tick followed by a thick wet paint splat, controlled short room tone, no gunshot, no voices, no music, isolated one-shot." },
    @{ Name="footstep_01"; Length=0.20; Prompt="One ordinary walking step from a soft rubber athletic sneaker on clean sealed warehouse concrete, natural light heel-to-toe sole contact, close dry professional Foley recording, quiet and grounded, no scrape, no squeak, no clothing, no equipment rattle, no stomp, no extra steps, no voice, no ambience, no music, isolated single footstep." },
    @{ Name="footstep_02"; Length=0.21; Prompt="One relaxed walking footstep in a cushioned sneaker on a firm indoor sports floor, soft heel contact and subtle rubber sole finish, close dry studio Foley, realistic and understated, no scrape, no squeak, no swish, no gear noise, no boom, no extra steps, no voice, no room tail, isolated single footstep." },
    @{ Name="footstep_03"; Length=0.19; Prompt="One clean walking shoe plant from a lightweight athletic sneaker on smooth concrete, restrained low sole tap with natural body, premium close-miked game Foley, no scrape, no squeak, no clothing, no equipment, no heavy thud, no extra steps, no ambience, isolated single footstep." },
    @{ Name="footstep_04"; Length=0.22; Prompt="One calm sneaker walking step on a firm rubberized arena floor, soft realistic sole contact, dry close microphone, subtle and comfortable for repeated gameplay, no scrape, no squeak, no gear rattle, no clothing swish, no stomp, no extra steps, no voice, isolated single footstep." },
    @{ Name="run_step_01"; Length=0.21; Prompt="One athletic running shoe foot plant on sealed warehouse concrete, firm cushioned rubber sole impact with a very short natural finish, close dry professional Foley, energetic but not heavy, no scrape, no squeak, no clothing, no gear rattle, no boom, no extra steps, isolated single footstep." },
    @{ Name="run_step_02"; Length=0.22; Prompt="One quick running sneaker step on a firm indoor sports floor, compact forefoot-to-sole contact, clean close-miked game Foley, controlled and realistic, no scrape, no squeak, no swish, no equipment noise, no huge stomp, no extra steps, isolated single footstep." },
    @{ Name="run_step_03"; Length=0.20; Prompt="One brisk athletic shoe plant on smooth concrete, concise cushioned impact from a rubber sole, polished dry studio Foley, natural sports energy, no scrape, no squeak, no clothing, no rattle, no reverb, no extra steps, isolated single footstep." },
    @{ Name="run_step_04"; Length=0.22; Prompt="One fast but controlled sneaker footfall on a rubberized arena floor, clear compact sole impact, close dry professional Foley designed for repeated gameplay, no scrape, no squeak, no gear, no clothing swish, no booming thud, no extra steps, isolated single footstep." },
    @{ Name="crouch_step_01"; Length=0.17; Prompt="One very quiet careful sneaker step while crouch-walking on smooth concrete, soft rubber sole touch with almost no impact, close dry Foley, natural and restrained, no scrape, no squeak, no clothing, no equipment, no extra steps, no ambience, isolated single footstep." },
    @{ Name="crouch_step_02"; Length=0.18; Prompt="One stealthy slow athletic shoe step on a firm indoor floor, gentle cushioned sole contact, subtle close-miked professional Foley, no scrape, no squeak, no swish, no rattle, no thud, no extra steps, no voice, isolated single footstep." },
    @{ Name="jump_takeoff"; Length=0.30; Prompt="Single athletic jump takeoff on paintball arena turf, both sneakers push firmly from the ground with a concise sole scuff and short clothing and protective-gear swish upward, close dry microphone, no landing, no grunt, no voice, no music, isolated one-shot." },
    @{ Name="landing"; Length=0.34; Prompt="Single controlled athletic landing on compact paintball arena turf, two sneakers make one clear cushioned impact with a brief soft gear rattle, close dry microphone, satisfying and readable without a huge thud, no jump takeoff, no grunt, no voice, no music, isolated one-shot." },
    @{ Name="tag_confirm_01"; Length=0.42; Prompt="Short polished family-friendly competitive game tag confirmation sound, bright two-note success chime with a tiny colorful pop accent, premium arcade UI, no speech, no melody tail, no music, isolated cue." },
    @{ Name="tag_confirm_02"; Length=0.44; Prompt="Short satisfying paintball tag confirmation cue, clean rising digital chime plus subtle bubbly paint pop, upbeat and readable but not childish, no speech, no music, isolated game UI cue." },
    @{ Name="reload_open"; Length=0.40; Prompt="Paintball hopper lid opening, compact premium plastic latch click and lid snap, close foley microphone, clean short mechanical sound, no paintball shot, no voices, no music, isolated one-shot." },
    @{ Name="reload_close"; Length=0.42; Prompt="Paintball hopper lid closing securely, firm premium plastic clack and small latch snap, close foley microphone, clean short mechanical sound, no shot, no voices, no music, isolated one-shot." },
    @{ Name="empty_warning"; Length=0.32; Prompt="Empty paintball marker trigger pull, harmless hollow mechanical click with a very soft compressed-air puff, unmistakably empty, no firearm bang, no gunpowder, no voices, no music, isolated one-shot." },
    @{ Name="ui_hover"; Length=0.12; Prompt="One ultra-short muted polymer menu hover tick, soft dry tactile controller-button texture, restrained premium game interface, deliberately non-tonal, no glass, no sparkle, no bell, no chime, no note, no melody, no speech, no music, isolated UI cue." },
    @{ Name="ui_confirm"; Length=0.20; Prompt="One short confident mechanical menu selection press, muted low plastic tock and compact soft latch, premium tactile game interface, deliberately non-tonal, no bell, no chime, no note, no melody, no sparkle, no speech, no music, isolated UI cue." },
    @{ Name="ui_back"; Length=0.18; Prompt="One short muted mechanical release click for returning from a game menu, soft polymer button and tiny fabric-damped latch, understated and non-tonal, no descending tone, no bell, no chime, no note, no melody, no speech, no music, isolated UI cue." },
    @{ Name="tagged_impact"; Length=0.38; Prompt="One close paintball bursting against a padded paintball jersey, immediately readable wet paint splat with a soft protective-gear thump and tiny gelatin shell crack, family-friendly sports impact, no firearm, no injury, no pain, no bone sound, no voice, no music, isolated one-shot." },
    @{ Name="out_stumble"; Length=0.48; Prompt="One paintball athlete taking a single harmless stumble down onto a padded knee and soft arena turf, concise sneaker scuff, protective clothing rustle and cushioned gear landing, family-friendly sport, no voice, no grunt, no pain, no bone sound, no dramatic crash, no music, isolated one-shot." }
)

if (-not [string]::IsNullOrWhiteSpace($CueNames)) {
    $requestedNames = @($CueNames.Split(",") | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
    $cues = @($cues | Where-Object { $requestedNames -contains $_.Name.ToLowerInvariant() })
    if ($cues.Count -ne $requestedNames.Count) {
        throw "One or more requested cue names are unknown."
    }
}

$headers = @{ "xi-api-key" = $ApiKey; "Accept" = "audio/mpeg" }
$endpoint = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"

try {
    New-Item -ItemType Directory -Path $rawRoot, $processedRoot -Force | Out-Null
    $cueNumber = 0
    foreach ($cue in $cues) {
        $cueNumber++
        Write-Host ("[{0}/{1}] Generating {2}" -f $cueNumber, $cues.Count, $cue.Name)
        $request = @{
            text = $cue.Prompt
            duration_seconds = 0.5
            prompt_influence = 0.55
            loop = $false
            model_id = "eleven_text_to_sound_v2"
        } | ConvertTo-Json -Compress
        $rawPath = Join-Path $rawRoot ($cue.Name + ".mp3")
        Invoke-WebRequest -Method Post -Uri $endpoint -Headers $headers -ContentType "application/json" -Body $request -OutFile $rawPath -TimeoutSec 60 | Out-Null

        $clipLength = ([double]$cue.Length).ToString("0.000", [Globalization.CultureInfo]::InvariantCulture)
        $fadeStart = [math]::Max(0.01, [double]$cue.Length - 0.025).ToString("0.000", [Globalization.CultureInfo]::InvariantCulture)
        $filter = "silenceremove=start_periods=1:start_duration=0.003:start_threshold=-48dB:start_silence=0.002,atrim=end=$clipLength,asetpts=N/SR/TB,afade=t=out:st=$fadeStart`:d=0.025,loudnorm=I=-19`:TP=-2`:LRA=5"
        $processedPath = Join-Path $processedRoot ($cue.Name + ".ogg")
        & ffmpeg -hide_banner -loglevel error -y -i $rawPath -af $filter -ac 1 -ar 44100 -c:a libvorbis -q:a 5 $processedPath
        if ($LASTEXITCODE -ne 0) {
            throw "Audio processing failed for $($cue.Name)."
        }
    }

    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Copy-Item -Path (Join-Path $processedRoot "*.ogg") -Destination $destination -Force
    $files = Get-ChildItem -LiteralPath $destination -Filter "*.ogg"
    $totalBytes = ($files | Measure-Object -Property Length -Sum).Sum
    Write-Host ("Finished: {0} production cues, {1:N0} bytes total." -f $files.Count, $totalBytes)
} finally {
    $headers.Clear()
    $ApiKey = $null
    if ($keyPointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($keyPointer)
    }
    if (Test-Path -LiteralPath $stageRoot) {
        Remove-Item -LiteralPath $stageRoot -Recurse -Force
    }
}
