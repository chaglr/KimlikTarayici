# Kimlik Tarayıcı

macOS 26+ (Apple Silicon) için yerel SwiftUI uygulaması; macOS 27 tasarım diliyle (Liquid Glass). Kimlik kartlarının ön ve arka yüzünü HP OfficeJet 5220'nin camından tarar, kartı bulur, dikleştirir, 2 mm payla kırpar ve tek A4 dikey PDF sayfasına yerleştirir. Dosyalar internete gönderilmez.

**Pencere düzeni**
- **Kenar çubuğu:** sayfadaki kartlar (küçük resim, "Ön ✓ · Arka –" durumu). Altta **Kart Ekle** (kalıp menüsü) ve **Kalıplar**. Sağ tıkla tür değiştirme / kaldırma.
- **Araç çubuğu:** ortada **Sıradakini Tara** (⌘T); solda tarayıcı menüsü; sağda PDF Kaydet (⌘S), Yazdır (⌘P), önizleme panelini aç/kapa. Başlığın altında tarayıcı · dpi · renk özeti.
- **Orta alan:** seçili kartın ön ve arka yüzü; tara / dosyadan / döndür / sıfırla düğmeleri görüntünün altında. Uyarılar turuncu şeritte.
- **Sağ panel:** A4 önizleme, Tarayıcı (durum, adres, cihaz, çözünürlük, renk) ve Sayfa (yerleşim, boyut, dosya sınırı).

**Tarayıcının ağ durumu**
- Araç çubuğundaki renkli nokta her 4 saniyede güncellenir: 🟢 Hazır · 🟡 Meşgul (tarama/kopya/baskı) · 🔴 Ulaşılamıyor (uyku modu ya da Wi-Fi kopuk) · 🟠 Sorun var · ⚪ Aranıyor.
- Noktaya tıklayınca cihaz adı, IP adresi ve son kontrol zamanı görünür. **Web sayfasını aç** yazıcının kendi web sayfasını varsayılan tarayıcıda açar; **Yeniden bağlan** adresi yeniden arar (IP değiştiyse).
- Tarayıcı ulaşılamazken tarama düğmeleri pasiftir. Son bilinen adres hatırlanır.
- Tarama sırasında **İptal** (Esc) düğmesi vardır; yazıcıdaki iş de iptal edilir. Tarayıcı tarama sırasında 20 saniye yanıt vermezse tarama durdurulur ve uyarı gösterilir.

## Nasıl tarar?

Uygulama yazıcıyla doğrudan **eSCL / AirScan** protokolü üzerinden (HTTP, yerel ağ) konuşur; sürücü, Image Capture veya HP Smart gerekmez.

1. Tarayıcı ağda Bonjour (`_uscan._tcp`) ile otomatik bulunur. Bulunamazsa listeden **IP adresi ile…** seçip adresi girin (ör. `192.168.1.20`; port verilmezse 8080).
2. **Camdan Tara** önce 75 dpi hızlı ön izleme yapar ve kartın sınırını bulur.
3. Ardından yalnızca kart bölgesini (3 mm payla) seçtiğiniz çözünürlükte tarar. 600 dpi bile birkaç saniye sürer.
4. Son görüntü yeniden sıkı kırpılır. Çözünürlük bilgisi korunur, böylece kartın fiziksel boyutu (mm) bilinir.

## Kullanım

1. Kartı camın üzerine koyun; kenarlardan **3–5 mm** boşluk bırakın (tarayıcı camın en dış ~2 mm'sini göremez; kart kenara değerse uygulama uyarır). Eğik koymak sorun değil: kart dikleştirilir. Kapağı kapatın.
2. **Çözünürlük** ve **Renk** seçin. 600 dpi + 2 MB sınırı en iyi kalite/boyut dengesini verir.
3. **Sıradakini Tara** (⌘T): uygulama sırayı kendisi izler. Ön yüzden sonra "kartı çevirin", sonra "sıradaki kartı koyun" der.
4. İlk taramadan sonra **"Ne taradınız?"** sorulur; kalıp listesinden seçin (Personalausweis, Reisepass, Fuehrerschein, Aufenthaltstitel, Gesundheitskarte, Schwerbehindertenausweis). Reisepass gibi kalıplarda arka yüz istenmez.
5. **Birden fazla kart:** **Kart Ekle** menüsünden kalıp seçin. Her kart sayfada bir satır olur: ön yüz solda, arka yüz sağda, kartlar alt alta. Dört kimlik kartı gerçek boyutta sığar; fazlası orantılı küçültülür.
6. **Kalıplar…** ile kendi kalıbınızı ekleyin veya silin (ad + "arka yüzü var"). Adlar düz ASCII saklanır (ü → ue, ß → ss) ve uygulama kapansa da kalır.
7. Kırpma: kart, kenarlarından **2 mm pay** bırakılarak kesilir; yuvarlak köşeler görünür kalır. Hatalıysa **↺ Sıfırla**, sonra görüntüde kartın çevresini fareyle sürükleyin. **⟳** 90° döndürür.
8. **A4 ÇIKTI** panelinde:
   - **Yerleşim:** *Otomatik (boyuta göre)*: kartlar sığıyorsa her satırda ön | arka, sığmıyorsa tek sütunda alt alta. *Alt alta* veya *Yan yana (arka yüz sağda)* zorlanabilir.
   - **Boyut:** *Gerçek boyut (taranan)* veya *Kimlik kartı (85,6 mm)*.
   - **Dosya:** *En fazla 1 / 2 / 5 MB* veya *Sınırsız*. Sınırın altındaki en yüksek JPEG kalitesi seçilir; fiziksel boyut korunur.
9. **A4 PDF Kaydet…** (⌘S): dosya adı kartlardan önerilir, ör. `Personalausweis_Fuehrerschein.pdf`. **Yazdır (%100)…** (⌘P): sayfa her zaman gerçek boyutta basılır.

**Dosya…** ile JPG, PNG, TIFF, HEIC veya PDF (ilk sayfası, 300 dpi) de alınabilir.

## Derleme

```sh
./build.command
```

Swift paketini sürüm modunda derler (`xcbeautify` varsa çıktı ondan geçer), `Kimlik Tarayıcı.app` paketini oluşturur ve yerel ad hoc imzalar. Projeyi iCloud ile eşitlenen bir klasörde (ör. `~/Documents`) tutmayın: iCloud'un eklediği dosya öznitelikleri kod imzalamayı bozar.

Testler (Swift Testing):

```sh
swift test
```

## Kaynak yapısı

- `Sources/KimlikCore`: mantık katmanı. `ESCLClient` (eSCL tarama), `AutoCrop` (kart algılama), `Deskew` (dikleştirme, 2 mm pay), `PageLayout` (çok kartlı A4 yerleşim), `PDFComposer` (boyut sınırı), `DocumentTemplate` (kalıplar), `ScanImage`.
- `Sources/KimlikTarayici/State`: `AppState` (`@MainActor @Observable`), `TemplateStore` (kendi kalıplarınız), `ScannerDiscovery` (Bonjour), `PagePrinter`, `ImageWork` (görüntü işini Swift iş parçacığı havuzu dışında çalıştırır).
- `Sources/KimlikTarayici/Views`: SwiftUI görünümleri.
- `Tests/KimlikCoreTests`: yerleşim, kırpma, PDF ve eSCL testleri.
