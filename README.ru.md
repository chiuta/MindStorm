# MINDSTORM

> Вы говорите. Она пишет. Вы сортируете идеи. Слова остаются.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · **Русский** · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM — частное приложение для Android/iOS для встреч партнёров: записывает и расшифровывает на телефоне, позволяет разложить каждую идею по значимости — важно, принципиально, идея для пробы — и выгружает аккуратный отчёт прямо в вашу библиотеку CartaColibri.

**[Скачать APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Скачать IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Исходный код](https://github.com/chiuta/MindStorm)

**[Руководство пользователя](GUIDE.ru.md)** · **[▶ Видеоурок](docs/video/ru.mp4)**

## Что она умеет

- **Вы говорите — она пишет** — Офлайн-распознавание речи превращает обсуждение в текст по ходу разговора, даже с выключенным экраном.
- **Слова — это протокол** — Звук остаётся на телефоне: вы можете переслушать любую заметку и проверить, что было распознано; в Настройках можно выбрать удаление после расшифровки.
- **Порядок по значимости** — Помечайте идеи как важные, принципиальные или для пробы; отмечайте решения, задачи, вопросы и риски — касанием или голосом.
- **Кто что сказал** — Добавьте участников и коснитесь того, кто говорит; смотрите заметки по говорящим, важности или типу.
- **Прямо в CartaColibri** — Отчёт в Markdown с метками и файл импорта, который читает CartaColibri: ваши совещания становятся документами, по которым можно искать и ссылаться.
- **Частная и открытая** — Без аккаунта, без облака, без рекламы, без слежки. Лицензия MIT, написано с нуля.

## Как это работает

1. Создайте совещание, добавьте участников и подтвердите, что они знают о записи.
2. Нажмите «Запись». Касайтесь имени говорящего по ходу разговора; помечайте важное.
3. Экспортируйте отчёт: отправьте его или сохраните в папку, синхронизируемую с CartaColibri.

## 27 языков

Весь интерфейс, эта страница и документация существуют на 27 языках. Офлайн-расшифровка вживую (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Почти вживую, после каждой паузы (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Приблизительно, через ближайший язык: Qırımtatarca, Romani, Русиньскый. Распознавание речи телефона и набранные заметки работают на всех языках.

## Конфиденциальность

Всё остаётся в телефоне. Сеть используется только для необязательной загрузки речевой модели. Вы выбираете, когда и куда экспортировать.

## Clean-room

MINDSTORM написан с нуля по публичным описаниям форматов и API. В нём нет кода, текстов или данных из других приложений для заметок или записи.

*Переводы, кроме восьми основных языков (ro, en, fr, it, es, pt, de, hu), машинные и пока не проверены носителями языка. Исправления приветствуются.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Лицензия Apache-2.0 · Alexio · trom.tf

</div>
