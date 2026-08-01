# ElevenLabs production sound set

The 30 short runtime cues in `final/` are generated specifically for Paintball
Party LAN. The original gameplay effects use ElevenLabs Sound Effects
(`eleven_text_to_sound_v2`) and the isolated prompts recorded in
`tools/generate_elevenlabs_sfx.ps1`.

The three Free-for-All milestone announcements use ElevenLabs Text to Speech
with the requested voice `QTGiyJvep6bcx4WD1qAq`. Their exact copy, voice
settings, processing, and API workflow are recorded in
`tools/generate_elevenlabs_announcer.ps1`. Only the finished one-, two-, and
three-tags-remaining Ogg clips ship. The live leader name is rendered by the HUD,
so LAN matches never need an API credential or internet connection at runtime.

The approved walk direction is the quieter `walk_c_barely_there` audition from
`tools/generate_elevenlabs_auditions.ps1`. Four natural contacts are extracted
by `tools/promote_selected_audio.ps1` as 44.1 kHz mono Ogg Vorbis cues. Sprint
uses the same neutral contacts at a quicker cadence and slightly higher runtime
mix; crouch uses quieter versions. This keeps movement consistent instead of
pretending every movement mode uses a different floor.

The same promotion script combines the approved three-minute mysterious music
directions with a ten-second crossfade, then crossfades the end back into the
beginning. The resulting 340-second stereo Ogg Vorbis bed loops continuously on
the independent Music bus. Raw API responses and the API credential are held
only in process/temp storage and are not retained by the project.

These generated files are governed by the ElevenLabs account and terms used to
create them. The previous Kenney CC0 set remains under `../kenney/` as a
documented, redistributable fallback.
