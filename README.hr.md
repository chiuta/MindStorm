# MINDSTORM

> Govorite. Piše. Razvrstavate ideje. Čuvate riječi.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · **Hrvatski** · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM je privatna Android/iOS aplikacija za sastanke među suradnicima: snima i transkribira na telefonu, dopušta da svaku ideju razvrstate prema težini — važno, načelno, za isprobati — i izvozi uredno izvješće izravno u vašu knjižnicu CartaColibri.

**[Preuzmi APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Preuzmi IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Izvorni kod](https://github.com/chiuta/MindStorm)

**[Upute za korištenje](GUIDE.hr.md)** · **[▶ Video vodič](docs/video/hr.mp4)**

## Što radi

- **Vi govorite, ona piše** — Prepoznavanje govora izvan mreže pretvara razgovor u tekst dok traje, čak i s ugašenim zaslonom.
- **Riječi su zapisnik** — Zvuk ostaje na telefonu pa možete ponovno poslušati svaku bilješku i provjeriti što je razumjeto; u Postavkama možete odabrati brisanje nakon transkripcije.
- **Razvrstavanje po važnosti** — Označite ideje kao važne, načelne ili za isprobati; označite odluke, zadatke, pitanja i rizike — dodirom ili glasom.
- **Tko je što rekao** — Dodajte sudionike i dodirnite tko govori; pregledajte bilješke po govorniku, važnosti ili vrsti.
- **Izravno u CartaColibri** — Izvješće u Markdownu s oznakama i datoteka za uvoz koju CartaColibri čita: vaši sastanci postaju dokumenti koji se mogu pretraživati i citirati.
- **Privatna i otvorena** — Bez računa, bez oblaka, bez oglasa, bez praćenja. Apache-2.0 licencija, napisana od nule.

## Kako radi

1. Stvorite sastanak, dodajte sudionike i potvrdite da znaju da se razgovor snima.
2. Pritisnite Snimaj. Dodirujte ime govornika dok razgovor teče; označite ono što je važno.
3. Izvezite izvješće: podijelite ga ili spremite u mapu sinkroniziranu s CartaColibrijem.

## 27 jezika

Cijelo sučelje, ova stranica i dokumentacija postoje na 27 jezika. Izvanmrežni prijepis uživo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Gotovo uživo, nakon svake stanke (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Približno, preko najbližeg jezika: Qırımtatarca, Romani, Русиньскый. Prepoznavanje govora na telefonu i tipkane bilješke rade na svim jezicima.

## Privatnost

Sve ostaje na telefonu. Mreža se koristi samo za neobavezno preuzimanje govornog modela. Vi birate kada i kamo izvoziti.

## Clean-room

MINDSTORM je napisan od nule prema javnim opisima formata i API-ja. Ne sadrži kod, tekstove ni podatke iz drugih aplikacija za bilješke ili snimanje.

*Prijevodi izvan osam osnovnih jezika (ro, en, fr, it, es, pt, de, hu) strojni su i još ih nisu pregledali izvorni govornici. Ispravci su dobrodošli.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0 licencija · Alexio · trom.tf

</div>
