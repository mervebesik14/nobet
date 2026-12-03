# Ana ekran widget'ı kurulumu (bir kez, Mac'te Xcode ile)

Uygulama widget verisini zaten yazıyor. Widget'ın kendisi iPhone'da ayrı bir
"hedef" (Widget Extension) olduğu için Xcode'da bir kez eklenmesi gerekir.
Bu adımlar uygulamanın paket kimliğini (`com.nobet.nobetListesi`) değiştirmez;
telefondaki veriler kaybolmaz. Uygulamayı telefondan silme.

1. Terminalde: `cd ~/nobet; open ios/Runner.xcworkspace`
2. Sol üstte **Runner** projesine, ortada **TARGETS > Runner**'a tıkla.
   **Signing & Capabilities** sekmesi > **+ Capability** > **App Groups**.
   Açılan kutuda **+** > `group.com.nobet.nobetListesi` yaz > OK. Kutunun
   işaretli olduğundan emin ol.
3. Menüden **File > New > Target…** > **Widget Extension** > Next.
   - Product Name: `SabahaKadarWidget`
   - "Include Live Activity", "Include Control" ve "Include Configuration
     App Intent" işaretlerini **kaldır**.
   - Finish. "Activate scheme?" sorusuna **Don't Activate** (ya da Cancel) de.
4. **TARGETS > SabahaKadarWidget**:
   - **General** > Minimum Deployments: **iOS 17.0**.
   - **Signing & Capabilities**: Team, Runner'daki ile aynı olsun.
     **+ Capability > App Groups** > aynı `group.com.nobet.nobetListesi`
     kutusunu işaretle.
5. Xcode'u kapat. Terminalde hazır kodu widget klasörüne kopyala:

   ```
   cd ~/nobet
   cp ios/WidgetSource/SabahaKadarWidget.swift ios/WidgetSource/SabahaKadarWidgetBundle.swift ios/SabahaKadarWidget/
   flutter run --release
   ```

6. Telefonda ana ekranda boş yere basılı tut > sol üstte **+** >
   "Sabaha Kadar" > küçük ya da orta boy "Nöbetçiler". Kilit ekranına da
   eklenebilir (kilit ekranına basılı tut > Özelleştir).

Widget'ta bugün ve yarının nöbetçileri görünür. Ayarlar'da "Sen kimsin?"
seçiliyse nöbet günün "Nöbettesin · 24" diye yazar. Uygulama her açılışta ve
liste değişince widget'ı günceller; arada widget kendi kendine günü ilerletir
(14 gün önceden bilgisi vardır).

## Sorun çıkarsa

- **"Cycle inside Runner"** hatası: TARGETS > Runner > **Build Phases**'te
  "Embed Foundation Extensions" satırını sürükleyip "Thin Binary"nin
  **üstüne** taşı, tekrar `flutter run --release`.
- **App Groups eklenemiyor** (ücretsiz Apple hesabı desteklemezse): widget
  eklenir ama "Uygulamayı bir kez aç" yazar, veri göremez. Bu durumda
  bana yaz; başka yol bulalım.
- Widget hedefini geri almak istersen: TARGETS'ta SabahaKadarWidget'ı seç >
  sil (–), `ios/SabahaKadarWidget` klasörünü sil. Uygulama etkilenmez.
