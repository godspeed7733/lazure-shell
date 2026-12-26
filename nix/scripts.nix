{ pkgs, lib, config }:
with pkgs;
[
  (pkgs.writeShellScriptBin "lazure-tray-quit" ''
    #!/usr/bin/env bash
    set -uo pipefail
    JQ=${pkgs.jq}/bin/jq
    ID="''${1:-}"
    [ -n "$ID" ] || { echo "usage: lazure-tray-quit <SNI-Id>" >&2; exit 2; }

    svc=""
    while read -r entry; do
      [ -n "$entry" ] || continue
      name="''${entry%%/*}"; path="/''${entry#*/}"
      got=$(busctl --user --json=short get-property "$name" "$path" \
              org.kde.StatusNotifierItem Id 2>/dev/null | "$JQ" -r '.data // empty')
      if [ "$got" = "$ID" ]; then svc="$name"; break; fi
    done < <(busctl --user --json=short get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
               org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems 2>/dev/null | "$JQ" -r '.data[]? // empty')

    if [ -z "$svc" ]; then
      notify-send -i dialog-warning "$ID" "This tray item was not found"; exit 1
    fi
    pid=$(busctl --user --json=short call org.freedesktop.DBus /org/freedesktop/DBus \
            org.freedesktop.DBus GetConnectionUnixProcessID s "$svc" 2>/dev/null | "$JQ" -r '.data[0] // empty')
    if [ -z "$pid" ]; then
      notify-send -i dialog-warning "$ID" "Could not find the process ID"; exit 1
    fi

    fp=$(sed -n 's;.*/app-flatpak-\(.*\)-[0-9]*\.scope.*;\1;p' /proc/$pid/cgroup 2>/dev/null)
    if [ -n "$fp" ]; then exec flatpak kill "$fp"; fi

    kill -TERM "$pid" 2>/dev/null || exit 1
    for _ in 1 2 3 4 5 6 7 8; do
      sleep 0.5
      kill -0 "$pid" 2>/dev/null || exit 0
    done
    kill -KILL "$pid" 2>/dev/null || true
  '')

  (pkgs.writeShellScriptBin "lazure-record-toggle" ''
    #!/usr/bin/env bash
    ST="$HOME/.local/state/lazure-settings"; CONF="$ST/rec.conf"; MODS="$ST/rec-modules"
    mkdir -p "$ST"
    AREA=screen; AUDIO=off; QUALITY=medium; FPS=30; COUNTDOWN=0; HW=off
    [ -f "$CONF" ] && . "$CONF"

    cleanup_audio() {
      if [ -f "$MODS" ]; then
        for m in $(cat "$MODS"); do lazure-pactl unload-module "$m" >/dev/null 2>&1 || true; done
        rm -f "$MODS"
      fi
    }

    if pgrep -x wf-recorder >/dev/null 2>&1; then
      pkill -INT wf-recorder
      for _ in $(seq 1 25); do pgrep -x wf-recorder >/dev/null 2>&1 || break; sleep 0.2; done
      if pgrep -x wf-recorder >/dev/null 2>&1; then
        pkill -TERM wf-recorder
        for _ in $(seq 1 15); do pgrep -x wf-recorder >/dev/null 2>&1 || break; sleep 0.2; done
      fi
      if pgrep -x wf-recorder >/dev/null 2>&1; then
        pkill -KILL wf-recorder
        notify-send -i media-record "Record" "Stopped (forced) – the last file may be damaged"
      else
        FILE="$(cat "$ST/rec-file" 2>/dev/null)"; IMG="''${XDG_RUNTIME_DIR:-/tmp}/lazure-rec.jpg"
        if [ -s "$FILE" ] && lazure-video thumb "$FILE" "$IMG"; then lazure-ipc screenshot recorded "$FILE" "$IMG"
        else notify-send -i media-record "Record" "Stopped"; fi
      fi
      cleanup_audio
      exit 0
    fi

    ARGS=()
    case "$AREA" in
      region)
        G="$(slurp -d)" || exit 0
        [ -n "$G" ] || exit 0
        ARGS+=(-g "$G") ;;
      window)
        WS="$(hyprctl activeworkspace -j | jq -r '.id')"
        G="$(hyprctl clients -j | jq -r --argjson ws "$WS" '.[] | select(.mapped and .workspace.id == $ws) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' | slurp -r)" || exit 0
        [ -n "$G" ] || exit 0
        ARGS+=(-g "$G") ;;
      *)
        O="$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name' | head -n1)"
        [ -n "$O" ] && ARGS+=(-o "$O") ;;
    esac

    cleanup_audio
    SINK="$(lazure-pactl get-default-sink 2>/dev/null)"
    SRC="$(lazure-pactl get-default-source 2>/dev/null)"
    case "$AUDIO" in
      system) ARGS+=("--audio=$SINK.monitor") ;;
      mic)    ARGS+=("--audio=$SRC") ;;
      both)
        M1="$(lazure-pactl load-module module-null-sink sink_name=lazure_rec_mix sink_properties=device.description=RecordMix 2>/dev/null)"
        M2="$(lazure-pactl load-module module-loopback source="$SINK.monitor" sink=lazure_rec_mix latency_msec=30 2>/dev/null)"
        M3="$(lazure-pactl load-module module-loopback source="$SRC" sink=lazure_rec_mix latency_msec=30 2>/dev/null)"
        echo "$M3 $M2 $M1" > "$MODS"
        ARGS+=("--audio=lazure_rec_mix.monitor") ;;
    esac

    case "$QUALITY" in low) CRF=30 ;; high) CRF=19 ;; *) CRF=24 ;; esac
    if [ "$HW" = on ]; then
      case "$QUALITY" in low) QP=34 ;; high) QP=20 ;; *) QP=27 ;; esac
      ARGS+=(-c h264_vaapi -d /dev/dri/renderD128 -p "qp=$QP")
    else
      ARGS+=(-p "crf=$CRF" -p preset=veryfast)
    fi
    ARGS+=(-r "$FPS")

    if [ "$COUNTDOWN" -gt 0 ] 2>/dev/null; then
      for i in $(seq "$COUNTDOWN" -1 1); do
        notify-send -t 1000 -h string:x-canonical-private-synchronous:rec-count -i media-record "Record" "Starting in $i…"
        sleep 1
      done
    fi

    mkdir -p "$HOME/Videos"
    OUT_FILE="$HOME/Videos/Recording_$(date +%Y%m%d_%H%M%S).mp4"
    echo "$OUT_FILE" > "$ST/rec-file"
    setsid -f wf-recorder "''${ARGS[@]}" -f "$OUT_FILE" >/dev/null 2>&1
    notify-send -i media-record "Record" "Started"
  '')

  (pkgs.writeShellScriptBin "lazure-iphone-mirror" ''
    #!/usr/bin/env bash
    NAME="''${MIRROR_NAME:-$(hostname)}"
    LOG="''${XDG_RUNTIME_DIR:-/tmp}/iphone-mirror.log"
    running() { pgrep -f '[u]xplay -n ' >/dev/null 2>&1; }
    start() {
      if ! command -v uxplay >/dev/null 2>&1; then
        notify-send -i dialog-error "iPhone Mirroring" "UxPlay is not installed (enable programs.lazure-shell.screenMirroring)"; return 1
      fi
      running && return 0
      setsid -f uxplay -n "$NAME" -nh -p 7100 -fps 60 -vsync no >"$LOG" 2>&1
      for i in 1 2 3 4 5 6 7 8; do running && break; sleep 0.25; done
      if running; then notify-send -i phone "iPhone Mirroring" "Ready. On your iPhone: Control Center › Screen Mirroring › $NAME"
      else notify-send -i dialog-error "iPhone Mirroring" "Could not start the receiver. Details: $LOG"; return 1; fi
    }
    stop() { pkill -f '[u]xplay -n ' 2>/dev/null; true; }
    case "''${1:-toggle}" in
      on)     start ;;
      off)    stop ;;
      status) running && echo on || echo off ;;
      toggle) if running; then stop; notify-send -i phone "iPhone Mirroring" "Off"; else start; fi ;;
      *) echo "usage: lazure-iphone-mirror on|off|toggle|status"; exit 1 ;;
    esac
  '')

  (pkgs.writeScriptBin "lazure-lazdrop" ''
    #!${pkgs.bash}/bin/bash
    export LAZDROP_OPENSSL=${pkgs.openssl}/bin/openssl
    exec ${pkgs.python3}/bin/python3 -u ${../shell/lazure-lazdrop.py} "$@"
  '')

  (pkgs.writeShellScriptBin "lazure-lazdrop-ctl" ''
    case "''${1:-toggle}" in
      on|off|toggle) exec lazure-ipc lazdrop "''${1:-toggle}" ;;
      status) exec lazure-ipc lazdrop status ;;
      send) shift; [ "$#" -gt 0 ] || exit 0
            p=(); for f in "$@"; do p+=("$(realpath -- "$f")"); done
            exec lazure-ipc lazdrop share "$(printf '%s\n' "''${p[@]}")" ;;
      *) echo "usage: lazure-lazdrop-ctl toggle|on|off|status|send <files>"; exit 1 ;;
    esac
  '')

  (pkgs.writeShellScriptBin "lazure-sidecar" ''
    #!/usr/bin/env bash
    set -u
    ST="$HOME/.local/state/lazure-settings"
    CFG="$HOME/.config/wayvnc"
    mkdir -p "$ST" "$CFG"
    RES="$(cat "$ST/sidecar-res" 2>/dev/null || echo "2388x1668@60")"
    Q="$(cat "$ST/sidecar-quality" 2>/dev/null || echo balanced)"
    case "$Q" in
      sharp)    D=100; SCALE=2; FPS=30 ;;
      smooth)   D=240; SCALE=1; FPS=60 ;;
      *)        D=200; SCALE=1; FPS=60 ;;
    esac
    PW_="''${RES%%x*}"; REST="''${RES#*x}"; PH_="''${REST%%@*}"; RR="''${RES##*@}"
    RES="$(( PW_ * 100 / D / 2 * 2 ))x$(( PH_ * 100 / D / 2 * 2 ))@$RR"
    on() {
      pgrep -x wayvnc >/dev/null && return 0
      if ! grep -q "BEGIN RSA PRIVATE KEY" "$CFG/rsa.pem" 2>/dev/null; then
        openssl genrsa -traditional -out "$CFG/rsa.pem" 2048 2>/dev/null; chmod 600 "$CFG/rsa.pem"
      fi
      if [ ! -f "$CFG/config" ]; then
        PW="$(openssl rand -base64 9 | tr -d '/+=' | head -c 10)"
        printf 'address=0.0.0.0\nenable_auth=true\nusername=ipad\npassword=%s\nrsa_private_key_file=%s\n' "$PW" "$CFG/rsa.pem" > "$CFG/config"
        chmod 600 "$CFG/config"
        notify-send -i video-display "Sidecar" "User: ipad  Password: $PW"
      fi
      before="$(hyprctl monitors -j | jq -r '.[].name' | sort)"
      hyprctl output create headless >/dev/null
      sleep 0.4
      NAME="$(comm -13 <(echo "$before") <(hyprctl monitors -j | jq -r '.[].name' | sort) | head -n1)"
      [ -n "$NAME" ] || { notify-send -i dialog-error "Sidecar" "Could not create a virtual display"; exit 1; }
      echo "$NAME" > "$ST/sidecar-output"
      hyprctl keyword monitor "$NAME,$RES,auto-right,$SCALE" >/dev/null
      LOG="$ST/sidecar.log"
      setsid -f wayvnc -C "$CFG/config" -o "$NAME" -f "$FPS" -d 0.0.0.0 5900 >"$LOG" 2>&1
      sleep 1.2
      if ! pgrep -x wayvnc >/dev/null; then
        notify-send -i dialog-error "Sidecar" "wayvnc stopped: $(tail -n 2 "$LOG" | tr '\n' ' ')"
        hyprctl output remove "$NAME" >/dev/null 2>&1 || true
        rm -f "$ST/sidecar-output"
        exit 1
      fi
      IP="$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')"
      notify-send -i video-display "Sidecar" "Connect with a VNC client: $IP:5900"
    }
    off() {
      pkill -x wayvnc 2>/dev/null || true
      N="$(cat "$ST/sidecar-output" 2>/dev/null || true)"
      [ -n "$N" ] && hyprctl output remove "$N" >/dev/null 2>&1 || true
      rm -f "$ST/sidecar-output"
      notify-send -i video-display "Sidecar" "Off"
    }
    case "''${1:-toggle}" in
      on) on ;;
      off) off ;;
      *) if pgrep -x wayvnc >/dev/null; then off; else on; fi ;;
    esac
  '')

  (pkgs.writeShellScriptBin "lazure-window-anim" ''
    #!/usr/bin/env bash
    ST="$HOME/.local/state/lazure-settings"; F="$ST/window-close-anim"
    mkdir -p "$ST"
    case "''${1:-apply}" in
      pop|slide|genie|funnel) echo "$1" > "$F" ;;
      apply) ;;
      *) echo "usage: lazure-window-anim pop|slide|genie|funnel|apply"; exit 1 ;;
    esac
    M="$(cat "$F" 2>/dev/null || echo pop)"
    case "$M" in
      slide) A="windowsOut, 1, 5, macEase, slide" ;;
      genie) A="windowsOut, 1, 7, macEase, gnomed" ;;
      funnel) A="windowsOut, 1, 3, macEase, popin 95%" ;;
      *)     A="windowsOut, 1, 5, macEase, popin 85%" ;;
    esac
    hyprctl keyword animation "$A" >/dev/null 2>&1 || true
  '')

  (pkgs.writeShellScriptBin "lazure-font" ''
    #!/usr/bin/env bash
    export PATH="${lib.makeBinPath (with pkgs; [ fontconfig glib coreutils gnugrep gnused ])}:$PATH"
    D="$HOME/.local/share/fonts/lazure-shell"
    S="$HOME/.local/state/lazure-settings"; A="$S/appearance"
    ok()  { printf 'OK\t%s\n' "$1"; }
    err() { printf 'ERR\t%s\n' "$1"; exit 1; }
    setkey() { mkdir -p "$S"; t="$A.$$"; { grep -v "^$1=" "$A" 2>/dev/null; echo "$1=$2"; } > "$t" && mv "$t" "$A"; }
    gtkfont() {
      cur="$(gsettings get org.gnome.desktop.interface font-name 2>/dev/null | tr -d "'")"
      size="$(printf '%s' "$cur" | grep -o '[0-9.]*$')"; [ -n "$size" ] || size=11
      gsettings set org.gnome.desktop.interface font-name "$1 $size" 2>/dev/null
      gsettings set org.gnome.desktop.interface document-font-name "$1 $size" 2>/dev/null
      true
    }
    case "$1" in
      add)
        shift
        [ $# -gt 0 ] || err "No file was given"
        mkdir -p "$D" || err "Cannot create $D"
        fam=""; n=0
        for f in "$@"; do
          [ -f "$f" ] || err "File not found: $(basename "$f")"
          case "''${f,,}" in
            *.ttf|*.otf|*.ttc|*.otc) ;;
            *.woff|*.woff2) err "$(basename "$f"): web fonts (.woff) are not supported, use the .ttf or .otf version" ;;
            *.zip|*.tar*|*.7z|*.rar) err "$(basename "$f"): unpack the archive first, then add the .ttf / .otf files" ;;
            *.dmg|*.pkg) err "$(basename "$f"): this is a macOS installer, not a font file (.ttf / .otf needed)" ;;
            *) err "$(basename "$f"): unsupported format (use .ttf, .otf or .ttc)" ;;
          esac
          one="$(fc-scan --format '%{family[0]}\n' "$f" 2>/dev/null | head -n1)"
          [ -n "$one" ] || err "$(basename "$f"): not a valid font file (it may be damaged)"
          cp -f -- "$f" "$D/" || err "$(basename "$f"): could not be copied (disk full or no permission?)"
          chmod 644 "$D/$(basename "$f")" 2>/dev/null
          [ -n "$fam" ] || fam="$one"
          n=$((n+1))
        done
        fc-cache -f "$D" >/dev/null 2>&1
        setkey fontrev "$(date +%s)"
        ok "$fam"
        ;;
      remove)
        [ -n "$2" ] || err "No file was given"
        rm -f -- "$D/$(basename "$2")" || err "Could not remove the file"
        fc-cache -f "$D" >/dev/null 2>&1
        setkey fontrev "$(date +%s)"
        ok ""
        ;;
      set)
        fam="$2"
        if [ -z "$fam" ]; then setkey font ""; gtkfont "Inter"; ok "Inter"; exit 0; fi
        fc-list : family | tr ',' '\n' | sed 's/^ *//' | grep -Fxq -- "$fam" || err "\"$fam\" is not installed. Add its font file first, or check the spelling."
        setkey font "$fam"
        gtkfont "$fam"
        ok "$fam"
        ;;
      apply)
        fam="$(sed -n 's/^font=//p' "$A" 2>/dev/null | tail -n1)"
        [ -n "$fam" ] && fc-list : family | tr ',' '\n' | sed 's/^ *//' | grep -Fxq -- "$fam" && gtkfont "$fam"
        ok "''${fam:-Inter}"
        ;;
      list)
        ls -1 "$D" 2>/dev/null | while read -r f; do printf '%s\t%s\n' "$D/$f" "$(fc-scan --format '%{family[0]} %{style[0]}\n' "$D/$f" 2>/dev/null | head -n1)"; done
        ;;
      *) err "usage: lazure-font add <file>… | set <family> | remove <file> | apply | list" ;;
    esac
  '')

  (pkgs.writeShellScriptBin "lazure-audio-reclaim" ''
    export RECLAIM_PACTL=${pkgs.pulseaudio}/bin/pactl
    export PATH="${lib.makeBinPath [ pkgs.bluez pkgs.libnotify pkgs.playerctl ]}:${config.home.profileDirectory}/bin:$PATH"
    exec ${pkgs.python3}/bin/python3 -u ${../shell/lazure-audio-reclaim.py} "$@"
  '')

  (pkgs.writeShellScriptBin "lazure-bt-agent" ''
    exec ${pkgs.python3.withPackages (ps: [ ps.dbus-python ps.pygobject3 ])}/bin/python3 -u ${../shell/lazure-bt-agent.py} "$@"
  '')

  (pkgs.writeShellScriptBin "lazure-messages" ''
    export PATH="${lib.makeBinPath [ pkgs.bluez pkgs.libnotify ]}:$PATH"
    exec ${pkgs.python3.withPackages (ps: [ ps.dbus-python ps.pygobject3 ])}/bin/python3 -u ${../shell/lazure-messages.py} "$@"
  '')

  (pkgs.writeShellScriptBin "lazure-sound" ''
    #!/usr/bin/env bash
    f="$HOME/.config/quickshell/lazure/sounds/$1.ogg"
    [ -f "$f" ] || exit 0
    exec ${pkgs.pipewire}/bin/pw-play --volume 0.55 "$f" >/dev/null 2>&1
  '')

  (pkgs.writeShellScriptBin "lazure-cursor-window" ''
    #!/usr/bin/env bash
    P="$(hyprctl cursorpos -j 2>/dev/null)"
    WS="$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]')"
    W="$(hyprctl clients -j | jq -c --argjson p "$P" --argjson wss "$WS" '
      [ .[] | select(.mapped and (.workspace.id as $w | $wss | index($w))
                     and $p.x >= .at[0] and $p.x < (.at[0] + .size[0])
                     and $p.y >= (.at[1] - (if ((.tags // []) | index("titlebar")) then 30 else 0 end)) and $p.y < (.at[1] + .size[1])) ]
      | sort_by([(if .floating then 0 else 1 end), .focusHistoryID]) | .[0] // empty' 2>/dev/null)"
    if [ -n "$W" ]; then echo "$W"; else hyprctl activewindow -j; fi
  '')

  (pkgs.writeShellScriptBin "lazure-zoom" ''
    #!/usr/bin/env bash
    W="$(hyprctl activewindow -j)"
    [ -n "$(jq -r '.address // empty' <<<"$W")" ] || exit 0
    FS="$(jq -r '(.fullscreen // 0) | if type == "boolean" then (if . then 1 else 0 end) else . end' <<<"$W")"
    FL="$(jq -r '.floating' <<<"$W")"
    LAYOUT="$(cat "$HOME/.local/state/lazure-settings/layout" 2>/dev/null)"
    if [ "$FS" != 0 ] || { [ "$FL" != true ] && [ "$LAYOUT" = tiling ]; }; then exec hyprctl dispatch fullscreen 1; fi
    exec lazure-arrange zoom
  '')

  (pkgs.writeShellScriptBin "lazure-titlebars" ''
    #!/usr/bin/env bash
    hyprctl clients -j | jq -r --arg a "''${1:-}" '.[] | select(.mapped and .size[1] >= 200 and ($a == "" or .address == $a) and ((.tags // []) | index("titlebar") | not))
      | "\(.address) \(.pid) \(.class | ascii_downcase | gsub(" "; "_"))"' | while read -r a pid cls; do
      case "$cls" in
        *quickshell*|kitty|steam*|"") continue ;;
        spotify|mpv) ;;
        *) grep -qE 'libQt[56]Gui' "/proc/$pid/maps" 2>/dev/null || continue ;;
      esac
      hyprctl dispatch tagwindow +titlebar "address:$a" >/dev/null
      lazure-arrange fit "$a" </dev/null
    done
  '')

  (pkgs.writeShellScriptBin "lazure-close-window" ''
    #!/usr/bin/env bash
    M="$(cat "$HOME/.local/state/lazure-settings/window-close-anim" 2>/dev/null || echo pop)"
    if [ "$M" = funnel ]; then lazure-ipc genie close && exit 0; fi
    A="$(lazure-cursor-window | jq -r '.address // empty')"
    if [ -n "$A" ]; then hyprctl dispatch closewindow "address:$A"; else hyprctl dispatch killactive; fi
  '')

  (pkgs.writeShellScriptBin "lazure-files" ''
    #!/usr/bin/env bash
    f="''${1:-}"
    f="''${f#file://}"
    if [ -n "$f" ]; then exec lazure-ipc files openPath "$f"; else exec lazure-ipc files open; fi
  '')

  (pkgs.writeShellScriptBin "lazure-photos" ''
    #!/usr/bin/env bash
    f="''${1:-}"
    f="''${f#file://}"
    if [ -n "$f" ]; then exec lazure-ipc photos openFile "$f"; else exec lazure-ipc photos open; fi
  '')

  (pkgs.writeShellScriptBin "lazure-preview" ''
    #!/usr/bin/env bash
    f="''${1:-}"
    f="''${f#file://}"
    if [ -n "$f" ]; then exec lazure-ipc preview openFile "$f"; else exec lazure-ipc preview open; fi
  '')

  (pkgs.writeShellScriptBin "lazure-icons-import" ''
    #!/usr/bin/env bash
    set -u
    base="$HOME/.local/share/lazure-icons"
    inbox="$base/import"
    state="$HOME/.local/state/lazure-settings"
    mkdir -p "$inbox" "$inbox/done" "$state"
    log="$inbox/errors.log"
    IM=${pkgs.imagemagick}/bin/magick
    exec 9>"$state/icons-import.lock"
    ${pkgs.util-linux}/bin/flock 9
    if [ "''${1:-}" = "reimport" ]; then mv -f "$inbox"/done/* "$inbox"/ 2>/dev/null || true; fi

    fit_icon() {
      local in="$1" outp="$2" bb w h s st rc
      st="$(mktemp --suffix=.png)"
      bb="$($IM "$in" -alpha on -alpha extract -threshold 50% -format '%@' info: 2>/dev/null)"
      if [ -n "$bb" ] && [ "$bb" != "0x0+0+0" ]; then
        $IM "$in" -alpha on -crop "$bb" +repage -filter Lanczos -resize '1024x1024>' -filter Mitchell -resize '256x256<' "$st" 2>>"$log" || { rm -f "$st"; return 1; }
      else
        $IM "$in" -alpha on -filter Lanczos -resize '1024x1024>' -filter Mitchell -resize '256x256<' "$st" 2>>"$log" || { rm -f "$st"; return 1; }
      fi
      w="$($IM identify -format %w "$st")"; h="$($IM identify -format %h "$st")"
      s=$(( w > h ? w : h ))
      $IM "$st" -background none -gravity center -extent "''${s}x''${s}" -colorspace sRGB -define png:compression-level=6 "$outp" 2>>"$log"
      rc=$?
      rm -f "$st"
      return $rc
    }
    best_of_icns() {
      local d="$1" f w best="" bw=0
      for f in "$d"/*.png; do
        [ -f "$f" ] || continue
        w="$($IM identify -format %w "$f" 2>/dev/null || echo 0)"
        if [ "$w" -gt "$bw" ] 2>/dev/null; then bw="$w"; best="$f"; fi
      done
      echo "$best"
    }

    n=0; bad=0
    shopt -s nullglob nocaseglob
    for pass in 1 2 3; do
      skipped=0
      for f in "$inbox"/*.icns "$inbox"/*.png "$inbox"/*.svg "$inbox"/*.ico "$inbox"/*.jpg "$inbox"/*.jpeg "$inbox"/*.webp; do
        [ -f "$f" ] || continue
        age=$(( $(date +%s) - $(stat -c %Y "$f") ))
        if [ "$age" -lt 2 ]; then skipped=$((skipped+1)); continue; fi
        file="$(basename "$f")"
        ext="''${file##*.}"; ext="$(echo "$ext" | tr 'A-Z' 'a-z')"
        name="''${file%.*}"
        name="$(echo "$name" | tr 'A-Z ' 'a-z-' | sed -e 's/^lazure-//' -e 's/[^a-z0-9._-]//g')"
        [ -n "$name" ] || continue
        case "$name" in
          calendar|settings|calculator|notes|reminders|clock|weather|activity|preview|photos|browser|files|store|messages|trash|trash-full) out="$base/lazure-$name" ;;
          appstore|app-store|app_store) out="$base/lazure-store" ;;
          *) out="$base/$name" ;;
        esac
        tmp="$(mktemp -d)"
        ok=0; target=""; tmpout=""
        case "$ext" in
          svg)
            cp "$f" "$out.svg.new" && ok=1 && target="$out.svg" && tmpout="$out.svg.new" ;;
          icns)
            ( cd "$tmp" && ${pkgs.libicns}/bin/icns2png -x "$f" >/dev/null 2>&1 ) || true
            best="$(best_of_icns "$tmp")"
            if [ -z "$best" ]; then
              $IM "$f[0]" "$tmp/fallback.png" >/dev/null 2>&1 || true
              best="$(best_of_icns "$tmp")"
            fi
            if [ -n "$best" ] && fit_icon "$best" "$out.png.new"; then
              ok=1; target="$out.png"; tmpout="$out.png.new"
            fi ;;
          *)
            if fit_icon "$f[0]" "$out.png.new"; then
              ok=1; target="$out.png"; tmpout="$out.png.new"
            fi ;;
        esac
        rm -rf "$tmp"
        if [ "$ok" = 1 ]; then
          rm -f "$out.png" "$out.svg"
          mv -f "$tmpout" "$target"
          mv -f "$f" "$inbox/done/$file"
          n=$((n+1))
        else
          echo "$(date '+%F %T') failed: $file" >> "$log"
          rm -f "$out.png.new" "$out.svg.new"
          mv -f "$f" "$inbox/failed-$file" 2>/dev/null || true
          bad=$((bad+1))
        fi
      done
      [ "$skipped" -eq 0 ] && break
      sleep 2
    done

    date +%s%N > "$state/icons-stamp"
    lazure-ipc icons reload >/dev/null 2>&1 || true
    [ "$n" -gt 0 ] && notify-send -i image-x-generic "Icons imported" "$n icon(s) updated"
    [ "$bad" -gt 0 ] && notify-send -u critical "Icon import failed" "$bad file(s) — see $log"
    exit 0
  '')

  (pkgs.writeShellScriptBin "lazure-pactl" ''
    exec ${pkgs.pulseaudio}/bin/pactl "$@"
  '')

  (pkgs.writeShellScriptBin "lazure-game-profile" ''
    #!/usr/bin/env bash
    S="$HOME/.local/state/lazure-settings"; mkdir -p "$S"
    AUTO="$S/gaming-auto"; MANUAL="$S/gaming"
    case "''${1:-}" in
      on)
        touch "''${XDG_RUNTIME_DIR:-/tmp}/lazure-game"
        [ -f "$AUTO" ] && exit 0
        command -v powerprofilesctl >/dev/null 2>&1 && powerprofilesctl get > "$AUTO" 2>/dev/null || echo balanced > "$AUTO"
        hyprctl --batch "keyword decoration:blur:enabled 0 ; keyword decoration:shadow:enabled 0 ; keyword decoration:inactive_opacity 1.0" >/dev/null
        command -v powerprofilesctl >/dev/null 2>&1 && powerprofilesctl set performance >/dev/null 2>&1 || true
        ;;
      off)
        rm -f "''${XDG_RUNTIME_DIR:-/tmp}/lazure-game"
        [ -f "$AUTO" ] || exit 0
        prev="$(cat "$AUTO")"; rm -f "$AUTO"
        command -v powerprofilesctl >/dev/null 2>&1 && powerprofilesctl set "''${prev:-balanced}" >/dev/null 2>&1 || true
        [ -f "$MANUAL" ] && exit 0
        hyprctl --batch "keyword decoration:blur:enabled 1 ; keyword decoration:shadow:enabled 1 ; keyword decoration:inactive_opacity 0.85" >/dev/null
        ;;
    esac
  '')

  (pkgs.writeShellScriptBin "lazure-night-toggle" ''
    if pidof wlsunset >/dev/null 2>&1; then
      pkill -x wlsunset
    else
      setsid -f wlsunset -T 3501 -t 3500 -S 06:00 -s 20:00 >/dev/null 2>&1
      sleep 0.4
      pidof wlsunset >/dev/null 2>&1 || notify-send -i weather-clear-night "Night Shift" "Could not be turned on"
    fi
  '')

    (writeShellScriptBin "lazure-gaming-toggle" ''
      #!/usr/bin/env bash
      STATE_FILE="$HOME/.local/state/lazure-settings/gaming"
      if [ -f "$STATE_FILE" ]; then
        rm "$STATE_FILE"
        hyprctl keyword animations:enabled true
        hyprctl keyword decoration:blur:enabled true
        hyprctl keyword decoration:shadow:enabled true
        systemctl --user start lazure-keys.service
        notify-send -i applications-games "Game Mode" "Disabled (Normal Mode)"
      else
        touch "$STATE_FILE"
        hyprctl keyword animations:enabled false
        hyprctl keyword decoration:blur:enabled false
        hyprctl keyword decoration:shadow:enabled false
        systemctl --user stop lazure-keys.service
        notify-send -i applications-games "Game Mode" "Disabled animations"
      fi
    '')

    (writeShellScriptBin "lazure-cycle-app" ''
      cur=$(hyprctl -j activewindow)
      cls=$(printf '%s' "$cur" | ${pkgs.jq}/bin/jq -r '.class // empty')
      [ -n "$cls" ] || exit 0
      addr=$(hyprctl -j clients | ${pkgs.jq}/bin/jq -r --arg c "$cls" --arg a "$(printf '%s' "$cur" | ${pkgs.jq}/bin/jq -r .address)" --arg d "''${1:-next}" '
        [.[] | select(.class == $c and .mapped and .workspace.id > 0)] | sort_by(.address) as $w
        | ($w | map(.address) | index($a)) as $i
        | if ($w | length) < 2 or $i == null then empty
          elif $d == "prev" then $w[($i - 1 + ($w | length)) % ($w | length)].address
          else $w[($i + 1) % ($w | length)].address end')
      [ -n "$addr" ] && hyprctl dispatch focuswindow "address:$addr" >/dev/null
    '')

    (writeShellScriptBin "lazure-genie-unlock" ''
      for a in $(hyprctl -j clients | ${pkgs.jq}/bin/jq -r '.[] | select(.workspace.name == "special:minimized") | .address'); do
        hyprctl dispatch setprop "address:$a" no_focus 0 >/dev/null
      done
    '')

    (writeShellScriptBin "lazure-arrange" ''
      export PATH="${pkgs.jq}/bin:${pkgs.coreutils}/bin:${pkgs.gnused}/bin:$PATH"
      exec ${pkgs.bash}/bin/bash ${../shell/lazure-arrange.sh} "$@"
    '')

    (writeShellScriptBin "lazure-video" ''
      export PATH="${pkgs.ffmpeg}/bin:${pkgs.gawk}/bin:${pkgs.coreutils}/bin:${pkgs.gnused}/bin:$PATH"
      exec ${pkgs.bash}/bin/bash ${../shell/lazure-video.sh} "$@"
    '')

    (writeShellScriptBin "lazure-backup" ''
      export PATH="${pkgs.rsync}/bin:${pkgs.coreutils}/bin:${pkgs.findutils}/bin:${pkgs.gnused}/bin:${pkgs.gnugrep}/bin:${pkgs.gawk}/bin:${pkgs.util-linux}/bin:${pkgs.procps}/bin:${pkgs.libnotify}/bin:$PATH"
      exec ${pkgs.bash}/bin/bash ${../shell/lazure-backup.sh} "$@"
    '')

    (writeShellScriptBin "lazure-phone" ''
      export PATH="${pkgs.systemd}/bin:${pkgs.coreutils}/bin:${pkgs.gnused}/bin:${pkgs.gawk}/bin:${pkgs.python3}/bin:${pkgs.wl-clipboard}/bin:${pkgs.libnotify}/bin:$PATH"
      export TETHER_HELPER=${../shell/lazure-iphone.py}
      exec ${pkgs.bash}/bin/bash ${../shell/lazure-phone.sh} "$@"
    '')

    (writeShellScriptBin "lazure-language" ''
      export PATH="${pkgs.libnotify}/bin:${pkgs.coreutils}/bin:$PATH"
      exec ${pkgs.bash}/bin/bash ${../shell/lazure-language.sh} "$@"
    '')

    (writeShellScriptBin "lazure-layout" ''
      export PATH="${pkgs.jq}/bin:${pkgs.libnotify}/bin:${pkgs.gnused}/bin:${pkgs.gnugrep}/bin:${pkgs.coreutils}/bin:$PATH"
      exec ${pkgs.bash}/bin/bash ${../shell/lazure-layout.sh} "$@"
    '')

    (writeShellScriptBin "lazure-layout-toggle" ''
      exec lazure-layout toggle
    '')

    (writeShellScriptBin "lazure-dock-set-hover" ''
      #!/usr/bin/env bash
      STATE_DIR="$HOME/.local/state/lazure-settings"
      mkdir -p "$STATE_DIR"
      echo "$1" > "$STATE_DIR/dock-hover"
    '')

    (writeShellScriptBin "lazure-input-set" ''
      #!/usr/bin/env bash
      STATE_DIR="$HOME/.local/state/lazure-settings"
      F="$STATE_DIR/input"
      mkdir -p "$STATE_DIR"
      [ -n "$1" ] && [ -n "$2" ] || exit 1
      hyprctl keyword "$1" "$2" >/dev/null
      { grep -v -F -- "$1=" "$F" 2>/dev/null; echo "$1=$2"; } > "$F.tmp" && mv "$F.tmp" "$F"
    '')

    (writeShellScriptBin "lazure-cursor-shake" ''
      #!/usr/bin/env bash
      D="$HOME/.local/state/lazure-settings"
      case "$1" in on|off) mkdir -p "$D"; echo "$1" > "$D/cursor-shake" ;; esac
    '')

    (writeScriptBin "lazure-cursor-shake-daemon" ''
      #!${python3}/bin/python3
      import fcntl, json, os, re, signal, socket, struct, subprocess, sys, time, zlib

      RUN = os.environ.get("XDG_RUNTIME_DIR") or "/run/user/%d" % os.getuid()
      SIG = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
      SOCK = os.path.join(RUN, "hypr", SIG, ".socket.sock")
      STATE = os.path.expanduser("~/.local/state/lazure-settings/cursor-shake")
      THEME = os.environ.get("XCURSOR_THEME", "default")
      WINDOW = 0.7
      HOLD = 0.45
      SHRINK = 0.30
      MAXLEVEL = 5
      GAMES = r"minecraft|net-minecraft|vinegarhq|sober|steam_app_|gamescope|lutris|\.exe$|^cs2$|^dota2$|^factorio$|^terraria$|^hl2_linux$"
      EXTRA = os.path.expanduser("~/.local/state/lazure-settings/game-classes")
      _blk = [0.0, False]

      def blocked(now):
          if now - _blk[0] < 0.5:
              return _blk[1]
          b = False
          try:
              w = json.loads(hypr("j/activewindow") or "{}")
              fs = w.get("fullscreen", 0)
              pat = GAMES
              try:
                  with open(EXTRA) as f:
                      ex = [l.strip() for l in f if l.strip() and not l.strip().startswith("#")]
                  if ex:
                      pat += "|" + "|".join(ex)
              except OSError:
                  pass
              try:
                  rx = re.compile(pat, re.I)
              except re.error:
                  rx = re.compile(GAMES, re.I)
              b = bool(fs) or w.get("contentType") == "game" \
                  or bool(rx.search(w.get("class") or "")) or bool(rx.search(w.get("initialClass") or ""))
          except Exception:
              b = False
          _blk[0], _blk[1] = now, b
          return b

      def hypr(cmd):
          s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
          s.settimeout(0.5)
          s.connect(SOCK)
          s.sendall(cmd.encode())
          out = b""
          while True:
              d = s.recv(4096)
              if not d:
                  break
              out += d
          s.close()
          return out.decode(errors="replace")

      def out(line):
          try:
              sys.stdout.write(line + "\n")
              sys.stdout.flush()
          except BrokenPipeError:
              cleanup()

      def hide_real(on):
          try:
              hypr("keyword cursor:invisible %s" % ("true" if on else "false"))
          except Exception:
              pass

      def cleanup(*_):
          hide_real(False)
          os._exit(0)

      def enabled():
          try:
              with open(STATE) as f:
                  return f.read().strip() != "off"
          except OSError:
              return True

      def green_button(x, y):
          mons = json.loads(hypr("j/monitors"))
          spaces = {m["activeWorkspace"]["id"] for m in mons} | {m["specialWorkspace"]["id"] for m in mons if m["specialWorkspace"]["id"]}
          found = []
          for c in json.loads(hypr("j/clients")):
              bar = 30 if "titlebar" in c.get("tags", []) else 0
              dx, dy = x - c["at"][0], y - c["at"][1] + bar
              if c["mapped"] and not c["fullscreen"] and c["workspace"]["id"] in spaces and 0 <= dx <= 130 and 0 <= dy <= 64:
                  found.append((not c["floating"], c["focusHistoryID"], bar, dx, dy, c))
          if not found:
              return None
          _, _, bar, dx, dy, c = min(found, key=lambda f: f[:2])
          if not c["floating"]:
              try:
                  with open(os.path.join(os.path.dirname(STATE), "layout")) as f:
                      if f.read().strip() == "tiling":
                          return None
              except OSError:
                  pass
          if bar:
              return (c["address"], x - dx + 62, y - dy + 15) if abs(dx - 62.5) <= 9 and abs(dy - 15) <= 9 else None
          x0, y0, w, h = x - 58, y - 12, 72, 25
          ppm = subprocess.run(["${grim}/bin/grim", "-s", "1", "-g", "%d,%d %dx%d" % (x0, y0, w, h), "-t", "ppm", "-"],
                               capture_output=True, timeout=1).stdout
          head = ppm.split(b"\n", 3)
          if len(head) < 4 or head[1].split() != [b"%d" % w, b"%d" % h]:
              return None
          px = head[3]
          green, red = [], 0
          for i in range(w * h):
              r, g, b = px[i * 3], px[i * 3 + 1], px[i * 3 + 2]
              u, v = i % w, i // w
              if g > 140 and g - r > 70 and g - b > 60 and abs(u - 58) <= 12:
                  green.append((u, v))
              elif r > 190 and r - g > 80 and r - b > 80 and u < 34:
                  red += 1
          if not 50 <= len(green) <= 220 or red < 40:
              return None
          cx = x0 + sum(p[0] for p in green) / len(green)
          cy = y0 + sum(p[1] for p in green) / len(green)
          return (c["address"], round(cx), round(cy)) if abs(cx - x) <= 9 and abs(cy - y) <= 9 else None

      def theme_dirs():
          home = os.path.expanduser("~")
          dirs = [p for p in os.environ.get("XCURSOR_PATH", "").split(":") if p]
          dirs += [home + "/.local/share/icons", home + "/.icons"]
          dirs += [d + "/icons" for d in os.environ.get("XDG_DATA_DIRS", "").split(":") if d]
          dirs += [home + "/.nix-profile/share/icons", "/etc/profiles/per-user/%s/share/icons" % os.environ.get("USER", ""),
                   "/run/current-system/sw/share/icons", "/usr/share/icons"]
          return dirs

      def find_cursor():
          for d in theme_dirs():
              for name in ("left_ptr", "default", "arrow"):
                  p = os.path.join(d, THEME, "cursors", name)
                  if os.path.isfile(p):
                      return p
          return None

      def read_xcursor(path):
          data = open(path, "rb").read()
          if data[:4] != b"Xcur":
              return None
          hsize, _ver, ntoc = struct.unpack_from("<III", data, 4)
          best = None
          for i in range(ntoc):
              typ, sub, pos = struct.unpack_from("<III", data, hsize + i * 12)
              if typ == 0xfffd0002 and (best is None or sub > best[0]):
                  best = (sub, pos)
          if best is None:
              return None
          pos = best[1]
          _h, _t, _s, _v, w, h, xh, yh, _d = struct.unpack_from("<9I", data, pos)
          px = data[pos + 36: pos + 36 + w * h * 4]
          rows = []
          for y in range(h):
              row = bytearray(b"\x00")
              for x in range(w):
                  b, g, r, a = px[(y * w + x) * 4: (y * w + x) * 4 + 4]
                  if a and a < 255:
                      r, g, b = min(255, r * 255 // a), min(255, g * 255 // a), min(255, b * 255 // a)
                  row += bytes((r, g, b, a))
              rows.append(bytes(row))
          raw = b"".join(rows)

          def chunk(t, d):
              return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
          png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) \
              + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
          return png, w, h, xh, yh, best[0]

      def is_shake(hist):
          if len(hist) < 6:
              return False
          path = 0.0
          for a, b in zip(hist, hist[1:]):
              path += abs(b[1] - a[1]) + abs(b[2] - a[2])
          net = abs(hist[-1][1] - hist[0][1]) + abs(hist[-1][2] - hist[0][2])
          if path < 1100 or path < 3 * net:
              return False
          best = 0
          for k in (1, 2):
              rev, sign, run = 0, 0, 0.0
              for a, b in zip(hist, hist[1:]):
                  d = b[k] - a[k]
                  if d == 0:
                      continue
                  s = 1 if d > 0 else -1
                  if s != sign:
                      if sign != 0 and run > 40:
                          rev += 1
                      sign, run = s, 0.0
                  run += abs(d)
              best = max(best, rev)
          return best >= 3

      def main():
          if not SIG:
              sys.exit("not running under Hyprland")
          lock = open(os.path.join(RUN, "lazure-cursor-shake.lock"), "w")
          try:
              fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
          except OSError:
              sys.exit(0)
          signal.signal(signal.SIGTERM, cleanup)
          signal.signal(signal.SIGINT, cleanup)
          signal.signal(signal.SIGHUP, cleanup)
          hide_real(False)

          try:
              cur = find_cursor()
              img = read_xcursor(cur) if cur else None
          except Exception:
              img = None
          if img:
              pth = os.path.join(RUN, "lazure-cursor-shake.png")
              with open(pth, "wb") as f:
                  f.write(img[0])
              out("img %s %d %d %d %d %d" % (pth, img[1], img[2], img[3], img[4], img[5]))
          else:
              out("img - 0 0 0 0 0")

          hist, level, last_shake, last_move, fails = [], 0, 0.0, 0.0, 0
          active, hidden, done_at, armed, reveal_at = False, False, 0.0, False, 0.0
          lastp = None
          on, on_checked = True, 0.0
          rest, rest_at, button = None, 0.0, None
          while True:
              now = time.monotonic()
              if now - on_checked > 1.0:
                  on, on_checked = enabled(), now
              try:
                  x, y = (int(float(v)) for v in hypr("cursorpos").split(","))
                  fails = 0
              except Exception:
                  fails += 1
                  if fails > 20 or not os.path.exists(SOCK):
                      cleanup()
                  time.sleep(0.5)
                  continue
              if not hist or (x, y) != hist[-1][1:]:
                  last_move = now
              hist.append((now, x, y))
              while hist and now - hist[0][0] > WINDOW:
                  hist.pop(0)

              if button and (abs(x - button[0]) > 12 or abs(y - button[1]) > 12):
                  button = None
                  out("y")
              if rest is None or abs(x - rest[0]) > 6 or abs(y - rest[1]) > 6:
                  rest, rest_at = (x, y), now
              elif rest_at and now - rest_at > 0.55:
                  rest_at = 0.0
                  try:
                      hit = None if active or blocked(now) else green_button(x, y)
                  except Exception:
                      hit = None
                  if hit:
                      button = hit[1:]
                      out("z %s %d %d" % hit)

              if on and not armed and len(hist) > 2:
                  travel = sum(abs(b[1] - a[1]) + abs(b[2] - a[2]) for a, b in zip(hist, hist[1:]))
                  if travel > 450 and not blocked(now):
                      armed = True
                      out("a")
              if armed and not active and now - last_move > 2.0:
                  armed = False
                  out("d")

              if on and now - last_move < 0.12 and is_shake(hist) and (active or not blocked(now)):
                  last_shake = now
                  if level < MAXLEVEL:
                      level += 1
                      if not active:
                          active = True
                          out("p %d %d" % (x, y))
                          lastp = (x, y)
                      out("g %d" % level)
                  done_at = reveal_at = 0.0
              elif level > 0 and now - last_shake > HOLD:
                  level = 0
                  out("g 0")
                  done_at = now + SHRINK

              if active:
                  if (x, y) != lastp:
                      out("p %d %d" % (x, y))
                      lastp = (x, y)
                  if not hidden and not reveal_at:
                      hide_real(True)
                      hidden = True
                  if done_at and now >= done_at:
                      hide_real(False)
                      try:
                          hypr("dispatch movecursor %d %d" % (x, y))
                      except Exception:
                          pass
                      hidden, done_at, reveal_at = False, 0.0, now + 1.4
                  if reveal_at and now >= reveal_at:
                      active, reveal_at = False, 0.0
                      out("h")

              if active:
                  time.sleep(1 / 120)
              elif now - last_move < 1.5:
                  time.sleep(1 / 40)
              else:
                  time.sleep(1 / 8)

      if __name__ == "__main__":
          main()
    '')

    (writeShellScriptBin "lazure-trackpad-daemon" ''
      exec ${python3}/bin/python3 -u ${../shell/lazure-trackpad.py}
    '')

    (writeShellScriptBin "lazure-trackpad" ''
      #!/usr/bin/env bash
      F="$HOME/.local/state/lazure-settings/trackpad"
      if [ "$1" = set ]; then
        mkdir -p "$(dirname "$F")"; touch "$F"
        t="$(grep -v "^$2=" "$F")"; printf '%s\n' "$t" "$2=$3" | sed '/^$/d' > "$F"
        case "$2" in fingers|drag3|spaces|zoom|rightclick) ;; *) exit 0 ;; esac
      fi
      get() { v="$(sed -n "s/^$1=//p" "$F" 2>/dev/null | tail -n 1)"; echo "''${v:-$2}"; }
      hk() { hyprctl keyword "$@" >/dev/null; }
      n=3; d3=0; cf=true
      [ "$(get fingers 3)" = 4 ] && n=4
      [ "$(get drag3 off)" = on ] && { n=4; d3=1; }
      [ "$(get rightclick two)" = corner ] && cf=false
      hk input:touchpad:drag_3fg $d3
      hk input:touchpad:clickfinger_behavior $cf
      hk gesture "3, horizontal, unset"; hk gesture "4, horizontal, unset"; hk gesture "3, pinch, unset"
      [ "$(get spaces on)" = off ] || hk gesture "$n, horizontal, workspace"
      if [ "$(get zoom on)" = off ] || [ $d3 = 1 ]; then hk cursor:zoom_factor 1
      else hk gesture "3, pinch, cursorZoom, 1, live"; fi
      exit 0
    '')

    (writeShellScriptBin "lazure-input-restore" ''
      #!/usr/bin/env bash
      F="$HOME/.local/state/lazure-settings/input"
      [ -f "$F" ] || exit 0
      while IFS='=' read -r k v; do
        [ -n "$k" ] && [ -n "$v" ] && hyprctl keyword "$k" "$v" >/dev/null
      done < "$F"
    '')

    (writeShellScriptBin "lazure-dock-set-autohide" ''
      #!/usr/bin/env bash
      STATE_DIR="$HOME/.local/state/lazure-settings"
      mkdir -p "$STATE_DIR"
      case "''${1:-off}" in
        always|smart) echo "$1" > "$STATE_DIR/dock-autohide" ;;
        *)            echo "off" > "$STATE_DIR/dock-autohide" ;;
      esac
    '')

    (writeShellScriptBin "lazure-appearance" ''
      #!/usr/bin/env bash
      S="$HOME/.local/state/lazure-settings"
      F="$S/appearance"
      mkdir -p "$S"
      cur="$(sed -n 's/^mode=//p' "$F" 2>/dev/null | head -n1)"
      [ -n "$cur" ] || cur=dark
      hour=$(date +%H); hour=$((10#$hour))
      if [ "$cur" = auto ]; then
        if [ "$hour" -ge 19 ] || [ "$hour" -lt 7 ]; then eff=dark; else eff=light; fi
      else
        eff="$cur"
      fi
      write_key() {
        local content
        content="$({ grep -v "^$1=" "$F" 2>/dev/null; echo "$1=$2"; })"
        printf '%s\n' "$content" > "$F"
      }
      if [ "''${1:-}" = accent ]; then
        [ -n "''${2:-}" ] || exit 1
        write_key accent "$2"
        exit 0
      fi
      if [ "''${1:-}" = refract ]; then
        case "''${2:-}" in on|off) write_key refract "$2" ;; *) exit 1 ;; esac
        exit 0
      fi
      case "''${1:-toggle}" in
        light|dark|auto) new="$1" ;;
        toggle) if [ "$eff" = dark ]; then new=light; else new=dark; fi ;;
        *) echo "usage: lazure-appearance light|dark|auto|toggle|accent <color>" >&2; exit 1 ;;
      esac
      write_key mode "$new"

      if [ "$new" = auto ]; then
        if [ "$hour" -ge 19 ] || [ "$hour" -lt 7 ]; then eff=dark; else eff=light; fi
      else
        eff="$new"
      fi
      if command -v gsettings >/dev/null 2>&1; then
        if [ "$eff" = dark ]; then
          gsettings set org.gnome.desktop.interface color-scheme prefer-dark 2>/dev/null
          gsettings set org.gnome.desktop.interface gtk-theme WhiteSur-Dark 2>/dev/null
        else
          gsettings set org.gnome.desktop.interface color-scheme prefer-light 2>/dev/null
          gsettings set org.gnome.desktop.interface gtk-theme WhiteSur-Light 2>/dev/null
        fi
      fi
    '')

    (writeShellScriptBin "lazure-brightness" ''
      #!/usr/bin/env bash
      case "''${1:-}" in
        up)   brightnessctl -c backlight -q set 5%+ ;;
        down) brightnessctl -c backlight -q set 5%- ;;
        *) exit 1 ;;
      esac
      V=$(brightnessctl -c backlight -m 2>/dev/null | cut -d, -f4 | tr -d %)
      [ -n "$V" ] && lazure-ipc osd brightness "$(awk -v v="$V" 'BEGIN { printf "%.3f", v/100 }')"
    '')

    (writeShellScriptBin "lazure-clock-set" ''
      #!/usr/bin/env bash
      S="$HOME/.local/state/lazure-settings"
      mkdir -p "$S"
      case "$1" in
        24h)     echo "''${2:-on}" > "$S/clock24" ;;
        seconds) echo "''${2:-off}" > "$S/clock-seconds" ;;
        *) exit 1 ;;
      esac
    '')

    (writeShellScriptBin "lazure-sound-manager" ''
      #!/usr/bin/env bash
      exec pavucontrol --tab=2
    '')

    (writeShellScriptBin "lazure-dock-resize" ''
      #!/usr/bin/env bash
      STATE_FILE="$HOME/.local/state/lazure-settings/dock"
      ICON_SIZE=44
      MARGIN=4
      [ -f "$STATE_FILE" ] && source "$STATE_FILE"
      
      if [ "$1" == "up" ]; then
        ICON_SIZE=$((ICON_SIZE + 2))
      else
        ICON_SIZE=$((ICON_SIZE - 2))
      fi
      
      if [ "$ICON_SIZE" -lt 32 ]; then ICON_SIZE=32; fi
      if [ "$ICON_SIZE" -gt 96 ]; then ICON_SIZE=96; fi
      
      lazure-dock-set "$ICON_SIZE" "$MARGIN"
    '')

    (writeShellScriptBin "lazure-set-wallpaper" ''
      #!/usr/bin/env bash
      set -euo pipefail
      STATE_DIR="$HOME/.local/state/lazure-settings"
      STATE_FILE="$STATE_DIR/wallpaper"
      mkdir -p "$STATE_DIR"

      prep() {
        local src="$1" W H key out
        read -r W H < <(hyprctl monitors -j 2>/dev/null | jq -r 'max_by(.width) | "\(.width) \(.height)"' 2>/dev/null || echo "1920 1080")
        [ "''${W:-0}" -gt 0 ] 2>/dev/null || { W=1920; H=1080; }
        key="$(printf '%s' "$src$(stat -c %Y "$src" 2>/dev/null)''${W}x''${H}" | md5sum | cut -d' ' -f1)"
        out="$HOME/.cache/lazure-wallpapers/$key.jpg"
        if [ ! -s "$out" ]; then
          mkdir -p "$HOME/.cache/lazure-wallpapers"
          if magick -define jpeg:size="$((W*2))x$((H*2))" "$src[0]" -resize "''${W}x''${H}^>" -quality 90 "$out.tmp.jpg" 2>/dev/null; then
            mv -f "$out.tmp.jpg" "$out"
          else
            rm -f "$out.tmp.jpg"; echo "$src"; return 0
          fi
          find "$HOME/.cache/lazure-wallpapers" -type f -mtime +30 -delete 2>/dev/null || true
        fi
        echo "$out"
      }
      DYN="$STATE_DIR/dynamic-wallpaper"
      phase() {
        h=$(date +%-H)
        if [ "$h" -ge 6 ] && [ "$h" -lt 8 ]; then echo dawn
        elif [ "$h" -ge 8 ] && [ "$h" -lt 17 ]; then echo day
        elif [ "$h" -ge 17 ] && [ "$h" -lt 20 ]; then echo dusk
        else echo night; fi
      }
      variant() {
        local src="$1" ph out
        grep -q on "$DYN" 2>/dev/null || { echo "$src"; return 0; }
        ph="$(phase)"
        [ "$ph" = day ] && { echo "$src"; return 0; }
        out="''${src%.*}-$ph.jpg"
        if [ ! -s "$out" ]; then
          case "$ph" in
            dawn)  magick "$src" -modulate 96,108 -fill "#ffb070" -colorize 12% -quality 90 "$out.tmp.jpg" ;;
            dusk)  magick "$src" -modulate 86,112 -fill "#ff6a2a" -colorize 18% -quality 90 "$out.tmp.jpg" ;;
            *)     magick "$src" -modulate 42,78 -fill "#14204d" -colorize 30% -quality 90 "$out.tmp.jpg" ;;
          esac && mv -f "$out.tmp.jpg" "$out" || { rm -f "$out.tmp.jpg"; echo "$src"; return 0; }
        fi
        echo "$out"
      }
      APPLIED=""
      SET_OK=0

      apply() {
        local img="$1"
        [ -f "$img" ] || return 0
        img="$(variant "$(prep "$img")")"
        phase > "$STATE_DIR/dynamic-phase"
        APPLIED="$img"
        hyprctl hyprpaper preload "$img" >/dev/null 2>&1 || true
        SET_OK=0
        for j in $(seq 1 40); do
          case "$(hyprctl hyprpaper wallpaper ",$img" 2>&1 | tr 'A-Z' 'a-z')" in
            *"not preloaded"*|*fail*|*error*|*invalid*|*"couldn't"*|*"no such"*) sleep 0.1 ;;
            *) SET_OK=1; break ;;
          esac
        done
        ln -sf "$img" "$STATE_DIR/current-wallpaper"
        printf '%s\n' "$img" > "$STATE_DIR/wallpaper-applied"
        hyprctl hyprpaper unload unused >/dev/null 2>&1 || true
        
        BRIGHTNESS=128
        if command -v magick &> /dev/null; then
          BRIGHTNESS=$(magick "$img" -colorspace gray -resize 1x1 -format "%[fx:int(mean*255)]" info: 2>/dev/null || echo 128)
        elif command -v convert &> /dev/null; then
          BRIGHTNESS=$(convert "$img" -colorspace gray -resize 1x1 -format "%[fx:int(mean*255)]" info: 2>/dev/null || echo 128)
        fi

        if command -v magick >/dev/null 2>&1; then IM=magick; IDENT="magick identify"; else IM=convert; IDENT=identify; fi
        IW=$($IDENT -format %w "$img[0]" 2>/dev/null || echo 0)
        IH=$($IDENT -format %h "$img[0]" 2>/dev/null || echo 0)
        SIZE=$(hyprctl monitors -j 2>/dev/null | jq -r '.[0] | "\(.width) \(.height)"' 2>/dev/null)
        SW=''${SIZE% *}; SH=''${SIZE#* }
        LCOL="#f5f5f7"; RCOL="#f5f5f7"; CCOL="#f5f5f7"; CT="#ffffff"
        if [ "$IW" -gt 0 ] 2>/dev/null && [ "$IH" -gt 0 ] 2>/dev/null && [ "''${SW:-0}" -gt 0 ] 2>/dev/null; then
          GEO=$(awk -v iw="$IW" -v ih="$IH" -v sw="$SW" -v sh="$SH" 'BEGIN {
            s = (sw/iw > sh/ih) ? sw/iw : sh/ih; vw = sw/s; vh = sh/s
            x0 = (iw - vw)/2; y0 = (ih - vh)/2
            printf "%d %d %d %d %d %d %d %d %d", 380/s, 36/s, x0, y0, vw, x0 + (sw/2 - 300)/s, y0 + (sh*0.075 - 8)/s, 600/s, 230/s }')
          set -- $GEO
          LW=$1; BH=$2; X0=$3; Y0=$4; VW=$5; CX=$6; CY=$7; CW=$8; CH=$9
          RX=$((X0 + VW - LW))
          LB=$($IM "$img" -crop "$LW"x"$BH"+"$X0"+"$Y0" +repage -colorspace gray -resize 1x1 -format "%[fx:int(mean*255)]" info: 2>/dev/null || echo 128)
          RB=$($IM "$img" -crop "$LW"x"$BH"+"$RX"+"$Y0" +repage -colorspace gray -resize 1x1 -format "%[fx:int(mean*255)]" info: 2>/dev/null || echo 128)
          [ "$LB" -gt 130 ] 2>/dev/null && LCOL="#1d1d1f"
          [ "$RB" -gt 130 ] 2>/dev/null && RCOL="#1d1d1f"
          CB=$($IM "$img" -crop "$CW"x"$CH"+"$CX"+"$CY" +repage -colorspace gray -resize 1x1 -format "%[fx:int(mean*255)]" info: 2>/dev/null || echo 128)
          [ "$CB" -gt 130 ] 2>/dev/null && CCOL="#1d1d1f"
          CT=$($IM "$img" -crop "$CW"x"$CH"+"$CX"+"$CY" +repage -alpha off -resize 1x1 -format "#%[hex:u.p{0,0}]" info: 2>/dev/null || echo "#ffffff")
          case "$CT" in \#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]) ;; *) CT="#ffffff" ;; esac
        else
          [ "$BRIGHTNESS" -gt 130 ] && { LCOL="#1d1d1f"; RCOL="#1d1d1f"; CCOL="#1d1d1f"; }
        fi
        printf 'left=%s\nright=%s\n' "$LCOL" "$RCOL" > "$STATE_DIR/menubar-colors"

        printf 'clock=%s\nstatus=%s\ntint=%s\n' "$CCOL" "$RCOL" "$CT" > "$STATE_DIR/lock-colors"

        if [ "$BRIGHTNESS" -gt 130 ]; then
          echo 'window#waybar { background-color: transparent; color: #1d1d1f; }' > "$STATE_DIR/waybar-overrides.css"
        else
          echo 'window#waybar { background-color: transparent; color: #f5f5f7; }' > "$STATE_DIR/waybar-overrides.css"
        fi
        
      }

      if [ "''${1:-}" = "--dynamic" ]; then
        case "''${2:-tick}" in
          on)  echo on > "$DYN" ;;
          off) echo off > "$DYN" ;;
          *)   grep -q on "$DYN" 2>/dev/null || exit 0
               if [ "$(cat "$STATE_DIR/dynamic-phase" 2>/dev/null)" = "$(phase)" ]; then exit 0; fi ;;
        esac
        img="$(cat "$STATE_FILE" 2>/dev/null || true)"
        [ -f "$img" ] || exit 0
        apply "$img"
        exit 0
      fi

      if [ "''${1:-}" = "--restore" ]; then
        exec >"$STATE_DIR/wallpaper-restore.log" 2>&1
        echo "start $(date '+%T')  state=$(cat "$STATE_FILE" 2>/dev/null)  HIS=''${HYPRLAND_INSTANCE_SIGNATURE:-none}"
        set -x
        if [ -f "$STATE_FILE" ]; then
          img="$(cat "$STATE_FILE")"
          [ -f "$img" ] || exit 0
          for i in $(seq 1 40); do
            pgrep -x hyprpaper >/dev/null 2>&1 \
              && [ -n "$(hyprctl monitors -j 2>/dev/null | jq -r '.[0].name // empty' 2>/dev/null)" ] && break
            sleep 0.5
          done
          for i in 1 2 3 4 5; do
            apply "$img"
            [ "$SET_OK" = 1 ] && break
            sleep 1
            hyprctl hyprpaper listactive 2>/dev/null | grep -qF "$APPLIED" && break
          done
          echo "listactive: $(hyprctl hyprpaper listactive 2>&1)"
        fi
        exit 0
      fi

      img="''${1:?usage: lazure-set-wallpaper <image>}"
      echo "$img" > "$STATE_FILE"
      apply "$img"
    '')

    (writeShellScriptBin "lazure-icon-bbox" ''
      #!/usr/bin/env bash
      IM=${pkgs.imagemagick}/bin/magick
      C="''${XDG_CACHE_HOME:-$HOME/.cache}/lazure-icon-bbox"
      mkdir -p "$C"
      for f in "$@"; do
        [ -f "$f" ] || continue
        k="$(printf '%s' "$f" | sha1sum | cut -c1-20)-$(stat -c %Y "$f")"
        if [ -f "$C/$k" ]; then
          v="$(cat "$C/$k")"
        else
          d="$(timeout 8 "$IM" -background none -density 192 "$f[0]" -resize 256x256 -gravity center -extent 256x256 \
                 -alpha extract -threshold 20% -trim -format '%w %h' info: 2>/dev/null)" || d=""
          read -r w h <<<"$d"
          if [ -n "$w" ] && [ "$w" -ge 8 ] 2>/dev/null; then
            m=$(( w > h ? w : h ))
            v="$(awk -v m="$m" 'BEGIN { printf "%.3f", m / 256 }')"
          else
            v=1
          fi
          echo "$v" > "$C/$k"
        fi
        printf '%s\t%s\n' "$f" "$v"
      done
    '')

    (writeShellScriptBin "lazure-dock-set" ''
      #!/usr/bin/env bash
      set -euo pipefail
      ICON_SIZE="''${1:-40}"
      MARGIN="''${2:-4}"
      STATE_DIR="$HOME/.local/state/lazure-settings"
      mkdir -p "$STATE_DIR"
      printf 'ICON_SIZE=%s\nMARGIN=%s\n' "$ICON_SIZE" "$MARGIN" > "$STATE_DIR/dock"
    '')

    (writeShellScriptBin "lazure-settings" ''
      #!/usr/bin/env bash
      CFG="$HOME/.config/quickshell/lazure"
      if [ -n "''${1:-}" ]; then
        exec ${pkgs.quickshell}/bin/qs -p "$CFG" ipc call settings openPage "$1"
      else
        exec ${pkgs.quickshell}/bin/qs -p "$CFG" ipc call settings open
      fi
    '')

    (writeShellScriptBin "lazure-picker-portal" ''
      multiple="$1"; directory="$2"; save="$3"; path="$4"; out="$5"
      mode=file; [ "$directory" = 1 ] && mode=folder; [ "$save" = 1 ] && mode=save
      dir="$path"; name=""
      if [ "$mode" = save ]; then dir=$(${pkgs.coreutils}/bin/dirname "$path"); name=$(${pkgs.coreutils}/bin/basename "$path")
      elif [ -n "$path" ] && [ ! -d "$path" ]; then dir=$(${pkgs.coreutils}/bin/dirname "$path"); fi
      rm -f "$out.done"
      ${pkgs.quickshell}/bin/qs -p "$HOME/.config/quickshell/lazure" ipc call picker portal "$mode" "$multiple" "$dir" "$name" "$out" || exit 1
      while [ ! -e "$out.done" ]; do
        ${pkgs.coreutils}/bin/sleep 0.2
        ${pkgs.procps}/bin/pgrep -f "quickshell.*lazure" >/dev/null || exit 1
      done
      rm -f "$out.done"
    '')

    (writeShellScriptBin "lazure-ipc" ''
      #!/usr/bin/env bash
      exec ${pkgs.quickshell}/bin/qs -p "$HOME/.config/quickshell/lazure" ipc call "$@"
    '')

    (writeShellScriptBin "lazure-photos-index" ''
      export PATH="${pkgs.ffmpeg}/bin:$PATH"
      exec ${pkgs.python3.withPackages (ps: [ ps.pillow ])}/bin/python3 -I ${../shell/photos-index.py} "$@"
    '')

    (writeShellScriptBin "sori" ''
      export PATH="${lib.makeBinPath (with pkgs; [ pulseaudio pipewire playerctl brightnessctl glib libnotify wl-clipboard networkmanager bluez xdg-utils systemd coreutils gnused gnugrep ])}:$PATH"
      exec ${pkgs.python3.withPackages (ps: [ ps.sherpa-onnx ps.onnxruntime ps.numpy ps.soundfile ])}/bin/python3 -I ${../shell/sori}/sori.py "$@"
    '')

    (writeShellScriptBin "lazure-store-index" ''
      exec ${pkgs.python3}/bin/python3 -I ${../shell/store-index.py} "$@"
    '')

    (writeShellScriptBin "lazure-lock" ''
      #!/usr/bin/env bash
      if [ -e /etc/pam.d/quickshell-lock ]; then
        tries=1; [ "''${1:-}" = "--wait" ] && tries=60
        for _ in $(seq "$tries"); do
          lazure-ipc lock lock >/dev/null 2>&1 && exit 0
          sleep 0.5
        done
      fi
      pidof hyprlock >/dev/null 2>&1 || exec hyprlock
    '')

    (writeShellScriptBin "lazure-desktop-click" ''
      #!/usr/bin/env bash
      [ -e "''${XDG_RUNTIME_DIR:-/tmp}/lazure-game" ] && exit 0
      POS=$(hyprctl cursorpos 2>/dev/null) || exit 0
      X=$(printf '%.0f' "$(echo "$POS" | cut -d, -f1 | tr -d ' ')" 2>/dev/null)
      Y=$(printf '%.0f' "$(echo "$POS" | cut -d, -f2 | tr -d ' ')" 2>/dev/null)
      [ -n "$X" ] && [ -n "$Y" ] || exit 0
      WS=$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]')
      hyprctl clients -j | jq -e --argjson x "$X" --argjson y "$Y" --argjson ws "$WS" \
        'any(.[]; .mapped and (.hidden | not) and (.workspace.id as $i | $ws | index($i)) and $x >= .at[0] and $x < (.at[0] + .size[0]) and $y >= .at[1] and $y < (.at[1] + .size[1]))' >/dev/null && exit 0
      hyprctl layers -j | jq -e --argjson x "$X" --argjson y "$Y" \
        'any(.[].levels | to_entries[] | select(.key == "2" or .key == "3") | .value[];
             (.namespace | IN("quickshell-dock", "cursor-shake", "genie", "arrange", "quickshell-osd", "stage-strip") | not)
             and $x >= .x and $x < (.x + .w) and $y >= .y and $y < (.y + .h))' >/dev/null && exit 0
      [ "$(lazure-ipc dock contains "$X" "$Y" 2>/dev/null)" = "true" ] && exit 0
      exec lazure-ipc widgets menu "$X" "$Y"
    '')

    (writeShellScriptBin "lazure-idle-apply" ''
      #!/usr/bin/env bash
      S="$HOME/.local/state/lazure-settings"; I="$S/idle"; OUT="$S/hypridle.conf"
      mkdir -p "$S"
      g() { v=$(sed -n "s/^$1=//p" "$I" 2>/dev/null | head -n1); echo "''${v:-$2}"; }
      {
        echo "general {"
        echo "  lock_cmd = lazure-lock"
        [ "$(g sleeplock on)" = off ] || echo "  before_sleep_cmd = loginctl lock-session"
        echo "  after_sleep_cmd = hyprctl dispatch dpms on"
        echo "  ignore_dbus_inhibit = false"
        echo "}"
        if [ "$(g enabled on)" != off ]; then
          d=$(g dim 5); l=$(g lock 8); o=$(g off 10); z=$(g sleep 30)
          if [ "$d" -gt 0 ] 2>/dev/null; then
            printf 'listener {\n  timeout = %s\n  on-timeout = brightnessctl -s set 10%%\n  on-resume = brightnessctl -r\n}\n' $((d*60))
          fi
          if [ "$l" -gt 0 ] 2>/dev/null; then
            printf 'listener {\n  timeout = %s\n  on-timeout = loginctl lock-session\n}\n' $((l*60))
          fi
          if [ "$o" -gt 0 ] 2>/dev/null; then
            printf 'listener {\n  timeout = %s\n  on-timeout = hyprctl dispatch dpms off\n  on-resume = hyprctl dispatch dpms on\n}\n' $((o*60))
          fi
          if [ "$z" -gt 0 ] 2>/dev/null; then
            printf 'listener {\n  timeout = %s\n  on-timeout = systemctl suspend\n}\n' $((z*60))
          fi
        fi
      } > "$OUT"
      pkill -x hypridle 2>/dev/null
      sleep 0.3
      setsid -f hypridle -c "$OUT" >/dev/null 2>&1
    '')

    (writeShellScriptBin "lazure-idle-set" ''
      #!/usr/bin/env bash
      S="$HOME/.local/state/lazure-settings"; I="$S/idle"
      mkdir -p "$S"; touch "$I"
      case "$1" in enabled|sleeplock|dim|lock|off|sleep) ;; *) echo "usage: lazure-idle-set enabled|sleeplock on|off | dim|lock|off|sleep <minutes>" >&2; exit 1 ;; esac
      [ -n "$2" ] || exit 1
      content="$({ grep -v "^$1=" "$I"; echo "$1=$2"; })"
      printf '%s\n' "$content" > "$I"
      exec lazure-idle-apply
    '')

    (pkgs.stdenv.mkDerivation {
      pname = "lazure-browser";
      version = "1.0";
      src = ../browser;
      nativeBuildInputs = [ pkgs.wrapGAppsHook4 pkgs.gobject-introspection pkgs.makeWrapper ];
      buildInputs = [ pkgs.gtk4 pkgs.webkitgtk_6_0 pkgs.glib-networking pkgs.libsoup_3 pkgs.gsettings-desktop-schemas pkgs.adwaita-icon-theme ];
      dontBuild = true;
      installPhase = ''
        mkdir -p $out/bin $out/share/lazure-browser
        cp browser.py glass.py trackers.txt $out/share/lazure-browser/
        makeWrapper ${pkgs.python3.withPackages (ps: [ ps.pygobject3 ])}/bin/python3 $out/bin/lazure-browser \
          --run '${pkgs.glib.bin}/bin/gapplication launch dev.lazure.Browser "$@" 2>/dev/null && exit 0' \
          --add-flags $out/share/lazure-browser/browser.py
      '';
    })
]
