# Changelog

## 0.1.0
- Speech-to-text route for all 27 languages: Vosk live (12), Whisper (12, whisper.cpp) near-live: each sentence is transcribed right after a pause, with a provisional text while speaking, approximate for crh/rmy/rue.
- First version: recording service, offline (Vosk) / phone / record-then-transcribe engines,
  importance and kind tagging, voice commands (ro, en), reports (md/html/txt),
  CartaColibri export bundle, 27-language UI, README and presentation page.
- Speed: audio context sized to the sentence (2-3x faster), single-segment decoding, flash attention, ARMv8.2 dotprod/fp16 build for arm64 (CPU checked at runtime), `tiny` model option (31 MB).
