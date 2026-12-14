# RobotStudio · M6_WinCC

[İstasyon arşivini indir](M6-Station.zip) · [Kontrolcü ağacı](../media/controller.jpg) · [RAPID modülleri](../rapid/) · [Ana sayfa](../README.md)

![Sanal hücre](../media/cell.jpg)

Arşiv, RobotStudio 2026 projesinin inceleme kopyasıdır. Aynı klasör yapısında çıkarın. **M6/Station** altında istasyon tanımı ile sekiz veri dosyası, **M6/User Files** altında 18 adet proje kütüphanesi bulunur.

| Grup | Kütüphaneler |
|---|---|
| CNC04 | Cabinet, Door, JawFixed, JawMoving, Rails, Shuttle, Spindle |
| Besleme ve çıkış | CV01, Outfeed04 |
| Kalite ve parçalar | QC05_Vision, RAW, OK, NOK, Samples |
| Hücre ve durum göstergeleri | Deck4, PP_IndustrialCell, BeaconGo, BeaconWait |

## İnceleme sırası

1. [İstasyon ekranında](../media/station.jpg) giriş bandını, CNC kızağını ve çıkışları bulun.
2. [Hedefler](../rapid/PickPlaceTargets.modx) ile [taşıma prosedürünü](../rapid/PickPlaceControl.modx#L383-L410) karşılaştırın.
3. [Hareketin videosunu](../media/SSRoboticCell-Demo.mp4) ve [sayım kaydını](../evidence/batch.csv) inceleyin.

## Bağımlılıklar

Yerel yollar değiştirildi ve sanal kontrolcü kimliği temizlendi. ABB_Smart_Gripper_Servo_Fingers.rslib, ABB sanal kontrolcü sistemi ve Siemens çalışma ortamı dağıtıma dahil değildir. Tam istasyonu yeniden kurmak için uygun ABB bileşenlerini kendi kurulumunuzdan edinmeniz ve kontrolcü bağlantısını yeniden yapılandırmanız gerekir. Arşiv bir Pack & Go yedeği değildir.

ZIP bütünlüğü, istasyon XML yapısı ve proje kütüphaneleri kontrol edildi. Düzenlenmiş kopyanın başka bir RobotStudio kurulumunda açılışı doğrulanmadı.
