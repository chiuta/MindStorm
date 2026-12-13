# MINDSTORM

> Ви говорите. Вона пише. Ви впорядковуєте ідеї. Слова лишаються.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · **Українська** · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM — приватний застосунок для Android/iOS для зустрічей партнерів: записує й розшифровує на телефоні, дає змогу впорядкувати кожну ідею за вагою — важливо, принципово, ідея для спроби — і експортує охайний звіт просто у вашу бібліотеку CartaColibri.

**[Завантажити APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Завантажити IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Вихідний код](https://github.com/chiuta/MindStorm)

**[Посібник користувача](GUIDE.uk.md)** · **[▶ Відеоурок](docs/video/uk.mp4)**

## Що вона робить

- **Ви говорите — вона пише** — Розпізнавання мовлення офлайн перетворює розмову на текст по ходу, навіть із вимкненим екраном.
- **Слова — це протокол** — Звук залишається на телефоні: ви можете переслухати будь-яку нотатку й перевірити, що було розпізнано; у Налаштуваннях можна обрати видалення після розшифровки.
- **Порядок за вагою** — Позначайте ідеї як важливі, принципові чи для спроби; мітьте рішення, завдання, питання й ризики — дотиком або голосом.
- **Хто що сказав** — Додайте учасників і торкніться того, хто говорить; переглядайте нотатки за мовцем, важливістю чи типом.
- **Прямо в CartaColibri** — Звіт у Markdown із мітками та файл імпорту, який читає CartaColibri: ваші наради стають документами, у яких можна шукати й на які можна посилатися.
- **Приватна й відкрита** — Без облікового запису, без хмари, без реклами, без стеження. Ліцензія Apache-2.0, написано з нуля.

## Як це працює

1. Створіть нараду, додайте учасників і підтвердьте, що вони знають про запис.
2. Натисніть «Запис». Торкайтеся імені мовця по ходу розмови; позначайте важливе.
3. Експортуйте звіт: поділіться ним або збережіть у теку, синхронізовану з CartaColibri.

## 27 мов

Увесь інтерфейс, ця сторінка й документація існують 27 мовами. Офлайн-розшифровка наживо (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Майже наживо, після кожної паузи (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Приблизно, через найближчу мову: Qırımtatarca, Romani, Русиньскый. Розпізнавання мовлення телефона й набрані нотатки працюють усіма мовами.

## Конфіденційність

Усе лишається в телефоні. Мережа потрібна лише для необов'язкового завантаження мовної моделі. Ви обираєте, коли й куди експортувати.

## Clean-room

MINDSTORM написано з нуля за публічними описами форматів і API. У ньому немає коду, текстів чи даних з інших застосунків для нотаток або запису.

*Переклади поза вісьмома основними мовами (ro, en, fr, it, es, pt, de, hu) машинні й ще не перевірені носіями мови. Виправлення вітаються.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Ліцензія Apache-2.0 · Alexio · trom.tf

</div>
