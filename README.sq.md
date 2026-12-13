# MINDSTORM

> Flisni. Shkruan. Rendisni idetë. Ruani fjalët.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · **Shqip** · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM është një aplikacion privat Android/iOS për mbledhjet mes ortakëve: regjistron dhe transkripton në telefon, ju lë të rendisni çdo ide sipas peshës — e rëndësishme, parimore, ide për provë — dhe eksporton një raport të pastër drejt e në bibliotekën tuaj CartaColibri.

**[Shkarko APK-në](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Shkarko IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Kodi burimor](https://github.com/chiuta/MindStorm)

**[Udhëzues përdorimi](GUIDE.sq.md)** · **[▶ Mësim me video](docs/video/sq.mp4)**

## Çfarë bën

- **Ju flisni, ajo shkruan** — Njohja e të folurit pa internet e kthen bisedën në tekst ndërsa ndodh, edhe me ekranin e fikur.
- **Fjalët janë procesverbali** — Audioja mbetet në telefon, kështu që mund ta dëgjoni përsëri çdo shënim dhe të kontrolloni çfarë u kuptua; te Cilësimet mund të zgjidhni fshirjen pas transkriptimit.
- **Rendit sipas rëndësisë** — Shënoni idetë si të rëndësishme, parimore ose për provë; etiketoni vendimet, veprimet, pyetjet dhe rreziqet — me prekje ose me zë.
- **Kush çfarë tha** — Shtoni pjesëmarrësit dhe prekni kush flet; shikoni shënimet sipas folësit, rëndësisë ose llojit.
- **Drejt e në CartaColibri** — Një raport Markdown me etiketa dhe skedari i importit që lexon CartaColibri: mbledhjet tuaja bëhen dokumente të kërkueshme dhe të citueshme.
- **Private dhe e hapur** — Pa llogari, pa re, pa reklama, pa gjurmim. Licencë Apache-2.0, shkruar nga e para.

## Si funksionon

1. Krijoni një mbledhje, shtoni pjesëmarrësit dhe konfirmoni që e dinë se biseda regjistrohet.
2. Shtypni Regjistro. Prekni emrin e folësit ndërsa biseda vazhdon; shënoni çka ka rëndësi.
3. Eksportoni raportin: ndajeni ose ruajeni në një dosje të sinkronizuar me CartaColibri.

## 27 gjuhë

E gjithë ndërfaqja, kjo faqe dhe dokumentacioni ekzistojnë në 27 gjuhë. Transkriptim pa internet drejtpërdrejt (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Gati drejtpërdrejt, pas çdo pauze (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Përafërsisht, përmes gjuhës më të afërt: Qırımtatarca, Romani, Русиньскый. Njohja e të folurit e telefonit dhe shënimet e shkruara funksionojnë në çdo gjuhë.

## Privatësia

Gjithçka mbetet në telefon. Rrjeti përdoret vetëm për shkarkimin opsional të një modeli të folurit. Ju zgjidhni kur dhe ku të eksportoni.

## Clean-room

MINDSTORM u shkrua nga e para sipas përshkrimeve publike të formateve dhe API-ve. Nuk përmban kod, tekste a të dhëna nga aplikacione të tjera shënimesh a regjistrimi.

*Përkthimet jashtë tetë gjuhëve bazë (ro, en, fr, it, es, pt, de, hu) janë automatike dhe ende nuk i kanë parë folës amtarë. Korrigjimet janë të mirëpritura.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licencë Apache-2.0 · Alexio · trom.tf

</div>
