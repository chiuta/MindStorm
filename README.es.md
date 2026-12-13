# MINDSTORM

> Hablas. Escribe. Ordenas las ideas. Conservas las palabras.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · **Español** · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM es una aplicación Android/iOS privada para reuniones entre socios: graba y transcribe en el teléfono, te deja ordenar cada idea según lo que importa — importante, de principio, de prueba — y exporta un informe limpio directamente a tu biblioteca CartaColibri.

**[Descargar el APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Descargar el IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Código fuente](https://github.com/chiuta/MindStorm)

**[Guía de uso](GUIDE.es.md)** · **[▶ Tutorial en vídeo](docs/video/es.mp4)**

## Qué hace

- **Hablas, escribe** — El reconocimiento de voz sin conexión convierte la conversación en texto mientras ocurre, incluso con la pantalla apagada.
- **Las palabras son el registro** — El audio se queda en el teléfono: puedes volver a escuchar cada nota y comprobar lo que se entendió; en Ajustes puedes elegir borrarlo tras la transcripción.
- **Ordena por lo que importa** — Marca ideas como importantes, de principio o de prueba; etiqueta decisiones, acciones, preguntas y riesgos — con el dedo o con la voz.
- **Quién dijo qué** — Añade a los participantes y toca quién habla; mira las notas por interlocutor, por importancia o por tipo.
- **Directo a CartaColibri** — Un informe Markdown con etiquetas, más el archivo de importación que lee CartaColibri: tus reuniones se vuelven documentos buscables y citables.
- **Privada y abierta** — Sin cuenta, sin nube, sin anuncios, sin rastreo. Licencia Apache-2.0, escrita desde cero.

## Cómo funciona

1. Crea una sesión, añade a los participantes y confirma que saben que la conversación se graba.
2. Pulsa Grabar. Toca el nombre de quien habla según avanza la conversación; marca lo que importa.
3. Exporta el informe: compártelo o guárdalo en una carpeta sincronizada con CartaColibri.

## 27 idiomas

Toda la interfaz, esta página y la documentación existen en 27 idiomas. Transcripción sin conexión, en directo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Casi en directo, tras cada pausa (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Aproximada, mediante el idioma más cercano: Qırımtatarca, Romani, Русиньскый. El reconocimiento de voz del teléfono y las notas escritas funcionan en todos los idiomas.

## Privacidad

Todo se queda en el teléfono. El único uso de la red es la descarga opcional de un modelo de voz. Tú eliges cuándo exportar y dónde.

## Clean-room

MINDSTORM se escribió desde cero a partir de descripciones públicas de formatos y API. No contiene código, textos ni datos de otras aplicaciones de notas o de grabación.

*Las traducciones fuera de los ocho idiomas principales (ro, en, fr, it, es, pt, de, hu) son automáticas y aún no las han revisado hablantes nativos. Se agradecen correcciones.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licencia Apache-2.0 · Alexio · trom.tf

</div>
