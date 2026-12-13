#!/usr/bin/env bash
# verytuffdots installer
# The optional monochrome iNiR icon patch included here was made by
# OpenCode (DeepSeek V4.1 Flash).
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
cd -- "$REPO_DIR" || exit 1
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/verytuffdots/backups/$STAMP"

ASSUME_YES=0
FORCE=0
DRY_RUN=0
MONOCHROME="ask"
AUDIO="ask"
CHECK_PACKAGES=1
MISSING_PKGS=()

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  -y, --yes              Answer yes to prompts (packages + monochrome patch)
  -f, --force            Replace an existing ~/.config/inir/config.json
  -n, --dry-run          Show what would happen, change nothing
      --optional         Show a TUI to optionally install monochrome icons
                       and the audio route guard (space to select, then OK)
      --monochrome       Apply the optional monochrome icon patch (without TUI)
      --no-monochrome    Skip the optional monochrome icon patch
      --no-audio         Skip the audio route guard installation
      --no-packages      Do not check/install packages
  -h, --help             Show this help

The iNiR shell itself is not installed by this script. See packages.txt.
EOF
}

while (($#)); do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        -f|--force) FORCE=1 ;;
        -n|--dry-run) DRY_RUN=1 ;;
        --optional) OPTIONAL=1 ;;
        --monochrome) MONOCHROME=yes ;;
        --no-monochrome) MONOCHROME=no ;;
        --no-audio) AUDIO=no ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n\n' "$1" >&2; usage; exit 2 ;;
    esac
    shift
done

# If --optional was used alone (no --yes, no --force, no --dry-run),
# show the TUI and exit immediately — don’t run the full install.
if [ "$OPTIONAL" = 1 ] && [ "$ASSUME_YES" = 0 ] && [ "$DRY_RUN" = 0 ]; then
    tui_optional_menu
    exit 0
fi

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

backup_path() {
    local dest="$1" rel target
    [ -e "$dest" ] || [ -L "$dest" ] || return 0
    rel="${dest#"$HOME"/}"
    target="$BACKUP_ROOT/$rel"
    say "  backup $dest -> $target"
    if [ "$DRY_RUN" = 0 ]; then
        mkdir -p "$(dirname "$target")"
        mv "$dest" "$target"
    fi
}

link_file() {
    local src="$1" dest="$2"
    [ -e "$src" ] || { say "  missing source: $src" >&2; return 1; }
    if [ -L "$dest" ] && [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ]; then
        say "  ok $dest"
        return 0
    fi
    say "  link $dest -> $src"
    [ "$DRY_RUN" = 1 ] && return 0
    backup_path "$dest"
    mkdir -p "$(dirname "$dest")"
    ln -sfn "$src" "$dest"
}

copy_file() {
    local src="$1" dest="$2" expr="${3:-}"
    [ -e "$src" ] || { say "  missing source: $src" >&2; return 1; }
    say "  copy $dest"
    [ "$DRY_RUN" = 1 ] && return 0
    backup_path "$dest"
    mkdir -p "$(dirname "$dest")"
    if [ -n "$expr" ]; then
        sed "$expr" "$src" > "$dest"
    else
        cp "$src" "$dest"
    fi
}

check_packages() {
    [ "$CHECK_PACKAGES" = 1 ] || return 0
    local pkgs=(git alacritty eza starship kvantum ttf-jetbrains-mono-nerd)
    local missing=() p
    if command -v pacman >/dev/null 2>&1; then
        for p in "${pkgs[@]}"; do
            pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p")
        done
        if ((${#missing[@]})); then
            MISSING_PKGS=("${missing[@]}")
            printf '\nMissing packages: %s\n' "${missing[*]}"
            if ask "Install them now with sudo pacman -S --needed? [Y/n]" y; then
                if [ "$DRY_RUN" = 1 ]; then
                    printf '[dry-run] sudo pacman -S --needed %s\n' "${missing[*]}"
                else
                    sudo pacman -S --needed "${missing[@]}"
                fi
            fi
        else
            say "Packages: all required packages are installed."
        fi
    else
        for p in git alacritty eza starship; do
            command -v "$p" >/dev/null 2>&1 || missing+=("$p")
        done
        if ((${#missing[@]})); then
            MISSING_PKGS=("${missing[@]}")
            printf '\nMissing commands: %s\n' "${missing[*]}"
            say "Install them with your package manager (see packages.txt)."
        else
            say "Packages: required commands are available."
        fi
    fi
}

install_inir_config() {
    local dest="$HOME/.config/inir/config.json"
    if [ ! -d "$HOME/.config/inir" ]; then
        say "  skip iNiR config (install iNiR first, then re-run)"
        say "  skip $HOME/.config/inir/plugins/fastfetch.json"
        return 0
    fi
    if [ -e "$dest" ] && [ "$FORCE" = 0 ]; then
        say "  keep existing $dest (use --force to replace)"
    else
        copy_file "config/inir/config.json" "$dest" "s|/home/watrib|$HOME|g"
    fi
    link_file "config/inir/plugins/fastfetch.json" \
        "$HOME/.config/inir/plugins/fastfetch.json"
}

install_desktop() {
    local name="$1" dest="$HOME/.local/share/applications/$1"
    if [ -e "$dest" ] && [ "$FORCE" = 0 ]; then
        say "  keep existing $dest"
        return 0
    fi
    copy_file "local/share/applications/$name" "$dest" \
        "s|/home/watrib|$HOME|g"
}

install_illogical_impulse() {
    local link="$HOME/.config/illogical-impulse"
    if [ -e "$link" ] || [ -L "$link" ]; then
        say "  ok $link"
        return 0
    fi
    [ -d "$HOME/.config/inir" ] || return 0
    say "  link $link -> $HOME/.config/inir"
    [ "$DRY_RUN" = 0 ] && ln -s "$HOME/.config/inir" "$link"
}

add_bash() {
    local rc="$HOME/.bashrc"
    [ -f "$rc" ] || return 0
    if grep -q '^# >>> verytuffdots >>>' "$rc"; then
        say "  ok $rc"
        return 0
    fi
    say "  update $rc"
    [ "$DRY_RUN" = 1 ] && return 0
    {
        printf '\n# >>> verytuffdots >>>\n'
        grep -q 'starship init bash' "$rc" ||
            printf '%s\n' 'command -v starship >/dev/null 2>&1 && eval "$(starship init bash)"'
        if ! grep -q 'alias ls=.*eza' "$rc"; then
            printf '%s\n' 'if command -v eza >/dev/null 2>&1; then'
            printf '%s\n' "    alias ls='eza --icons --group-directories-first'"
            printf '%s\n' "    alias ll='eza -l --icons --group-directories-first'"
            printf '%s\n' "    alias la='eza -la --icons --group-directories-first'"
            printf '%s\n' "    alias lt='eza --tree --level=2 --icons'"
            printf '%s\n' 'fi'
        fi
        printf '%s\n' '# <<< verytuffdots <<<'
    } >> "$rc"
}

add_fish() {
    local cfg="$HOME/.config/fish/config.fish"
    local file="$HOME/.config/fish/conf.d/verytuffdots.fish"
    [ -d "$HOME/.config/fish" ] || return 0
    local need_starship=1 need_eza=1
    if [ -f "$cfg" ]; then
        grep -q 'starship init fish' "$cfg" && need_starship=0
        grep -q 'eza' "$cfg" && need_eza=0
    fi
    if [ "$need_starship" = 0 ] && [ "$need_eza" = 0 ]; then
        say "  ok fish (starship + eza already wired)"
        return 0
    fi
    say "  write $file"
    [ "$DRY_RUN" = 1 ] && return 0
    mkdir -p "$(dirname "$file")"
    {
        printf '%s\n' '# verytuffdots: added because fish config did not already have these'
        printf '%s\n' 'if status is-interactive'
        if [ "$need_starship" = 1 ]; then
            printf '%s\n' '    if command -q starship'
            printf '%s\n' '        starship init fish | source'
            printf '%s\n' '    end'
        fi
        if [ "$need_eza" = 1 ]; then
            printf '%s\n' '    if command -q eza'
            printf '%s\n' "        alias ls 'eza --icons=auto'"
            printf '%s\n' '    end'
        fi
        printf '%s\n' 'end'
    } > "$file"
}

maybe_monochrome() {
    local plugin="$HOME/.local/share/inir/plugins/iris"
    if [ ! -d "$plugin" ]; then
        say "  skip monochrome icons (iNiR iRiS plugin not installed yet)"
        say "       after installing iNiR: ./inir/install-monochrome-icons.sh"
        return 0
    fi
    if [ "$MONOCHROME" = ask ]; then
        if ask "Apply the optional monochrome icon patch to iNiR iRiS? [Y/n]" y; then
            MONOCHROME=yes
        else
            MONOCHROME=no
        fi
    fi
    if [ "$MONOCHROME" = yes ]; then
        if [ "$DRY_RUN" = 1 ]; then
            say "  [dry-run] bash $REPO_DIR/inir/install-monochrome-icons.sh --yes"
            return 0
        fi
        bash "$REPO_DIR/inir/install-monochrome-icons.sh" --yes
    else
        say "  skip monochrome icons (optional)"
    fi
}

maybe_audio() {
    if [ "$AUDIO" = ask ]; then
        if ask "Install the audio route guard systemd user service? [Y/n]" y; then
            AUDIO=yes
        else
            AUDIO=no
        fi
    fi
    if [ "$AUDIO" = yes ]; then
        if [ "$DRY_RUN" = 1 ]; then
            say "  [dry-run] copy audio-route-guard files and enable systemd service"
            return 0
        fi
        say "  copy audio-route-guard.sh -> $HOME/.local/bin/"
        [ "$DRY_RUN" = 1 ] || cp -f "$REPO_DIR/local/bin/audio-route-guard.sh" "$HOME/.local/bin/"
        chmod +x "$HOME/.local/bin/audio-route-guard.sh"

        say "  enable systemd user service"
        [ "$DRY_RUN" = 1 ] || {
            local svc="$HOME/.config/systemd/user/audio-route-guard.service"
            cp -f "$REPO_DIR/config/systemd/user/audio-route-guard.service" "$svc"
            systemctl --user daemon-reload >/dev/null 2>&1
            systemctl --user enable audio-route-guard.service >/dev/null 2>&1
        }
    else
        say "  skip audio route guard (optional)"
    fi
}

tui_optional_menu() {
    # Show a whiptail checklist for monochrome + audio.
    # Returns two space-separated flags via stdout: "monochrome audio" or "monochrome" or "audio" or ""
    local result
    result=$(whiptail --title "verytuffdots optional components" \
        --checklist "Use SPACE to select, then press OK:" 20 70 10 \
        "monochrome" "Apply monochrome iRiS icon patch" \
        "audio"     "Install audio route guard systemd service" \
        3>&1 1>&2 2>&3 3>/dev/null) || {
        # User pressed Cancel/Escape — just continue without optional stuff
        MONOCHROME=no
        AUDIO=no
        return 0
    }

    # whiptail --checklist outputs selected tags separated by newlines, each line like "TAG on"
    # or "TAG off". We need to parse them.
    local chosen=""
    if [ -n "$result" ]; then
        # Each selected tag appears as "TAG on" on its own line
        chosen=$(echo "$result" | grep "^.*on$" | sed 's/ on$//g' | tr '\n' ' ' | sed 's/ $//')
    fi

    if [ -n "$chosen" ]; then
        # Set the globals based on what was selected
        for tag in $chosen; do
            case "$tag" in
                monochrome) MONOCHROME=yes ;;
                audio)      AUDIO=yes ;;
            esac
        done
    else
        # Nothing selected
        MONOCHROME=no
        AUDIO=no
    fi
}

# ── Main ──

# Handle --optional with TUI
if [ "$OPTIONAL" = 1 ]; then
    tui_optional_menu
fi

# Handle --monochrome / --no-monochrome overrides (when not using --optional)
if [ "$MONOCHROME" = yes ] || [ "$MONOCHROME" = no ]; then
    # Just set the flag; the later logic will use it
    :
fi

# Handle --no-audio override
if [ "$AUDIO" = no ]; then
    AUDIO=no
fi

check_packages

printf '\nConfigs\n'
link_file "config/alacritty/alacritty.toml" "$HOME/.config/alacritty/alacritty.toml"
link_file "config/eza/theme.yml" "$HOME/.config/eza/theme.yml"
link_file "config/starship.toml" "$HOME/.config/starship.toml"
link_file "config/Kvantum/kvantum.kvconfig" "$HOME/.config/Kvantum/kvantum.kvconfig"
install_inir_config

printf '\nLocal share\n'
copy_file "local/share/color-schemes/Darkly.colors" \
    "$HOME/.local/share/color-schemes/Darkly.colors"
copy_file "local/share/color-schemes/iNiR-qtct.conf" \
    "$HOME/.local/share/color-schemes/iNiR-qtct.conf"
install_desktop inir.desktop
install_desktop inir-files.desktop
install_desktop inir-settings.desktop
install_illogical_impulse

printf '\nShell integration\n'
add_bash
add_fish

printf '\nOptional components\n'
maybe_monochrome
maybe_audio

printf '\nDone.\n\n'
if ((${#MISSING_PKGS[@]})); then
    printf 'Still missing packages: %s\n' "${MISSING_PKGS[*]}"
    say 'Install them before using these dots.'
    printf '\n'
fi
cat <<'EOF'
The iNiR shell itself is NOT installed by this script. Install it with:

    git clone https://github.com/snowarch/inir.git
    cd inir
    ./setup install

Main project: https://github.com/snowarch/iNiR

iNiR installs most of the packages it needs (niri, quickshell, fonts, icon
themes, plugins). Double-check afterwards with:

    inir doctor

If iNiR was installed after this script, re-run it so the iNiR config and the
optional icon patch are picked up:

    ./install.sh

Then restart the shell:

    inir restart
EOF