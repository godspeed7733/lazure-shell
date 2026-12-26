#!/usr/bin/env bash
set -u
G=8
RUN="${XDG_RUNTIME_DIR:-/tmp}/lazure-arrange"; mkdir -p "$RUN"
JQ_DEFS='
def usable($m):
  ($m.scale // 1) as $s
  | (if (($m.transform // 0) % 2) == 1 then [($m.height / $s), ($m.width / $s)] else [($m.width / $s), ($m.height / $s)] end) as $wh
  | ($m.reserved // [0,0,0,0]) as $r
  | {x: ($m.x + $r[0]), y: ($m.y + $r[1]), w: ($wh[0] - $r[0] - $r[2]), h: ($wh[1] - $r[1] - $r[3])};
def bar: if ((.tags // []) | index("titlebar")) then 30 else 0 end;
def fs: (.fullscreen // 0) | if type == "boolean" then (if . then 1 else 0 end) else . end;
'
near() { local d=$(( $1 - $2 )); [ "${d#-}" -le "${3:-6}" ]; }
mode() { [ "$(cat "$HOME/.local/state/lazure-settings/layout" 2>/dev/null)" = tiling ] && echo tiling || echo float; }

info() {
  local a="$1"
  jq -r --arg a "$a" --argjson mons "$(hyprctl monitors -j)" "$JQ_DEFS"'
    [ .[] | select(.address == $a and .mapped and fs == 0) ][0] // empty
    | . as $c | ([ $mons[] | select(.id == $c.monitor) ][0] // $mons[0]) as $m | usable($m) as $u
    | "\($c.address) \($c.at[0]) \($c.at[1] - ($c | bar)) \($c.size[0]) \($c.size[1] + ($c | bar)) \($u.x|floor) \($u.y|floor) \($u.w|floor) \($u.h|floor) \($c.floating) \($c | bar)"
  ' <<<"$(hyprctl clients -j)"
}

place() {
  local a="$1" x="$2" y="$3" w="$4" h="$5" cur
  cur="$(info "$a")"; [ -n "$cur" ] || return 0
  set -- $cur
  local b="${11}"; local x0="$2" y0=$(($3 + b)) w0="$4" h0=$(($5 - b))
  y=$((y + b)); h=$((h - b))
  date +%s%3N > "$RUN/last"
  local lock="$RUN/lock-${a#0x}"
  if ! mkdir "$lock" 2>/dev/null; then
    if [ $(( $(date +%s) - $(stat -c %Y "$lock" 2>/dev/null || echo 0) )) -lt 2 ]; then return 0; fi
    rmdir "$lock" 2>/dev/null; mkdir "$lock" 2>/dev/null
  fi
  if [ "${LAZURE_ARRANGE_ANIM:-1}" = 1 ] && [ $(( (x - x0) * (x - x0) + (y - y0) * (y - y0) + (w - w0) * (w - w0) + (h - h0) * (h - h0) )) -gt 400 ]; then
    local rad
    rad="$(hyprctl getoption decoration:rounding -j 2>/dev/null | jq -r '(.int // 0) / 1.5287 | round' 2>/dev/null)"
    if [ -n "${COLLECT:-}" ]; then echo "$a $x0 $y0 $w0 $h0 $x $y $w $h ${rad:-0};"
    else lazure-ipc arrange morph "$a" "$x0" "$y0" "$w0" "$h0" "$x" "$y" "$w" "$h" "${rad:-0}"; fi
    rmdir "$lock" 2>/dev/null
    date +%s%3N > "$RUN/last"
    return 0
  fi
  hyprctl --batch "dispatch setprop address:$a no_anim 1 ; dispatch resizewindowpixel exact $w $h,address:$a ; dispatch movewindowpixel exact $x $y,address:$a" >/dev/null
  local n k
  for k in 1 2 3; do
    sleep 0.04
    n="$(info "$a")"; [ -n "$n" ] || break
    set -- $n
    if [ "$4" = "$w" ] && [ "$5" = $((h + b)) ] && [ "$2" = "$x" ] && [ "$3" = $((y - b)) ]; then break; fi
    hyprctl --batch "dispatch resizewindowpixel exact $w $h,address:$a ; dispatch movewindowpixel exact $x $y,address:$a" >/dev/null 2>&1
  done
  ( sleep 0.3; hyprctl dispatch setprop "address:$a" no_anim 0 >/dev/null 2>&1 ) &
  rmdir "$lock" 2>/dev/null
  date +%s%3N > "$RUN/last"
}

tile() {
  [ -e "$st" ] && printf '%s\n%s %s %s %s\n' "$(head -n1 "$st")" "$2" "$3" "$4" "$5" > "$st"
  place "$@"
}

back() {
  local bx="$2" by="$3" bw="$4" bh="$5"
  [ "$bw" -gt "$fw" ] && bw="$fw"; [ "$bh" -gt "$fh" ] && bh="$fh"
  [ "$bx" -lt "$lx" ] && bx="$lx"; [ $((bx + bw)) -gt $((lx + fw)) ] && bx=$((lx + fw - bw))
  [ "$by" -lt "$ty" ] && by="$ty"; [ $((by + bh)) -gt $((ty + fh)) ] && by=$((ty + fh - bh))
  place "$1" "$bx" "$by" "$bw" "$bh"
}

arrange() {
  local act="$1" a="${2:-}" i
  [ -n "$a" ] || a="$(hyprctl activewindow -j | jq -r '.address // empty')"
  [ -n "$a" ] || return 0
  i="$(info "$a")"; [ -n "$i" ] || return 0
  set -- $i
  local x="$2" y="$3" w="$4" h="$5" ux="$6" uy="$7" uw="$8" uh="$9" fl="${10}"
  if [ "$fl" != true ]; then
    [ "$(mode)" = float ] || return 0
    hyprctl dispatch setfloating "address:$a" >/dev/null
  fi
  local st="$RUN/${a#0x}"
  if [ -e "$st" ]; then
    set -- $(sed -n 2p "$st")
    if [ $# -lt 4 ] || ! { near "$x" "$1" && near "$y" "$2" && near "$w" "$3" 32 && near "$h" "$4" 32; }; then rm -f "$st"; fi
  fi
  if [ "$act" != restore ] && [ ! -e "$st" ]; then echo "$x $y $w $h" > "$st"; fi
  local hw=$(( (uw - 3 * G) / 2 )) hh=$(( (uh - 3 * G) / 2 ))
  local lx=$((ux + G)) rx=$((ux + 2 * G + hw)) ty=$((uy + G)) by=$((uy + 2 * G + hh))
  local fw=$((uw - 2 * G)) fh=$((uh - 2 * G))
  case "$act" in
    left)   tile "$a" "$lx" "$ty" "$hw" "$fh" ;;
    right)  tile "$a" "$rx" "$ty" "$hw" "$fh" ;;
    top)    tile "$a" "$lx" "$ty" "$fw" "$hh" ;;
    bottom) tile "$a" "$lx" "$by" "$fw" "$hh" ;;
    tl)     tile "$a" "$lx" "$ty" "$hw" "$hh" ;;
    tr)     tile "$a" "$rx" "$ty" "$hw" "$hh" ;;
    bl)     tile "$a" "$lx" "$by" "$hw" "$hh" ;;
    br)     tile "$a" "$rx" "$by" "$hw" "$hh" ;;
    fill)   tile "$a" "$lx" "$ty" "$fw" "$fh" ;;
    center)
      local cw="$w" ch="$h"
      [ "$cw" -gt "$fw" ] && cw="$fw"; [ "$ch" -gt "$fh" ] && ch="$fh"
      place "$a" "$((ux + (uw - cw) / 2))" "$((uy + (uh - ch) / 2))" "$cw" "$ch"
      rm -f "$st" ;;
    zoom)
      if [ -e "$st" ] && near "$x" "$lx" && near "$y" "$ty" && near "$w" "$fw" 32 && near "$h" "$fh" 32; then
        set -- $(cat "$st"); rm -f "$st"
        back "$a" "$1" "$2" "$3" "$4"
      else
        tile "$a" "$lx" "$ty" "$fw" "$fh"
      fi ;;
    fit)
      rm -f "$st"
      if [ "$y" -lt "$uy" ] || [ $((y + h)) -gt $((uy + uh)) ]; then LAZURE_ARRANGE_ANIM=0 back "$a" "$x" "$y" "$w" "$h"; fi ;;
    restore)
      [ -e "$st" ] || return 0
      set -- $(cat "$st"); rm -f "$st"
      back "$a" "$1" "$2" "$3" "$4" ;;
  esac
}

case "${1:-}" in press|release|fit) ;; *) [ -e "${XDG_RUNTIME_DIR:-/tmp}/lazure-reveal" ] && { lazure-ipc reveal toggle; sleep 0.05; } ;; esac

case "${1:-}" in
  press|release)
    [ "${1:-}" = release ] && [ -e "${XDG_RUNTIME_DIR:-/tmp}/lazure-game" ] && { rm -f "$RUN/press"; exit 0; }
    [ -e "${XDG_RUNTIME_DIR:-/tmp}/lazure-game" ] && exit 0
  ;;&
  press)
    [ -e "${XDG_RUNTIME_DIR:-/tmp}/lazure-reveal" ] && { rm -f "$RUN/press"; exit 0; }
    P="$(hyprctl cursorpos -j 2>/dev/null)"
    hyprctl clients -j | jq -r --arg a "${2:-}" --argjson p "$P" --argjson ws "$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]')" "$JQ_DEFS"'
      [ .[] | select(.mapped and .floating and (.workspace.id as $w | $ws | index($w)))
        | select(if $a != "" then .address == $a else $p.x >= .at[0] and $p.x < (.at[0] + .size[0]) and $p.y >= (.at[1] - bar) and $p.y < (.at[1] + .size[1]) end) ]
      | sort_by(.focusHistoryID) | .[0] // empty | "\(.address) \(.at[0]) \(.at[1] - bar) \(.size[0]) \(.size[1] + bar)"' > "$RUN/press" 2>/dev/null
    date +%s%3N >> "$RUN/press"
    ;;
  release)
    [ -s "$RUN/press" ] || exit 0
    if [ -s "$RUN/last" ] && [ $(( $(date +%s%3N) - $(cat "$RUN/last") )) -lt 400 ]; then rm -f "$RUN/press"; exit 0; fi
    read -r a px py pw ph < "$RUN/press" || exit 0
    t0="$(sed -n 2p "$RUN/press")"; rm -f "$RUN/press"
    [ -n "${a:-}" ] && [ -n "${t0:-}" ] || exit 0
    [ $(( $(date +%s%3N) - t0 )) -ge 150 ] || exit 0
    i="$(info "$a")"; [ -n "$i" ] || exit 0
    set -- $i
    x="$2"; y="$3"; ux="$6"; uy="$7"; uw="$8"; uh="$9"
    [ "$4" = "${pw:-$4}" ] && [ "$5" = "${ph:-$5}" ] || exit 0
    dx=$((x - px)); dy=$((y - py))
    [ $(( dx * dx + dy * dy )) -ge 400 ] || exit 0
    st="$RUN/${a#0x}"
    C="$(hyprctl cursorpos -j)"; cx=$(jq -r '.x|floor' <<<"$C"); cy=$(jq -r '.y|floor' <<<"$C")
    E=3; Q=$((uh / 4))
    act=""
    if [ "$cx" -le $((ux + E)) ]; then
      if [ "$cy" -le $((uy + Q)) ]; then act=tl; elif [ "$cy" -ge $((uy + uh - Q)) ]; then act=bl; else act=left; fi
    elif [ "$cx" -ge $((ux + uw - E - 1)) ]; then
      if [ "$cy" -le $((uy + Q)) ]; then act=tr; elif [ "$cy" -ge $((uy + uh - Q)) ]; then act=br; else act=right; fi
    elif [ "$cy" -le $((uy + E)) ]; then
      act=fill
    fi
    if [ -n "$act" ]; then arrange "$act" "$a"
    elif [ "$y" -lt "$uy" ] && [ ! -e "$st" ]; then
      place "$a" "$x" "$uy" "$4" "$5"
    elif [ -e "$st" ]; then
      set -- $(cat "$st"); rm -f "$st"
      w0="$3"; h0="$4"
      [ "$w0" -gt "$uw" ] && w0="$uw"; [ "$h0" -gt "$uh" ] && h0="$uh"
      nx=$((cx - w0 / 2)); ny="$y"
      [ "$nx" -lt "$ux" ] && nx="$ux"; [ $((nx + w0)) -gt $((ux + uw)) ] && nx=$((ux + uw - w0))
      [ "$ny" -lt "$uy" ] && ny="$uy"; [ $((ny + h0)) -gt $((uy + uh)) ] && ny=$((uy + uh - h0))
      place "$a" "$nx" "$ny" "$w0" "$h0"
    fi
    ;;
  left|right|top|bottom|tl|tr|bl|br|fill|center|restore|zoom|fit) arrange "$1" "${2:-}" ;;
  pair|trio|quad)
    a="${2:-$(hyprctl activewindow -j | jq -r '.address // empty')}"
    case "$1" in pair) P=(left right) ;; trio) P=(left tr br) ;; quad) P=(tl tr bl br) ;; esac
    mapfile -t L < <(hyprctl clients -j | jq -r --arg a "$a" "$JQ_DEFS"'
      ([ .[] | select(.address == $a) ][0] // empty) as $c
      | $a, ([ .[] | select(.mapped and .address != $a and fs == 0 and (.pinned | not) and .workspace.id == $c.workspace.id and .monitor == $c.monitor) ]
             | sort_by(.focusHistoryID) | .[].address)')
    COLLECT=1
    M="$(for i in "${!P[@]}"; do [ -n "${L[$i]:-}" ] && arrange "${P[$i]}" "${L[$i]}" & done; wait)"
    up=""
    for i in "${!P[@]}"; do [ -n "${L[$i]:-}" ] && up="dispatch alterzorder top,address:${L[$i]} ; $up"; done
    hyprctl --batch "$up" >/dev/null
    [ -z "$M" ] || lazure-ipc arrange morphs "$(tr -d '\n' <<<"$M")" ;;
  *) echo "usage: lazure-arrange left|right|top|bottom|tl|tr|bl|br|fill|center|restore|zoom|pair|trio|quad [address] | press | release"; exit 1 ;;
esac
exit 0
