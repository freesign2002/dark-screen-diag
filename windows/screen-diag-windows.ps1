# ============================================================================
# screen-diag-windows.ps1
# Preliminary, READ-ONLY diagnostics for an Android phone that is powered on
# (rings, vibrates, makes sounds) but has a dark/black screen.
#
# What it does:
#   1. Checks whether Windows can see the phone over USB (normal enumeration).
#   2. Reports the driver state (working / missing driver / error).
#   3. If Android Debug Bridge (ADB) is installed AND the phone has USB
#      debugging already enabled AND this PC is already authorized, it reads
#      basic device information and battery/display state - READ ONLY.
#   4. Prints a verdict that separates RELIABLE findings from POSSIBLE causes.
#
# What it NEVER does:
#   - No lock screen, account, or FRP bypass. No rooting. No exploits.
#   - No flashing, no unlocking, no data extraction, no settings changes.
#   - It cannot force-enable USB debugging; that is impossible without the
#     phone owner's interaction on the phone itself, by design.
#
# Usage (Windows):
#   Right-click run.bat -> "Run"   (or: powershell -ExecutionPolicy Bypass -File screen-diag-windows.ps1)
# ============================================================================

$ErrorActionPreference = "Continue"

function Write-Section($title) {
    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host "  $title" -ForegroundColor Cyan
    Write-Host ("=" * 64) -ForegroundColor Cyan
}
function Write-Ok($msg)    { Write-Host "  [OK]      $msg" -ForegroundColor Green }
function Write-Warn($msg)  { Write-Host "  [CHECK]   $msg" -ForegroundColor Yellow }
function Write-Bad($msg)   { Write-Host "  [PROBLEM] $msg" -ForegroundColor Red }
function Write-Info($msg)  { Write-Host "  [INFO]    $msg" -ForegroundColor Gray }

$findings   = New-Object System.Collections.Generic.List[string]  # reliable facts
$possible   = New-Object System.Collections.Generic.List[string]  # hypotheses, not facts
$adbState   = $null
$adbSerial  = $null
$phoneSeen  = $false
$driverBad  = $false

Write-Section "Dark-Screen Diagnostics (read-only) - step 1 of 3: USB detection"

# ---- 1. Look for the phone among present USB devices -----------------------
$keywords = 'adb|android|composite|mtp|phone|galaxy|redmi|pixel|nexus|huawei|honor|oppo|vivo|xiaomi|poco|samsung|oneplus|realme|infinix|tecno|motorola|nokia|sony|lg |zte'
try {
    $usb = Get-CimInstance Win32_PnPEntity -ErrorAction Stop |
        Where-Object { $_.PNPDeviceID -like 'USB*' }
} catch {
    $usb = Get-WmiObject Win32_PnPEntity |
        Where-Object { $_.PNPDeviceID -like 'USB*' }
}

$matchesUsb = $usb | Where-Object { $_.Name -match $keywords }

if ($matchesUsb) {
    foreach ($d in $matchesUsb) {
        $phoneSeen = $true
        $code = $d.ConfigManagerErrorCode
        switch ($code) {
            0  { Write-Ok "$($d.Name)"; $findings.Add("Windows sees the phone over USB: $($d.Name)") }
            28 { Write-Bad "$($d.Name)  --> driver missing (code 28)"; $driverBad = $true
                 $findings.Add("Phone detected but its USB driver is missing (code 28): $($d.Name)") }
            default { Write-Warn "$($d.Name)  --> driver status code $code, status $($d.Status)"
                 $findings.Add("Phone detected with driver status code ${code}: $($d.Name)") }
        }
    }
} else {
    Write-Warn "No phone-like USB device found by name."
    Write-Info "Listing all present USB devices so you can look for your phone:"
    if ($usb) {
        foreach ($d in $usb) { Write-Host "      - $($d.Name)" -ForegroundColor Gray }
        $findings.Add("No device with a phone-like name was found among USB devices.")
    } else {
        Write-Bad "Could not enumerate USB devices at all (permission or WMI problem)."
        $findings.Add("USB enumeration failed on this PC.")
    }
}

Write-Section "Step 2 of 3: ADB (Android Debug Bridge) check"

# ---- 2. Find adb.exe --------------------------------------------------------
$adbExe = $null
$cmd = Get-Command adb.exe -ErrorAction SilentlyContinue
if ($cmd) { $adbExe = $cmd.Source }
if (-not $adbExe) {
    $candidates = @(
        "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
        "$env:USERPROFILE\platform-tools\adb.exe",
        "$env:USERPROFILE\Downloads\platform-tools\adb.exe",
        "$PSScriptRoot\platform-tools\adb.exe",
        "$PSScriptRoot\adb.exe",
        "C:\platform-tools\adb.exe"
    )
    foreach ($c in $candidates) { if (Test-Path $c) { $adbExe = $c; break } }
}

if (-not $adbExe) {
    Write-Warn "ADB (platform-tools) is not installed on this PC."
    Write-Info "It is free from Google: https://developer.android.com/tools/releases/platform-tools"
    Write-Info "Download, unzip, then put this script next to adb.exe and run it again."
    $findings.Add("ADB not installed on this PC; deep check skipped.")
} else {
    Write-Ok "ADB found: $adbExe"
    $findings.Add("ADB is installed: $adbExe")

    & $adbExe start-server 2>&1 | Out-Null
    $devicesOut = & $adbExe devices -l 2>&1 | Out-String

    $lines = $devicesOut -split "`r?`n" | Where-Object { $_ -match '\t' }
    if (-not $lines -or $lines.Count -eq 0) {
        Write-Warn "ADB server is running but reports no devices."
        $findings.Add("ADB reports no connected devices.")
    } else {
        foreach ($line in $lines) {
            $parts  = $line -split '\s+'
            $serial = $parts[0]
            $state  = $parts[1]
            switch ($state) {
                "device" {
                    Write-Ok "Phone connected and ADB is authorized: $serial"
                    $adbState = "authorized"; $adbSerial = $serial
                    $findings.Add("ADB connection authorized for device $serial (USB debugging was already enabled and this PC was already trusted).")
                }
                "unauthorized" {
                    Write-Warn "Phone connected but ADB is NOT authorized yet ($serial)."
                    Write-Info "Android is asking on the phone's screen whether to trust this PC."
                    Write-Info "With a black screen that prompt cannot be seen, so ADB cannot be"
                    Write-Info "used from this PC right now. Never approve prompts you cannot see."
                    Write-Info "ADB works only if this PC was trusted BEFORE, or once the screen"
                    Write-Info "works again and the owner can see and knowingly approve the prompt."
                    $adbState = "unauthorized"
                    $findings.Add("Phone detected by ADB, waiting for an on-screen authorization that cannot be seen with a black screen.")
                }
                "offline" {
                    Write-Warn "Phone shows as OFFLINE ($serial). Unplug, wait 5 seconds, plug back in."
                    $adbState = "offline"
                    $findings.Add("ADB sees the phone but it is offline (unstable connection).")
                }
                default {
                    Write-Info "ADB entry: $line"
                    $findings.Add("ADB entry in state '$state' for $serial.")
                }
            }
        }
    }
}

# ---- 3. If authorized, read basic info (READ ONLY) --------------------------
Write-Section "Step 3 of 3: device information (only if ADB is authorized)"

if ($adbState -eq "authorized" -and $adbSerial) {
    function Get-Prop($prop) {
        (& $adbExe -s $adbSerial shell getprop $prop 2>&1 | Out-String).Trim()
    }
    $brand   = Get-Prop "ro.product.brand"
    $model   = Get-Prop "ro.product.model"
    $devname = Get-Prop "ro.product.device"
    $android = Get-Prop "ro.build.version.release"
    $sdk     = Get-Prop "ro.build.version.sdk"
    $patch   = Get-Prop "ro.build.version.security_patch"

    Write-Ok "Brand: $brand   Model: $model   (device: $devname)"
    Write-Ok "Android $android (SDK $sdk), security patch: $patch"
    $findings.Add("Identified device: $brand $model, Android $android, patch $patch.")

    # Battery
    $batt = & $adbExe -s $adbSerial shell dumpsys battery 2>&1 | Out-String
    $level  = ([regex]'level:\s*(\d+)').Match($batt).Groups[1].Value
    $bstat  = ([regex]'status:\s*(\d+)').Match($batt).Groups[1].Value
    $statMap = @{ "1"="unknown"; "2"="charging"; "3"="discharging"; "4"="not charging"; "5"="full" }
    $bstatTxt = $statMap[$bstat]; if (-not $bstatTxt) { $bstatTxt = "code $bstat" }
    if ($level) {
        Write-Ok "Battery: $level%, $bstatTxt"
        $findings.Add("Battery reports $level%, state: $bstatTxt (the phone's power management is alive).")
    }

    # Display state (what Android itself thinks the screen is doing)
    $disp = & $adbExe -s $adbSerial shell dumpsys display 2>&1 | Out-String
    $mstate = ([regex]'mState=([A-Z_]+)').Match($disp).Groups[1].Value
    if ($mstate) {
        Write-Ok "Android display state: $mstate"
        $findings.Add("Android's display manager reports state: $mstate.")
        if ($mstate -match 'ON|DOZE') {
            $possible.Add("Android THINKS the screen is on ($mstate) but you see nothing. This pattern fits a hardware display fault: panel, flex cable, backlight, or display power circuit. Software cannot tell them apart.")
        }
    }

    # Touch input alive?
    $indev = & $adbExe -s $adbSerial shell cat /proc/bus/input/devices 2>&1 | Out-String
    if ($indev -match 'touch|ts_input|synaptics|goodix|fts|sec_touch|himax|ilitek|focaltech') {
        Write-Ok "A touch controller is registered in the system."
        $findings.Add("A touchscreen controller is registered (input subsystem alive).")
    }

    Write-Info "Everything above was read-only. Nothing on the phone was changed."
} else {
    Write-Info "Skipped: ADB is not authorized on this PC, so device details cannot be read."
    Write-Info "(That is normal Android security, not a fault.)"
}

# ---- Verdict ----------------------------------------------------------------
Write-Section "VERDICT - what is RELIABLE vs what is only POSSIBLE"

Write-Host ""
Write-Host "  RELIABLE (directly observed by Windows/ADB):" -ForegroundColor Green
foreach ($f in $findings) { Write-Host "    + $f" -ForegroundColor Green }

Write-Host ""
Write-Host "  POSSIBLE causes - software cannot prove these, a technician must:" -ForegroundColor Yellow
if ($possible.Count -eq 0) {
    if (-not $phoneSeen) {
        $possible.Add("Phone not seen over USB: could be cable/charge-only cable, dirty or damaged USB port, USB host problem on the PC, or a deeper board issue. Try another cable and another USB port first - those are the most common causes.")
    } elseif ($adbState -eq $null -and -not $adbExe) {
        $possible.Add("USB works but ADB was not installed, so the display question is still open. Install platform-tools and run again.")
    } elseif ($adbState -eq "unauthorized") {
        $possible.Add("ADB detected the phone, but detection alone does not prove Android finished booting, and ADB cannot be used without an on-screen approval you cannot see on a black screen. The cause of the black screen stays fully open - panel, flex cable, backlight, board, or software. A technician should diagnose.")
    } elseif ($adbState -eq "offline") {
        $possible.Add("Unstable USB link: try another cable/port before assuming any hardware fault.")
    } else {
        $possible.Add("No strong display-fault signal found from what software can see. The cause may still be hardware (panel, backlight, flex cable) - software cannot see those directly.")
    }
}
foreach ($p in $possible) { Write-Host "    ? $p" -ForegroundColor Yellow }

Write-Host ""
Write-Host "  IMPORTANT:" -ForegroundColor Magenta
Write-Host "    - This tool NEVER modifies the phone. It cannot enable USB debugging," -ForegroundColor Magenta
Write-Host "      bypass any lock, or read personal data. No tool can legitimately do" -ForegroundColor Magenta
Write-Host "      that on a locked phone - be careful with tools that claim otherwise." -ForegroundColor Magenta
Write-Host "    - 'Phone not detected' does NOT prove a dead motherboard." -ForegroundColor Magenta
Write-Host ""
Write-Host ("=" * 64) -ForegroundColor Cyan
Write-Host "  Done. You can close this window." -ForegroundColor Cyan
Write-Host ("=" * 64) -ForegroundColor Cyan
Write-Host ""
Read-Host "Press Enter to exit"
