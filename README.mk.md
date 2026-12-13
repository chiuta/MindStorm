# MINDSTORM

> Зборувате. Пишува. Ги подредувате идеите. Ги чувате зборовите.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · **Македонски** · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM е приватна Android/iOS-апликација за состаноци меѓу содружници: снима и транскрибира на телефонот, ви дозволува секоја идеја да ја подредите според значењето — важно, принципиално, идеја за проба — и извезува чист извештај директно во вашата библиотека CartaColibri.

**[Преземи го APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Преземи IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Изворен код](https://github.com/chiuta/MindStorm)

**[Упатство за користење](GUIDE.mk.md)** · **[▶ Видео туторијал](docs/video/mk.mp4)**

## Што прави

- **Вие зборувате, таа пишува** — Препознавањето говор офлајн го претвора разговорот во текст додека трае, дури и со изгаснат екран.
- **Зборовите се записникот** — Звукот останува на телефонот, па можете повторно да ја слушнете секоја белешка и да проверите што е разбрано; во Поставки можете да изберете бришење по транскрипцијата.
- **Подредување според значењето** — Означете идеи како важни, принципиални или за проба; означете одлуки, задачи, прашања и ризици — со допир или со глас.
- **Кој што рекол** — Додајте ги учесниците и допрете кој зборува; прегледајте ги белешките по говорник, важност или вид.
- **Директно во CartaColibri** — Извештај во Markdown со ознаки и датотека за увоз што ја чита CartaColibri: вашите состаноци стануваат документи што се пребаруваат и цитираат.
- **Приватна и отворена** — Без сметка, без облак, без реклами, без следење. Лиценца Apache-2.0, напишана од нула.

## Како работи

1. Создајте состанок, додајте ги учесниците и потврдете дека знаат за снимањето.
2. Притиснете Снимај. Допирајте го името на говорникот како што тече разговорот; означете го важното.
3. Извезете го извештајот: споделете го или зачувајте го во папка синхронизирана со CartaColibri.

## 27 јазици

Целиот интерфејс, оваа страница и документацијата постојат на 27 јазици. Транскрипција без мрежа во живо (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Речиси во живо, по секоја пауза (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Приближно, преку најблискиот јазик: Qırımtatarca, Romani, Русиньскый. Препознавањето говор на телефонот и напишаните белешки работат на сите јазици.

## Приватност

Сè останува на телефонот. Мрежата се користи само за по желба преземање говорен модел. Вие одлучувате кога и каде да извезете.

## Clean-room

MINDSTORM е напишан од нула според јавни описи на формати и API. Не содржи код, текстови или податоци од други апликации за белешки или снимање.

*Преводите надвор од осумте основни јазици (ro, en, fr, it, es, pt, de, hu) се машински и сè уште не ги провериле мајчини говорници. Поправките се добредојдени.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Лиценца Apache-2.0 · Alexio · trom.tf

</div>
