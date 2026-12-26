<p align="center"><img src="docs/images/icon.png" width="128" alt="Nabız simgesi"></p>

<h1 align="center">Nabız</h1>
<p align="center"><b>macOS menü çubuğu için ücretsiz, açık kaynak işlemci, bellek, GPU ve ağ monitörü.</b><br>
Canlı grafikler, menü çubuğunda iki küçük öğe, veri toplamaz.</p>

<p align="center">
<a href="https://omeryasironal.github.io/nabiz/tr/">Web sitesi</a> ·
<a href="README.md">English</a> ·
<a href="docs/privacy.html#tr">Gizlilik</a> ·
<a href="LICENSE">MIT Lisansı</a>
</p>

<p align="center"><img src="docs/images/tr/hero.jpg" alt="Menü çubuğundan açılan Nabız sistem ve ağ panelleri"></p>

## Özellikler

- **Önce sade bir yanıt:** panel "Mac'iniz iyi durumda" diye ya da neyin sorun olduğunu ve ne yapabileceğinizi söyleyerek açılır. Ardından işlemci, bellek, grafik, ısı, disk ve en çok çalışan uygulamalar birer kolay satırda gelir.
- **Ağ paneli:** indirme ve gönderme aynı grafikte; bugün, son 7 gün ve bu ayın trafiği.
- **İsteğe bağlı geçmiş:** dakikalık özetler 14 gün Mac'inizde saklanır; ne zaman, neden zorlandığını ve o sırada hangi uygulamaların çalıştığını gösterir.
- **Size göre:** menü çubuğunda ve panelde ne görüneceğini, açık, koyu ya da otomatik görünümü siz seçersiniz. Teknik değerler Ayrıntılar altında durur.
- **Gizlilik:** tamamen sandbox içinde; hesap, reklam, analiz veya ağ isteği yok.
- **Yerel ve hafif:** Swift ve AppKit, bağımlılık yok. Türkçe ve İngilizce arayüz.

| Sistem | Ağ | Geçmiş | Ayarlar |
| --- | --- | --- | --- |
| <img src="docs/images/tr/01.jpg" alt="Nabız sistem paneli"> | <img src="docs/images/tr/02.jpg" alt="Nabız ağ paneli"> | <img src="docs/images/tr/04.jpg" alt="Nabız geçmiş penceresi"> | <img src="docs/images/tr/05.jpg" alt="Nabız ayarları"> |

## Kurulum

### Mac App Store

[**Nabız'ı Mac App Store'dan indirin**](https://apps.apple.com/app/id6834947762). Ücretsizdir; macOS 13 Ventura ve sonrasında, Apple silicon ve Intel Mac'lerde çalışır.

### Kaynaktan derleme

Kaynaktan derlenen sürüm işlemci sıcaklığını ve fan hızını da okur.

**Gereksinimler:** macOS 13 Ventura ve sonrası (Apple silicon veya Intel), Xcode komut satırı araçları ve bir kod imzalama kimliği. Sandbox uygulamaları sabit bir imza ister; ad-hoc imza kabul edilmez.

```bash
git clone https://github.com/OmerYasirOnal/nabiz.git
cd nabiz/app
NABIZ_SIGN_IDENTITY="Apple Development: Adınız (TEAMID)" ./build.zsh
open build/Nabiz.app
```

Mac'inizdeki kimlikleri `security find-identity -v -p codesigning` listeler. Tek bir *Developer ID Application* kimliğiniz varsa `./build.zsh` onu kendisi seçer.

Mac App Store sürümü sandbox nedeniyle sıcaklık ve fan hızı yerine macOS ısı durumunu gösterir.

## Dallar ve sürümler

| Dal | Ne için | GitHub Actions ne yapar |
| --- | --- | --- |
| `develop` | Geliştirme. Pull request'ler buraya açılır. | Her push ve pull request'te derler ve kendi testlerini çalıştırır; her push'ta bir **Nabız Dev** uygulaması yükler. |
| `main` | Yayın. Web sitesi de buradaki `docs/` klasöründen çıkar. | Üzerindeki `vX.Y` etiketi, elle onaydan sonra imzalı ve noter onaylı bir taslak sürüm hazırlar (evrensel zip ve SHA-256). |

**Nabız Dev** ayrı ada, kimliğe ve veriye sahiptir; kurulu Nabız'ın yanında çalışır (`NABIZ_DEV=1 ./build.zsh`). Actions'tan inen kopya ad-hoc imzalıdır ve noter onayı yoktur: macOS, Sistem Ayarları → Gizlilik ve Güvenlik altında izin vermenizi ister, yeni derlemede tekrar sorabilir. Ayrıntı: [CHANGELOG.md](CHANGELOG.md) ve [CONTRIBUTING.md](CONTRIBUTING.md) (İngilizce).

## Katkı

Hata bildirimleri ve pull request'ler açıktır. Uygulama bağımlılıksız, sandbox içinde ve gizliliğe saygılı kalmalı: ağ erişimi ve telemetri yok.

## Lisans

MIT © 2026 Ömer Yasir Önal
