# SSRoboticCell test kayıtları

[Ana sayfa](README.md) · [Parça sonuçları](evidence/batch.csv) · [Çevrim günlüğü](evidence/session.log) · [Çekim günlüğü](evidence/recording.log)

## 30 parçalık üretim çevrimi

14 Aralık 2026 tarihinde, yerel saatle 04:59:15’te başlatma isteği kabul edildi. PLC saat 05:11:10’da parti toplamını doğruladı.

| Ölçüm | Sonuç |
|---|---|
| Toplam süre | 715 saniye |
| Parça başına ortalama | 23,8 saniye |
| Sağlam parça (OK) | 25 |
| Hatalı parça (NOK) | 5. Hatalı parçaların sıra numaraları 4, 9, 15, 22 ve 28. |
| Bitiş anı | Durum 40, hata kodu 0, bağlantı etkin, toplam 30 |
| Başlatma isteğinin köprü tarafından okunması ile RAPID tarafından kabulü arasındaki süre | 405 milisaniye |

405 milisaniyelik ölçüm, operatörün düğmeye basmasıyla köprünün isteği okuması arasında geçen süreyi kapsamaz. Toplam süreye simüle edilen CNC işlemi dahildir. Beş hatalı parça test senaryosunda tanımlanmıştır.

## PLC durum kodları

| Kod | Operatörün gördüğü durum | Açıklama |
|---|---|---|
| 00 | Bekle | Başlatma koşullarının sağlanması bekleniyor. |
| 10 | Hazır | Yeni bir başlatma isteği kabul edilebilir. |
| 20 | Onay bekliyor | İstek alındı, robotun çalışma onayı bekleniyor. |
| 30 | Çalışıyor | Robot çevrimi yürütüyor. |
| 40 | Bitti | Bitiş sinyali geldi ve sayaç toplamı 30 olarak doğrulandı. |
| 90 | Arıza | Arıza nedeni giderildikten sonra operatörün sıfırlama komutu gerekiyor. |

[PLC programı](plc/V3.scl) · [Alarm açıklamaları](bridge/alarms.json) · [Operatör ekranı](media/wincc.jpg)

## Sıfırlama

PLC’nin bitiş onayından 25 saniye sonra, saat 05:11:35’te Open Pipe bağlantısı zaman aşımına uğradı. Sonucu ekranda tutan işlem sonlandı. Bu olaydan sonra yalnızca sıfırlamaya izin veren bir kurtarma adımı ekledim.

Robot başlangıç konumunda durmuşken tamamlanan parti doğrulandı. Yeni çevrim başlatılmadan bağlantı yeniden kuruldu. Saat 05:15:07’de operatörün sıfırlama komutuyla PLC bekleme durumuna döndü. Paneldeki sıfırlama komutu çalışan robotu durdurmaz.

Test düzeninde her sanal kontrolcü oturumu için tek parti çalıştırıldı. Kesintisiz ve gözetimsiz art arda üretim henüz doğrulanmadı.

## Çevrimdışı kontroller

Depo kökünde Python 3 ve PowerShell 7 ile aşağıdaki komutları çalıştırabilirsiniz. Bu beş kontrol ABB veya Siemens kurulumu gerektirmez.

~~~sh
python evidence/check.py
python plc/Replay.py
pwsh -NoProfile -File bridge/Mock.ps1
pwsh -NoProfile -File bridge/VerifyGrip.ps1
pwsh -NoProfile -File bridge/TestAlarms.ps1
~~~

| Dosya | Denetlenen davranış |
|---|---|
| [check.py](evidence/check.py) | Her parçanın kalite sayaçları ve PLC toplamı, aynı zamana ait günlük satırıyla eşleşiyor mu? |
| [Replay.py](plc/Replay.py) | SCL kodunun desteklenen bölümü ayrı test verisiyle yürütüldüğünde beklenen durumlara geçiyor mu? |
| [Mock.ps1](bridge/Mock.ps1) | Tek başlatma isteği tek çevrim oluşturuyor mu? Sıfırlama ve geçersiz istek kontrolleri çalışıyor mu? |
| [VerifyGrip.ps1](bridge/VerifyGrip.ps1) | Geçici tutucu sinyalleri ile kalıcı arızalar ayırt ediliyor mu? |
| [TestAlarms.ps1](bridge/TestAlarms.ps1) | Alarm kodları, bağlantı kaybı ve zaman aşımı doğru açıklamalara karşılık geliyor mu? |

[Etiket tablosunda](plc/Tags.csv) ilk sütun değişken adını, ikinci sütun veri türünü, son sütun değeri yazan bileşeni gösterir. [Parti kaydında](evidence/batch.csv) sütunlar sırasıyla parça numarası, kalite sonucu, sağlam parça sayısı, hatalı parça sayısı, PLC toplamı ve yerel okuma saatidir.

## Tanıtım videosunun çekimi

![RobotStudio hücresinin iç görünümü](media/pick.jpg)

Görüntüler ayrı bir oturumda çekildi. İlk istek zaman aşımına uğradığı için RAPID başlamadı. İkinci istek 05:29:02’de kabul edildi. Saat 05:33:44’te Open Pipe bağlantısı kesildiğinde PLC’ye 9 sağlam ve 2 hatalı parça ulaşmıştı. Sanal kontrolcü bağımsız çalışmayı sürdürdü. Bu oturumda uçtan uca haberleşme testi tamamlanamadı.

RobotStudio, tutucu parmağı (UpFinger) ile CNC kızağı (CNC04_Shuttle) ve kontrol istasyonu (QC05_Vision) arasında çarpışma uyarıları verdi. İç görünümü kaydetmek için dış çerçeve geçici olarak gizlendi ve ardından yeniden gösterildi. Mekanik açıklık kontrolü henüz tamamlanmadı.

[İstasyon arşivi ve gerekli bileşenler](robotstudio/) · [Robot hareketleri](rapid/PickPlaceControl.modx)
