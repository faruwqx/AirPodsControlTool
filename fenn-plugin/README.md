# AirPods Control — Fenn plugin

A [Fenn](https://fenn.click/) notch tile for AirPods Control: battery rings (left / right / case) and
ANC / Transparency / Adaptive / Off buttons. Battery comes from BLE advertisements (no Bluetooth interruption);
mode buttons use the WSL bridge (`airpodsctl bridge-mode`, ~10 s Bluetooth pause).
Turkish labels are used automatically on Turkish Windows. Hotkey: `Ctrl+Alt+A` opens the page.

## Install
1. Set up AirPods Control first (driverless mode must work in the app).
2. Start AirPods Control: when Fenn is installed, the app copies this folder to `%APPDATA%\Fenn\plugins\airpods-control`
   by itself on every start and restarts Fenn once after an install or update.
   (Manual install: copy the folder there and restart Fenn.)
3. Add the **AirPods** tile in Fenn's tile editor.

The plugin finds `airpodsctl.exe` in this order: `AIRPODSCTL` environment variable, an `airpodsctl.path` file next to
`plugin.ps1` (first line = full path), the plugin folder, `%USERPROFILE%\AirPodsControl\`, then `PATH`.

## Kurulum (Türkçe)
1. Önce AirPods Control'ü kurun (uygulamada mod değiştirme çalışıyor olmalı).
2. AirPods Control'ü açın: Fenn yüklüyse uygulama bu klasörü her açılışta `%APPDATA%\Fenn\plugins\airpods-control` içine
   kendisi kopyalar ve kurulum ya da güncellemeden sonra Fenn'i bir kez yeniden başlatır.
   (Elle kurmak için klasörü oraya kopyalayıp Fenn'i yeniden başlatın.)
3. Fenn'in kutucuk düzenleyicisinden **AirPods** kutucuğunu ekleyin.

`airpodsctl.exe` başka bir klasördeyse, `plugin.ps1`'in yanına tek satırında tam yolu yazan bir `airpodsctl.path` dosyası koyun.
