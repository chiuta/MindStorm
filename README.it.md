# MINDSTORM

> Parli. Scrive. Ordini le idee. Conservi le parole.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · **Italiano** · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM è un'app Android/iOS privata per le riunioni tra soci: registra e trascrive sul telefono, ti lascia ordinare ogni idea per quanto conta — importante, di principio, da provare — ed esporta un rapporto pulito direttamente nella tua biblioteca CartaColibri.

**[Scarica l'APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Scarica l'IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Codice sorgente](https://github.com/chiuta/MindStorm)

**[Guida all'uso](GUIDE.it.md)** · **[▶ Tutorial video](docs/video/it.mp4)**

## Cosa fa

- **Parli, scrive** — Il riconoscimento vocale offline trasforma la discussione in testo mentre avviene, anche a schermo spento.
- **Le parole sono il documento** — L'audio resta sul telefono: puoi riascoltare ogni nota e verificare cosa è stato capito; dalle Impostazioni puoi scegliere di eliminarlo dopo la trascrizione.
- **Ordina per ciò che conta** — Segna le idee come importanti, di principio o da provare; etichetta decisioni, azioni, domande e rischi — con il tocco o con la voce.
- **Chi ha detto cosa** — Aggiungi i partecipanti e tocca chi parla; vedi le note per interlocutore, per importanza o per tipo.
- **Direttamente in CartaColibri** — Un rapporto Markdown con etichette, più il file di importazione che CartaColibri legge: le riunioni diventano documenti ricercabili e citabili.
- **Privata e aperta** — Nessun account, nessun cloud, nessuna pubblicità, nessun tracciamento. Licenza Apache-2.0, scritta da zero.

## Come funziona

1. Crea una riunione, aggiungi i partecipanti, conferma che sanno che la discussione è registrata.
2. Premi Registra. Tocca il nome di chi parla mentre la discussione si sposta; segna ciò che conta.
3. Esporta il rapporto: condividilo o salvalo in una cartella sincronizzata con CartaColibri.

## 27 lingue

Tutta l'interfaccia, questa pagina e la documentazione esistono in 27 lingue. Trascrizione offline, in diretta (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Quasi in diretta, dopo ogni pausa (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Approssimata, tramite la lingua più vicina: Qırımtatarca, Romani, Русиньскый. Il riconoscimento vocale del telefono e le note scritte funzionano in tutte le lingue.

## Riservatezza

Tutto resta sul telefono. L'unico uso della rete è il download facoltativo di un modello vocale. Scegli tu quando esportare e dove.

## Clean-room

MINDSTORM è stata scritta da zero a partire da descrizioni pubbliche di formati e API. Non contiene codice, testi o dati di altre app di appunti o di registrazione.

*Le traduzioni oltre le otto principali (ro, en, fr, it, es, pt, de, hu) sono automatiche e non ancora riviste da madrelingua. Le correzioni sono benvenute.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licenza Apache-2.0 · Alexio · trom.tf

</div>
