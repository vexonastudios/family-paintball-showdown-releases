param(
    [string]$ApiKey = $env:ELEVENLABS_API_KEY,
    [string]$VoiceId = "QTGiyJvep6bcx4WD1qAq",
    [switch]$MatchFlowOnly,
    [string[]]$ClipName = @()
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$destination = Join-Path $repoRoot "assets/audio/elevenlabs/final"
$stageRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("paintball-announcer-" + [guid]::NewGuid().ToString("N"))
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
    throw "ffmpeg is required to process the announcer clips."
}

$lines = @(
    @{ Name="ffa_three_to_win"; Text="The leader needs three more tags to win." },
    @{ Name="ffa_two_to_win"; Text="The leader needs two more tags to win." },
    @{ Name="ffa_one_to_win"; Text="Match point! The leader needs one more tag to win." },
    @{ Name="match_countdown_three"; Text="Three." },
    @{ Name="match_countdown_two"; Text="Two." },
    @{ Name="match_countdown_one"; Text="One." },
    @{ Name="match_live"; Text="Go!" },
    @{ Name="winner_reveal"; Text="And we have a winner!" }
)
if ($MatchFlowOnly) {
    $lines = @($lines | Where-Object { $_.Name -like "match_*" -or $_.Name -eq "winner_reveal" })
}
if ($ClipName.Count -gt 0) {
    $lines = @($lines | Where-Object { $_.Name -in $ClipName })
}
$headers = @{ "xi-api-key" = $ApiKey; "Accept" = "audio/mpeg" }
$endpoint = "https://api.elevenlabs.io/v1/text-to-speech/$VoiceId`?output_format=mp3_44100_128"

try {
    New-Item -ItemType Directory -Path $stageRoot, $destination -Force | Out-Null
    $number = 0
    foreach ($line in $lines) {
        $number++
        Write-Host ("[Announcer {0}/{1}] {2}" -f $number, $lines.Count, $line.Name)
        $request = @{
            text = $line.Text
            model_id = "eleven_multilingual_v2"
            voice_settings = @{
                stability = 0.58
                similarity_boost = 0.82
                style = 0.12
                use_speaker_boost = $true
                speed = 1.04
            }
        } | ConvertTo-Json -Depth 4 -Compress
        $rawPath = Join-Path $stageRoot ($line.Name + ".mp3")
        Invoke-WebRequest -Method Post -Uri $endpoint -Headers $headers -ContentType "application/json" -Body $request -OutFile $rawPath -TimeoutSec 120 | Out-Null
        $outputPath = Join-Path $destination ($line.Name + ".ogg")
        & ffmpeg -hide_banner -loglevel error -y -i $rawPath `
            -af "silenceremove=start_periods=1:start_duration=0.015:start_threshold=-45dB:start_silence=0.015,areverse,silenceremove=start_periods=1:start_duration=0.03:start_threshold=-48dB:start_silence=0.06,areverse,afade=t=in:st=0:d=0.012,alimiter=limit=0.8,loudnorm=I=-19:TP=-2:LRA=6" `
            -ac 1 -ar 44100 -c:a libvorbis -q:a 5 $outputPath
        if ($LASTEXITCODE -ne 0) {
            throw "Audio processing failed for $($line.Name)."
        }
    }
    Get-ChildItem -LiteralPath $destination -Filter "*.ogg" |
        Where-Object { $_.BaseName -in $lines.Name } |
        Sort-Object Name |
        Select-Object Name, Length |
        Format-Table -AutoSize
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
