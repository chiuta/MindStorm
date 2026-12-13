# MINDSTORM

> Vi parolas. Ĝi skribas. Vi ordigas la ideojn. La vortoj restas.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · **Esperanto** · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM estas privata Android/iOS-aplikaĵo por kunsidoj inter partneroj: ĝi registras kaj transskribas en la telefono, lasas vin ordigi ĉiun ideon laŭ pezo — grava, principa, ideo por provo — kaj eksportas puran raporton rekte en vian bibliotekon CartaColibri.

**[Elŝuti la APK-on](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Elŝuti la IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Fontkodo](https://github.com/chiuta/MindStorm)

**[Uzogvidilo](GUIDE.eo.md)** · **[▶ Video-lernilo](docs/video/eo.mp4)**

## Kion ĝi faras

- **Vi parolas, ĝi skribas** — Senreta parolrekono ŝanĝas la diskuton en tekston dum ĝi okazas, eĉ kun elŝaltita ekrano.
- **La vortoj estas la protokolo** — La sono restas en la telefono, do vi povas reaŭskulti ĉiun noton kaj kontroli kion oni komprenis; en Agordoj vi povas elekti forigon post transskribo.
- **Ordigo laŭ graveco** — Markuru ideojn kiel gravajn, principajn aŭ por provo; etikedu decidojn, taskojn, demandojn kaj riskojn — per tuŝo aŭ voĉo.
- **Kiu kion diris** — Aldonu partoprenantojn kaj tuŝu kiu parolas; rigardu la notojn laŭ parolanto, graveco aŭ speco.
- **Rekte en CartaColibri** — Markdown-raporto kun etikedoj kaj importa dosiero, kiun CartaColibri legas: viaj kunsidoj fariĝas serĉeblaj, citeblaj dokumentoj.
- **Privata kaj malferma** — Sen konto, sen nubo, sen reklamoj, sen spurado. Apache-2.0-licenco, verkita de nulo.

## Kiel ĝi funkcias

1. Kreu kunsidon, aldonu partoprenantojn kaj konfirmu, ke ili scias pri la registrado.
2. Premu Registri. Tuŝu la nomon de la parolanto dum la konversacio; markuru la gravan.
3. Eksportu la raporton: kunhavigu ĝin aŭ konservu en dosierujo sinkronigata kun CartaColibri.

## 27 lingvoj

La tuta interfaco, ĉi tiu paĝo kaj la dokumentaro ekzistas en 27 lingvoj. Senreta transskribo rekte (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Preskaŭ rekte, post ĉiu paŭzo (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Proksimume, per la plej proksima lingvo: Qırımtatarca, Romani, Русиньскый. La parolrekono de la telefono kaj tajpitaj notoj funkcias en ĉiu lingvo.

## Privateco

Ĉio restas en la telefono. La reto estas uzata nur por la nedeviga elŝuto de parolmodelo. Vi decidas kiam kaj kien eksporti.

## Clean-room

MINDSTORM estis verkita de nulo laŭ publikaj priskriboj de formatoj kaj API-oj. Ĝi ne enhavas kodon, tekstojn aŭ datumojn el aliaj aplikaĵoj por notoj aŭ registrado.

*Tradukoj ekster la ok bazaj lingvoj (ro, en, fr, it, es, pt, de, hu) estas maŝinaj kaj ankoraŭ ne kontrolitaj de denaskaj parolantoj. Korektoj estas bonvenaj.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0-licenco · Alexio · trom.tf

</div>
