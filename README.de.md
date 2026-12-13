# MINDSTORM

> Sie sprechen. Es schreibt. Sie ordnen die Ideen. Sie behalten die Worte.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · **Deutsch** · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM ist eine private Android/iOS-App für Besprechungen unter Gesellschaftern: Sie nimmt auf und transkribiert auf dem Handy, lässt Sie jede Idee nach Gewicht ordnen — wichtig, grundsätzlich, Testidee — und exportiert einen sauberen Bericht direkt in Ihre CartaColibri-Bibliothek.

**[APK herunterladen](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[IPA herunterladen](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Quellcode](https://github.com/chiuta/MindStorm)

**[Anleitung](GUIDE.de.md)** · **[▶ Video-Tutorial](docs/video/de.mp4)**

## Was sie kann

- **Sie sprechen, es schreibt** — Die Spracherkennung offline verwandelt das Gespräch live in Text, auch bei ausgeschaltetem Bildschirm.
- **Die Worte sind das Protokoll** — Das Audio bleibt auf dem Telefon: Sie können jede Notiz erneut anhören und prüfen, was verstanden wurde; in den Einstellungen lässt es sich nach der Transkription löschen.
- **Nach Wichtigkeit ordnen** — Markieren Sie Ideen als wichtig, grundsätzlich oder Testidee; kennzeichnen Sie Entscheidungen, Aufgaben, Fragen und Risiken — per Fingertipp oder Stimme.
- **Wer hat was gesagt** — Teilnehmer hinzufügen und antippen, wer spricht; Notizen nach Sprecher, Wichtigkeit oder Typ ansehen.
- **Direkt in CartaColibri** — Ein Markdown-Bericht mit Schlagwörtern plus die Importdatei, die CartaColibri liest: Ihre Sitzungen werden durchsuchbare, zitierfähige Dokumente.
- **Privat und offen** — Kein Konto, keine Cloud, keine Werbung, kein Tracking. Apache-2.0-Lizenz, von Grund auf geschrieben.

## So funktioniert es

1. Sitzung anlegen, Teilnehmer hinzufügen, bestätigen, dass sie von der Aufnahme wissen.
2. Auf Aufnehmen tippen. Den Namen des Sprechers antippen, wenn das Gespräch wechselt; Wichtiges markieren.
3. Bericht exportieren: teilen oder in einen mit CartaColibri synchronisierten Ordner speichern.

## 27 Sprachen

Die gesamte Oberfläche, diese Seite und die Dokumentation gibt es in 27 Sprachen. Offline-Transkription live (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Fast live, nach jeder Sprechpause (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Näherungsweise über die verwandteste Sprache: Qırımtatarca, Romani, Русиньскый. Die Spracherkennung des Telefons und getippte Notizen funktionieren in jeder Sprache.

## Datenschutz

Alles bleibt auf dem Handy. Das Netz wird nur für den optionalen Download eines Sprachmodells genutzt. Sie bestimmen, wann und wohin exportiert wird.

## Clean-Room

MINDSTORM wurde von Grund auf nach öffentlichen Beschreibungen von Formaten und APIs geschrieben. Es enthält keinen Code, keine Texte und keine Daten aus anderen Notiz- oder Aufnahme-Apps.

*Übersetzungen außerhalb der acht Kernsprachen (ro, en, fr, it, es, pt, de, hu) sind maschinell und noch nicht von Muttersprachlern geprüft. Korrekturen sind willkommen.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0-Lizenz · Alexio · trom.tf

</div>
