# ElevenLabs production sound set

The 27 short runtime cues in `final/` are generated specifically for Paintball
Party LAN with ElevenLabs Sound Effects (`eleven_text_to_sound_v2`). Generation
uses the isolated prompts recorded in `tools/generate_elevenlabs_sfx.ps1`.

Each source response is generated as a 0.5-second, non-looping MP3. The local
pipeline removes leading silence, trims the cue to its gameplay-appropriate
transient, applies a short anti-click fade and loudness normalization, and
encodes it as 44.1 kHz mono Ogg Vorbis. Raw API responses and the API credential
are held only in process/temp storage and are not retained by the project.

These generated files are governed by the ElevenLabs account and terms used to
create them. The previous Kenney CC0 set remains under `../kenney/` as a
documented, redistributable fallback.
