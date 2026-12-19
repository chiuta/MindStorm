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
other app, nor from any of their plug-ins. The query language, the formula language and the search syntax are our own
design; they are inspired by what these apps let people do, not by their syntax. The options below reproduce what the apps
and their plug-ins *do for the person using them*, as their public feature lists and documentation describe it.
Do not paste code from other apps into this folder.

## Basics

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
| Zettelkasten | Timestamp-prefixed note names | done (see Vault management) |
| Graph | Whole vault and local graph (2 steps), tap a node to open it | done |
| Canvas | JSON Canvas 1.0 read/write; the Links tab and the mind map write a `.canvas` file (open it in any JSON Canvas app) | export only, no canvas editor |
| Boards | Kanban boards in plain Markdown (`## Column`, `- [ ] card`): a Board tab for notes with `kanban-plugin: board`, move cards between columns, add and remove cards | done |
| Outliner | Editor buttons ⇥ ⇤ ↑ ↓ ☑: indent, outdent, move a bullet with its children, cycle `TODO/DOING/DONE`; block ids `^id` | done |
| Flashcards | `Question::Answer`, `{{c1::cloze}}`, spaced repetition whose schedule is kept inside the note | done (see Learning) |
| Publish | Static HTML site of the vault with backlinks, callouts, task boxes | done |
| Meetings | Send a MINDSTORM session to the vault: participants become `[[links]]`, decisions, actions as tasks, key ideas | done |
| Safety | Paths that leave the vault (`..`, absolute) are refused; hidden folders are ignored on import | done |

## Options

Everything that Obsidian's core and community plug-ins and its competitors do, and that fits a local, offline,
trade-free phone app, is built into the vault as an **option**. There are 128 options with 282 commands.

* **Options** (in the Vault menu) lists the options by group. Each one is a switch; the choice is remembered on the device.
  Switching an option off removes its commands from the command list and stops its automatic behaviour.
* **Commands** (the ⌘ button) is the command palette: type a few letters of the name, fill in the few parameters,
  and the result appears as an edit of the open note, as a report (list, table, board, calendar, chart, diff), as a file to
  share, or as a message. Commands that work on the note use the cursor position or the selection.
* All options are on by default, except “Run the linter on every save”, “Add a “modified” property on every save”, “Add a “created” property to new notes”: they change your notes without being asked, so you have to turn them on.
* Nothing needs a plug-in store, a script or a network. Everything is computed on the device from the Markdown files.

### Editing

17 options, 71 commands.

| Option | Commands | Default |
|---|---|---|
| Tables: create, format, sort, rows and columns | Table: new; Table: format; Table: add row; Table: delete row; Table: move row up; Table: move row down; Table: add column; Table: delete column; Table: column alignment; Table: sort by column; Table: transpose; Table: from CSV (selection or clipboard); Table: copy as CSV; Table: add a totals row | on |
| Table of contents inside the note | Insert or update table of contents | on |
| Numbered headings (1., 1.1, …) | Number the headings; Remove heading numbers | on |
| Footnotes: add, renumber, inline | Footnote: new; Footnotes: renumber; Footnotes: convert inline ^[…] to numbered | on |
| Callouts (note, tip, warning…) | Callout: wrap selection; Callout: remove | on |
| Formatting: bold, italic, highlight, code, math… | Bold; Italic; Strikethrough; Highlight; Inline code; Comment (hidden); Math (LaTeX); Underline; Subscript; Superscript; Wiki link [[ ]]; Markdown link; Clear formatting | on |
| Lists: bullets, numbers, checklists, quotes, headings | Bulleted list; Numbered list; Checklist; Quote; Heading (set level); Heading: promote; Heading: demote; Code block; Horizontal rule | on |
| Note linter (cleans up Markdown) | Lint this note | on |
| Run the linter on every save | works by itself, no command | **off** |
| Typography: curly quotes, dashes, ellipsis | Typography: curly quotes and dashes; Typography: straight quotes | on |
| Line tools: sort, unique, reverse, join, split, duplicate | Lines: sort; Lines: remove duplicates; Lines: reverse; Lines: join; Lines: split sentences; Line: duplicate; Line: delete; Lines: trim spaces; Lines: remove blank lines; UPPERCASE; lowercase; Title Case; Sentence case; Wrap text to a width; Join wrapped lines | on |
| Convert links between [[wiki]] and [markdown](links) | Links: wiki → Markdown; Links: Markdown → wiki; Links: make bare URLs clickable | on |
| Snippets and templates with variables | Insert snippet or template | on |
| Insert and convert dates and times | Insert date; Insert time; Convert selected date | on |
| Add a “modified” property on every save | works by itself, no command | **off** |
| Add a “created” property to new notes | works by itself, no command | **off** |
| Emoji: turn :codes: into emoji and insert by name | Emoji: replace :codes:; Emoji: insert by name | on |

### Tasks

13 options, 29 commands.

| Option | Commands | Default |
|---|---|---|
| Tasks: toggle done, turn a line into a task | Task: toggle done (or make a task) | on |
| Due, scheduled and start dates (natural language) | Task: set due date; Task: set scheduled date; Task: set start date; Task: add created date | on |
| Task priorities (highest … lowest) | Task: set priority; Task: raise priority; Task: lower priority | on |
| Recurring tasks: next occurrence when completed | Task: set repeat rule | on |
| Add a ✅ date when a task is completed | works by itself, no command | on |
| More task states: in progress, cancelled, deferred… | Task: set status; Task: cancel or restore | on |
| TODO / DOING / DONE and LATER / NOW workflows, [#A] priorities, SCHEDULED / DEADLINE lines | TODO / DOING / DONE: cycle state; TODO state: set; Priority [#A]: set; SCHEDULED line: set; DEADLINE line: set | on |
| Task queries: filters, sort, group | Tasks: query | on |
| Agenda, overdue / today / week lists and task board | Tasks: overdue; Tasks: due today and overdue; Tasks: this week; Agenda; Agenda: board | on |
| Day planner: tasks with times | Day plan; Day plan: insert time block; Day plan: shift times | on |
| Archive completed tasks | Tasks: archive completed | on |
| Sort tasks in a list | Tasks: sort list | on |
| Task progress: done of total, as a bar in a note or a report of all notes | Task progress: insert a bar; Task progress: all notes | on |

### Periodic notes and calendar

6 options, 13 commands.

| Option | Commands | Default |
|---|---|---|
| Daily, weekly, monthly, quarterly and yearly notes | Open daily note; Open weekly note; Open monthly note; Open quarterly note; Open yearly note; Periodic note: previous; Periodic note: next; Periodic note: parent period | on |
| Calendar view | Calendar | on |
| On this day (notes from earlier years) | On this day | on |
| Journal heatmap and writing streak | Journal heatmap | on |
| Journal feed (latest daily notes) | Journal feed | on |
| Turn a date phrase into a link to its daily note | Date phrase → daily note link | on |

### Vault management

21 options, 58 commands.

| Option | Commands | Default |
|---|---|---|
| Rename, merge, remove and add tags across the whole vault | Tag: rename or merge into another; Tag: remove from all notes; Tag: merge several tags into one; Tag: add to a group of notes; Tag: add to this note | on |
| Tag overview and tag cloud | Tags: all tags with counts; Tag: notes with this tag; Tags: cloud by popularity | on |
| Split a note into several notes by headings | Note: split by headings | on |
| Move a selection or a section into a new or another note | Note: move selection to a new note; Note: move this section to a new note; Note: move this section to another note; Note: move selection to another note | on |
| Merge notes and keep every link working | Note: merge into another note; Notes: merge a group into one | on |
| Duplicate, move, delete with link cleanup, open a random note | Note: duplicate; Note: move to a folder; Note: delete and unlink; Note: open a random one | on |
| Zettelkasten: notes with a unique ID in the name | Zettelkasten: new note with an ID; Zettelkasten: add an ID to this note's name | on |
| Folder notes and maps of content (index of a folder or a tag) | Folder note: create or update the index; Map of content: from a tag; Insert a list of notes | on |
| Edit properties for many notes at once | Properties: set for a group of notes; Properties: remove from a group of notes; Properties: rename a property; Properties: add an item to a list; Properties: remove an item from a list; Alias: add to this note; Aliases: add from first headings | on |
| Properties overview: every property and its values | Properties: overview; Properties: values of one property | on |
| Rename many notes at once (find and replace, prefix, case, from a property) | Rename notes: find and replace; Rename notes: add a prefix or suffix; Rename notes: change case or make slugs; Rename notes: from a property | on |
| Rename a heading with every link to it; keep note name and first heading in step | Heading: rename and update links; Name: make it match the first heading; Heading: make it match the note name | on |
| Link note names that appear as plain text | Links: link mentions of this note elsewhere; Links: link note names in this note | on |
| Give a paragraph or list item a block id and copy its link | Block: give it an id and copy its link | on |
| Link to or embed a block of another note: [[Note#^id]] or ((id)) | Block: insert a link to a block | on |
| Check block ids and block references: broken, duplicated | Block: check ids and references | on |
| Quick capture: add a thought to the Inbox note or to today's note | Quick capture | on |
| Bookmarks: a list of favourite notes | Bookmarks: add this note; Bookmarks: remove this note; Bookmarks | on |
| Saved searches | Searches: save a search; Saved searches; Searches: run a search; Searches: delete a saved search | on |
| Mind map: show the headings and lists of a note as a tree, or export it as a canvas | Mind map; Mind map: export as a canvas (.canvas) | on |
| Find and replace in a note or across the vault (text or regular expression), with a preview | Replace in this note; Replace in the vault: preview; Replace in the vault | on |

### Analysis and statistics

7 options, 26 commands.

| Option | Commands | Default |
|---|---|---|
| Vault health: broken links, orphans, empty notes, duplicates | Vault health; Create all missing notes; Delete empty notes | on |
| Graph analysis: hubs, groups, communities, paths, link suggestions | Graph: overview; Graph: hubs and bridges; Graph: connected groups; Graph: shortest path between two notes; Graph: notes worth linking to; Graph: communities; Graph: notes by distance | on |
| Similar notes, keywords and tag suggestions (computed on the device) | Similar notes; Similar notes not linked yet; Keywords of this note; Suggest tags from similar notes; Near-duplicate notes; Insert a list of related notes | on |
| Statistics: words, reading time, readability, word frequency, notes per month | Vault statistics; Note statistics; Most used words; Count words in the selection; Notes per month | on |
| Writing goals for notes and a progress report | Set a writing goal; Writing goals; Writing goal progress | on |
| Compare two notes line by line | Compare this note with another | on |
| Web links in the vault: every link, how often it is used, and the sites | Web links in the vault | on |

### Database views

15 options, 35 commands.

| Option | Commands | Default |
|---|---|---|
| Table view with filters, sorting, grouping, formula columns and summaries | View: table | on |
| List view with grouping | View: list | on |
| Board view: group notes by a property, tap a card to move it | View: board | on |
| Calendar view by a date property | View: calendar by date | on |
| Gallery view with excerpts | View: gallery | on |
| Timeline (Gantt-style) from start and end dates | View: timeline | on |
| Charts: bars, shares, line | View: chart | on |
| Pivot table | View: pivot table | on |
| Formulas: calculated columns and a calculator for any expression | Calculate a formula; Calculate a formula and insert the result; Formulas: functions and examples | on |
| Relations between notes: reverse links and two-way sync | Relations of this note; Relation: link this note to another; Relation: remove a link; Relation: make it two-way (fill the reverse property) | on |
| Saved views and snapshots inside notes | View: open a saved view; Saved views; View: delete a saved view; View: insert a snapshot in the note; View: refresh the snapshots in this note; View: refresh the snapshots in all notes | on |
| Queries (list, table, tasks) with a result screen | Query: run; Query: insert the result in the note | on |
| Fields written in the text (key:: value), usable like properties | Fields: properties and fields of this note; Fields: move fields from the text to properties; Fields: add a field in the text | on |
| Boards in Markdown: create, add cards and columns, archive | Board: new board; Board: add a card; Board: add a column; Board: archive the cards of a column; Board: show this board | on |
| Note types with default properties and a check for missing ones | Type: new note type; Type: apply to this note; Type: notes with missing fields; Type: add missing fields to all notes | on |

### Import and export

30 options, 30 commands.

| Option | Commands | Default |
|---|---|---|
| Import Evernote exports (.enex) | Import: Evernote export (.enex) | on |
| Import outlines (OPML) | Import: outline (OPML) | on |
| Import CSV tables as notes or tables | Import: table (CSV) as notes or as a table | on |
| Import web pages (HTML) as Markdown | Import: web page (HTML) | on |
| Import Google Keep notes | Import: Google Keep notes (JSON) | on |
| Import tasks from todo.txt | Import: tasks from todo.txt | on |
| Import calendars (ICS) | Import: calendar (ICS) as notes, a table or tasks | on |
| Import contacts (vCard) | Import: contacts (vCard) | on |
| Import browser bookmarks | Import: browser bookmarks | on |
| Import Day One journals | Import: Day One journal (JSON) into daily notes | on |
| Repair Notion exports (names, links, properties) | Fix notes exported from Notion | on |
| Repair Roam Research syntax | Fix notes exported from Roam Research | on |
| Repair Logseq syntax (properties, tasks, block ids) | Fix notes from a Logseq graph | on |
| Repair Joplin exports (metadata, links) | Fix notes exported from Joplin | on |
| Repair Bear syntax (tags, highlights) | Fix notes exported from Bear | on |
| Repair Zettlr notes (IDs, keywords) | Fix notes from Zettlr | on |
| Remove link reference blocks generated by Foam | Fix notes from Foam | on |
| Export to OPML | Export: outline (OPML) | on |
| Export a note as a web page | Export: web page (HTML) | on |
| Export notes as a small website | Export: a small website (ZIP of HTML pages) | on |
| Export a note as a slide show | Export: slide show (HTML) | on |
| Export a note as a Word document | Export: Word document (DOCX) | on |
| Export notes as an e-book (EPUB) | Export: e-book (EPUB) | on |
| Export a note as LaTeX | Export: LaTeX | on |
| Export properties as a CSV table | Export: table of properties (CSV) | on |
| Export notes as JSON | Export: notes as JSON | on |
| Export dates and tasks as a calendar (ICS) | Export: calendar (ICS) | on |
| Export a note as plain text | Export: plain text | on |
| Export as standard Markdown (plain links, no comments) | Export: standard Markdown | on |
| Compile linked notes into one manuscript | Compile the notes linked from this note into one text | on |

### History and protection

7 options, 7 commands.

| Option | Commands | Default |
|---|---|---|
| Keep earlier versions of every note automatically each time it is saved | works by itself, no command | on |
| List the saved versions of a note, with a comparison against the current text | Versions: list the saved versions | on |
| Save a named version of the note right now | Versions: save one now | on |
| Restore an earlier version of a note | Versions: restore an earlier one | on |
| Recover deleted notes from the history | Versions: deleted notes | on |
| Delete the saved versions of a note | Versions: delete this note's history | on |
| Encrypt and decrypt text inside a note with a password (AES-256) | Encrypt the selected text (or the whole note); Decrypt the encrypted text | on |

### Learning (flashcards)

6 options, 7 commands.

| Option | Commands | Default |
|---|---|---|
| Create flashcards: Question::Answer, both directions, and cloze deletions | Flashcards: new card; Flashcards: make a cloze of the selection | on |
| Show the flashcards found in a note | Flashcards: cards in this note | on |
| Review flashcards with spaced repetition | Flashcards: review | on |
| Flashcard statistics and the forecast for the coming days | Flashcards: statistics | on |
| Reset the review schedule of a note | Flashcards: reset this note's schedule | on |
| Export flashcards for Anki (tab-separated text) | Flashcards: export for Anki | on |

### Citations and references

6 options, 6 commands.

| Option | Commands | Default |
|---|---|---|
| Import sources from a BibTeX file (.bib) as notes | Bibliography: import a .bib file | on |
| Insert a citation of a source: [@key] or (Author, year) | Bibliography: insert a citation | on |
| List all sources | Bibliography: all sources | on |
| Build the list of references in APA, MLA, Chicago or IEEE style | Bibliography: build the list of references | on |
| Export the sources as a BibTeX file | Bibliography: export as .bib | on |
| Check the sources: missing, incomplete, duplicated | Bibliography: check the sources | on |


### Where things are stored

Everything is an ordinary note, so any Markdown app can read it and a zip of the vault carries it all:
`Inbox.md` (quick capture), `Bookmarks.md`, `Searches.md` (saved searches), `Daily/ Weekly/ Monthly/ Quarterly/ Yearly/`
(periodic notes, with an optional `Templates/Daily.md` etc.), `Types/<Name>.md` (note types), `Views/<Name>.md`
(saved views), `Sources/<key>.md` (bibliography entries), a `## Archive` section at the end of a note (archived tasks) and `<board> archive.md` (archived board cards).
The spaced-repetition schedule is a small `<!--SR:!2026-12-24,4,270-->` comment at the end of the card line.
The one exception is the version history, kept in the hidden folder `.history/` (see below).

## What other apps offer, and what MINDSTORM does about it

Status: **done** = works on Android and iOS and is covered by tests; **core only** = the logic exists and is tested, no
dedicated screen; **no** = not included, and why. Nothing is hidden: what does not fit a local, offline, trade-free phone
app stays marked *no*.

### Obsidian core plug-ins

| Feature | Status | In MINDSTORM |
|---|---|---|
| Backlinks, outgoing links, unlinked mentions | done | Links tab |
| Bases (database views) | done | Database views: table, list, board, calendar, gallery, timeline, chart, pivot; saved views; result screens (a board lets you move cards) |
| Bookmarks | done | Bookmarks (a list in `Bookmarks.md`) |
| Canvas | no | Export only: neighbourhood of a note and mind map as `.canvas`; no canvas editor |
| Command palette | done | Commands |
| Daily notes | done | Periodic notes |
| File recovery, snapshots | done | History and protection |
| Find and replace | done | Replace in a note (text or regular expression, whole note or selection); in the whole vault with a preview first |
| Format converter | done | Links: wiki ⇄ Markdown, plus repair of notes from other apps |
| Graph view | done | Graph tab, graph analysis |
| Note composer (merge, extract) | done | Vault management |
| Outline | done | Table of contents inside the note; no side panel |
| Page preview on hover | no | Touch screens have no hover |
| Properties view | done | Properties overview, edit many notes at once |
| Publish | done | Small website as a ZIP; hosting is not included |
| Quick switcher | done | Search box with operators |
| Random note | done | Vault management |
| Search | done | Search operators |
| Slash commands | no | The command palette does the same job |
| Slides | done | Slide show (HTML) |
| Sync | no | Local only on purpose; copy the vault folder or its ZIP |
| Tags view | done | Tag overview and cloud, tag operations |
| Templates | done | Snippets and templates with variables |
| Unique note creator | done | Zettelkasten IDs |
| Web viewer | no | Local and offline |
| Word count | done | Statistics |
| Workspaces, tabs, split panes | no | One note at a time on a phone |
| Audio recorder | done | The app itself: sessions, transcription, export to the vault |

### Obsidian community plug-ins

| Feature | Status | In MINDSTORM |
|---|---|---|
| Dataview: list, table, task queries; inline fields `key:: value` | done | Queries, Fields written in the text |
| DataviewJS, Templater scripts, any user JavaScript | no | Running user code is out of scope; the formula language and the queries replace most uses |
| Templater: dates, title, cursor, snippets | done | Snippets and templates with variables |
| Calendar, Periodic Notes, Journals, Day Planner | done | Periodic notes and calendar, Day planner |
| Tasks: due, scheduled, start, recurrence, priority, done date, statuses, queries | done | Tasks |
| Kanban | done | Boards in Markdown |
| Advanced Tables | done | Tables, with a totals row (sum, average, minimum, maximum, count) |
| Natural Language Dates | done | English and Romanian phrases (`tomorrow`, `mâine`, `next friday`, `+2w`) |
| Linter | done | Note linter, optional run on save |
| Number Headings, Table of Contents, Footnote Shortcut, Highlightr, Typing transformer | done | Editing |
| Sort & Permute Lines, Wrap/Unwrap, Case converter | done | Line tools |
| Admonition / callouts | done | Callouts |
| Omnisearch | done | Search operators; no OCR, no fuzzy ranking |
| Regex find and replace, search-and-replace across the vault | done | Replace, with a preview of every note that would change |
| Note diff, version-history diff | done | Compare two notes line by line; History |
| Emoji Shortcodes, emoji pickers | done | Emoji: `:tada:` → 🎉, replace all in a note, insert by name |
| Task progress bars, task counters | done | Task progress: a bar `▰▰▰▱▱ 3/5` in a note, and a report of all notes |
| External-link lists | done | Web links in the vault: every address, how often it is used, and the sites; no online check |
| Folder Notes, Waypoint, maps of content | done | Folder notes and maps of content |
| Tag Wrangler | done | Tag operations |
| Note Refactor, Auto Link, Link Mentions | done | Vault management |
| Metadata Menu, Projects, DB Folder, Notion-style databases | done | Note types, Database views, Relations, Formulas |
| Charts, Heatmap Calendar, Tracker | done | Charts, Journal heatmap, writing streak |
| QuickAdd / Inbox | done | Quick capture |
| Mind Map, Markmap | done | Mind map (tree report) and export to canvas |
| Spaced Repetition | done | Learning |
| Citations, Zotero Integration, Pandoc citations | done | BibTeX file import, citation keys, APA / MLA / Chicago / IEEE; live Zotero connection: no |
| Smart Connections (similar notes) | done | Similar notes, keywords, tag suggestions, computed on the device |
| Copilot, Text Generator, ChatGPT, any AI chat | no | AI assistants inside the vault are out of scope |
| Obsidian Git, Remotely Save, Readwise, WordPress, Notion sync | no | No sync or network services |
| Excalidraw, Draw, handwriting, whiteboards | no | No drawing surface |
| Mermaid, PlantUML, LaTeX preview | no | Shown as source in the preview; `math` writes `$…$` and LaTeX export keeps it |
| Map View, geolocation | no | |
| Reminder, notifications | no | Dates and a day planner, but no alarms |
| Hover Editor, Vim mode, Typewriter scroll, Focus mode, Style Settings, themes, CSS snippets | no | Phone UI |
| Paste image rename, image toolbox, attachment management, OCR | no | The vault holds Markdown notes only |
| Auto Link Title (fetch page titles) | no | Needs the network |
| Banners, Icon Folder, Commander, custom hotkeys | no | |

### Logseq and Roam Research

| Feature | Status | In MINDSTORM |
|---|---|---|
| Outliner with blocks, indent, move, fold | done | Outliner buttons, block ids |
| Block references `((id))`, block embeds | done | Block ids and block links, check for broken or duplicated ids |
| Journals | done | Periodic notes, journal feed |
| TODO / DOING / DONE, LATER / NOW, `[#A]` priorities, SCHEDULED / DEADLINE | done | Logseq task workflows |
| Simple queries | done | Queries, Task queries, Saved searches |
| Advanced queries (Datalog) | no | Own query language instead |
| Flashcards | done | Learning |
| Properties and page types | done | Properties, Note types |
| Whiteboards, PDF annotation, namespaces as pages | no | |
| Repair of Logseq and Roam exports | done | Import and export |

### Notion, Anytype, Capacities, Tana, Airtable-style tools

| Feature | Status | In MINDSTORM |
|---|---|---|
| Databases with table, list, board, calendar, gallery, timeline views | done | Database views |
| Filters, sorting, grouping, summaries | done | Table view |
| Formulas, rollups | done | Formulas (calculated columns and calculator, `if`, `rollup`, dates, text, lists) |
| Relations, two-way relations | done | Relations |
| Types / supertags / object types with default fields | done | Note types |
| Templates | done | Snippets and templates |
| Charts, pivot tables | done | Charts, Pivot table |
| Forms, sync blocks, toggles, columns, comments, real-time collaboration, AI | no | |
| Repair of Notion exports | done | Import and export |

### Joplin, Evernote, Bear, Standard Notes, Apple Notes, Google Keep, OneNote

| Feature | Status | In MINDSTORM |
|---|---|---|
| Import Evernote (`.enex`), Google Keep, Day One, OPML, CSV, HTML, ICS, vCard, bookmarks, todo.txt | done | Import and export; ENEX attachments are skipped and counted |
| Repair of Joplin, Bear, Zettlr, Foam exports | done | Import and export |
| Export: HTML, site, slides, DOCX, EPUB, LaTeX, OPML, CSV, JSON, ICS, text, plain Markdown | done | Import and export |
| Note history / versions | done | History and protection |
| Locked notes, end-to-end encrypted text | done | Encrypt text inside a note with a password (AES-256); encrypted synchronisation: no |
| Saved searches / smart folders | done | Saved searches |
| To-dos with alarms | done | Tasks; alarms: no |
| Web clipper | no | Import of HTML and bookmarks instead |
| Sketches, ink, document scanning | no | |
| Sync, shared notebooks, publishing to a hosted URL | no | |

### Zettlr, Foam, Dendron, Trilium, writing tools

| Feature | Status | In MINDSTORM |
|---|---|---|
| Zettelkasten IDs, wiki links, tags | done | Vault management |
| Citations, bibliography, export with references | done | Citations and references |
| Writing goals, word counts | done | Writing goals, Statistics |
| Compile many notes into one manuscript; Word, EPUB, LaTeX | done | Compile, Import and export |
| Snapshots, corkboard, labels and status | done | Named versions, Gallery view, Properties |
| Orphans, placeholders, link reference definitions | done | Vault health, Foam repair |
| Hierarchies with dots (`a.b.c`), schemas | no | Folders and note types instead |
| Scripting, note clones, geo maps, render notes | no | |
| WYSIWYG editing, focus mode, parts-of-speech highlighting | no | Markdown source with a preview |
| Direct PDF export | no | Export to HTML or LaTeX and print to PDF with the system |

### Anki, RemNote

| Feature | Status | In MINDSTORM |
|---|---|---|
| Basic cards, both directions, cloze deletions | done | Learning |
| Spaced repetition with four grades, statistics, forecast | done | Learning |
| Export cards to Anki (tab-separated text, like the Obsidian-to-Anki add-on) | done | Flashcards: export for Anki; no AnkiConnect, no media |
| Image occlusion, deck sharing, add-ons | no | |

## Notes on formats and limits

* **Properties and fields.** Properties in the `---` block and fields written in the text (`key:: value`, `(key:: value)`,
  `[key:: value]`) are read the same way by search, queries, views and formulas.
* **Version history.** Every save of a note keeps the previous text in `.history/<note>/<date>T<time>.md`, at most one version
  per five minutes, at most 60 per note, and after a week one per day. Named versions (a label in the file name) and the last text
  of a deleted note are kept until you delete them. The history is plain text on the device and is not part of the vault
  `.zip` export or import. Saving encrypted text clears the older versions of that note, so they cannot expose it.
* **Encryption.** Text is replaced by `%%enc:v1:…%%`. AES-256-GCM, key from the password with PBKDF2-HMAC-SHA256 and 100 000
  rounds, random salt and nonce. The password is never stored: a lost password means lost text. File names, headings outside
  the encrypted part, and the vault folder itself are not encrypted.
* **Bibliography.** BibTeX files with `@article`, `@book` and similar entries; names, years, titles, DOI, URL, journal, publisher.
  The four citation styles are close approximations, not a full CSL engine; check them against your style guide.
* **Flashcards.** A note counts when it has the tag `flashcards` or `flashcards/Deck`. A card is one line `Question::Answer`,
  `Question:::Answer` (both ways), several lines with `?` (one way) or `??` (both ways) on its own line, `{{c1::cloze}}`
  or `{{c1::cloze::hint}}`, or `==highlight==` for a cloze. A multi-line card needs a blank line before it.
* **Replace.** Works on the whole text of a note, front matter and code blocks included. The vault-wide command shows a preview first (how many matches in how many notes, with an excerpt of each) and only then applies; every changed note keeps its previous text in the version history. A regular expression that takes longer than two seconds is stopped and reported. In a replacement `$1` is the first group.
* **Anki export.** One line per card: front, back, deck (as a tag); bold becomes `<b>`, line breaks `<br>`, HTML characters are escaped. Cards that work both ways give two lines; a cloze `{{c1::…}}` stays as written for the Anki cloze type. Import it in Anki with the header lines the file carries.
* **Emoji.** About 170 common names (`:tada:`, `:warning:`, `:+1:` …). Codes inside code blocks and inline code are left alone.
* **Table totals.** One extra row; run it again and the row is replaced, not duplicated. Numbers may use a comma (`1,5`) or a percent sign.
* **Block ids.** An id has at least two characters: letters, digits and dashes (`^plan-1`).
* **Import limits.** ENEX attachments are skipped and counted in the report. vCard quoted-printable text is not decoded. Embedded
  images are not carried into DOCX or EPUB (the alt text is kept), and `view` / `query` code fences are exported as code.
* **Dates.** `YYYY-MM-DD` everywhere. Natural phrases are read in English and Romanian; weeks start on Monday.
* **Languages.** The interface, command names, parameter labels, messages and report headings exist in the 27 languages of the app;
  a few rare technical terms in crh, la, rmy, rue and yi are best-effort and welcome corrections.

## Query language

```
list from #project where status = "active" sort due asc limit 10
table file.name, status, due from "Projects" where due < "2026-12-31"
tasks from [[Launch]] where not done
```

`from`: `#tag`, `"folder"`, or `[[Note]]` (notes that link to it). Fields: any property, plus `file.name`,
`file.path`, `file.folder`, `file.tags`, `file.links`, `file.words`. Operators: `=`, `!=`, `<`, `>`, `<=`, `>=`,
`contains`, joined with `and` / `or`. Numbers compare as numbers, everything else as lower-case text.

## Formulas

Calculated columns in views and the calculator use one small language: numbers, text in quotes, lists `[a, b]`,
`+ - * / % ^`, comparisons, `and` / `or` / `not`, fields (`cost`, `file.name`, `{field with spaces}`) and functions:
`if`, `coalesce`, `round`, `floor`, `ceil`, `abs`, `sqrt`, `pow`, `min`, `max`, `sum`, `avg`, `median`, text functions
(`lower`, `upper`, `concat`, `join`, `replace`, `substring`, `split`, `format`, `test`, `regexReplace` …), list functions
(`count`, `first`, `last`, `sort`, `unique`, `slice`), date functions (`today`, `dateAdd`, `dateBetween`, `year`, `month`,
`weekday`, `week`, `formatDate`, `startOf`, `endOf`), and note functions (`prop`, `rel`, `link`, `rollup`). Dates are
`YYYY-MM-DD`, and a date minus a date gives days. The command “Formulas: functions and examples” lists them all.
