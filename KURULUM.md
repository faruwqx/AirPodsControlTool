# AirPods Control — Kurulum (Türkçe)

AirPods'un **ANC / Şeffaf / Uyarlanabilir / Kapalı** modlarını Windows'tan değiştirir.
**Secure Boot ve Test Mode'a dokunmaz, sürücü kurmaz.** WSL2 içindeki küçük bir Linux, her komutta
Bluetooth adaptörünü birkaç saniye ödünç alıp komutu AirPods'a gönderiyor.

## Gerekenler
- Windows 10/11 64 bit, BIOS'ta sanallaştırma açık (çoğu bilgisayarda zaten açık).
- **USB bağlı bir Intel Bluetooth adaptörü** (çoğu dizüstünde dahili Bluetooth budur).
  Kontrol: Aygıt Yöneticisi → Bluetooth → "Intel(R) Wireless Bluetooth(R)".
  AX211'de test edildi. AX200/AX201/AX210/9560 için firmware var ama denenmedi.
  MediaTek adaptörler için çekirdeği kendiniz derlemeniz gerekiyor (README). Realtek ve Broadcom desteklenmiyor.
- AirPods'un Windows'ta eşleşmiş olması (Ayarlar → Bluetooth ve cihazlar).
- Kurulum sırasında internet bağlantısı.

## Adımlar
1. **Yönetici PowerShell** açın:
   ```powershell
   wsl --install --no-distribution
   ```
   WSL zaten kuruluysa `wsl --update` çalıştırın. Ardından bilgisayarı **yeniden başlatın**.
2. Zip'i bir klasöre çıkarın ve `AirPodsControl.exe`'yi çalıştırın.
   SmartScreen uyarı verirse *Ek bilgi → Yine de çalıştır*'a tıklayın (exe imzalı değil).
3. **Set up driverless mode (WSL2)** düğmesine basın:
   - "Install WSL kernel with MediaTek/Intel support" sorusuna **Yes** deyin.
     Zip içindeki hazır çekirdek kurulur. Bu çekirdek bilgisayardaki tüm WSL dağıtımlarını (Docker dahil) etkiler.
   - Çıkan **UAC** penceresinde **Evet**'e tıklayın. Bu adımda usbipd kurulur ve yalnızca bu AirPods'un
     eşleştirme anahtarı Linux tarafına kopyalanır.
4. Kurulum bitince mod düğmelerine basın ya da kısayolları kullanın
   (`Ctrl+Alt+1` ANC, `Ctrl+Alt+2` Kapalı, `Ctrl+Alt+3` Şeffaf).

## Bilinmesi gerekenler
- Her mod değişikliğinde Bluetooth yaklaşık **10 saniye** kesilir, sonra AirPods yeniden bağlanır.
- Köprü çalışırken WSL yaklaşık **900 MB RAM** kullanır. `wsl --shutdown` komutuyla bu bellek boşalır.
- Aynı adaptöre bağlı Bluetooth fare veya klavye varsa uygulama her komuttan önce onay ister.

## Fenn notch (isteğe bağlı)
[Fenn](https://fenn.click/) yüklüyse AirPods Control her açılışta notch eklentisini kendiliğinden kurar ya da günceller (`%APPDATA%\Fenn\plugins\airpods-control`) ve gerekirse Fenn'i bir kez yeniden başlatır. Sonra Fenn'in kutucuk düzenleyicisinden **AirPods** kutucuğunu ekleyin. Ayrıntılar: `fenn-plugin/README.md`.

## Kaldırma
Uygulamada **Remove driverless mode**'a tıklayın. Linux dağıtımı ve anahtar silinir, adaptörün paylaşımı kaldırılır,
`.wslconfig` eski hâline döner.

## Lisans
Uygulama MIT lisanslıdır (orijinal proje: [leosieltief-sudo/AirPodsControlTool](https://github.com/leosieltief-sudo/AirPodsControlTool)).
Çekirdek GPL-2.0 lisanslıdır; kaynağı ve derleme betiği `wsl-kernel/` klasöründe.
İçindeki Intel firmware'i Intel lisansıyla geliyor: `wsl-kernel/LICENCE.ibt_firmware`.
