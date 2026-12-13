# MINDSTORM

> Mluvíte. Píše. Třídíte nápady. Uchováte slova.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · **Čeština** · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM je soukromá aplikace pro Android/iOS pro jednání mezi společníky: nahrává a přepisuje v telefonu, nechá vás roztřídit každý nápad podle významu — důležité, zásadní, k vyzkoušení — a vyexportuje čistou zprávu přímo do vaší knihovny CartaColibri.

**[Stáhnout APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Stáhnout IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Zdrojový kód](https://github.com/chiuta/MindStorm)

**[Návod k použití](GUIDE.cs.md)** · **[▶ Videonávod](docs/video/cs.mp4)**

## Co umí

- **Mluvíte, píše** — Rozpoznávání řeči offline mění rozhovor v text, jak probíhá, i při vypnuté obrazovce.
- **Slova jsou záznam** — Zvuk zůstává v telefonu, takže si můžete každou poznámku znovu přehrát a ověřit, čemu se rozumělo; v Nastavení lze zvolit smazání po přepisu.
- **Třídění podle významu** — Označte nápady jako důležité, zásadní nebo k vyzkoušení; štítkujte rozhodnutí, úkoly, otázky a rizika — dotykem nebo hlasem.
- **Kdo co řekl** — Přidejte účastníky a klepněte na toho, kdo mluví; poznámky zobrazte podle řečníka, důležitosti nebo druhu.
- **Rovnou do CartaColibri** — Zpráva v Markdownu se štítky a importní soubor, který čte CartaColibri: z jednání se stanou prohledávatelné a citovatelné dokumenty.
- **Soukromá a otevřená** — Žádný účet, žádný cloud, žádné reklamy, žádné sledování. Licence Apache-2.0, napsáno od nuly.

## Jak to funguje

1. Vytvořte jednání, přidejte účastníky a potvrďte, že o nahrávání vědí.
2. Stiskněte Nahrávat. Klepejte na jméno mluvčího, jak se rozhovor posouvá; označujte důležité.
3. Exportujte zprávu: sdílejte ji nebo ji uložte do složky synchronizované s CartaColibri.

## 27 jazyků

Celé rozhraní, tato stránka i dokumentace existují ve 27 jazycích. Přepis offline naživo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Téměř naživo, po každé pauze (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Přibližně přes nejbližší jazyk: Qırımtatarca, Romani, Русиньскый. Rozpoznávání řeči telefonu a psané poznámky fungují ve všech jazycích.

## Soukromí

Vše zůstává v telefonu. Síť se používá jen pro nepovinné stažení řečového modelu. Vy rozhodujete, kdy a kam exportovat.

## Clean-room

MINDSTORM byl napsán od nuly podle veřejných popisů formátů a API. Neobsahuje kód, texty ani data z jiných aplikací pro poznámky nebo nahrávání.

*Překlady mimo osm základních jazyků (ro, en, fr, it, es, pt, de, hu) jsou strojové a zatím je nezkontrolovali rodilí mluvčí. Opravy vítáme.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licence Apache-2.0 · Alexio · trom.tf

</div>
