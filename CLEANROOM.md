# Clean-room statement

MINDSTORM was written from scratch for this repository.

- No source code, strings, icons, layouts or data were copied or adapted from any
  note-taking, dictation or recording application.
- The only third-party code is the Vosk library, JNA and whisper.cpp/ggml (see `NOTICE`), used
  through their public APIs.
- The CartaColibri export format was written against CartaColibri's own public
  import format (`cartacolibri-export.json`, format version 1).
- Voice-command words, auto-tag keywords and all UI texts were written by the
  author; translations are machine-assisted and marked as such.
- Contributors must not paste code from other applications. Describe behaviour,
  then implement it independently.

## Vault mode

`app/.../core/vault/` and `ios/MindStorm/Core/Vault*.swift` were written from public descriptions of Markdown, wiki-link
conventions and the open JSON Canvas 1.0 format. The search and query languages are our own. See `VAULT.md`.
