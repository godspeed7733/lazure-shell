#!/usr/bin/env bash
#
#
set -u
S="$HOME/.local/state/lazure-settings"; F="$S/layout"
CONF="$HOME/.config/hypr/hyprland.conf"
mkdir -p "$S"

mode() { [ "$(cat "$F" 2>/dev/null)" = tiling ] && echo tiling || echo float; }

JQ_DEFS='
def usable($m):
  ($m.scale // 1) as $s
  | (if (($m.transform // 0) % 2) == 1 then [($m.height / $s), ($m.width / $s)] else [($m.width / $s), ($m.height / $s)] end) as $wh
  | ($m.reserved // [0,0,0,0]) as $r
  | {x: ($m.x + $r[0]), y: ($m.y + $r[1]), w: ($wh[0] - $r[0] - $r[2]), h: ($wh[1] - $r[1] - $r[3])};
def fs: (.fullscreen // 0) | if type == "boolean" then (if . then 1 else 0 end) else . end;
def inscope: .mapped and ((.workspace.id >= 0) or (.workspace.name == "special:minimized"));
'

rules() {
  local fm=1; [ "$1" = true ] && fm=2
  out="$(hyprctl --batch "keyword windowrule[lazure-float-all]:enable $1 ; keyword windowrule[lazure-float-solid]:enable $1 ; keyword input:follow_mouse $fm" 2>&1)"
  if [ -n "$(printf '%s' "$out" | tr -s ' \n' '\n\n' | grep -v -x -e ok -e '')" ]; then
    notify-send -u critical "Window mode" "Hyprland refused the layout rules: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)"
  fi
}

to_float() {
  local mons cl
  mons="$(hyprctl monitors -j)"; cl="$(hyprctl clients -j)"
  local plan
  plan="$(jq -r --argjson mons "$mons" "$JQ_DEFS"'
    [ .[] | select(inscope and (.floating | not) and fs == 0) ]
    | sort_by(-.focusHistoryID)
    | .[] | . as $c
    | ([ $mons[] | select(.id == $c.monitor) ][0] // $mons[0]) as $m | usable($m) as $u
    | (if $c.size[0] > ($u.w * 0.85) then ($u.w * 0.70) else $c.size[0] end | floor) as $w
    | (if $c.size[1] > ($u.h * 0.85) then ($u.h * 0.78) else $c.size[1] end | floor) as $h
    | "dispatch setfloating address:\($c.address) ; dispatch resizewindowpixel exact \($w) \($h),address:\($c.address)"
  ' <<<"$cl" | paste -sd ';' -)"
  [ -n "$plan" ] || return 0
  local active; active="$(hyprctl activewindow -j | jq -r '.address // empty')"
  hyprctl --batch "$plan" >/dev/null
  sleep 0.15
  local ids; ids="$(jq -c "$JQ_DEFS"'[ .[] | select(inscope and (.floating | not) and fs == 0) | .address ]' <<<"$cl")"
  cl="$(hyprctl clients -j)"
  plan="$(jq -r --argjson mons "$mons" --argjson ids "$ids" "$JQ_DEFS"'
    [ .[] | select(.address as $a | $ids | index($a)) ]
    | group_by(.workspace.id)[]
    | sort_by(-.focusHistoryID) as $g | ($g | length) as $n
    | range(0; $n) as $i | $g[$i] as $c
    | ([ $mons[] | select(.id == $c.monitor) ][0] // $mons[0]) as $m | usable($m) as $u
    | ((($i - (($n - 1) / 2)) * 32) | floor) as $off
    | ([[($u.x + ($u.w - $c.size[0]) / 2 + $off), ($u.x + $u.w - $c.size[0])] | min, $u.x] | max | floor) as $tx
    | ([[($u.y + ($u.h - $c.size[1]) / 2 + $off), ($u.y + $u.h - $c.size[1])] | min, $u.y] | max | floor) as $ty
    | select(($tx - $c.at[0]) != 0 or ($ty - $c.at[1]) != 0)
    | "dispatch movewindowpixel \($tx - $c.at[0]) \($ty - $c.at[1]),address:\($c.address)"
  ' <<<"$cl" | paste -sd ';' -)"
  [ -n "$plan" ] && hyprctl --batch "$plan" >/dev/null
  [ -n "$active" ] && hyprctl dispatch focuswindow "address:$active" >/dev/null
}

keep_rules() {
  sed -nE 's/^[[:space:]]*windowrule[[:space:]]*=[[:space:]]*float on,[[:space:]]*match:(title|class)[[:space:]]+(.*[^[:space:]])[[:space:]]*$/\1\t\2/p' "$CONF" 2>/dev/null \
    | jq -R -s -c '[ split("\n")[] | select(length > 0) | split("\t") | {k: .[0], re: .[1]} ]'
}

to_tiling() {
  local cl keep plan active
  cl="$(hyprctl clients -j)"; keep="$(keep_rules)"; [ -n "$keep" ] || keep='[]'
  plan="$(jq -r --argjson keep "$keep" "$JQ_DEFS"'
    def kept: . as $c | any($keep[]; . as $r
      | (if $r.k == "title" then [$c.initialTitle, $c.title] else [$c.initialClass, $c.class] end)
      | any(.[]; (. // "") as $s | try ($s | test($r.re)) catch false));
    [ .[] | select(inscope and .floating and (.pinned | not) and fs == 0 and (kept | not)) ]
    | sort_by(-.focusHistoryID) | .[]
    | "dispatch settiled address:\(.address)"
  ' <<<"$cl" | paste -sd ';' -)"
  [ -n "$plan" ] || return 0
  active="$(hyprctl activewindow -j | jq -r '.address // empty')"
  hyprctl --batch "$plan" >/dev/null
  [ -n "$active" ] && hyprctl dispatch focuswindow "address:$active" >/dev/null
}

fit() {
  local a="$1"; [ -n "$a" ] || return 0
  case "$a" in 0x*) ;; *) a="0x$a" ;; esac
  sleep 0.15
  local mons sel cmd
  mons="$(hyprctl monitors -j)"
  sel='[ .[] | select(.address == $a and .mapped and .floating and (.pinned | not) and fs == 0) ][0] // empty
    | . as $c | ([ $mons[] | select(.id == $c.monitor) ][0] // $mons[0]) as $m | usable($m) as $u'
  cmd="$(jq -r --arg a "$a" --argjson mons "$mons" "$JQ_DEFS$sel"'
    | ([$c.size[0], ($u.w * 0.92)] | min | floor) as $w | ([$c.size[1], ($u.h * 0.92)] | min | floor) as $h
    | if ($w != $c.size[0]) or ($h != $c.size[1]) then "resizewindowpixel exact \($w) \($h),address:\($a)" else empty end
  ' <<<"$(hyprctl clients -j)")"
  local shrunk=false
  if [ -n "$cmd" ]; then hyprctl dispatch $cmd >/dev/null; shrunk=true; sleep 0.05; fi
  cmd="$(jq -r --arg a "$a" --argjson mons "$mons" --argjson shrunk "$shrunk" "$JQ_DEFS$sel"'
    | (if $shrunk then ($u.x + ($u.w - $c.size[0]) / 2) else ([[$c.at[0], ($u.x + $u.w - $c.size[0])] | min, $u.x] | max) end | floor) as $tx
    | (if $shrunk then ($u.y + ($u.h - $c.size[1]) / 2) else ([[$c.at[1], ($u.y + $u.h - $c.size[1])] | min, $u.y] | max) end | floor) as $ty
    | if ($tx != $c.at[0]) or ($ty != $c.at[1]) then "movewindowpixel \($tx - $c.at[0]) \($ty - $c.at[1]),address:\($a)" else empty end
  ' <<<"$(hyprctl clients -j)")"
  [ -n "$cmd" ] && hyprctl dispatch $cmd >/dev/null
  return 0
}

set_mode() {
  local new="$1" quiet="${2:-}"
  echo "$new" > "$F"
  if [ "$new" = float ]; then rules true; to_float; else rules false; to_tiling; fi
  if [ -z "$quiet" ]; then
    if [ "$new" = tiling ]; then notify-send -i view-grid "Tiling" "Turned on"; else notify-send -i view-restore "Tiling" "Turned off"; fi
  fi
}

case "${1:-status}" in
  toggle) if [ "$(mode)" = tiling ]; then set_mode float; else set_mode tiling; fi ;;
  float|normal) set_mode float ;;
  tiling|tile) set_mode tiling ;;
  apply) if [ "$(mode)" = float ]; then rules true; else rules false; fi ;;
  status) mode ;;
  fit) [ "$(mode)" = float ] && fit "${2:-}" ;;
  *) echo "usage: lazure-layout toggle|float|tiling|apply|status|fit <address>"; exit 1 ;;
esac
exit 0
