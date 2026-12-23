#!/usr/bin/env bash
#
#
set -u
ST="$HOME/.local/state/lazure-settings"
CONF="$ST/backup.conf"
EXC="$ST/backup-exclude"
STATUS="$ST/backup-status"
RUN="${XDG_RUNTIME_DIR:-/tmp}/lazure-backup"
mkdir -p "$ST" "$RUN"
HOSTN=$(cat /etc/hostname 2>/dev/null || hostname 2>/dev/null || echo nixos)
HOSTN=${HOSTN%%.*}

conf() { [ -f "$CONF" ] && sed -n "s/^$1=//p" "$CONF" | tail -n1; }
setconf() {
  touch "$CONF"
  grep -v "^$1=" "$CONF" > "$CONF.tmp" 2>/dev/null
  printf '%s=%s\n' "$1" "$2" >> "$CONF.tmp"
  mv "$CONF.tmp" "$CONF"
}
DEST=$(conf DEST)
ROOT=""
[ -n "$DEST" ] && ROOT="$DEST/Backups.lazure/$HOSTN"

sget() { [ -f "$STATUS" ] && sed -n "s/^$1=//p" "$STATUS" | tail -n1; }
sset() {
  local tmp="$STATUS.$$" k
  [ -f "$STATUS" ] && cp "$STATUS" "$tmp" || : > "$tmp"
  while [ $# -ge 2 ]; do
    k=$1
    grep -v "^$k=" "$tmp" > "$tmp.2"; mv "$tmp.2" "$tmp"
    printf '%s=%s\n' "$k" "$(printf '%s' "$2" | tr '\n' ' ')" >> "$tmp"
    shift 2
  done
  mv "$tmp" "$STATUS"
}
notify() { command -v notify-send >/dev/null && notify-send -a "Backups" -i lazure-backups "Backups" "$1" 2>/dev/null; return 0; }

default_excludes() {
  [ -f "$EXC" ] && return
  cat > "$EXC" <<'E'
# rsync patterns, one per line (/ = your home folder). # = comment
/.cache/
/.local/share/Trash/
/.local/share/Steam/
/.steam/
/.var/app/*/cache/
/.mozilla/firefox/*/cache2/
/.config/*/Cache/
/.config/*/GPUCache/
/.npm/
/.cargo/registry/
/.gradle/caches/
/.local/state/lazure-settings/backup-status
/.thumbnails/
node_modules/
__pycache__/
*.tmp
*.part
/Downloads/*.iso
E
}

dest_ok() {
  [ -n "$DEST" ] || return 1
  [ -d "$DEST" ] && [ -w "$DEST" ] || return 2
  case "$DEST" in /run/media/*|/media/*|/mnt/*|/mnt)
    [ "$(findmnt -n -o TARGET --target "$DEST" 2>/dev/null)" != "/" ] || return 2 ;;
  esac
  mkdir -p "$ROOT" 2>/dev/null || return 2
  if [ ! -f "$ROOT/.hardlinks-ok" ]; then
    : > "$ROOT/.probe" 2>/dev/null || return 2
    if ln "$ROOT/.probe" "$ROOT/.probe2" 2>/dev/null; then rm -f "$ROOT/.probe" "$ROOT/.probe2"; : > "$ROOT/.hardlinks-ok"
    else rm -f "$ROOT/.probe" "$ROOT/.probe2"; return 3; fi
  fi
  return 0
}

snapshots() { [ -n "$ROOT" ] && [ -d "$ROOT" ] && ls -1 "$ROOT" 2>/dev/null | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}$' | sort -r; }

refresh() {
  local free="" total="" n last ok msg
  dest_ok; ok=$?
  case $ok in
    0) msg="";;
    1) msg="No backup disk selected";;
    2) msg="Backup disk not available";;
    3) msg="This disk can't be used (no hard link support – use ext4, btrfs or xfs)";;
  esac
  if [ $ok -eq 0 ]; then
    read -r total free < <(df -B1 --output=size,avail "$DEST" 2>/dev/null | tail -n1)
  fi
  n=$(snapshots | wc -l)
  last=$(snapshots | head -n1)
  local st; st=$(sget state)
  if [ "$st" = "running" ] && ! pgrep -F "$RUN/pid" >/dev/null 2>&1; then st="idle"; fi
  sset state "${st:-idle}" dest "$DEST" root "$ROOT" auto "$(conf AUTO)" ok "$ok" destmsg "$msg" free "${free:-}" total "${total:-}" \
       count "$n" latest "$last"
}

thin() {
  [ -n "$ROOT" ] && [ -d "$ROOT" ] || return
  local now day week s t age keep seenD="" seenW="" list
  now=$(date +%s)
  list=$(snapshots)
  local latest; latest=$(echo "$list" | head -n1)
  for s in $list; do
    t=$(date -d "${s:0:10} ${s:11:2}:${s:13:2}:${s:15:2}" +%s 2>/dev/null) || continue
    age=$(( now - t ))
    keep=0
    if [ "$s" = "$latest" ] || [ $age -lt 86400 ]; then keep=1
    elif [ $age -lt $(( 30 * 86400 )) ]; then
      day=${s:0:10}
      case " $seenD " in *" $day "*) ;; *) keep=1; seenD="$seenD $day";; esac
    else
      week=$(date -d "${s:0:10}" +%G-%V)
      case " $seenW " in *" $week "*) ;; *) keep=1; seenW="$seenW $week";; esac
    fi
    [ $keep -eq 1 ] || rm -rf --one-file-system "$ROOT/$s"
  done
  while :; do
    local pct; pct=$(df --output=pcent "$DEST" 2>/dev/null | tail -n1 | tr -dc 0-9)
    [ -n "$pct" ] && [ "$pct" -ge 90 ] || break
    [ "$(snapshots | wc -l)" -gt 1 ] || break
    rm -rf --one-file-system "$ROOT/$(snapshots | tail -n1)"
  done
}

backup() {
  exec 9>"$RUN/lock"
  flock -n 9 || { echo "already running"; return 0; }
  default_excludes
  dest_ok; local ok=$?
  if [ $ok -ne 0 ]; then refresh; [ "${1:-}" = "auto" ] || notify "$(sget destmsg)"; return 1; fi
  local name prev tmp rc started
  name=$(date +%Y-%m-%d-%H%M%S)
  started=$(date +%s)
  tmp="$ROOT/in-progress"
  prev=""
  [ -L "$ROOT/Latest" ] && [ -d "$ROOT/Latest/" ] && prev=$(readlink -f "$ROOT/Latest")
  [ -z "$prev" ] && prev=$(snapshots | head -n1) && [ -n "$prev" ] && prev="$ROOT/$prev"
  mkdir -p "$tmp"
  sset state running pct 0 started "$started" msg "" eta ""
  echo $$ > "$RUN/pid"
  local args=(-aH --delete --delete-excluded --one-file-system --no-inc-recursive --info=progress2 --exclude-from="$EXC"
              --exclude="/$(realpath --relative-to="$HOME" "$DEST" 2>/dev/null || echo .__none__)/")
  [ -n "$prev" ] && args+=(--link-dest="$prev")
  local lastp=-1
  ionice -c3 nice -n 19 rsync "${args[@]}" "$HOME/" "$tmp/" 2> "$RUN/err" \
    | tr '\r' '\n' | while IFS= read -r line; do
        p=$(printf '%s' "$line" | grep -oE '[0-9]+%' | head -n1 | tr -d %)
        if [ -n "$p" ] && [ "$p" != "$lastp" ]; then lastp=$p; sset pct "$p"; fi
      done
  rc=${PIPESTATUS[0]}
  rm -f "$RUN/pid"
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 24 ]; then
    mv "$tmp" "$ROOT/$name" && ln -sfn "$name" "$ROOT/Latest"
    touch "$ROOT/$name"
    sset state idle pct 100 last "$(date +%s)" lastdur $(( $(date +%s) - started )) msg ""
    thin
    refresh
    [ "${1:-}" = "auto" ] || notify "Backup completed"
  elif [ -f "$RUN/stopped" ]; then
    rm -f "$RUN/stopped"
    sset state idle msg "Backup stopped"
    refresh
  else
    local e; e=$(grep -v '^$' "$RUN/err" | tail -n1)
    sset state error msg "${e:-rsync error $rc}"
    refresh
    notify "Backup failed: ${e:-rsync error $rc}"
  fi
}

case "${1:-}" in
  now) backup now ;;
  auto)
    grep -qx on "$ST/experimental-backups" 2>/dev/null || exit 0
    [ "$(conf AUTO)" = "on" ] || exit 0
    last=$(sget last); now=$(date +%s)
    [ -n "$last" ] && [ $(( now - last )) -lt 3300 ] && exit 0
    backup auto ;;
  stop)
    if [ -f "$RUN/pid" ]; then
      touch "$RUN/stopped"
      pkill -TERM -P "$(cat "$RUN/pid")" 2>/dev/null
      pkill -TERM -f "rsync .*$ROOT/in-progress" 2>/dev/null
    fi ;;
  refresh) refresh ;;
  disks)
    findmnt -rn -b -o TARGET,FSTYPE,SIZE,AVAIL 2>/dev/null \
      | awk '$1 ~ "^(/run/media/|/media/|/mnt)" && $2 !~ "^(squashfs|tmpfs|overlay|proc|sysfs|devtmpfs|autofs|fuse.portal|nsfs)$" { print $1 "\t" $2 "\t" $3 "\t" $4 }' \
      | sed 's/\\x20/ /g' ;;
  set-dest)
    d=${2:-}
    [ -n "$d" ] || { echo "usage: lazure-backup set-dest DIR"; exit 1; }
    setconf DEST "${d%/}"
    DEST="${d%/}"; ROOT="$DEST/Backups.lazure/$HOSTN"
    refresh ;;
  auto-set) setconf AUTO "${2:-on}"; refresh ;;
  list) snapshots ;;
  thin) thin ;;
  restore)
    src=${2:-}
    [ -n "$src" ] && [ -e "$src" ] || { echo "no such path"; exit 1; }
    rel=${src#"$ROOT"/}; rel=${rel#*/}
    tgt="$HOME/$rel"
    if [ -e "$tgt" ]; then
      base=${tgt%/}; ext=""
      if [ ! -d "$src" ] && [[ "$(basename "$base")" == *.* ]]; then ext=".${base##*.}"; base=${base%.*}; fi
      tgt="$base (restored)$ext"; i=2
      while [ -e "$tgt" ]; do tgt="$base (restored $i)$ext"; i=$((i + 1)); done
    fi
    mkdir -p "$(dirname "$tgt")"
    if cp -a --reflink=auto "$src" "$tgt"; then notify "Restored “$(basename "$tgt")”"; echo "$tgt"
    else notify "Restore failed"; exit 1; fi ;;
  *) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
