# MINDSTORM

> Говорите. Пише. Сређујете идеје. Чувате речи.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · **Српски** · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM је приватна Android/iOS апликација за састанке међу ортацима: снима и транскрибује на телефону, дозвољава да сваку идеју сврстате по тежини — важно, начелно, идеја за пробу — и извози уредан извештај директно у вашу библиотеку CartaColibri.

**[Преузми APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Преузми IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Изворни код](https://github.com/chiuta/MindStorm)

**[Упутство за коришћење](GUIDE.sr.md)** · **[▶ Видео туторијал](docs/video/sr.mp4)**

## Шта ради

- **Ви говорите, она пише** — Препознавање говора ван мреже претвара разговор у текст док траје, чак и са угашеним екраном.
- **Речи су записник** — Звук остаје на телефону, па можете поново да саслушате сваку белешку и проверите шта је разумљено; у Подешавањима можете изабрати брисање након транскрипције.
- **Сређивање по важности** — Означите идеје као важне, начелне или за пробу; означите одлуке, задатке, питања и ризике — додиром или гласом.
- **Ко је шта рекао** — Додајте учеснике и додирните ко говори; прегледајте белешке по говорнику, важности или врсти.
- **Право у CartaColibri** — Извештај у Markdown-у са ознакама и датотека за увоз коју CartaColibri чита: ваши састанци постају документи у којима се може тражити и које је могуће цитирати.
- **Приватна и отворена** — Без налога, без облака, без реклама, без праћења. Apache-2.0 лиценца, написано од нуле.

## Како ради

1. Направите састанак, додајте учеснике и потврдите да знају да се разговор снима.
2. Притисните Снимај. Додирујте име говорника како разговор тече; означите шта је важно.
3. Извезите извештај: поделите га или сачувајте у фасциклу синхронизовану са CartaColibri.

## 27 језика

Цео интерфејс, ова страница и документација постоје на 27 језика. Транскрипција ван мреже уживо (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Скоро уживо, после сваке паузе (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Приближно, преко најближег језика: Qırımtatarca, Romani, Русиньскый. Препознавање говора на телефону и куцане белешке раде на свим језицима.

## Приватност

Све остаје на телефону. Мрежа се користи само за необавезно преузимање говорног модела. Ви бирате када и где ћете извозити.

## Clean-room

MINDSTORM је написан од нуле према јавним описима формата и API-ја. Не садржи код, текстове ни податке из других апликација за белешке или снимање.

*Преводи изван осам основних језика (ro, en, fr, it, es, pt, de, hu) су машински и још их нису проверили изворни говорници. Исправке су добродошле.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0 лиценца · Alexio · trom.tf

</div>
