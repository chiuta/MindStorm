# MINDSTORM

> Ты гваришь. Она пише. Ты упорядковуєш ідеї. Слова зостають.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · **Русиньскый** · [ייִדיש](README.yi.md)

<div>

MINDSTORM є приватна проґрама про Android/iOS про стрічі партнерів: записує і росшыфровує в телефоні, дозволят упорядковати кажду ідею подля важности — важне, принципове, ідея про спробу — і експортує чістый звіт просто до ватой бібліотеки CartaColibri.

**[Звантажити APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Скачати IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Выходный код](https://github.com/chiuta/MindStorm)

**[Порадник хоснователя](GUIDE.rue.md)** · **[▶ Відео-науча](docs/video/rue.mp4)**

## Што робить

- **Ты гваришь, она пише** — Розпознаваня бесіды без интернету робить з розмовы текст підчас розмовы, хоць бы і з выпнутым екраном.
- **Слова суть протокол** — Звук остає на телефонї, так же можете знова переслухати кажду нотатку і перевірити, што было розпознане; в Наставлёваньох можете выбрати выдалёваня по росшыфрованю.
- **Порядок подля важности** — Означуйте ідеї яко важны, принципові або про спробу; мітьте рішіня, задачі, питаня і ризика — дотыком або голосом.
- **Хто што повів** — Додайте учасників і дотякніте ся того, хто гварить; позерайте нотаткы подля бесідника, важности або тіпу.
- **Просто до CartaColibri** — Звіт в Markdown з мітками і файл імпорту, котрый чітат CartaColibri: ваше засїдань ся стануть документами, в котрых мож глядати і котры мож цітовати.
- **Приватна і отворена** — Без рахунку, без хмары, без реклам, без слїдованя. Ліцензія Apache-2.0, написана од нуля.

## Як то робить

1. Створте засїдань, додайте учасників і потвердьте, же знають о записованю.
2. Стисніть «Записати». Дотыкайте ся імена бесідника, кедь бесіда іде; означуйте важне.
3. Експортуйте звіт: подїльте ся ним або уховайте до теки, синхронізованой з CartaColibri.

## 27 языків

Весь интерфейс, тота сторінка і документація суть в 27 языках. Офлайн-росшыфровка наживо (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Скоро наживо, по каждій паузі (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Приблизно, через найблизшый язык: Qırımtatarca, Romani, Русиньскый. Розпознаваня бесіды телефона і написаны нотаткы робят в вшыткых языках.

## Приватность

Вшытко остає в телефоні. Сіть ся хоснує лем про не обовязкове звантажіня бесідовой моделі. Ты рішаш, кедь і куда експортовати.

## Clean-room

MINDSTORM написаный од нуля подля публічных описів формат і API. Не міст кода, текстів або дат з іншых проґрам про нотаткы або записованя.

*Переклады поза осмома основныма языками (ro, en, fr, it, es, pt, de, hu) машиновы і єще не перевірены родженыма бесідниками. Поправкы ласкаво просиме.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Ліцензія Apache-2.0 · Alexio · trom.tf

</div>
