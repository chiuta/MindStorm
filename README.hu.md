# MINDSTORM

> Beszél. Ír. Rendezi az ötleteket. Megőrzi a szavakat.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · **Magyar** · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

A MINDSTORM privát Android/iOS-alkalmazás társak közötti megbeszélésekhez: a telefonon rögzít és ír át, minden ötletet súly szerint rendezhet — fontos, elvi, kipróbálandó — és tiszta jelentést exportál közvetlenül a CartaColibri-könyvtárába.

**[APK letöltése](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[IPA letöltése](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Forráskód](https://github.com/chiuta/MindStorm)

**[Felhasználói útmutató](GUIDE.hu.md)** · **[▶ Videóbemutató](docs/video/hu.mp4)**

## Mit tud

- **Beszél, ő ír** — Az offline hangfelismerés a beszélgetést közben szöveggé alakítja, kikapcsolt képernyővel is.
- **A szavak a jegyzőkönyv** — A hang a telefonon marad, így bármelyik jegyzetet újra meghallgathatod, és ellenőrizheted, mit értett meg a program; a Beállításokban kérheted a törlését az átírás után.
- **Rendezés fontosság szerint** — Jelölje az ötleteket fontosnak, elvinek vagy kipróbálandónak; címkézze a döntéseket, teendőket, kérdéseket és kockázatokat — érintéssel vagy hanggal.
- **Ki mit mondott** — Adja hozzá a résztvevőket, és érintse meg, ki beszél; nézze a jegyzeteket beszélő, fontosság vagy típus szerint.
- **Közvetlenül a CartaColibribe** — Markdown-jelentés címkékkel, plusz a CartaColibri által olvasott importfájl: az ülései kereshető, idézhető dokumentumok lesznek.
- **Privát és nyílt** — Nincs fiók, nincs felhő, nincs reklám, nincs követés. Apache-2.0-licenc, teljesen önállóan írva.

## Hogyan működik

1. Hozzon létre ülést, adja hozzá a résztvevőket, és erősítse meg, hogy tudnak a rögzítésről.
2. Nyomja meg a Felvételt. Érintse meg a beszélő nevét, ahogy a beszélgetés halad; jelölje meg a fontosat.
3. Exportálja a jelentést: ossza meg, vagy mentse a CartaColibrivel szinkronizált mappába.

## 27 nyelv

A teljes felület, ez az oldal és a dokumentáció 27 nyelven érhető el. Offline átirat élőben (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Majdnem élőben, minden szünet után (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Közelítőleg, a legközelebbi nyelven keresztül: Qırımtatarca, Romani, Русиньскый. A telefon beszédfelismerője és a begépelt jegyzetek minden nyelven működnek.

## Adatvédelem

Minden a telefonon marad. A hálózatot csak egy hangmodell nem kötelező letöltésére használja. Ön dönti el, mikor és hová exportál.

## Clean-room

A MINDSTORM-ot nulláról írtuk, formátumok és API-k nyilvános leírásai alapján. Nem tartalmaz kódot, szöveget vagy adatot más jegyzet- vagy felvevőalkalmazásokból.

*A nyolc alapnyelven (ro, en, fr, it, es, pt, de, hu) kívüli fordítások gépiek, anyanyelvi beszélők még nem nézték át. A javításokat szívesen fogadjuk.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0-licenc · Alexio · trom.tf

</div>
