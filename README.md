# MINDSTORM

> Speak. It writes. Sort the ideas. Keep the words.

**English** · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM is a private Android/iOS app for meetings between partners: it records and transcribes on the phone, lets you sort every idea by how much it matters — important, in principle, trial idea — and exports a clean report straight into your CartaColibri library.

**[Download the APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Download the IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Source code](https://github.com/chiuta/MindStorm)

**[User guide](GUIDE.md)** · **[▶ Video tutorial](docs/video/en.mp4)**

## What it does

- **Speak, it writes** — Offline speech recognition turns the discussion into text as it happens, even with the screen off.
- **The words are the record** — Audio stays on the phone, so you can replay any note and check what was understood; in Settings you can have it deleted after transcription instead.
- **Sort by what matters** — Mark ideas important, in principle or trial idea; tag decisions, actions, questions and risks — by touch or by voice.
- **Who said what** — Add the participants and tap who is speaking; view the notes by speaker, by importance or by type.
- **Straight into CartaColibri** — A Markdown report with tags, plus the import file CartaColibri reads: your meetings become searchable, citable documents.
- **Private and open** — No account, no cloud, no ads, no tracking. Apache-2.0 licence, written from scratch.

## How it works

1. Create a session, add the participants, confirm they know the discussion is recorded.
2. Press Record. Tap the speaker's name as the conversation moves; mark what matters.
3. Export the report: share it, or save it into a folder synced with CartaColibri.

## 27 languages

The whole interface, this page and the docs exist in 27 languages. Offline speech-to-text, live (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Near-live, after each pause (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Approximate, through the closest language: Qırımtatarca, Romani, Русиньскый. The phone's recognizer and typed notes work in every language.

## Privacy

Everything stays on the phone. The only network use is the optional download of a speech model. You choose when to export, and where.

## Clean-room

MINDSTORM was written from scratch from public descriptions of formats and APIs. It contains no code, texts or data from other note-taking or recording apps.

*Translations other than the core eight (ro, en, fr, it, es, pt, de, hu) are machine translations, not yet reviewed by native speakers. Corrections are welcome.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0 licence · Alexio · trom.tf

</div>
