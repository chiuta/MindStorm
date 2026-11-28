# Changelog

## 0.1.0
- iOS (SwiftUI, iOS 17+): same session format and logic as Android; Whisper near-live, Apple speech recognition, record-then-transcribe, maximum-quality pass, voice commands, auto-tag, export (md/txt/html/CartaColibri zip), 27 languages incl. permission texts; CI builds an unsigned IPA on macOS and attaches it to the release.
- Speech-to-text route for all 27 languages: Vosk live (12), Whisper (12, whisper.cpp) near-live: each sentence is transcribed right after a pause, with a provisional text while speaking, approximate for crh/rmy/rue.
- First version: recording service, offline (Vosk) / phone / record-then-transcribe engines,
  importance and kind tagging, voice commands (ro, en), reports (md/html/txt),
  CartaColibri export bundle, 27-language UI, README and presentation page.
- Speed: audio context sized to the sentence (2-3x faster), single-segment decoding, flash attention, ARMv8.2 dotprod/fp16 build for arm64 (CPU checked at runtime), `tiny` model option (31 MB).
- Maximum-quality pass (setting): after recording, the whole audio is transcribed again with the best installed Whisper model (beam search, 5-minute blocks cut at the quietest moment) and the live text is corrected, keeping importance, kind, star and speaker; typed and hand-edited notes are never touched.
