# MINDSTORM

> Siz konuşursunuz. O yazar. Fikirleri sıralarsınız. Sözleri saklarsınız.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · [Português](README.pt.md) · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · **Türkçe** · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

MINDSTORM, ortaklar arasındaki toplantılar için özel bir Android/iOS uygulamasıdır: telefonda kaydeder ve yazıya döker, her fikri önemine göre — önemli, ilkesel, denenecek fikir — sıralamanıza izin verir ve temiz bir raporu doğrudan CartaColibri kitaplığınıza aktarır.

**[APK'yı indir](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[IPA'yı indir](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Kaynak kodu](https://github.com/chiuta/MindStorm)

**[Kullanım kılavuzu](GUIDE.tr.md)** · **[▶ Video eğitim](docs/video/tr.mp4)**

## Ne yapar

- **Siz konuşun, o yazsın** — Çevrimdışı konuşma tanıma, ekran kapalıyken bile görüşmeyi gerçekleştiği anda metne çevirir.
- **Sözler kayıttır** — Ses telefonda kalır; her notu yeniden dinleyip nelerin anlaşıldığını kontrol edebilirsiniz. İsterseniz Ayarlar'dan yazıya dökme sonrası silinmesini seçebilirsiniz.
- **Önemine göre sırala** — Fikirleri önemli, ilkesel veya denenecek olarak işaretleyin; kararları, görevleri, soruları ve riskleri etiketleyin — dokunarak ya da sesle.
- **Kim ne dedi** — Katılımcıları ekleyin ve konuşana dokunun; notları konuşmacıya, öneme veya türe göre görün.
- **Doğrudan CartaColibri'ye** — Etiketli bir Markdown raporu ve CartaColibri'nin okuduğu içe aktarma dosyası: toplantılarınız aranabilir, alıntılanabilir belgelere dönüşür.
- **Özel ve açık** — Hesap yok, bulut yok, reklam yok, izleme yok. MIT lisansı, sıfırdan yazıldı.

## Nasıl çalışır

1. Bir toplantı oluşturun, katılımcıları ekleyin ve kayıttan haberdar olduklarını onaylayın.
2. Kaydet'e basın. Görüşme ilerledikçe konuşanın adına dokunun; önemli olanı işaretleyin.
3. Raporu dışa aktarın: paylaşın veya CartaColibri ile eşitlenen bir klasöre kaydedin.

## 27 dil

Arayüzün tamamı, bu sayfa ve belgeler 27 dilde bulunur. Çevrimdışı canlı döküm (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Neredeyse canlı, her duraklamadan sonra (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Yaklaşık olarak, en yakın dil üzerinden: Qırımtatarca, Romani, Русиньскый. Telefonun konuşma tanıma özelliği ve yazılan notlar her dilde çalışır.

## Gizlilik

Her şey telefonda kalır. Ağ yalnızca isteğe bağlı konuşma modeli indirmek için kullanılır. Ne zaman ve nereye aktaracağınızı siz seçersiniz.

## Clean-room

MINDSTORM, biçimlerin ve API'lerin herkese açık tanımlarından sıfırdan yazıldı. Başka not alma veya kayıt uygulamalarından kod, metin ya da veri içermez.

*Sekiz temel dil (ro, en, fr, it, es, pt, de, hu) dışındaki çeviriler makine çevirisidir ve henüz anadili konuşanlarca gözden geçirilmemiştir. Düzeltmeler memnuniyetle karşılanır.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Apache-2.0 lisansı · Alexio · trom.tf

</div>
