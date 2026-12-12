# Dark-Screen Diagnostics (تشخيص شاشة سوداء)

أداة تشخيص مبدئية، **للقراءة فقط**، لموبايل أندرويد شغّال (بيرنّ أو بيهتز) بس الشاشة سودا.
A preliminary, **read-only** diagnostic tool for an Android phone that is powered on (rings or vibrates) but shows a dark/black screen.

Two versions / نسختان:

| Version | Runs on | Connect the broken phone with |
|---|---|---|
| `windows/screen-diag-windows.ps1` | Windows PC | USB cable |
| `android-termux/screen-diag-android.sh` | Another Android phone (Termux) | OTG adapter + cable |

---

## شو بتعمل الأداة؟ (Arabic)

1. بتفحص إذا الموبايل العطلان ظاهر على USB (التعرّف العادي على الجهاز).
2. بتقرا معلومات أساسية **فقط إذا** كان تصحيح USB مفعّل من قبل على الموبايل العطلان **و** الجهاز اللي شبكت عليه معطي إذن من قبل.
3. بتلخّصلك النتيجة بقسمين:
   - **موثوق (RELIABLE):** شغلات شافها النظام فعلاً.
   - **ممكن (POSSIBLE):** احتمالات زي الشاشة أو الفلاتة أو الإضاءة الخلفية. البرنامج ما بيقدر يأكدها؛ الفنّي هو اللي بيأكد.

## What the tool does (English)

1. Checks whether the phone is visible over USB (normal device enumeration).
2. Reads basic info **only if** USB debugging was already enabled on the broken phone **and** this computer/phone was already authorized.
3. Separates the result into:
   - **RELIABLE:** things the system actually observed.
   - **POSSIBLE:** hypotheses like panel, flex cable, or backlight faults. Software cannot prove these; only a technician can.

## حدود مهمة / Important limits

- الأداة **ما بتغيّر أي شي** على الموبايل: لا روت، لا تخطّي قفل أو حساب أو FRP، لا فلاش، لا سحب بيانات.
- **مافي برنامج شرعي** بيقدر يفعّل تصحيح USB من برّا على موبايل مقفل. انتبه من أي أداة بتدّعي هيك.
- «الموبايل مش ظاهر» **مش دليل** إن البورد خربان: جرّب كيبل تاني وفتحة USB تانية أول شي.
- The tool never modifies the phone: no root, no lock/account/FRP bypass, no flashing, no data extraction.
- No legitimate tool can force-enable USB debugging on a locked phone. Beware tools that claim this.
- "Not detected" does NOT prove a dead motherboard: try another cable and USB port first.

---

## Windows version

1. Connect the broken phone by USB.
2. Double-click `windows/run.bat` (or run the `.ps1` with PowerShell).
3. Optional but recommended: install Google's free
   [platform-tools](https://developer.android.com/tools/releases/platform-tools)
   and put `adb.exe` next to the script, so the deep check (step 3) can run.

The script checks USB detection and driver state, looks for ADB, and if the
phone is already authorized it reads brand/model, Android version, battery,
and Android's own display state — all read-only.

## Android (Termux) version

On the **working** phone:

```bash
# 1. Install Termux from F-Droid (Play Store build is outdated)
# 2. In Termux:
pkg update && pkg install usbutils
# 3. Connect the broken phone with an OTG adapter, then:
bash screen-diag-android.sh
```

It lists what enumerates over OTG, reads USB descriptors, and tells you
whether the broken phone exposes an ADB interface (i.e. USB debugging is
already on). Full ADB conversation from phone-to-phone needs the broken
phone's screen authorization; the Windows version handles the authorized
case fully.

## License

MIT. Free to use and share.
