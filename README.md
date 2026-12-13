# verytuffdots

My dotfiles for a small, monochrome iNiR + niri desktop: Alacritty, eza, starship,
Kvantum, and the iNiR shell itself — plus an optional patch that turns every app
and tray icon in the iRiS plugin monochrome.

```
config/
  alacritty/alacritty.toml        terminal (copied to ~/.config/alacritty/)
  eza/theme.yml                   grey monochrome eza theme (copied to ~/.config/eza/)
  starship.toml                   prompt (copied to ~/.config/starship/)
  Kvantum/kvantum.kvconfig        Qt style (MaterialAdw) (copied to ~/.config/Kvantum/)
  inir/config.json                iNiR settings (secrets stripped, copied to ~/.config/inir/)
  inir/plugins/fastfetch.json     iNiR fastfetch plugin choice (copied to ~/.config/inir/plugins/)
local/share/
  color-schemes/                  Qt colour schemes (Darkly, iNiR) (copied to ~/.local/share/)
  applications/                   iNiR desktop entries (copied to ~/.local/share/applications/)
inir/
  monochrome-icons.patch          optional iRiS icon patch
  install-monochrome-icons.sh     applies / re-applies it after updates
install.sh                        installs everything above by copying (not symlinking) configs
packages.txt                      packages + how to install iNiR
```

## Install

```bash
git clone https://github.com/Watrib/verytuffdots.git
cd verytuffdots
./install.sh
```

`install.sh` will:

- check for the packages these dots need and offer to install the missing ones
  with `pacman` (Arch / CachyOS);
- back up anything it replaces under
  `~/.local/state/verytuffdots/backups/<timestamp>/`;
- symlink the static configs, copy the iNiR `config.json` (so live settings do
  not dirty the repo), and install the colour schemes + desktop entries;
- wire starship and the eza aliases into bash / fish if they are not already
  wired;
- create `~/.config/illogical-impulse` as a compatibility symlink to
  `~/.config/inir`;
- ask whether to apply the optional monochrome icon patch.

Useful flags:

```bash
./install.sh --no-monochrome     # skip the icon patch
./install.sh --monochrome        # apply it without asking
./install.sh --force             # replace an existing iNiR config.json
./install.sh --yes               # answer yes to prompts (packages + patch)
./install.sh --dry-run           # show what would happen
./install.sh --optional          # show a TUI to optionally install
                                   monochrome icons and the audio route guard
                                   (space to select, then OK)
```

## iNiR is required

These dots do **not** install the shell. Install iNiR first (or afterwards and
re-run `./install.sh`):

```bash
git clone https://github.com/snowarch/inir.git
cd inir
./setup install
```

Main project: <https://github.com/snowarch/iNiR>

The iNiR setup installs most of what the shell needs (niri, quickshell, fonts,
icon themes, plugins). Check it afterwards with `inir doctor`, and see
[`packages.txt`](packages.txt) for the extra packages used by these dots.

## Optional: monochrome icons

The patch makes every application icon and every system-tray icon in the iRiS
plugin desaturated and tinted with the active foreground colour. Wallpapers,
album covers and live window previews are left alone.

```bash
./inir/install-monochrome-icons.sh
```

It is idempotent, backs up the plugin as a tarball, and copies the patch and
itself into the plugin directory so you can re-apply after `inir update`:

```bash
cd ~/.local/share/inir/plugins/iris
./install-monochrome-icons.sh
# or: patch -p1 < monochrome-icons.patch
inir restart
```

Apply it only after iNiR has installed the iRiS plugin.

## Notes

- `~/.config/illogical-impulse` is normally a symlink to `~/.config/inir`
  (kept for compatibility with older iNiR layouts). `install.sh` recreates it.
- The iNiR `config.json` in this repo has the Wi-Fi hotspot password removed.
  The installer copies it once; it never overwrites your live config unless you
  pass `--force`.
- Optional extras used on my machine but not shipped here: the
  `yet-another-monochrome-icon-set` icon theme (installed by iNiR) and the
  Iosevka Nerd Font family (large; install it yourself if you want it).

## Audio route guard

A systemd user service that keeps the built-in analog sink on the best
available output port, re‑registers the default sink if WirePlumber loses it,
and clears stale mutes that WirePlumber applies when it restores a muted route.

It is installed by `install.sh` (or by copying the files manually):

```bash
# already in the repo; install.sh does this for you:
./install.sh
# or manually:
cp config/systemd/user/audio-route-guard.service ~/.config/systemd/user/
cp local/bin/audio-route-guard.sh ~/.local/bin/
chmod +x ~/.local/bin/audio-route-guard.sh
systemctl --user daemon-reload
systemctl --user enable audio-route-guard.service
```

The service is `After=pipewire.service pipewire-pulse.service wireplumber.service`
and `Wants=pipewire.service wireplumber.service`. It runs as a oneshot loop
that re‑applies the guard logic every ~10 seconds and also reacts to PipeWire
card/server events.

- Script: `~/.local/bin/audio-route-guard.sh`
- Service: `~/.config/systemd/user/audio-route-guard.service`
- Enabled via: `systemctl --user enable audio-route-guard.service`

## Credits

- Dotfiles and configuration: Watrib.
- Monochrome iNiR icon patch: made by **OpenCode (DeepSeek V4.1 Flash)**.
- iNiR shell: <https://github.com/snowarch/iNiR> — GPL-3.0.
