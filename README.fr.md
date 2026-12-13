# MINDSTORM

> Vous parlez. Elle écrit. Vous classez les idées. Vous gardez les mots.

[English](README.md) · [Română](README.ro.md) · **Français** · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM est une application Android/iOS privée pour les réunions entre associés : elle enregistre et transcrit sur le téléphone, vous laisse classer chaque idée selon son poids — importante, de principe, à tester — et exporte un rapport propre directement dans votre bibliothèque CartaColibri.

**[Télécharger l'APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Télécharger l'IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Code source](https://github.com/chiuta/MindStorm)

**[Guide d'utilisation](GUIDE.fr.md)** · **[▶ Tutoriel vidéo](docs/video/fr.mp4)**

## Ce qu'elle fait

- **Vous parlez, elle écrit** — La reconnaissance vocale hors ligne transforme la discussion en texte au fil de l'eau, même écran éteint.
- **Les mots font foi** — L'audio reste sur le téléphone : vous pouvez réécouter chaque note et vérifier ce qui a été compris ; dans les Réglages, vous pouvez le faire supprimer après la transcription.
- **Classer selon l'importance** — Marquez les idées comme importantes, de principe ou à tester ; étiquetez décisions, actions, questions et risques — au toucher ou à la voix.
- **Qui a dit quoi** — Ajoutez les participants et touchez celui qui parle ; affichez les notes par intervenant, par importance ou par type.
- **Directement dans CartaColibri** — Un rapport Markdown avec étiquettes, plus le fichier d'import lu par CartaColibri : vos réunions deviennent des documents recherchables et citables.
- **Privée et ouverte** — Pas de compte, pas de cloud, pas de publicité, pas de pistage. Licence Apache-2.0, écrite de zéro.

## Comment ça marche

1. Créez une séance, ajoutez les participants, confirmez qu'ils savent que la discussion est enregistrée.
2. Appuyez sur Enregistrer. Touchez le nom de l'intervenant au fil de la discussion ; marquez l'essentiel.
3. Exportez le rapport : partagez-le ou enregistrez-le dans un dossier synchronisé avec CartaColibri.

## 27 langues

Toute l'interface, cette page et la documentation existent en 27 langues. Transcription hors ligne, en direct (Vosk) : English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Presque en direct, après chaque pause (Whisper) : Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Approximative, via la langue la plus proche : Qırımtatarca, Romani, Русиньскый. Le moteur vocal du téléphone et les notes tapées fonctionnent dans toutes les langues.

## Confidentialité

Tout reste sur le téléphone. Le réseau n'est utilisé que pour le téléchargement facultatif d'un modèle vocal. Vous choisissez quand exporter, et où.

## Clean-room

MINDSTORM a été écrite de zéro à partir de descriptions publiques de formats et d'API. Elle ne contient ni code, ni textes, ni données d'autres applications de notes ou d'enregistrement.

*Les traductions hors des huit langues principales (ro, en, fr, it, es, pt, de, hu) sont automatiques et pas encore relues par des locuteurs natifs. Les corrections sont bienvenues.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licence Apache-2.0 · Alexio · trom.tf

</div>
