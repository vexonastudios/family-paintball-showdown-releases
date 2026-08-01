param(
    [string]$AuditionRoot = "",
    [string]$Destination = ""
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($AuditionRoot)) {
    $AuditionRoot = Join-Path $repoRoot "auditions/elevenlabs/revision_2"
}
if ([string]::IsNullOrWhiteSpace($Destination)) {
    $Destination = Join-Path $repoRoot "assets/audio/elevenlabs/final"
}
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    throw "ffmpeg is required to promote selected audio."
}
if (-not (Get-Command ffprobe -ErrorAction SilentlyContinue)) {
    throw "ffprobe is required to measure the selected music."
}

$stepSource = Join-Path $AuditionRoot "walk_c_barely_there_review.mp3"
$musicA = Join-Path $AuditionRoot "music_a_mysterious_color.mp3"
$musicB = Join-Path $AuditionRoot "music_b_hidden_paths.mp3"
foreach ($requiredPath in @($stepSource, $musicA, $musicB)) {
    if (-not (Test-Path -LiteralPath $requiredPath)) {
        throw "Selected audition is missing: $requiredPath"
    }
}

$stageRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("paintball-selected-audio-" + [guid]::NewGuid().ToString("N"))
$stepWindows = @(
    @{ Start = 0.255; Duration = 0.250 },
    @{ Start = 1.105; Duration = 0.230 },
    @{ Start = 2.385; Duration = 0.215 },
    @{ Start = 3.090; Duration = 0.230 }
)

try {
    New-Item -ItemType Directory -Path $stageRoot, $Destination -Force | Out-Null

    $walkPaths = @()
    for ($index = 0; $index -lt $stepWindows.Count; $index++) {
        $window = $stepWindows[$index]
        $number = $index + 1
        $outputPath = Join-Path $stageRoot ("footstep_{0:D2}.ogg" -f $number)
        $start = ([double]$window.Start).ToString("0.000", [Globalization.CultureInfo]::InvariantCulture)
        $duration = ([double]$window.Duration).ToString("0.000", [Globalization.CultureInfo]::InvariantCulture)
        $fadeStart = ([math]::Max(0.08, [double]$window.Duration - 0.04)).ToString("0.000", [Globalization.CultureInfo]::InvariantCulture)
        $filter = "atrim=start=$start`:duration=$duration,asetpts=N/SR/TB,highpass=f=55,lowpass=f=11000,afade=t=in:st=0:d=0.008,afade=t=out:st=$fadeStart`:d=0.04"
        & ffmpeg -hide_banner -loglevel error -y -i $stepSource -af $filter -ac 1 -ar 44100 -c:a libvorbis -q:a 4 $outputPath
        if ($LASTEXITCODE -ne 0) {
            throw "Footstep extraction failed for variation $number."
        }
        $walkPaths += $outputPath
    }

    for ($index = 0; $index -lt 4; $index++) {
        Copy-Item -LiteralPath $walkPaths[$index] -Destination (Join-Path $stageRoot ("run_step_{0:D2}.ogg" -f ($index + 1))) -Force
    }
    for ($index = 0; $index -lt 2; $index++) {
        $crouchPath = Join-Path $stageRoot ("crouch_step_{0:D2}.ogg" -f ($index + 1))
        & ffmpeg -hide_banner -loglevel error -y -i $walkPaths[$index * 2 + 1] -af "volume=-3dB" -ac 1 -ar 44100 -c:a libvorbis -q:a 4 $crouchPath
        if ($LASTEXITCODE -ne 0) {
            throw "Crouch-step processing failed for variation $($index + 1)."
        }
    }

    $linearMusic = Join-Path $stageRoot "linear_music.wav"
    & ffmpeg -hide_banner -loglevel error -y -i $musicA -i $musicB `
        -filter_complex "[0:a][1:a]acrossfade=d=10:c1=tri:c2=tri[music]" `
        -map "[music]" -ar 44100 -c:a pcm_s16le $linearMusic
    if ($LASTEXITCODE -ne 0) {
        throw "Music crossfade failed."
    }

    $linearDuration = [double](& ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 $linearMusic)
    $wrapDuration = 10.0
    $tailStart = ($linearDuration - $wrapDuration).ToString("0.000", [Globalization.CultureInfo]::InvariantCulture)
    $middleEnd = $tailStart
    $loopFilter = "[0:a]atrim=start=$tailStart`:end=$($linearDuration.ToString('0.000', [Globalization.CultureInfo]::InvariantCulture)),asetpts=N/SR/TB[tail];" +
        "[0:a]atrim=start=0:end=10,asetpts=N/SR/TB[head];" +
        "[tail][head]acrossfade=d=10:c1=tri:c2=tri[wrap];" +
        "[0:a]atrim=start=10:end=$middleEnd,asetpts=N/SR/TB[middle];" +
        "[wrap][middle]concat=n=2:v=0:a=1[loop]"
    $musicOutput = Join-Path $stageRoot "gameplay_music_loop.ogg"
    & ffmpeg -hide_banner -loglevel error -y -i $linearMusic -filter_complex $loopFilter `
        -map "[loop]" -ar 44100 -c:a libvorbis -q:a 4 $musicOutput
    if ($LASTEXITCODE -ne 0) {
        throw "Music loop processing failed."
    }

    foreach ($output in Get-ChildItem -LiteralPath $stageRoot -Filter "*.ogg") {
        Copy-Item -LiteralPath $output.FullName -Destination (Join-Path $Destination $output.Name) -Force
    }

    $finalMusic = Join-Path $Destination "gameplay_music_loop.ogg"
    $musicDuration = [double](& ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 $finalMusic)
    Write-Host ("Promoted four walk contacts, matching run/crouch cues, and a {0:N1}-second seamless music bed." -f $musicDuration)
} finally {
    if (Test-Path -LiteralPath $stageRoot) {
        Remove-Item -LiteralPath $stageRoot -Recurse -Force
    }
}
