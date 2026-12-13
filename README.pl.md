# MINDSTORM

> Mówisz. Ona pisze. Porządkujesz pomysły. Zachowujesz słowa.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · **Polski** · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM to prywatna aplikacja na Android/iOS/iOS do spotkań wspólników: nagrywa i przepisuje w telefonie, pozwala uporządkować każdy pomysł według wagi — ważne, zasadnicze, do wypróbowania — i eksportuje czysty raport prosto do Twojej biblioteki CartaColibri.

**[Pobierz APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Pobierz IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Kod źródłowy](https://github.com/chiuta/MindStorm)

**[Instrukcja obsługi](GUIDE.pl.md)** · **[▶ Samouczek wideo](docs/video/pl.mp4)**

## Co robi

- **Mówisz, ona pisze** — Rozpoznawanie mowy offline zamienia rozmowę w tekst na bieżąco, nawet przy wyłączonym ekranie.
- **Słowa są protokołem** — Dźwięk zostaje w telefonie, więc możesz odsłuchać każdą notatkę i sprawdzić, co zrozumiano; w Ustawieniach możesz wybrać usuwanie po transkrypcji.
- **Porządek według wagi** — Oznaczaj pomysły jako ważne, zasadnicze lub do wypróbowania; etykietuj decyzje, zadania, pytania i ryzyka — dotykiem lub głosem.
- **Kto co powiedział** — Dodaj uczestników i dotknij tego, kto mówi; przeglądaj notatki według mówcy, ważności lub rodzaju.
- **Prosto do CartaColibri** — Raport w Markdownie z etykietami oraz plik importu, który czyta CartaColibri: spotkania stają się dokumentami do przeszukiwania i cytowania.
- **Prywatna i otwarta** — Bez konta, bez chmury, bez reklam, bez śledzenia. Licencja Apache-2.0, napisana od zera.

## Jak to działa

1. Utwórz spotkanie, dodaj uczestników i potwierdź, że wiedzą o nagrywaniu.
2. Naciśnij Nagrywaj. Dotykaj nazwiska mówiącego, gdy rozmowa się przesuwa; oznaczaj to, co ważne.
3. Wyeksportuj raport: udostępnij go albo zapisz w folderze synchronizowanym z CartaColibri.

## 27 języków

Cały interfejs, ta strona i dokumentacja istnieją w 27 językach. Transkrypcja offline na żywo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Prawie na żywo, po każdej pauzie (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Przybliżona, przez najbliższy język: Qırımtatarca, Romani, Русиньскый. Rozpoznawanie mowy w telefonie i pisane notatki działają we wszystkich językach.

## Prywatność

Wszystko zostaje w telefonie. Sieć służy tylko do opcjonalnego pobrania modelu mowy. Ty wybierasz, kiedy i gdzie eksportować.

## Clean-room

MINDSTORM napisano od zera na podstawie publicznych opisów formatów i API. Nie zawiera kodu, tekstów ani danych z innych aplikacji do notatek lub nagrywania.

*Tłumaczenia poza ośmioma językami podstawowymi (ro, en, fr, it, es, pt, de, hu) są maszynowe i nie sprawdzili ich jeszcze rodzimi użytkownicy. Poprawki mile widziane.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licencja Apache-2.0 · Alexio · trom.tf

</div>
