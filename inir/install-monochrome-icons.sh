#!/usr/bin/env bash
# Monochrome app + tray icons for the iNiR iRiS plugin.
#
# What it does:
#   - desaturates and tints every application icon and every tray icon in the
#     iRiS plugin with the active foreground colour;
#   - leaves wallpapers, album artwork and live window previews untouched.
#
# The patch was made by OpenCode (DeepSeek V4.1 Flash) for Watrib's verytuffdots.
# `inir update` replaces the plugin, so simply re-run this script (or copy it
# and monochrome-icons.patch into the plugin directory and run it there).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
PATCH="${PATCH:-$SCRIPT_DIR/monochrome-icons.patch}"
PLUGIN_DIR="${INIR_PLUGIN_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/plugins/iris}"
ASSUME_YES=0
RESTART="ask"

usage() {
    cat <<'EOF'
Usage: ./install-monochrome-icons.sh [options]

Options:
  -y, --yes             Do not ask before restarting the shell
      --no-restart      Never restart the shell
      --plugin-dir DIR  iRiS plugin directory (default: ~/.local/share/inir/plugins/iris)
  -h, --help            Show this help

Re-apply this after `inir update`, which replaces the plugin.
EOF
}

while (($#)); do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        --no-restart) RESTART="no" ;;
        --plugin-dir)
            shift
            [ $# -gt 0 ] || { printf 'Missing value for --plugin-dir\n' >&2; exit 2; }
            PLUGIN_DIR="$1"
            ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n\n' "$1" >&2; usage; exit 2 ;;
    esac
    shift
done

say() { printf '%s\n' "$*"; }

ask() {
    local prompt="$1" default="${2:-y}" reply
    if [ "$ASSUME_YES" = 1 ]; then
        printf '%s yes\n' "$prompt"
        return 0
    fi
    if [ -t 0 ]; then
        printf '%s ' "$prompt"
        read -r reply || reply=""
    else
        reply="$default"
    fi
    reply="${reply:-$default}"
    case "$reply" in
        [Yy]*) return 0 ;;
        *) return 1 ;;
    esac
}

command -v patch >/dev/null 2>&1 || {
    say "patch is required (Arch: sudo pacman -S patch)"
    exit 1
}
[ -f "$PATCH" ] || {
    say "Patch not found: $PATCH"
    say "Run this script from the verytuffdots/inir directory, or set PATCH=/path/to/monochrome-icons.patch."
    exit 1
}
[ -d "$PLUGIN_DIR" ] || {
    say "iNiR iRiS plugin not found: $PLUGIN_DIR"
    say "Install iNiR first:"
    say "  git clone https://github.com/snowarch/inir.git"
    say "  cd inir && ./setup install"
    say "Main project: https://github.com/snowarch/iNiR"
    exit 1
}

if patch -p1 -R --dry-run -d "$PLUGIN_DIR" -i "$PATCH" >/dev/null 2>&1; then
    say "Monochrome icons are already applied to $PLUGIN_DIR"
    cp -f "$PATCH" "$PLUGIN_DIR/monochrome-icons.patch"
    cp -f "${BASH_SOURCE[0]}" "$PLUGIN_DIR/install-monochrome-icons.sh"
    chmod +x "$PLUGIN_DIR/install-monochrome-icons.sh"
    exit 0
fi

if ! patch -p1 --dry-run -d "$PLUGIN_DIR" -i "$PATCH" >/dev/null 2>&1; then
    say "The patch does not apply cleanly to $PLUGIN_DIR"
    say "The plugin was probably updated or edited. Re-generate the patch against"
    say "the current plugin before applying it."
    exit 1
fi

BACKUP_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/verytuffdots/backups"
mkdir -p "$BACKUP_DIR"
TARBALL="$BACKUP_DIR/iris-$(date +%Y%m%d-%H%M%S).tar.gz"
say "Backing up the plugin to $TARBALL"
tar -czf "$TARBALL" -C "$(dirname "$PLUGIN_DIR")" "$(basename "$PLUGIN_DIR")"

say "Applying monochrome icons to $PLUGIN_DIR"
patch -p1 -d "$PLUGIN_DIR" -i "$PATCH"

# Keep the patch and installer inside the plugin so it survives a reinstall of
# these dotfiles and is easy to re-run after `inir update`.
cp -f "$PATCH" "$PLUGIN_DIR/monochrome-icons.patch"
cp -f "${BASH_SOURCE[0]}" "$PLUGIN_DIR/install-monochrome-icons.sh"
chmod +x "$PLUGIN_DIR/install-monochrome-icons.sh"

say ""
say "Monochrome icons applied."
say "The patch also lives at: $PLUGIN_DIR/monochrome-icons.patch"

if [ "$RESTART" = no ]; then
    exit 0
fi
if ! command -v inir >/dev/null 2>&1; then
    say "Restart the shell when iNiR is available (inir restart)."
    exit 0
fi
if ask "Restart the shell now with 'inir restart'? [Y/n]" y; then
    inir restart
else
    say "Restart later with: inir restart"
fi
