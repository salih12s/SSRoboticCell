# SSRoboticCell

**ABB IRB 1200 ile CNC besleme ve kaliteye göre ayrıştırma simülasyonu**  
Hüseyin Salih Saydam · [69 saniyelik tanıtım videosu](https://raw.githubusercontent.com/salih12s/SSRoboticCell/main/media/SSRoboticCell-Demo.mp4) · [İstasyon ve parçalar](robotstudio/) · [Test kaydı](evidence/batch.csv)

[![SSRoboticCell temsili kapak görseli. Tanıtım videosunu açmak için tıklayın.](media/cover.png)](https://raw.githubusercontent.com/salih12s/SSRoboticCell/main/media/SSRoboticCell-Demo.mp4)

Operatör tek tuşla 30 parçalık bir üretim çevrimi başlatıyor. Peki panelde “Bitti” yazdığında son parçanın da ayrıştırıldığını nasıl doğrulayabiliriz?

Bu soruyu yanıtlamak için ABB RobotStudio’da bir üretim hücresi kurdum. IRB 1200 konveyörden aldığı parçayı CNC fikstürüne yüklüyor. İşlem tamamlandığında parçayı geri alıyor ve simüle edilen kalite sinyaline göre iki çıkıştan birine bırakıyor. Siemens PLC, robotun bitiş sinyaliyle parça toplamını birlikte kontrol ediyor.

| Tamamlanan simülasyon testi | Sonuç |
|---|---|
| Parti | **30 parça** · 25 OK ve 5 NOK |
| Başlatma kabulünden PLC onayına | **11 dk 55 sn** · parça başına ortalama 23,8 sn |
| PLC son durumu | **40** · Bitti · toplam 30 · hata kodu 0 |
| Kayıtlar | [Parça bazında sonuç](evidence/batch.csv) · [Zaman damgalı günlük](evidence/session.log) · [Doğrulama kodu](evidence/check.py) |

Beş NOK sonucu test senaryosunda tanımlandı. Bu dağılım bir üretim hattının hata oranını ölçmüyor.

## Projede geliştirdiğim bileşenler

| Bileşen | Görevi |
|---|---|
| [Siemens PLC programı](plc/V3.scl) | TIA Portal’da SCL ile çevrim adımlarını, zaman aşımı kontrollerini ve parça sayımını programladım. |
| [WinCC Unified operatör paneli](media/wincc.jpg) | Başlatma ve sıfırlama komutlarını, bağlantı durumunu ve kalite sayaçlarını aynı ekranda topladım. |
| [ABB robot programı](rapid/PickPlaceControl.modx) | RAPID ile tutucuyu, CNC yükleme ve boşaltma hareketlerini ve kaliteye göre ayrıştırmayı yönettim. |
| [Haberleşme uygulaması](bridge/Cevrim.ps1) | Windows üzerinde PowerShell ile Siemens ve ABB simülasyonları arasında komut ve durum aktarımını sağladım. |

## Operatör komutundan robot hareketine

| WinCC Unified · panel tasarımı | RobotStudio · sanal hücre |
|:---:|:---:|
| [![WinCC sayaçları ve operatör komutları](media/wincc.jpg)](media/wincc.jpg) | [![RobotStudio istasyonu](media/station.jpg)](media/station.jpg) |

WinCC ekranında operatörün verdiği komutla robotun komutu kabul ettiği anı ayırdım. PLC önce **20 · Onay bekliyor** durumuna geçiyor. Robot çalışmaya başladığını bildirdiğinde panel **30 · Çalışıyor** durumuna geçiyor.

~~~mermaid
flowchart LR
  P["S7-1200 / PLCSIM"] <-->|19 etiket| H["WinCC Unified"]
  H <-->|Open Pipe| B["Windows köprüsü"]
  B <-->|ABB PC SDK| V["ABB sanal kontrolcü"]
  V <-->|Giriş ve çıkışlar| R["RobotStudio"]
~~~

[Etiket tablosu](plc/Tags.csv) her değeri hangi bileşenin yazdığını gösteriyor. [Windows köprüsü](bridge/Cevrim.ps1#L7-L47) panelden başlatma isteğini okuyor ve robotun durumunu, bağlantı bilgisini ve sayaçları geri yazıyor. Siemens ve ABB arasındaki veri alışverişi bu uygulama üzerinden gerçekleşiyor. Doğrudan PROFINET bağlantısı kullanılmadı.

## Videodaki hareketlerin kodu

| Zaman | Karar | Kaynak ve ekran |
|---|---|---|
| 00:14 | Başlatma isteği ile robotun çalışma onayını ayrı adımlarda izledim. | [FB_M6](plc/V3.scl#L86-L105) · [TIA Portal](media/start.jpg) |
| 00:26 | Parça yerinde olsa bile bant hareket ediyor olabilir. Robot iki koşulu da kontrol ediyor. | [RunLot30](rapid/PickPlaceControl.modx#L29-L47) · [RAPID](media/lot.jpg) |
| 00:35 | Fikstürün üzerine MoveJ ile yaklaşıp tutucuyu MoveL ile doğrusal indirdim. | [TransferPart ve PlacePart](rapid/PickPlaceControl.modx#L383-L410) · [Hareket kodu](media/place.jpg) |
| 00:43 | Kızak geri geldikten sonra robot parçayı almak için fikstür sinyalini bekliyor. | [UnloadCNC](rapid/PickPlaceControl.modx#L97-L119) · [Tutucu](rapid/GripperControl.modx) |
| 00:49 | OK ve NOK girişlerinden yalnızca biri aktif olduğunda sonucu kabul ediyorum. | [InspectPart](rapid/PickPlaceControl.modx#L179-L191) · [Kontrol kodu](media/quality.jpg) |
| 00:57 | PLC, robotun bitiş sinyalini ve iki sayacın toplamını birlikte doğruluyor. | [SCL koşulu](plc/V3.scl#L103-L105) · [Bitiş ekranı](media/done.jpg) |

| Siemens · SCL | ABB · RAPID |
|:---:|:---:|
| [![S7-1200 program bloğu](media/plc.jpg)](media/plc.jpg) | [![Robotun parça alma koşulları](media/lot.jpg)](media/lot.jpg) |

## Dördüncü parçanın izini sürmek

Saat 05:00:27’de PLC toplamı 3, OK sayısı 3 ve NOK sayısı 0. Saat 05:00:51’de dördüncü parça NOK çıkışına ayrılıyor. OK sayısı değişmiyor, NOK 1’e ve toplam 4’e çıkıyor. [CSV kaydında bu iki satırı karşılaştırın.](evidence/batch.csv#L4-L5)

[Robot kodu](rapid/PickPlaceControl.modx#L74-L90) sayaçları ayrıştırma tamamlanıp kol başlangıç noktasına döndükten sonra artırıyor. [Kayıt kontrolü](evidence/check.py) her satırdaki sayaçları aynı saniyedeki PLC geri bildirimiyle eşleştiriyor.

## Çevrimdışı doğrulama

Depo kökünde Python 3 ve PowerShell 7 ile çalıştırın. Bu kontroller için ABB veya Siemens yazılımı gerekmez.

~~~sh
python evidence/check.py
python plc/Replay.py
pwsh -NoProfile -File bridge/Mock.ps1
pwsh -NoProfile -File bridge/VerifyGrip.ps1
pwsh -NoProfile -File bridge/TestAlarms.ps1
~~~

İlk komut kaydedilmiş partiyi denetler. İkinci komut [SCL kodunun](plc/V3.scl) desteklenen bölümünü ayrı bir test verisiyle yürütür. PowerShell kontrolleri başlatma, sıfırlama, tutucu ve alarm mantığını sanal girdilerle sınar. [Ayrıntılı test ve oturum notları](TESTLER.md)

## Simülasyonun kapsamı ve sınırları

- CNC işlemi ve kalite girişleri simüle edildi. Fiziksel makine devreye alma veya kamera ile kusur tespiti yapılmadı.
- Yukarıdaki sonuçlar tamamlanmış bir testten alındı. Bitişten 25 saniye sonra bağlantı zaman aşımına uğradı. [Sıfırlama kaydı](TESTLER.md#sıfırlama)
- Tanıtım görüntüleri farklı bir çekimden seçildi. Bu oturumda PLC geri bildirimi 11. parçadan sonra kesildi. RobotStudio, tutucu ile kızak ve kontrol istasyonu arasında çarpışma uyarıları verdi. Mekanik açıklık ve arka arkaya kesintisiz parti çalışması henüz doğrulanmadı. [Çekim günlüğü](evidence/recording.log)
- Yayınlanan köprü çevrimdışı incelemeyle sınırlıdır. [RobotStudio arşivi](robotstudio/) kontrolcü yedeği içermez. Kapak temsili bir çizimdir. Uygulama ekranları ve hareketler projeden alınmıştır.
