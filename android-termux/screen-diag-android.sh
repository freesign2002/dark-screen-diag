#!/data/data/com.termux/files/usr/bin/bash
# ============================================================================
# screen-diag-android.sh
# Preliminary, READ-ONLY diagnostics for an Android phone that is powered on
# (rings, vibrates, makes sounds) but has a dark/black screen.
# This version runs on ANOTHER Android phone using Termux + an OTG cable.
#
# What it does:
#   1. Lists USB devices seen through the OTG port (normal enumeration only).
#   2. Reads USB descriptors: vendor/product IDs and interface classes, and
#      tells you whether the connected phone exposes an ADB interface
#      (meaning USB debugging is already enabled on it).
#   3. Prints a verdict separating RELIABLE findings from POSSIBLE causes.
#
# What it NEVER does:
#   - No lock screen, account, or FRP bypass. No rooting. No exploits.
#   - No flashing, no unlocking, no data extraction, no settings changes.
#   - It cannot force-enable USB debugging on the other phone; Android does
#     not allow that without the owner interacting on that phone, by design.
#
# Setup on THIS phone (the working one):
#   1. Install Termux from F-Droid (the Play Store build is outdated).
#   2. In Termux run:   pkg update && pkg install usbutils
#   3. Optional, for friendlier device names: install the "Termux:API" app
#      from F-Droid, then in Termux:  pkg install termux-api
#   4. Connect the broken phone with an OTG adapter/cable, then run:
#         bash screen-diag-android.sh
# ============================================================================

set -u

c_reset=$'\033[0m'; c_cyan=$'\033[36m'; c_green=$'\033[32m'
c_yellow=$'\033[33m'; c_red=$'\033[31m'; c_gray=$'\033[90m'

section() { printf '\n%s================================================================%s\n  %s\n%s================================================================%s\n' "$c_cyan" "$c_reset" "$1" "$c_cyan" "$c_reset"; }
ok()   { printf '  %s[OK]%s      %s\n' "$c_green" "$c_reset" "$1"; }
warn() { printf '  %s[CHECK]%s   %s\n' "$c_yellow" "$c_reset" "$1"; }
bad()  { printf '  %s[PROBLEM]%s %s\n' "$c_red" "$c_reset" "$1"; }
info() { printf '  %s[INFO]%s    %s\n' "$c_gray" "$c_reset" "$1"; }

findings=""   # reliable facts
possible=""   # hypotheses

add_finding() { findings="$findings\n    + $1"; }
add_possible() { possible="$possible\n    ? $1"; }

vendor_name() {
    case "$(printf '%s' "$1" | tr 'A-F' 'a-f')" in
        04e8) echo "Samsung" ;;
        2717) echo "Xiaomi" ;;
        18d1) echo "Google" ;;
        12d1) echo "Huawei" ;;
        22d9) echo "Oppo" ;;
        2d95) echo "Vivo" ;;
        0fce) echo "Sony" ;;
        1004) echo "LG" ;;
        22b8) echo "Motorola" ;;
        2a70) echo "OnePlus" ;;
        0e8d) echo "MediaTek-based device" ;;
        1782) echo "Spreadtrum/Unisoc-based device" ;;
        2916) echo "Android device (generic ADB VID)" ;;
        *)    echo "unknown vendor" ;;
    esac
}

section "Dark-Screen Diagnostics (read-only) - step 1 of 2: USB over OTG"

seen_any=0
seen_adb=0

# ---- Path A: sysfs scan (works on many phones without extra apps) ----------
if [ -d /sys/bus/usb/devices ]; then
    for dev in /sys/bus/usb/devices/*; do
        [ -f "$dev/idVendor" ] || continue
        vid=$(cat "$dev/idVendor" 2>/dev/null)
        pid=$(cat "$dev/idProduct" 2>/dev/null)
        [ -n "$vid" ] || continue
        # Skip the phone's own root hubs (vendor 1d6b) and empty entries
        [ "$vid" = "1d6b" ] && continue
        seen_any=1
        mfr=$(cat "$dev/manufacturer" 2>/dev/null)
        prod=$(cat "$dev/product" 2>/dev/null)
        vname=$(vendor_name "$vid")
        ok "USB device found: vendor $vid ($vname), product $pid"
        [ -n "$mfr$prod" ] && info "Descriptor strings: $mfr $prod"
        add_finding "A USB device enumerated over OTG: vendor ID $vid ($vname), product ID $pid${mfr:+, identifies as '$mfr $prod'}."
        # Look at its interfaces for an ADB interface (class ff, subclass 42, proto 01)
        devbase=$(basename "$dev")
        for intf in "$dev/$devbase":*/; do
            [ -f "$intf/bInterfaceClass" ] || continue
            ic=$(cat "$intf/bInterfaceClass" 2>/dev/null)
            isc=$(cat "$intf/bInterfaceSubClass" 2>/dev/null)
            ipr=$(cat "$intf/bInterfaceProtocol" 2>/dev/null)
            if [ "$ic" = "ff" ] && [ "$isc" = "42" ] && [ "$ipr" = "01" ]; then
                seen_adb=1
                ok "This phone exposes an ADB interface -> USB debugging appears enabled."
                add_finding "The connected phone exposes an ADB USB interface (USB debugging appears to be enabled on it)."
            fi
        done
    done
fi

# ---- Path B: Termux:API listing (nicer names, needs the Termux:API app) ----
if command -v termux-usb >/dev/null 2>&1; then
    tusb=$(termux-usb -l 2>/dev/null)
    if printf '%s' "$tusb" | grep -q '/dev/bus/usb'; then
        info "Termux:API also sees: $(printf '%s' "$tusb" | tr '\n' ' ')"
    fi
fi

# ---- Path C: lsusb if installed --------------------------------------------
if [ "$seen_any" -eq 0 ] && command -v lsusb >/dev/null 2>&1; then
    ls=$(lsusb 2>/dev/null | grep -vi '1d6b')
    if [ -n "$ls" ]; then
        seen_any=1
        printf '%s\n' "$ls" | while IFS= read -r line; do
            ok "lsusb: $line"
        done
        add_finding "lsusb sees an external USB device: $(printf '%s' "$ls" | head -n1)"
        if printf '%s' "$ls" | grep -qi '2916\|adb'; then
            seen_adb=1
            add_finding "The connected phone appears to expose an ADB interface."
        fi
    fi
fi

if [ "$seen_any" -eq 0 ]; then
    warn "No external USB device detected through OTG."
    info "Check, in this order:"
    info "  1. OTG is enabled on THIS phone (some phones have an OTG toggle in Settings)."
    info "  2. The OTG adapter and cable work (test with a USB flash drive)."
    info "  3. The broken phone's USB port is clean and not loose."
    add_finding "No external USB device was detected through the OTG connection."
fi

section "Step 2 of 2: what this phone can and cannot do next"

if [ "$seen_adb" -eq 1 ]; then
    info "Using ADB still requires the connection to be AUTHORIZED: either this"
    info "device was trusted BEFORE, or the owner can clearly see the"
    info "'Allow USB debugging?' prompt on the broken phone's screen and approve"
    info "it knowingly. With a black screen that prompt cannot be seen, so ADB"
    info "cannot be used right now. Never approve prompts you cannot see."
else
    if [ "$seen_any" -eq 1 ]; then
        warn "The phone enumerates over USB but shows no ADB interface."
        info "That usually means USB debugging was never enabled on it. No legitimate"
        info "tool can turn it on from outside; be careful with tools that claim they can."
    fi
fi

section "VERDICT - what is RELIABLE vs what is only POSSIBLE"

printf '\n  %sRELIABLE (directly observed over USB):%s' "$c_green" "$c_reset"
if [ -n "$findings" ]; then
    printf '%b\n' "$findings"
else
    printf '\n    + (nothing observed yet)'
fi

printf '\n  %sPOSSIBLE causes - software cannot prove these, a technician must:%s' "$c_yellow" "$c_reset"
if [ "$seen_any" -eq 0 ]; then
    add_possible "Nothing seen over OTG: most often OTG is disabled on this phone, the adapter/cable is charge-only, or the broken phone's USB port is damaged. A dead board is only one possibility and is NOT proven by this."
elif [ "$seen_adb" -eq 1 ]; then
    add_possible "The ADB interface was detected, but detection alone does not prove Android finished booting, and ADB cannot be used without an on-screen approval you cannot see on a black screen. The cause of the black screen stays fully open - panel, flex cable, backlight, board, or software. A technician should diagnose."
else
    add_possible "USB enumeration works (basic hardware handshake alive), but without ADB the display question stays open. The cause may still be panel, backlight, or flex cable - software cannot see those directly."
fi
printf '%b\n' "$possible"

printf '\n  %sIMPORTANT:%s\n' "$c_yellow" "$c_reset"
printf '    - This tool NEVER modifies either phone. It cannot enable USB debugging,\n'
printf '      bypass any lock, or read personal data from the other phone.\n'
printf '    - "Not detected" does NOT prove a dead motherboard.\n'
printf '\n%s================================================================%s\n  Done.\n%s================================================================%s\n\n' "$c_cyan" "$c_reset" "$c_cyan" "$c_reset"
