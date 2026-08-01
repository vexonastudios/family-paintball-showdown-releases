param(
    [string]$ApiKey = $env:ELEVENLABS_API_KEY,
    [ValidateSet("All", "Footsteps", "Music")]
    [string]$Kind = "All"
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$destination = Join-Path $repoRoot "auditions/elevenlabs"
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
        -af "loudnorm=I=-24:TP=-4:LRA=5" -ar 44100 -b:a 128k $reviewPath
    if ($LASTEXITCODE -ne 0) {
        throw "Audio review processing failed for $OptionName."
    }
}

$footstepOptions = @(
    @{
        Name = "walk_a_balanced_concrete"
        Duration = 4.5
        Prompt = "Professional Foley: six alternating walking footsteps from lightweight rubber sneakers on clean sealed warehouse concrete. Medium pace, complete soft heel-to-toe contact, tiny natural sole release, consistent close microphone, dry, understated, realistic human weight. No running, boots, stomps, squeaks, scrapes, exaggerated bass, clicks, gear, clothing, voices, ambience or music."
    },
    @{
        Name = "walk_b_soft_sports_floor"
        Duration = 4.5
        Prompt = "Professional Foley: six evenly spaced alternating walking steps in cushioned court sneakers on a firm rubberized sports floor. Soft rounded contacts with gentle heel and toe detail, quiet athletic movement, close dry studio recording, warm and natural for repetition. No running, stomps, clicks, squeaks, scrapes, clothing, equipment, echo, voices or music."
    },
    @{
        Name = "walk_c_light_warehouse_grit"
        Duration = 4.5
        Prompt = "Professional Foley: six relaxed alternating sneaker footsteps on smooth painted warehouse concrete with a trace of fine floor grit. Natural full heel-to-toe plants, subtle sole lifts, medium pace, close controlled microphone, tactile but restrained. No running, heavy boots, crunches, stomps, squeals, metal, clothing, gear rattle, echo, voices or music."
    },
    @{
        Name = "walk_d_muted_family_fps"
        Duration = 4.5
        Prompt = "Premium family sports-game Foley: six alternating walking footsteps from soft modern trainers on a neutral indoor arena floor. Clean rounded transients, complete light foot plants, subtle body, short decay, polished and unobtrusive under gameplay effects, close and dry. No cartoon sound, running, stomps, hard clicks, squeaks, scrapes, clothing, equipment, reverb, voices or music."
    }
)

$musicOptions = @(
    @{
        Name = "music_a_warehouse_glow"
        Prompt = "Thirty-second instrumental background loop for a colorful indoor paintball arena during active gameplay. Low-density modern electronic ambience at about 92 BPM: warm soft synth pulse, muted mallet accents, restrained rounded bass, tiny brushed electronic percussion, airy warehouse glow. Confident, playful and subtly tactical, never tense. Mix stays quiet and spacious so footsteps, marker pops and UI cues remain clear. No vocals, no spoken words, no cinematic hits, no risers, no dramatic melody, no heavy kick, no aggressive bass, no intro flourish, no ending cadence; steady energy and a clean loopable start and end."
    },
    @{
        Name = "music_b_color_tactics"
        Prompt = "Thirty-second instrumental gameplay background loop for a polished family paintball FPS. Light colorful tactical groove near 100 BPM with soft plucked synth, gentle marimba-like notes, warm subdued bass and very restrained crisp percussion. Modern, optimistic and focused with lots of open space; it supports movement without demanding attention. No vocals, no choir, no cinematic trailer sound, no loud drums, no drop, no dominant lead melody, no suspense, no intro or outro; maintain an even low-key texture with loop-friendly boundaries."
    },
    @{
        Name = "music_c_calm_competition"
        Prompt = "Thirty-second instrumental background loop for friendly competitive paintball gameplay. Calm contemporary sports ambience around 88 BPM: soft glassy pads, a minimal filtered pulse, understated organic clicks and a smooth light bass bed. Clean premium production, gently energetic and welcoming, with ample frequency space for footsteps and paint impacts. No vocals, no lyrics, no heroic theme, no orchestral instruments, no distorted bass, no loud snare, no build, no climax, no fade-out; consistent low intensity and a seamless-feeling loop point."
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
            Invoke-WebRequest -Method Post -Uri $soundEndpoint -Headers $headers -ContentType "application/json" -Body $request -OutFile $outputPath -TimeoutSec 120 | Out-Null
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
                music_length_ms = 30000
                model_id = "music_v2"
                force_instrumental = $true
            } | ConvertTo-Json -Compress
            $outputPath = Join-Path $destination ($option.Name + ".mp3")
            Invoke-WebRequest -Method Post -Uri $musicEndpoint -Headers $headers -ContentType "application/json" -Body $request -OutFile $outputPath -TimeoutSec 240 | Out-Null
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
