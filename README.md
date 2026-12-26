<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.svg">
    <img src="docs/logo-light.svg" width="140" alt="Lazure Shell logo">
  </picture>
</p>

<h1 align="center">Lazure Shell</h1>

<p align="center">A liquid glass desktop shell for Hyprland on NixOS, built with Quickshell.</p>

<p align="center"><img src="docs/desktop.webp" alt="Desktop with the menu bar, widgets, notch and Dock over a painted Venice wallpaper"></p>

## Lazure Glass

Panels and widgets bend the wallpaper and the windows behind them.

<p align="center"><img src="docs/glass.webp" alt="Calendar and system widgets refracting the wallpaper"></p>

## Dock

<p align="center"><img src="docs/dock.webp" alt="The Dock with clear icons, minimised windows and the Trash"></p>

## More pictures

| Spotlight | Another wallpaper |
| --- | --- |
| <img src="docs/spotlight.webp" alt="Spotlight search field with four round buttons"> | <img src="docs/desktop-2.webp" alt="The same desktop over a black and white painting"> |

The pictures show a personal setup. Its wallpapers, photo and imported icons are not part of this repository.

## What is in it

- **Desktop:** menu bar with app menus, Dock with minimise animation, notch, Control Center, Notification Center, desktop icons and widgets, Mission Control, App Exposé, Stage Manager, Spotlight search, lock screen
- **Windows:** close, minimise and zoom buttons on the left, also for apps that draw none themselves (Spotify, Qt apps), snapping to the screen edges, and an arrange menu when the pointer rests on the green button
- **Apps:** Files, Photos, Preview, Calendar, Notes, Reminders, Clock, Weather, Calculator, Messages, Activity Monitor, Store (Flathub), Browser, System Settings
- **Phones and headphones:** LazDrop (works with LocalSend), KDE Connect, AirPods battery and pairing window, iPhone screen mirroring
- **Lazure Glass:** refraction, highlights and continuous corners are drawn by shaders, and stay readable on light and dark wallpapers
- **Languages:** English, German, French, Hungarian

## Install

You need NixOS with flakes and Home Manager. Add the input to your `flake.nix`:

```nix
inputs.lazure-shell = {
  url = "github:godspeed7733/lazure-shell";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.home-manager.follows = "home-manager";
};
```

Import the NixOS module and enable it:

```nix
imports = [ inputs.lazure-shell.nixosModules.default ];

programs.lazure-shell = {
  enable = true;
  users = [ "alice" ];
  openFirewall = true;
};
```

Then the Home Manager module for your user:

```nix
imports = [ inputs.lazure-shell.homeManagerModules.default ];

programs.lazure-shell = {
  enable = true;
  keyboardLayout = "us";
};
```

Rebuild, log out, and choose Hyprland on the login screen. A complete configuration is in [`example/configuration.nix`](example/configuration.nix).

The shell was developed against the nixpkgs revision in `flake.lock`. Leave out the `follows` lines if a newer Quickshell or Hyprland causes trouble.

### Options

Home Manager, under `programs.lazure-shell`:

| Option | Default | What it does |
| --- | --- | --- |
| `hyprland.enable` | `true` | Shortcuts, window rules, blur and animations |
| `keyboardLayout` | `"us"` | Hyprland keyboard layout |
| `terminal` | `"kitty"` | Command for <kbd>Ctrl</kbd> <kbd>Super</kbd> <kbd>T</kbd> |
| `superKeys.enable` | `true` | <kbd>Super</kbd> <kbd>C</kbd>, <kbd>Super</kbd> <kbd>V</kbd> and similar shortcuts in apps |
| `kdeconnect.enable` | `true` | Phone page |
| `theme.enable` | `true` | WhiteSur GTK theme, icons and cursors |
| `updates.flake` | `"/etc/nixos"` | Folder of your system flake, for Software Update. Add `#name` if the configuration is not named after the host. |
| `defaultApps.enable` | `true` | Open folders, media and PDF files with the built-in apps |

NixOS, under `programs.lazure-shell`:

| Option | Default | What it does |
| --- | --- | --- |
| `users` | `[ ]` | Users who may use the Super shortcuts and the trackpad gestures. Membership of the `input` group lets their programs read all keyboard input. |
| `openFirewall` | `false` | Opens port 53317 for LazDrop |
| `kdeconnect.enable` | `true` | Installs KDE Connect and opens its ports |
| `screenMirroring.enable` | `false` | AirPlay receiver for iPhone screen mirroring |

## Updates

When a new version is out, a Software Update window shows what changed. **Update Now** updates the `lazure-shell` input in your `flake.lock`, builds the system and asks for your password before switching to it. Any other unapplied changes in your configuration are applied too. You can also open it from System Settings → General → Software Update, and turn off the automatic check there.

It needs Home Manager as a NixOS module. To update by hand:

```
sudo nix flake update lazure-shell --flake /etc/nixos
sudo nixos-rebuild switch --flake /etc/nixos
```

## Your own fonts and icons

**Fonts:** open System Settings → Appearance → System Font and add a `.ttf`, `.otf` or `.ttc` file. In a terminal:

```
lazure-font add MyFont.ttf
lazure-font set "My Font"
```

**Icons:** copy an image into `~/.local/share/lazure-icons/import/`. It is converted and used straight away. Accepted formats are `.icns`, `.png`, `.svg`, `.ico`, `.jpg` and `.webp`.

The file name decides which app gets the icon:

- Built-in apps: `files`, `settings`, `calendar`, `calculator`, `notes`, `reminders`, `clock`, `weather`, `activity`, `preview`, `photos`, `browser`, `store`, `messages`, `trash`, `trash-full`
- Other apps: the app's icon name, for example `firefox.png` or `discord.icns`

To go back to the original icon, delete the file from `~/.local/share/lazure-icons/`.

## Shortcuts

| Keys | Action |
| --- | --- |
| <kbd>Super</kbd> <kbd>Space</kbd> | Spotlight |
| <kbd>Super</kbd> <kbd>Tab</kbd> | Switch apps |
| <kbd>Super</kbd> <kbd>Q</kbd> / <kbd>M</kbd> / <kbd>H</kbd> | Close, minimise, hide |
| <kbd>Ctrl</kbd> <kbd>↑</kbd> | Mission Control |
| <kbd>Ctrl</kbd> <kbd>↓</kbd> | App Exposé: all windows of the current app |
| <kbd>Ctrl</kbd> <kbd>←</kbd> / <kbd>→</kbd> | Change workspace |
| <kbd>Ctrl</kbd> <kbd>Super</kbd> + arrows | Snap the window to half the screen |
| <kbd>Ctrl</kbd> <kbd>Super</kbd> + drag | Move the window |
| <kbd>Super</kbd> <kbd>Shift</kbd> <kbd>3</kbd> / <kbd>4</kbd> / <kbd>5</kbd> | Screenshots |
| <kbd>Ctrl</kbd> <kbd>Super</kbd> <kbd>Space</kbd> | Emoji |
| <kbd>Ctrl</kbd> <kbd>Super</kbd> <kbd>T</kbd> | Terminal |
| <kbd>Ctrl</kbd> <kbd>Super</kbd> <kbd>Q</kbd> | Lock |
| <kbd>Alt</kbd> <kbd>Super</kbd> <kbd>Esc</kbd> | Force Quit |

## Trackpad gestures

| Gesture | Action |
| --- | --- |
| Three fingers up / down | Mission Control / App Exposé |
| Three fingers sideways | Change workspace |
| Two fingers in from the right edge | Notification Center |
| Pinch with four fingers | Launchpad |
| Spread four fingers | Show the desktop |
| Pinch with three fingers | Zoom the screen at the pointer |
| Two fingers sideways in Files | Back and forward |
| Click with two fingers | Right click |

Each gesture can be turned off in System Settings → Trackpad. Three-finger drag is there too, and moves the other swipes to four fingers.

## Troubleshooting

```
systemctl --user restart lazure-shell
journalctl --user -u lazure-shell -n 50 --no-pager
```

## Online services

Some features contact the internet: Software Update (a version file on GitHub, every six hours), weather (Open-Meteo), lyrics (LRCLIB, which receives the title and artist of the song that is playing), currency rates (Frankfurter), definitions (Wiktionary) and the Store (Flathub). The Sori voice assistant is off by default. It recognises speech on your computer, and only sends questions to the Anthropic API if you enter your own key.

## Usage of AI 

The following components were made by AI:
- AirPods popup, AirPods detection
- Dock magnification
- Widget dragging and scaling
- The funnel animation

## Licence

[GPL-3.0](LICENSE). Adapted code is listed in [THIRD_PARTY.md](THIRD_PARTY.md).

Lazure Shell is an independent project and is not affiliated with or endorsed by Apple Inc. AirPods, AirPlay, iPhone, iPad and macOS are trademarks of Apple Inc. No Apple icons, fonts, sounds or wallpapers are included.
