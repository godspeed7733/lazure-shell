#!/usr/bin/env bash
set -u
S="$HOME/.local/state/lazure-settings"
mkdir -p "$S" "$HOME/.config/environment.d"
code="${1:-}"
if [ -z "$code" ]; then cat "$S/language" 2>/dev/null || echo en_GB; exit 0; fi
case "$code" in
  en_GB|de_DE|fr_FR|hu_HU) ;;
  *) echo "usage: lazure-language en_GB|de_DE|fr_FR|hu_HU"; exit 1 ;;
esac
short="${code%%_*}"
lang="$code.UTF-8"
langs="$code:$short"
[ "$short" = en ] || langs="$langs:en_GB:en"

printf '%s\n' "$code" > "$S/language"

printf 'LANG=%s\nLANGUAGE=%s\nLC_MESSAGES=%s\n' "$lang" "$langs" "$lang" > "$HOME/.config/environment.d/90-lazure-language.conf"
printf 'env = LANG,%s\nenv = LANGUAGE,%s\nenv = LC_MESSAGES,%s\n' "$lang" "$langs" "$lang" > "$S/hypr-language.conf"
hyprctl --batch "keyword env LANG,$lang ; keyword env LANGUAGE,$langs ; keyword env LC_MESSAGES,$lang" >/dev/null 2>&1 || true
systemctl --user set-environment "LANG=$lang" "LANGUAGE=$langs" "LC_MESSAGES=$lang" 2>/dev/null || true
LANG="$lang" LANGUAGE="$langs" LC_MESSAGES="$lang" dbus-update-activation-environment --systemd LANG LANGUAGE LC_MESSAGES 2>/dev/null || true

sys=""
if [ -f /etc/nixos/language.nix ] && [ -w /etc/nixos/language.nix ]; then
  cat > /etc/nixos/language.nix <<EOF
{ ... }:
{
  i18n.defaultLocale = "$lang";
  i18n.supportedLocales = [ "en_GB.UTF-8/UTF-8" "en_US.UTF-8/UTF-8" "de_DE.UTF-8/UTF-8" "fr_FR.UTF-8/UTF-8" "hu_HU.UTF-8/UTF-8" ];
}
EOF
  sys=" · system: after nixos-rebuild"
fi

case "$short" in
  de) msg="Abmelden, um die Sprache in allen Apps zu übernehmen" ;;
  fr) msg="Fermez la session pour appliquer la langue à toutes les apps" ;;
  hu) msg="Jelentkezz ki, hogy a nyelv minden appra érvényes legyen" ;;
  *)  msg="Log out to apply the language to all apps" ;;
esac
notify-send -i preferences-desktop-locale "Language" "$msg$sys" 2>/dev/null || true
exit 0
