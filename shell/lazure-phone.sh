#!/usr/bin/env bash
set -u
BUS=(busctl --user)
SVC=org.kde.kdeconnect
prop() {
  "${BUS[@]}" get-property "$SVC" "/modules/kdeconnect/devices/$1$2" "$3" "$4" 2>/dev/null | sed -E 's/^[a-z]+ //; s/^"(.*)"$/\1/'
}
tether_line() { [ -n "${TETHER_HELPER:-}" ] && command -v python3 >/dev/null && python3 -I "$TETHER_HELPER" 2>/dev/null; }
tether_up() { tether_line | awk -F'\t' '$3 == "1" { ok = 1 } END { exit !ok }'; }
first() { if tether_up; then echo tether; else kdeconnect-cli -a --id-only 2>/dev/null | head -n1; fi; }
dev() { local d="${1:-}"; [ -z "$d" ] || [ "$d" = "-" ] && d=$(first); [ -n "$d" ] || { notify-send -a "Phone" "Phone" "No phone connected" 2>/dev/null; exit 1; }; echo "$d"; }
unsupported() { notify-send -a "Phone" "iPhone" "$1" 2>/dev/null; exit 1; }

case "${1:-status}" in
  status)
    tl=$(tether_line)
    [ -n "$tl" ] && echo "$tl"
    command -v kdeconnect-cli >/dev/null || { [ -n "$tl" ] || echo "missing"; exit 0; }
    kdeconnect-cli -l --id-name-only 2>/dev/null | while read -r id name; do
      [ -n "$id" ] || continue
      reach=$(prop "$id" "" org.kde.kdeconnect.device isReachable)
      typ=$(prop "$id" "" org.kde.kdeconnect.device type)
      ch=$(prop "$id" /battery org.kde.kdeconnect.device.battery charge)
      chg=$(prop "$id" /battery org.kde.kdeconnect.device.battery isCharging)
      net=$(prop "$id" /connectivity_report org.kde.kdeconnect.device.connectivity_report cellularNetworkType)
      sig=$(prop "$id" /connectivity_report org.kde.kdeconnect.device.connectivity_report cellularNetworkStrength)
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\tkdeconnect\n' "$id" "$name" "$([ "$reach" = true ] && echo 1 || echo 0)" "${ch:--1}" \
        "$([ "$chg" = true ] && echo 1 || echo 0)" "${net:-}" "${sig:--1}" "${typ:-smartphone}"
    done ;;
  ring) d=$(dev "${2:-}"); [ "$d" = tether ] && unsupported "Ringing an iPhone isn't supported"; kdeconnect-cli --ring -d "$d" ;;
  ping) d=$(dev "${2:-}"); [ "$d" = tether ] && unsupported "Ping isn't supported on iPhone"; kdeconnect-cli --ping -d "$d" ;;
  share)
    d=$(dev "${2:-}"); shift 2 2>/dev/null || shift $#
    n=0
    for f in "$@"; do
      if [ "$d" = tether ]; then tether send "$f" && n=$((n + 1))
      else kdeconnect-cli --share "$f" -d "$d" && n=$((n + 1)); fi
    done
    notify-send -a "Phone" "Phone" "Sent $n item(s) to your phone" 2>/dev/null ;;
  clip)
    d=$(dev "${2:-}")
    if [ "$d" = tether ]; then tether share && notify-send -a "Phone" "iPhone" "Clipboard sent to your iPhone" 2>/dev/null; exit; fi
    t=$(wl-paste --no-newline 2>/dev/null)
    [ -n "$t" ] && kdeconnect-cli --share-text "$t" -d "$d" && notify-send -a "Phone" "Phone" "Clipboard sent to your phone" 2>/dev/null ;;
  browse)
    d=$(dev "${2:-}")
    [ "$d" = tether ] && unsupported "Browsing iPhone files isn't supported – use Send File or the Tether app"
    "${BUS[@]}" call "$SVC" "/modules/kdeconnect/devices/$d/sftp" org.kde.kdeconnect.device.sftp mountAndWait >/dev/null 2>&1
    mp=$("${BUS[@]}" call "$SVC" "/modules/kdeconnect/devices/$d/sftp" org.kde.kdeconnect.device.sftp mountPoint 2>/dev/null | sed -E 's/^s "(.*)"$/\1/')
    if [ -n "$mp" ] && [ -d "$mp" ]; then
      [ -d "$mp/storage/emulated/0" ] && mp="$mp/storage/emulated/0"
      echo "$mp"; lazure-files "$mp" >/dev/null 2>&1 &
    else notify-send -a "Phone" "Phone" "Could not open the phone's files (allow file access in the KDE Connect app)" 2>/dev/null; exit 1; fi ;;
  pair)
    if command -v tether-gtk >/dev/null; then tether-gtk >/dev/null 2>&1 & exit 0; fi
    (kdeconnect-app || kdeconnect-settings || kcmshell6 kcm_kdeconnect) >/dev/null 2>&1 & ;;
  *) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
