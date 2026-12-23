{ lib, writeShellScript, writeShellScriptBin, coreutils, curl, git, jq, nix, systemd, flake, standalone }:
let
  activate = writeShellScript "lazure-update-activate" ''
    set -eu
    export PATH=${lib.makeBinPath [ coreutils nix systemd ]}
    dir="$1" lock="$2" system="$3"
    case "$system" in /nix/store/*) ;; *) echo "not a store path: $system" >&2; exit 1 ;; esac
    [ -x "$system/bin/switch-to-configuration" ]
    nix-env -p /nix/var/nix/profiles/system --set "$system"
    cat "$lock" > "$dir/flake.lock"
    code=0
    "$system/bin/switch-to-configuration" switch || code=$?
    # 4: the new system is active, but a unit unrelated to the switch itself failed to start
    [ "$code" = 0 ] || [ "$code" = 4 ]
  '';
in
writeShellScriptBin "lazure-update" ''
  export PATH=${lib.makeBinPath [ coreutils curl git jq nix systemd ]}:$PATH
  FLAKE=${lib.escapeShellArg flake}
  STANDALONE=${lib.optionalString standalone "1"}
  ACTIVATE=${activate}
  ${builtins.readFile ./update.sh}
''
