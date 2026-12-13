# MINDSTORM

> Tu vakeres. Voj rakhel. Tu urederes e misaja. O lava ačhon.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · **Romani** · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM si privatno Android/iOS aplikacija vaš o sastipe maškar ortaci: regiscril the transkribil ando telefono, mekhel te urederes sakon misao pale zuralipe — zuralo, po principo, misao vaš te probuines — the eksportil curdo izvešćajo direktno ande ti biblioteka CartaColibri.

**[Lel tele o APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Ladjar o IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Kodo](https://github.com/chiuta/MindStorm)

**[Vodič kaj te hasnines](GUIDE.rmy.md)** · **[▶ Video lekcija](docs/video/rmy.mp4)**

## So kerel

- **Tu vakeres, voj rakhel** — O pinjaripe vakeripnasko bi internetosko kerel e vakeripe lil sar džal, the kana o ekrano si phandlo.
- **O lava si o protokolo** — O glaso ačhol ando telefon, te šaj ašunes palpale sakoja bilješka thaj te dikhes so si haljardo; ande Podešavanja šaj alosares te mekhel pale transkripcija.
- **Ureder pale zuralipe** — Markin e misaja sar zurale, po principo vaj vaš probuipe; markin odluke, butja, pučipa the rizikurja — le anglencar vaj le glasosa.
- **Kon so phendja** — Thov participantija the čhiv e anglen kon vakerel; dikh e notice pale vakerdo, zuralipe vaj felo.
- **Direktno ande CartaColibri** — Markdown izvešćajo le etiketenca the fajli vaš import so ladžarel CartaColibri: ti sastipe ovena dokumentija so šaj te rodes the te citirines.
- **Privatno the putardo** — Bi akaunto, bi oblako, bi reklame, bi dikhipe. Apache-2.0 licenca, ghelo ramome katar o jekh.

## Sar kerel buti

1. Ker sastipe, thov participantija the zurar kaj džanen e regiscripe.
2. Pritisni Regiscrin. Čhiv o navo le vakerdoskoro sar džal o vakeripe; markin so si zuralo.
3. Eksportin o izvešćajo: del les vaj ikhal les ando direktorijumo savo sinhronizil CartaColibrisa.

## 27 čhiba

Sa o interfejso, kadi strana the e dokumentacija si pe 27 čhiba. Transkripto bi internetosko sigo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Zoralo sigo, palal sakoi pauza (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Cirdo, pal i maj paše čhib: Qırımtatarca, Romani, Русиньскый. O pinjaripe vakeripnasko le telefonosko the e ramome notici kerel buti ande sakon čhib.

## Privatnost

Sa ačhel ando telefono. O internet hasnil pes samo vaš te lel tele vakeripnasko model, ako kames. Tu hares kana the kaj te eksportines.

## Clean-room

MINDSTORM ghelo ramome katar o jekh pale o publikune dikhipe le formatenge the API. Ande leste nane kodo, lila vaj podaci katar avre aplikaciji vaš notici vaj regiscrajipe.

*E prevodurja avral e oxto bazna čhiba (ro, en, fr, it, es, pt, de, hu) si mašinaqe the ašti na dikhle le manušenge so vakeren len sar dajaki čhib. Ladžano si e ispravke.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0 licenca · Alexio · trom.tf

</div>
