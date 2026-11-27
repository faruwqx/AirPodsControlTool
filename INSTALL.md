# AirPods Control — Installation (English)

Switches AirPods **ANC / Transparency / Adaptive / Off** from Windows.
**No Test Mode, no Secure Boot change, no driver.** For each command a tiny Linux in WSL2 borrows the
Bluetooth adapter for a few seconds and sends the command to the AirPods.

## Requirements
- Windows 10/11 x64 with virtualization enabled in the BIOS (on by default on most PCs).
- **An Intel or Realtek Bluetooth adapter connected over USB** (most laptops' built-in Bluetooth is one).
  Check: Device Manager → Bluetooth → "Intel(R) Wireless Bluetooth(R)" or "Realtek Bluetooth Adapter".
  Tested on Intel AX211. Firmware for other Intel cards (AX200/AX201/AX210/9560) and for Realtek chips
  (e.g. RTL8852CE) is included but untested.
  MediaTek adapters need a self-built kernel (see README). Broadcom is not supported.
- AirPods paired with Windows (Settings → Bluetooth & devices).
- Internet access during setup.

## Steps
1. Open an **administrator PowerShell**:
   ```powershell
   wsl --install --no-distribution
   ```
   If WSL is already installed, run `wsl --update` instead. Then **restart** the PC.
2. Unzip the release and run `AirPodsControl.exe`.
   If SmartScreen warns, click *More info → Run anyway* (the exe is not code-signed).
3. Click **Set up driverless mode (WSL2)**:
   - Answer **Yes** to "Install WSL kernel with MediaTek/Intel support".
     The kernel bundled in the zip is installed. It applies to every WSL distribution on the PC (Docker too).
   - Click **Yes** on the **UAC** prompt. This installs usbipd and copies the pairing key of these AirPods only
     into the Linux side.
4. When setup finishes, use the mode buttons or the hotkeys
   (`Ctrl+Alt+1` ANC, `Ctrl+Alt+2` Off, `Ctrl+Alt+3` Transparency).

## Good to know
- Each mode switch pauses Bluetooth for about **10 seconds**, then the AirPods reconnect.
- While the bridge is active WSL uses about **900 MB of RAM**. `wsl --shutdown` frees it.
- If a Bluetooth mouse or keyboard uses the same adapter, the app asks before every command.

## Fenn notch (optional)
If [Fenn](https://fenn.click/) is installed, AirPods Control installs its notch plugin by itself every time it starts (`%APPDATA%\Fenn\plugins\airpods-control`) and restarts Fenn once after an install or update. Then add the **AirPods** tile in Fenn's tile editor. See `fenn-plugin/README.md`.

## Uninstall
Click **Remove driverless mode** in the app. It deletes the Linux distribution and the key, un-shares the adapter
and restores `.wslconfig`.

## Licences
The app is MIT-licensed (original project: [leosieltief-sudo/AirPodsControlTool](https://github.com/leosieltief-sudo/AirPodsControlTool)).
The kernel is GPL-2.0; its source and build script are in `wsl-kernel/`.
The Intel firmware inside it comes under Intel's licence: `wsl-kernel/LICENCE.ibt_firmware`.
