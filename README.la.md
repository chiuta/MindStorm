# MINDSTORM

> Tu loqueris. Illa scribit. Tu ideas ordinas. Verba manent.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · **Latina** · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM est applicatio Android/iOS privata pro conventibus sociorum: in telephono recordatur et transcribit, sinit unamquamque ideam pondere ordinare — magni momenti, ex principio, idea experienda — et relationem mundam directe in bibliothecam tuam CartaColibri exportat.

**[APK descarca](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[IPA deferre](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Codex fontis](https://github.com/chiuta/MindStorm)

**[Index usus](GUIDE.la.md)** · **[▶ Disciplina per video](docs/video/la.mp4)**

## Quid faciat

- **Tu loqueris, illa scribit** — Agnitio vocis sine rete colloquium in textum vertit dum fit, etiam obscurato velo.
- **Verba sunt acta** — Sonus in telephono manet, ut quamque notam iterum audias et quid intellectum sit probes; in Optionibus eligere potes ut post transcriptionem deleatur.
- **Ordo secundum momentum** — Ideas ut magni momenti, ex principio vel experiendas signa; decreta, munera, quaestiones et pericula nota — tactu vel voce.
- **Quis quid dixerit** — Participes adde et tange quis loquatur; notas secundum loquentem, momentum vel genus vide.
- **Directe in CartaColibri** — Relatio Markdown cum tesseris et tabula importationis quam CartaColibri legit: conventus tui documenta fiunt quae quaeri et citari possunt.
- **Privata et aperta** — Sine ratione, sine nube, sine publicitate, sine vestigatione. Licentia MIT, ab initio scripta.

## Quomodo operatur

1. Conventum crea, participes adde et confirma eos recordationem scire.
2. Preme Recorda. Nomen loquentis tange dum colloquium procedit; quod magni est signa.
3. Relationem exporta: communica eam vel in fasciculo cum CartaColibri synchronizato serva.

## 27 linguae

Tota interfacies, haec pagina et documenta in 27 linguis exstant. Transcriptio sine rete in vivo (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Paene in vivo, post singulas intermissiones (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Fere, per linguam proximam: Qırımtatarca, Romani, Русиньскый. Agnitio vocis telephoni et notae scriptae in omni lingua operantur.

## Secretum

Omnia in telephono manent. Rete solum ad exemplar vocis ex arbitrio descarcandum adhibetur. Tu eligis quando et quo exportes.

## Clean-room

MINDSTORM ab initio scriptus est ex descriptionibus publicis formarum et API. Codicem, textus vel data ex aliis applicationibus notarum vel recordationis non continet.

*Versiones praeter octo linguas fundamentales (ro, en, fr, it, es, pt, de, hu) machinales sunt neque adhuc a nativis recognitae. Correctiones gratae sunt.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licentia Apache-2.0 · Alexio · trom.tf

</div>
