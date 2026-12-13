# MINDSTORM

> Siz laf etesiz. O yaza. Siz fikirlerni tizesiz. Sözler qala.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · **Qırımtatarca** · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM — şerikler arasındaki toplaşuvlar içün hususiy Android/iOS programması: telefonda yaza ve metinge çevire, er fikirni ağırlığına köre — mühim, prensipli, sınav fikiri — tizmege imkân bere ve temiz raportnı doğrudan CartaColibri kitaphañızğa eksport ete.

**[APK-nı yükle](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[IPA'nı yükle](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Çıqış kodı](https://github.com/chiuta/MindStorm)

**[Qullanuv qılavuzı](GUIDE.crh.md)** · **[▶ Video dersi](docs/video/crh.mp4)**

## Ne yapa

- **Siz laf etesiz, o yaza** — İnternetsiz lâf tanıma sohbetni oluyatqan sırada metinge çevire, ekran söngen olsa da.
- **Sözler protokoldir** — Ses telefonda qala, şuña kora er notanı yañıdan tıñlap ne añlaşılğanını teşirip bilesiñiz; Sazlamalarda metinge çevirgennen soñ silinmesini saylap olasıñız.
- **Ehemiyetine köre tertip** — Fikirlerni mühim, prensipli yaki sınav olaraq işaretleñiz; qararlarnı, vazifelerni, suallarnı ve riskelerni etiketleñiz — tokunuv yaki ses ile.
- **Kim ne dedi** — Iştirakçilerni ekleñiz ve laf etkenge tokunıñız; notlarnı laf etkenge, ehemiyetke yaki cinske köre kördiñiz.
- **Doğrudan CartaColibri-ge** — Etiketli Markdown raportı ve CartaColibri oqığan import dosyası: toplaşuvlarıñız qıdırıla ve añılıp olacaq vesiqalarğa çevrile.
- **Hususiy ve açıq** — Hesapsız, bulutsız, reklamasız, közetüvsiz. MIT lisenziyası, sıfırdan yazılğan.

## Nasıl çalışa

1. Toplaşuv yaratıñız, iştirakçilerni ekleñiz ve yazuvnı bilgenlerini tasdıqlañız.
2. Yaz töymecigine basıñız. Sohbet devam etkende laf etkenniñ adına tokunıñız; mühimni işaretleñiz.
3. Raportnı eksport etiñiz: paylaşıñız yaki CartaColibri ile eşleşken papkağa saqlañız.

## 27 til

Bütün interfeys, bu saife ve vesiqalar 27 tilde bar. İnternetsiz kanlı metinge çevirüv (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Her fasıldan soñ, deñ-degil kanlı (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Taqriben, eñ yaqın til ile: Qırımtatarca, Romani, Русиньскый. Telefonnıñ lâf tanıması ve yazılğan notlar er tilde çalışa.

## Hususiylik

Er şey telefonda qala. Ağ yalıñız lâf modelini isteğe köre yüklemek içün qullanıla. Qaçan ve nereye eksport etmekni siz saylaysıñız.

## Clean-room

MINDSTORM format ve API-lerniñ açıq tarifleri boyunca sıfırdan yazıldı. İçinde başqa not yazuv yaki yazma programmalarından kod, metin yaki malümat yoqtır.

*Sekiz asıl til (ro, en, fr, it, es, pt, de, hu) haricindeki tercimeler maşina tercimesidir ve daa ana tilli insanlar tarafından tekşerilmedi. Tüzetmeler qabul etilir.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0 lisenziyası · Alexio · trom.tf

</div>
