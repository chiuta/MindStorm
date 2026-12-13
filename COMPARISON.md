# MINDSTORM compared with other ways of taking meeting notes

This compares kinds of tools, not named products, because product features change often.
Everything about MINDSTORM below is in this repository; check it, don't take our word.

| | MINDSTORM | Cloud transcription services | Phone-maker recorder apps | Plain voice recorders | Whisper-based offline apps |
|---|---|---|---|---|---|
| Where audio is processed | On the phone (Vosk, Whisper) | On the provider's servers | Mostly on the phone, depends on language | Nowhere (audio only) | On the phone |
| Account or subscription | None | Usually required | Often a vendor account | None | Usually none |
| Audio kept by default | No: text stays, audio is deleted | Yes, on the provider's side | Yes | Yes | Varies |
| Notes ordered by importance (important / principle / trial idea) | Yes, by voice command, auto-tag or tap | Rarely; usually summaries | No | No | No |
| Decisions, actions, questions, risks | Yes, own sections in the report | Sometimes, as AI summary | No | No | No |
| Languages in the interface | 27 | Usually 10-40 | Usually follows the phone | Usually follows the phone | Usually a few |
| Speech languages | 27 (12 live with Vosk, 12 near-live with Whisper, 3 approximate); see README | Usually many | Few, vendor-dependent | None | Whisper's list, usually after recording |
| Live text while talking | Yes in all 27 (word by word with Vosk, sentence by sentence with Whisper) | Yes | Yes in a few languages | No | Rarely |
| Maximum-quality second pass | Yes, optional (beam search, corrects the live text) | Provider decides | No | No | Sometimes |
| Export | Markdown with front-matter, HTML, text, CartaColibri bundle | Provider formats | Share text/audio | Share audio | Text |
| Source code | Apache-2.0, clean-room | Closed | Closed | Mixed | Mixed |

## What MINDSTORM does not do

- No speaker identification from the voice: you tap or name the speaker.
- No AI summary and no cloud: the report is built from the notes you or the rules marked.
- Whisper languages are near-live (a sentence after each pause), not word by word.
- Crimean Tatar, Romani and Rusyn have no speech model of their own; MINDSTORM uses Turkish, Romanian and Ukrainian and says so in Settings.
- Translations other than the core eight are machine translations, not yet reviewed by native speakers.
- arm64 phones older than ARMv8.2 (no dotprod/fp16) cannot run Whisper; they use the phone recognizer or typed notes.
- Not yet verified on a range of real devices; see the repository's CI and issues for the current state.
