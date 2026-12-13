# MINDSTORM

> Hovoríte. Píše. Triedite nápady. Zachováte slová.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · **Slovenčina** · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM je súkromná aplikácia pre Android/iOS na rokovania medzi spoločníkmi: nahráva a prepisuje v telefóne, nechá vás roztriediť každý nápad podľa významu — dôležité, zásadné, na vyskúšanie — a exportuje čistú správu priamo do vašej knižnice CartaColibri.

**[Stiahnuť APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Stiahnuť IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Zdrojový kód](https://github.com/chiuta/MindStorm)

**[Návod na použitie](GUIDE.sk.md)** · **[▶ Videonávod](docs/video/sk.mp4)**

## Čo robí

- **Hovoríte, ona píše** — Rozpoznávanie reči offline mení rozhovor na text, keď prebieha, aj pri vypnutej obrazovke.
- **Slová sú záznam** — Zvuk zostáva v telefóne, takže si môžete každú poznámku znova prehrať a overiť, čomu sa porozumelo; v Nastaveniach možno zvoliť zmazanie po prepise.
- **Triedenie podľa významu** — Označte nápady ako dôležité, zásadné alebo na vyskúšanie; označte rozhodnutia, úlohy, otázky a riziká — dotykom alebo hlasom.
- **Kto čo povedal** — Pridajte účastníkov a ťuknite na toho, kto hovorí; poznámky zobrazte podľa rečníka, dôležitosti alebo druhu.
- **Priamo do CartaColibri** — Správa v Markdowne so štítkami a importný súbor, ktorý číta CartaColibri: z rokovaní sa stanú dokumenty, v ktorých sa dá hľadať a ktoré sa dajú citovať.
- **Súkromná a otvorená** — Bez účtu, bez cloudu, bez reklám, bez sledovania. Licencia Apache-2.0, napísané od nuly.

## Ako to funguje

1. Vytvorte rokovanie, pridajte účastníkov a potvrďte, že o nahrávaní vedia.
2. Stlačte Nahrávať. Ťukajte na meno hovoriaceho, ako sa rozhovor posúva; označujte dôležité.
3. Exportujte správu: zdieľajte ju alebo ju uložte do priečinka synchronizovaného s CartaColibri.

## 27 jazykov

Celé rozhranie, táto stránka aj dokumentácia existujú v 27 jazykoch. Prepis offline naživo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Takmer naživo, po každej pauze (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Približne, cez najbližší jazyk: Qırımtatarca, Romani, Русиньскый. Rozpoznávanie reči telefónu a písané poznámky fungujú vo všetkých jazykoch.

## Súkromie

Všetko zostáva v telefóne. Sieť sa používa len na nepovinné stiahnutie rečového modelu. Vy rozhodujete, kedy a kam exportovať.

## Clean-room

MINDSTORM bol napísaný od nuly podľa verejných opisov formátov a API. Neobsahuje kód, texty ani údaje z iných aplikácií na poznámky alebo nahrávanie.

*Preklady mimo ôsmich základných jazykov (ro, en, fr, it, es, pt, de, hu) sú strojové a zatiaľ ich nekontrolovali rodení hovoriaci. Opravy vítame.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licencia Apache-2.0 · Alexio · trom.tf

</div>
