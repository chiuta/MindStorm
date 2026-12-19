# Changelog

## Unreleased
- Vault mode (clean-room): Markdown notes with wiki links, backlinks, tags, properties, search operators, queries, tasks, daily notes, graph, flashcards, publish as web pages, send a meeting to the vault, outliner buttons (indent, outdent, move, to-do cycle), Kanban boards in plain Markdown, JSON Canvas export, note templates. Android and iOS. See VAULT.md.
- Vault options (clean-room): 128 switchable options and 282 commands that cover what Obsidian's core and community plug-ins and competing apps do: tables, formatting, linter, snippets; tasks with dates, priorities, recurrence, Logseq workflows, agenda and day planner; daily to yearly notes, calendar, heatmap; tag, note, property and rename tools; block ids and references; graph, similarity and statistics; database views (table, list, board, calendar, gallery, timeline, chart, pivot), formulas, relations, note types; imports (Evernote, Keep, Day One, OPML, CSV, HTML, ICS, vCard, bookmarks, todo.txt) and repair of Notion, Roam, Logseq, Joplin, Bear, Zettlr and Foam notes; exports (HTML, site, slides, DOCX, EPUB, LaTeX, OPML, CSV, JSON, ICS, text, Markdown); version history and encryption of text in a note; BibTeX citations and bibliographies; spaced-repetition flashcards; quick capture, bookmarks, saved searches, mind map; find and replace (text or regular expression, a note or the whole vault with a preview), comparing two notes, Anki export of flashcards, emoji shortcodes, a report of web links, task progress bars, totals rows in tables. An Options screen switches them and remembers the choice; VAULT.md lists every feature with its status, including what is not included.
- Import commands open a file chooser; the encryption password is typed in a masked field.

## 0.2.0
- Audio is now kept on the phone by default (Settings: 7 days / delete after transcription); playback speed 0.75× / 1× / 1.5× on the ▶ button; iOS app; direct download links; presentation page with section links.

## 0.1.0
- Play the audio of a note (▶ on every note, Android and iOS): plays from 1.5 s before the sentence for up to 15 s, to check what Whisper understood. Needs audio kept (Settings → keep audio: a week or always). New recordings carry their offset in the file name; older ones are laid end to end.
- iOS (SwiftUI, iOS 17+): same session format and logic as Android; Whisper near-live, Apple speech recognition, record-then-transcribe, maximum-quality pass, voice commands, auto-tag, export (md/txt/html/CartaColibri zip), 27 languages incl. permission texts; CI builds an unsigned IPA on macOS and attaches it to the release.
- Speech-to-text route for all 27 languages: Vosk live (12), Whisper (12, whisper.cpp) near-live: each sentence is transcribed right after a pause, with a provisional text while speaking, approximate for crh/rmy/rue.
- First version: recording service, offline (Vosk) / phone / record-then-transcribe engines,
  importance and kind tagging, voice commands (ro, en), reports (md/html/txt),
  CartaColibri export bundle, 27-language UI, README and presentation page.
- Speed: audio context sized to the sentence (2-3x faster), single-segment decoding, flash attention, ARMv8.2 dotprod/fp16 build for arm64 (CPU checked at runtime), `tiny` model option (31 MB).
- Maximum-quality pass (setting): after recording, the whole audio is transcribed again with the best installed Whisper model (beam search, 5-minute blocks cut at the quietest moment) and the live text is corrected, keeping importance, kind, star and speaker; typed and hand-edited notes are never touched.
