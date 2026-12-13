# MINDSTORM

> Vorbești. Scrie. Ordonezi ideile. Păstrezi cuvintele.

[English](README.md) · **Română** · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM este o aplicație Android/iOS privată pentru ședințe între asociați: înregistrează și transcrie pe telefon, te lasă să ordonezi fiecare idee după cât contează — important, de principiu, idee de probă — și exportă un raport curat direct în biblioteca ta CartaColibri.

**[Descarcă APK-ul](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Descarcă IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Cod sursă](https://github.com/chiuta/MindStorm)

**[Ghid de utilizare](GUIDE.ro.md)** · **[▶ Tutorial video](docs/video/ro.mp4)**

## Ce face

- **Vorbești, scrie** — Recunoașterea vocală offline transformă discuția în text pe măsură ce are loc, chiar și cu ecranul stins.
- **Cuvintele sunt documentul** — Audio rămâne pe telefon, ca să poți reasculta orice notă și să verifici ce s-a înțeles; din Setări poți alege ștergerea lui după transcriere.
- **Ordonezi după ce contează** — Marchezi ideile ca importante, de principiu sau de probă; etichetezi decizii, acțiuni, întrebări și riscuri — cu degetul sau cu vocea.
- **Cine ce a spus** — Adaugi participanții și atingi cine vorbește; vezi notele pe vorbitori, pe importanță sau pe tip.
- **Direct în CartaColibri** — Un raport Markdown cu etichete, plus fișierul de import pe care îl citește CartaColibri: ședințele devin documente căutabile și citabile.
- **Privată și deschisă** — Fără cont, fără cloud, fără reclame, fără urmărire. Licență Apache-2.0, scrisă de la zero.

## Cum funcționează

1. Creezi o ședință, adaugi participanții și confirmi că știu că discuția este înregistrată.
2. Apeși Înregistrează. Atingi numele celui care vorbește pe măsură ce discuția se mută; marchezi ce contează.
3. Exporți raportul: îl trimiți sau îl salvezi într-un folder sincronizat cu CartaColibri.

## 27 de limbi

Întreaga interfață, această pagină și documentația există în 27 de limbi. Transcriere offline, în direct (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Aproape în direct, după fiecare pauză (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Aproximativ, prin cea mai apropiată limbă: Qırımtatarca, Romani, Русиньскый. Recunoașterea vocală a telefonului și notele scrise merg în toate limbile.

## Confidențialitate

Totul rămâne pe telefon. Singura folosire a rețelei este descărcarea opțională a unui model vocal. Tu alegi când exporți și unde.

## Clean-room

MINDSTORM a fost scrisă de la zero, după descrieri publice de formate și API-uri. Nu conține cod, texte sau date din alte aplicații de notițe sau de înregistrare.

*Traducerile în afara celor opt de bază (ro, en, fr, it, es, pt, de, hu) sunt traduceri automate, încă nerevizuite de vorbitori nativi. Corecturile sunt binevenite.*

## Semnarea APK-ului Android

APK-urile de release se semnează **doar** cu o cheie privată, citită din variabile de mediu (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Fără ele, build-ul se semnează cu cheia debug Android și se numește `mindstorm-test-INSECURE.apk`: nu îl distribui. În repo nu se păstrează nicio cheie.

1. Generează cheia o singură dată și păstrează-o, cu parolele, în siguranță, în afara repo-ului: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Adaugă secretele repo-ului (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (rezultatul `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Un tag `v*` fără ele eșuează.
3. Publică amprenta SHA-256 a certificatului (apare în sumarul jobului, din `apksigner verify --print-certs`), ca oricine să verifice APK-ul.

APK-urile semnate înainte cu vechea cheie publică (acum scoasă) trebuie dezinstalate și reinstalate o dată.

---
Licență Apache-2.0 · Alexio · trom.tf

</div>
