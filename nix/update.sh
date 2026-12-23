# lazure-update check | start | install
#   check    prints the newest update.json from the repository
#   start    runs "install" in the background (user unit lazure-update)
#   install  updates the flake input, builds the system, then asks for the administrator password and switches
# Progress goes to $XDG_RUNTIME_DIR/lazure-update as "<phase> <detail>".
set -uo pipefail

DIR="${FLAKE%%#*}"
NAME="$(cat /proc/sys/kernel/hostname)"
case "$FLAKE" in *"#"*) NAME="${FLAKE#*#}" ;; esac
STATUS="${XDG_RUNTIME_DIR:-/tmp}/lazure-update"
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/lazure-settings/update.log"
nix() { command nix --extra-experimental-features "nix-command flakes" "$@"; }

status() { printf '%s\n' "$*" > "$STATUS.tmp" && mv "$STATUS.tmp" "$STATUS"; }
fail() { trap - EXIT; echo "failed: $1"; status "error $1 $FLAKE"; exit 1; }

install_update() {
  mkdir -p "$(dirname "$LOG")"
  exec > "$LOG" 2>&1
  trap 'status "error stopped $FLAKE"' EXIT
  status "download"

  [ -z "$STANDALONE" ] || fail standalone
  [ -r "$DIR/flake.nix" ] && [ -r "$DIR/flake.lock" ] || fail noflake

  local ref="$DIR" input tmp old new system
  if [ -e "$DIR/.git" ] && [ ! -O "$DIR/.git" ]; then ref="path:$DIR"; fi
  input="$(jq -r '.nodes as $n | $n[.root].inputs | to_entries[] | select(.value | type == "string")
    | select(($n[.value].original | (.repo // .url // "")) | test("lazure-shell")) | .key' "$DIR/flake.lock" | head -n1)"
  [ -n "$input" ] || fail noinput

  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'; status \"error stopped \$FLAKE\"" EXIT
  nix flake update "$input" --flake "$ref" --refresh --output-lock-file "$tmp/flake.lock" || fail download
  locked() { jq -c --arg i "$input" '.nodes[.nodes[.root].inputs[$i]].locked' "$1"; }
  old="$(locked "$DIR/flake.lock")"; new="$(locked "$tmp/flake.lock")"
  [ "$old" != "$new" ] || fail pinned

  status "build"
  nix build "$ref#nixosConfigurations.\"$NAME\".config.system.build.toplevel" \
    --reference-lock-file "$tmp/flake.lock" --no-write-lock-file --out-link "$tmp/system" -L || fail build
  system="$(readlink -f "$tmp/system")"

  status "install"
  systemd-run --quiet --wait --pipe --collect --service-type=exec \
    --description="Lazure Shell update" "$ACTIVATE" "$DIR" "$tmp/flake.lock" "$system" < /dev/null || fail install

  trap - EXIT
  rm -rf "$tmp"
  status "done"
  systemctl --user daemon-reload
  systemctl --user restart lazure-shell.service
}

case "${1:-}" in
  check) exec curl -fsSL --max-time 20 "${LAZURE_UPDATE_URL:-https://raw.githubusercontent.com/godspeed7733/lazure-shell/main/shell/update.json}" ;;
  start)
    status "download"
    systemctl --user reset-failed lazure-update.service 2>/dev/null
    exec systemd-run --user --quiet --collect --unit=lazure-update "$0" install ;;
  install) install_update ;;
  *) echo "usage: lazure-update check|start|install" >&2; exit 2 ;;
esac
