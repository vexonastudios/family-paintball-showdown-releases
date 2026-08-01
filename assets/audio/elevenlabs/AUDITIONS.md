# Audio audition workflow

`tools/generate_elevenlabs_auditions.ps1` creates four full-stride walking
recordings and three quiet gameplay-music directions under the ignored local
`auditions/elevenlabs/` directory. It never replaces runtime audio.

The older production pipeline requested isolated half-second responses and then
trimmed walking cues to 0.19–0.22 seconds. That was useful for strict memory and
latency limits, but it can cut away the natural heel-to-toe body and leave an
unnaturally hard transient. The audition workflow instead generates complete
4.5-second multi-step Foley performances. Once a direction is selected, clean
individual left/right contacts can be extracted from the chosen performance
without guessing how a single 0.2-second event should sound.

Each walking response is retained as the original MP3 and also receives a
`_review.mp3` loudness-matched copy. Compare the review copies so a louder model
response does not unfairly sound more impressive than a quieter one.

Music candidates are 30-second, instrumental, low-density gameplay beds. Their
prompts reserve space for footsteps, marker pops, impacts and UI cues and avoid
prominent melodies, builds, drops and ending cadences. A selected direction
will receive a dedicated loop edit and conservative in-game mix rather than
shipping the audition file directly.
