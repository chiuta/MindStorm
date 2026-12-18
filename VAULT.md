# Vault mode

Vault mode turns MINDSTORM into a local, offline Markdown knowledge base next to the meeting notes.
It exists on Android and on iOS, with the same rules and the same tests on both.

Notes are plain `.md` files in a folder. Nothing is locked in: on iOS the folder is visible in the Files app
(`MINDSTORM/vault`) and can be exported as a `.zip`; on Android you can export and import it as a `.zip`. A folder from another
Markdown notebook app works as it is.

## Clean-room

Vault mode was written from the public descriptions of Markdown, YAML-style properties, wiki links and the open
[JSON Canvas](https://jsoncanvas.org) format, and from the behaviour of such apps as a user sees it.
No code, icons, strings or layouts were taken from Obsidian, Logseq, Roam, Joplin, Zettlr, Foam, Notion, Bear or any
other app. The query language and the search syntax are our own design; they are inspired by what these apps let
people do, not by their syntax. Do not paste code from other apps into this folder.

## What it does

| Area | Feature | Status |
|---|---|---|
| Notes | Folders, `.md` files, new / rename / delete, word count | done |
| Notes | Rename with every `[[link]]` rewritten (short and full path) | done |
| Links | `[[Note]]`, `[[Note#Heading]]`, `[[Note#^block]]`, `[[Note\|alias]]`, `[text](note.md)`, aliases from properties | done |
| Links | Backlinks, outgoing links, unlinked mentions, missing notes (create all), orphans | done |
| Embeds | `![[Note]]`, `![[Note#Heading]]`, `![[Note#^block]]` shown in the preview | done |
| Properties | `---` front matter: text, number, true/false, lists, `tags`, `aliases` | done |
| Tags | `#tag`, nested `#a/b`, tag tree with counts, tags from properties | done |
| Search | words, "phrases", `-exclude`, `OR`, `( )`, `/regex/`, `tag:`, `path:`, `file:`, `content:`, `line:`, `section:`, `task:`, `task-todo:`, `task-done:`, `prop:key=value` | done |
| Queries | `list`, `table`, `tasks` with `from` (tag, folder, backlinks), `where`, `sort`, `limit` | done |
| Tasks | `- [ ]` / `- [x]` across the vault, due dates (`📅 2026-12-31` or `due:: 2026-12-31`) | done |
| Daily notes | One note per day, template with `{{date}}`, `{{yesterday}}`, `{{tomorrow}}`, `{{title}}`, `{{time}}` | done |
| Templates | Notes in a `Templates/` folder appear as chips when you create a note; `{{title}}` and `{{date}}` are filled in | done |
| Zettelkasten | Timestamp-prefixed note names | core only |
| Graph | Whole vault and local graph (2 steps), tap a node to open it | done |
| Canvas | JSON Canvas 1.0 read/write; the Links tab writes a `.canvas` file from a note's neighbourhood (open it in any JSON Canvas app) | export only, no canvas editor |
| Boards | Kanban boards in plain Markdown (`## Column`, `- [ ] card`): a Board tab for notes with `kanban-plugin: board`, move cards between columns, add and remove cards | done |
| Outliner | Editor buttons ⇥ ⇤ ↑ ↓ ☑: indent, outdent, move a bullet with its children, cycle `TODO/DOING/DONE`; block ids `^id` | done |
| Flashcards | `Question::Answer` and `{{c1::cloze}}`, SM-2 spaced repetition (session only) | done |
| Publish | Static HTML site of the vault with backlinks, callouts, task boxes | done |
| Meetings | Send a MINDSTORM session to the vault: participants become `[[links]]`, decisions, actions as tasks, key ideas | done |
| Safety | Paths that leave the vault (`..`, absolute) are refused; hidden folders are ignored on import | done |

"Core only" means the logic exists and is tested on both platforms, with no screen yet. Create a template by naming a note `Templates/Name`.

## Not included

Plug-in systems, sync services, web clipper, PDF annotation, handwriting, end-to-end encrypted sync, real-time
collaboration, AI assistants inside the vault. These are on purpose: MINDSTORM is local and trade-free.
Rendering is a simple preview, not a full Markdown engine (no tables, footnotes or math yet).

## Query language

```
list from #project where status = "active" sort due asc limit 10
table file.name, status, due from "Projects" where due < "2026-12-31"
tasks from [[Launch]] where not done
```

`from`: `#tag`, `"folder"`, or `[[Note]]` (notes that link to it). Fields: any property, plus `file.name`,
`file.path`, `file.folder`, `file.tags`, `file.links`, `file.words`. Operators: `=`, `!=`, `<`, `>`, `<=`, `>=`,
`contains`, joined with `and` / `or`. Numbers compare as numbers, everything else as lower-case text.
