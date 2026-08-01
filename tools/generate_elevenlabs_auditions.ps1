param(
    [string]$ApiKey = $env:ELEVENLABS_API_KEY,
    [ValidateSet("All", "Footsteps", "Music")]
    [string]$Kind = "All"
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$destination = Join-Path $repoRoot "auditions/elevenlabs/revision_2"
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
    throw "ffmpeg is required to create level-matched review copies."
}

function New-FootstepReviewCopy {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourcePath,
        [Parameter(Mandatory = $true)]
        [string]$OptionName
    )

    $reviewPath = Join-Path $destination ($OptionName + "_review.mp3")
    & ffmpeg -hide_banner -loglevel error -y -i $SourcePath `
        -af "loudnorm=I=-27:TP=-9:LRA=4,volume=-7dB" -ar 44100 -b:a 128k $reviewPath
    if ($LASTEXITCODE -ne 0) {
        throw "Audio review processing failed for $OptionName."
    }
}

$footstepOptions = @(
    @{
        Name = "walk_a_plain_soft"
        Duration = 4.5
        Prompt = "Six quiet ordinary sneaker footsteps. A person walks casually on a plain smooth floor at an easy pace. Soft short taps from light rubber soles, evenly spaced, very low volume, neutral and dry. Nothing else. No stomps, heavy heels, bass thumps, squeaks, scrapes, reverb, clothing, equipment, ambience, voices or music."
    },
    @{
        Name = "walk_b_gentle_trainers"
        Duration = 4.5
        Prompt = "Six gentle everyday footsteps from soft trainers on a plain neutral floor. Small relaxed walking steps, subtle sole contact, short quiet taps, evenly spaced and deliberately simple. Dry close sound with nothing else. No stomps, heel slams, low thuds, squeaks, scrapes, swishes, room sound, clothing, gear, voices or music."
    },
    @{
        Name = "walk_c_barely_there"
        Duration = 4.5
        Prompt = "Six very soft sneaker steps while walking normally on a plain smooth floor. Barely-there cushioned sole taps, light human weight, even timing, minimal detail and very short decay. Quiet neutral dry recording. No running, stomping, hard impacts, clicks, squeaks, scraping, bass, reverb, clothing, equipment, voices or music."
    },
    @{
        Name = "walk_d_simple_game_step"
        Duration = 4.5
        Prompt = "Six simple quiet walking sounds for a friendly game: soft sneakers making small muted taps on a plain floor, relaxed pace, clean and unobtrusive, short dry sound, no extra texture. No cartoon effect, running, stomps, heel impact, heavy thud, squeak, scrape, clothing, equipment, echo, ambience, voices or music."
    }
)

$musicOptions = @(
    @{
        Name = "music_a_mysterious_color"
        Prompt = "Three-minute instrumental gameplay background piece for a friendly colorful paintball game. Gently mysterious and curious, never scary: quiet analog synth haze, sparse soft plucked notes, a slow muted pulse near 84 BPM, very restrained bass and tiny brushed electronic percussion. Low-density modern production with abundant silence and space for footsteps, paint impacts and UI cues. The mood suggests hidden routes and playful discovery without tension. No vocals, cinematic hits, risers, drops, loud drums, dominant melody, heroic theme, ominous drones, climax, intro flourish or ending cadence. Maintain subtle even energy and loop-friendly boundaries."
    },
    @{
        Name = "music_b_hidden_paths"
        Prompt = "Three-minute instrumental background piece for active gameplay in a polished family paintball FPS. Subtle mystery with a warm safe feeling: airy glassy pads, occasional muted marimba-like notes, soft filtered rhythm around 88 BPM, delicate organic clicks and a smooth nearly subliminal bass bed. Spacious, restrained and gently investigative rather than exciting or dramatic; gameplay sounds must remain the focus. No vocals, choir, orchestra, trailer sound, suspense sting, loud kick or snare, bass drop, lead melody, build, climax, fade-out or final cadence. Keep a consistent quiet texture with loop-friendly start and end."
    }
)

$headers = @{ "xi-api-key" = $ApiKey; "Accept" = "audio/mpeg" }
$soundEndpoint = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"
$musicEndpoint = "https://api.elevenlabs.io/v1/music?output_format=mp3_44100_128"

try {
    New-Item -ItemType Directory -Path $destination -Force | Out-Null

    if ($Kind -in @("All", "Footsteps")) {
        $number = 0
        foreach ($option in $footstepOptions) {
            $number++
            Write-Host ("[Footsteps {0}/{1}] {2}" -f $number, $footstepOptions.Count, $option.Name)
            if ($option.Prompt.Length -gt 450) {
                throw "Sound-effect prompt exceeds ElevenLabs' 450-character limit: $($option.Name)"
            }
            $request = @{
                text = $option.Prompt
                duration_seconds = $option.Duration
                prompt_influence = 0.42
                loop = $false
                model_id = "eleven_text_to_sound_v2"
            } | ConvertTo-Json -Compress
            $outputPath = Join-Path $destination ($option.Name + ".mp3")
            if (-not (Test-Path -LiteralPath $outputPath)) {
                Invoke-WebRequest -Method Post -Uri $soundEndpoint -Headers $headers -ContentType "application/json" -Body $request -OutFile $outputPath -TimeoutSec 120 | Out-Null
            } else {
                Write-Host "  Reusing existing raw response"
            }
            New-FootstepReviewCopy -SourcePath $outputPath -OptionName $option.Name
        }
    }

    if ($Kind -in @("All", "Music")) {
        $number = 0
        foreach ($option in $musicOptions) {
            $number++
            Write-Host ("[Music {0}/{1}] {2}" -f $number, $musicOptions.Count, $option.Name)
            $request = @{
                prompt = $option.Prompt
                music_length_ms = 180000
                model_id = "music_v2"
                force_instrumental = $true
            } | ConvertTo-Json -Compress
            $outputPath = Join-Path $destination ($option.Name + ".mp3")
            if (-not (Test-Path -LiteralPath $outputPath)) {
                Invoke-WebRequest -Method Post -Uri $musicEndpoint -Headers $headers -ContentType "application/json" -Body $request -OutFile $outputPath -TimeoutSec 600 | Out-Null
            } else {
                Write-Host "  Reusing existing raw response"
            }
        }
    }

    Get-ChildItem -LiteralPath $destination -Filter "*.mp3" |
        Sort-Object Name |
        Select-Object Name, Length |
        Format-Table -AutoSize
} finally {
    $headers.Clear()
    $ApiKey = $null
    if ($keyPointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($keyPointer)
    }
}
