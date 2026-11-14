# Contributing / Как помочь

Thanks for your interest! The most valuable help right now is **testing on hardware we have not seen yet.**

## 1. Report your setup (no code needed)
Open an issue with the **"Device report"** template: your Bluetooth adapter (chip), AirPods model, Windows version and
whether modes switched. Even "it did not work" helps — that is how the compatibility list grows.

## 2. Report a bug
Use the **"Bug report"** template. Please attach the latest log from `%LOCALAPPDATA%\AirPodsControl\logs`.
Replace your AirPods Bluetooth address (XX:XX:XX:XX:XX:XX) before posting.

## 3. Code
1. Fork, create a branch from `main`.
2. Build and test: `./build.ps1` (runs C# and Python tests). `./build.ps1 -NoKernel` if you do not have the kernel.
3. Keep changes focused; one topic per pull request.
4. Do not commit firmware, kernel images (`*.vhdx`, `bzImage`), personal MAC addresses or build output.
5. Do not add code that requires Windows Test Mode, disabling Secure Boot or replacing system Bluetooth drivers —
   working without them is the point of this project.
6. Do not claim something was tested on real AirPods unless you actually tested it.

Small fixes of README/translations are welcome without discussion; for larger changes open an issue first.

---

**По-русски:** самое полезное — проверить программу на своём адаптере и AirPods и написать результат через шаблон
«Device report». Баги — через «Bug report» с логом. Код — форк, ветка, `./build.ps1`, один PR — одна тема.
