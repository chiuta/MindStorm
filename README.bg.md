# MINDSTORM

> Говорите. Пише. Подреждате идеите. Пазите думите.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · **Български** · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM е частно приложение за Android/iOS за срещи между съдружници: записва и транскрибира в телефона, оставя ви да подредите всяка идея по значимост — важно, принципно, идея за проба — и изнася чист отчет направо в библиотеката ви CartaColibri.

**[Изтегляне на APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Изтегли IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Изходен код](https://github.com/chiuta/MindStorm)

**[Ръководство за употреба](GUIDE.bg.md)** · **[▶ Видеоурок](docs/video/bg.mp4)**

## Какво прави

- **Вие говорите, то пише** — Офлайн разпознаването на реч превръща разговора в текст, докато протича, дори при угасен екран.
- **Думите са протоколът** — Звукът остава на телефона, така че можете да чуете отново всяка бележка и да проверите какво е разбрано; от Настройки можете да изберете изтриване след транскрибирането.
- **Подреждане по значимост** — Отбелязвайте идеите като важни, принципни или за проба; етикетирайте решения, действия, въпроси и рискове — с докосване или с глас.
- **Кой какво е казал** — Добавете участниците и докоснете кой говори; разгледайте бележките по говорител, важност или вид.
- **Направо в CartaColibri** — Отчет в Markdown с етикети плюс файла за импорт, който CartaColibri чете: заседанията ви стават документи, в които се търси и които се цитират.
- **Частно и отворено** — Без профил, без облак, без реклами, без проследяване. Лиценз MIT, написано от нулата.

## Как работи

1. Създайте заседание, добавете участниците и потвърдете, че знаят за записа.
2. Натиснете Запис. Докосвайте името на говорещия, докато разговорът върви; отбелязвайте важното.
3. Експортирайте отчета: споделете го или го запазете в папка, синхронизирана с CartaColibri.

## 27 езика

Целият интерфейс, тази страница и документацията има на 27 езика. Офлайн транскрипция на живо (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Почти на живо, след всяка пауза (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Приблизително, чрез най-близкия език: Qırımtatarca, Romani, Русиньскый. Разпознаването на телефона и написаните бележки работят на всички езици.

## Поверителност

Всичко остава в телефона. Мрежата се ползва само за по желание изтегляне на речеви модел. Вие решавате кога и къде да експортирате.

## Clean-room

MINDSTORM е написан от нулата по публични описания на формати и API. Не съдържа код, текстове или данни от други приложения за бележки или записване.

*Преводите извън осемте основни езика (ro, en, fr, it, es, pt, de, hu) са машинни и още не са проверени от носители на езика. Поправките са добре дошли.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Лиценз Apache-2.0 · Alexio · trom.tf

</div>
