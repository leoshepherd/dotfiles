#!/usr/bin/env bash
#
# Sets up these dotfiles: installs missing programs, then links the configs.
# Safe to run again: anything already in place is skipped, and files with other
# contents are never replaced.
#
#   ./install.sh       ask before installing packages
#   ./install.sh -y    install without asking (on Arch this also runs a full
#                      system update, if anything is missing)

SOURCE_DIR=$(dirname "$(realpath "$0")")
ASSUME_YES=false
FAILED=()

for arg in "$@"; do
    case "$arg" in
        -y | --yes) ASSUME_YES=true ;;
        *)
            echo "Usage: $0 [-y|--yes]" >&2
            exit 2
            ;;
    esac
done

if [ "$EUID" -eq 0 ]; then
    echo "Cannot perform install as root. Exiting..."
    exit 1
fi

info() { printf '\n==> %s\n' "$*"; }

# Report a problem and carry on, so one failure doesn't stop the rest
fail() {
    echo "FAILED: $*" >&2
    FAILED+=("$*")
}

confirm() {
    $ASSUME_YES && return 0
    local response
    read -r -p "$1 (y/n) " response
    [[ $response =~ ^[yY]([eE][sS])?$ ]]
}

# --- Packages ----------------------------------------------------------------

# Make sure an AUR helper exists and put its name in $AUR_HELPER
get_aur_helper() {
    local helper build_dir
    for helper in paru yay; do
        # Run it, as a helper can break when pacman itself is updated
        if "$helper" --version &>/dev/null; then
            AUR_HELPER=$helper
            return 0
        fi
    done

    echo "No AUR helper found, building paru..."
    sudo pacman -S --needed --noconfirm base-devel git || return 1
    build_dir=$(mktemp -d)
    git clone --depth 1 https://aur.archlinux.org/paru.git "$build_dir/paru" &&
        (cd "$build_dir/paru" && makepkg -si --noconfirm --rmdeps)
    rm -rf "$build_dir"
    AUR_HELPER=paru
    paru --version &>/dev/null
}

install_arch() {
    # The programs, what the prompt and the Neovim config use, and Hyprland,
    # which Caelestia runs on
    local wanted=(
        neovim tmux fzf jq git
        ripgrep fd gcc wl-clipboard
        ttf-jetbrains-mono-nerd
        hyprland caelestia-shell caelestia-cli
        pear-desktop
    )
    local missing pkg repo=() aur=()

    # pacman -T prints what isn't installed, and accepts -git/-bin variants
    mapfile -t missing < <(pacman -T "${wanted[@]}")
    if [ ${#missing[@]} -eq 0 ]; then
        echo "Everything is already installed"
        return
    fi

    echo "Missing: ${missing[*]}"
    if ! confirm "Install them? This also runs a full system update"; then
        echo "Skipping package install"
        return
    fi

    # Arch doesn't support installing packages on an outdated system
    if ! sudo pacman -Syu --noconfirm; then
        fail "updating the system, so no packages were installed"
        return
    fi

    for pkg in "${missing[@]}"; do
        case "$pkg" in
            caelestia-*) ;; # handled below
            pear-desktop)
                # CachyOS packages it. Elsewhere take the prebuilt AUR package,
                # because the other one builds the app from source.
                if pacman -Si pear-desktop &>/dev/null; then
                    repo+=(pear-desktop)
                else
                    aur+=(pear-desktop-bin)
                fi
                ;;
            *) repo+=("$pkg") ;;
        esac
    done

    if [[ " ${missing[*]} " == *" caelestia-"* ]]; then
        # The themes need the C++ Caelestia, which only the -git packages have.
        # aur/ because the ftxui-git in the CachyOS repos breaks the CLI build.
        aur+=(aur/ftxui aur/caelestia-lib aur/caelestia-cli-git aur/caelestia-shell-git)
    fi

    if [ ${#repo[@]} -gt 0 ]; then
        sudo pacman -S --needed --noconfirm "${repo[@]}" || fail "installing ${repo[*]}"
    fi
    if [ ${#aur[@]} -gt 0 ]; then
        # Arch builds on one core unless told otherwise
        export MAKEFLAGS=${MAKEFLAGS:--j$(nproc)}
        if get_aur_helper; then
            # One at a time and in order, so one failure doesn't block the rest
            for pkg in "${aur[@]}"; do
                "$AUR_HELPER" -S --needed --noconfirm --sudoloop "$pkg" || fail "installing $pkg"
            done
        else
            fail "setting up an AUR helper, so these were not installed: ${aur[*]}"
        fi
    fi
}

# Other distros only get the command line tools
install_other() {
    local missing=() cmd
    echo "Not an Arch based system, so install Caelestia and Pear Desktop by hand if you want them"
    for cmd in nvim tmux fzf git; do
        command -v "$cmd" >/dev/null || missing+=("${cmd/nvim/neovim}")
    done
    if [ ${#missing[@]} -eq 0 ]; then
        echo "Everything else is already installed"
        return
    fi

    echo "Missing: ${missing[*]}"
    if ! confirm "Install them?"; then
        echo "Skipping package install"
        return
    fi

    if command -v apt-get >/dev/null; then
        sudo apt-get update && sudo apt-get install -y "${missing[@]}"
    elif command -v dnf >/dev/null; then
        sudo dnf install -y "${missing[@]}"
    elif command -v zypper >/dev/null; then
        sudo zypper --non-interactive install "${missing[@]}"
    else
        echo "Unknown package manager" >&2
        false
    fi || fail "installing ${missing[*]}"
}

check_nvim_version() {
    command -v nvim >/dev/null || return
    local version
    version=$(nvim --version | sed -n '1s/^NVIM v//p')
    if [ "$(printf '%s\n' 0.9 "$version" | sort -V | head -1)" != "0.9" ]; then
        echo "WARNING: Neovim $version is too old for this config (needs 0.9 or later)"
    fi
}

# --- Configs -----------------------------------------------------------------

link() {
    local target=$1 link=$2
    mkdir -p "$(dirname "$link")"
    if [ "$(readlink -f "$link")" = "$(readlink -f "$target")" ]; then
        echo "$link is already linked, skipping"
    elif [ -f "$link" ] && [ ! -L "$link" ] && cmp -s "$target" "$link"; then
        ln -sf "$target" "$link" && echo "Replaced identical $link with a link"
    elif [ -e "$link" ] || [ -L "$link" ]; then
        fail "$link already exists and is not our symlink. Move it away and run this again"
    elif ln -s "$target" "$link"; then
        echo "Linked $link"
    else
        fail "creating symlink $link"
    fi
}

setup_bashrc() {
    if grep -qsE '^[^#]*bailias\.sh' ~/.bashrc; then
        echo "$HOME/.bashrc already loads bailias.sh, skipping"
    elif printf '\nsource "%s"\n' "$SOURCE_DIR/bailias.sh" >> ~/.bashrc; then
        echo "Added bailias.sh to $HOME/.bashrc"
    else
        fail "adding bailias.sh to $HOME/.bashrc"
    fi
}

# Caelestia's config.json holds the hook that recolours tmux when the wallpaper
# changes. If this machine already has its own config, only add the hook to it.
setup_caelestia_hook() {
    local ours=$SOURCE_DIR/.config/caelestia/config.json
    local config=~/.config/caelestia/config.json hook existing new

    if [ ! -f "$config" ] || [ -L "$config" ] || cmp -s "$ours" "$config"; then
        link "$ours" "$config"
        return
    fi

    hook=$(jq -r '.theme.postHook' "$ours")
    existing=$(jq -r '.theme.postHook // empty' "$config") || { fail "reading $config"; return; }
    if [[ $existing == *"$hook"* ]]; then
        echo "$config already has the hook, skipping"
    elif [ -n "$existing" ]; then
        fail "$config has its own theme.postHook. Add this to it: $hook"
    elif new=$(jq --arg hook "$hook" '.theme.postHook = $hook' "$config"); then
        printf '%s\n' "$new" > "$config" && echo "Added the hook to $config"
    else
        fail "adding the hook to $config"
    fi
}

# On plain Arch the shell crashes at startup while loading the distro's logo as
# an icon (seen with quickshell-git 0.3.2.r11). Giving it the file works.
setup_arch_logo() {
    local config=~/.config/caelestia/shell.json logo=/usr/share/pixmaps/archlinux-logo.svg
    if grep -qs '^LOGO="\?archlinux-logo' /etc/os-release && [ -e "$logo" ] && [ ! -e "$config" ]; then
        printf '{\n    "general": {\n        "logo": "%s"\n    }\n}\n' "$logo" > "$config" &&
            echo "Set the logo in $config"
    fi
}

setup_caelestia() {
    if ! command -v caelestia >/dev/null; then
        echo "Caelestia is not installed, skipping"
        return
    fi
    if [ ! -e /usr/lib/libcaelestia.so ]; then
        fail "this Caelestia is too old for the themes. Replace caelestia-cli with caelestia-cli-git"
        return
    fi

    local file wallpaper new_scheme=false
    for file in "$SOURCE_DIR"/.config/caelestia/themes/*; do
        link "$file" ~/.config/caelestia/themes/"$(basename "$file")"
    done
    setup_caelestia_hook
    setup_arch_logo

    # The scheme Caelestia starts with ignores the wallpaper. Use the one that
    # follows it, unless a scheme has already been chosen.
    caelestia scheme get &>/dev/null || new_scheme=true

    # The colour files are only written when a wallpaper is applied, so apply
    # the current one again, or Caelestia's default if there is none yet
    wallpaper=$(caelestia wallpaper get 2>/dev/null) || wallpaper=/usr/share/caelestia/wallpaper.webp
    if ! caelestia wallpaper set "$wallpaper"; then
        fail "generating the colours. Pick a wallpaper in Caelestia to do it"
    elif $new_scheme && ! caelestia scheme set -n dynamic; then
        fail "making the colours follow the wallpaper. Run: caelestia scheme set -n dynamic"
    fi
}

# Point Pear Desktop at the generated theme, keeping its other settings
setup_pear() {
    # The AUR package still uses the old name, youtube-music
    if ! command -v pear-desktop >/dev/null && ! command -v youtube-music >/dev/null; then
        echo "Pear Desktop is not installed, skipping"
        return
    fi

    local theme=$HOME/.local/state/caelestia/theme/pear-desktop.css
    local config="$HOME/.config/YouTube Music/config.json" new
    if [ -s "$config" ] && jq -e --arg t "$theme" '.options.themes // [] | index($t) != null' "$config" >/dev/null; then
        echo "Pear Desktop already uses the theme, skipping"
        return
    fi
    if pgrep -f '/pear-desktop|/youtube-music' >/dev/null; then
        fail "setting the Pear Desktop theme while it is running. Close it and run this again"
        return
    fi

    mkdir -p "$(dirname "$config")"
    # A new config needs all of Pear's default options: it doesn't fill in missing
    # ones, and without appVisible its window never shows
    [ -s "$config" ] || cat > "$config" <<'JSON'
{
  "options": {
    "tray": false,
    "appVisible": true,
    "autoUpdates": true,
    "alwaysOnTop": false,
    "hideMenu": false,
    "hideMenuWarned": false,
    "startAtLogin": false,
    "disableHardwareAcceleration": false,
    "removeUpgradeButton": false,
    "restartOnConfigChanges": false,
    "trayClickPlayPause": false,
    "autoResetAppCache": false,
    "resumeOnStart": true,
    "likeButtons": "",
    "swapLikeButtonsOrder": false,
    "proxy": "",
    "startingPage": "",
    "overrideUserAgent": false,
    "usePodcastParticipantAsArtist": false,
    "themes": []
  }
}
JSON
    if new=$(jq --arg t "$theme" '.options.themes = (.options.themes // []) + [$t]' "$config"); then
        printf '%s\n' "$new" > "$config" && echo "Set the Pear Desktop theme"
    else
        fail "reading $config"
    fi
}

# Start Pear Desktop through our launcher, which makes it follow the wallpaper
# while it's running
setup_pear_launcher() {
    local entry=com.github.th-ch.youtube-music.desktop
    local system=/usr/share/applications/$entry ours=~/.local/share/applications/$entry
    local launcher=~/.local/bin/pear-desktop new

    # The prebuilt AUR package brings its own Electron, which can't load it
    if ! grep -qsE '^exec electron[0-9]* ' /usr/bin/pear-desktop; then
        [ ! -e /usr/bin/youtube-music ] ||
            echo "This Pear Desktop package only picks up new colours when it restarts"
        return
    fi

    link "$SOURCE_DIR/pear/pear-desktop" "$launcher"
    new=$(sed "s|^Exec=pear-desktop|Exec=$launcher|" "$system") || { fail "reading $system"; return; }
    if [ ! -e "$ours" ]; then
        mkdir -p "$(dirname "$ours")"
        printf '%s\n' "$new" > "$ours" && echo "Added $ours"
    elif grep -qF "Exec=$launcher" "$ours"; then
        echo "$ours already uses our launcher, skipping"
    else
        fail "$ours already exists. Set its Exec to $launcher"
    fi
}

# --- Run ---------------------------------------------------------------------

echo "Beginning dotfile setup install"

info "Checking programs"
if command -v pacman >/dev/null; then
    install_arch
else
    install_other
fi
check_nvim_version

info "Linking Neovim and tmux configs"
link "$SOURCE_DIR/.config/nvim" ~/.config/nvim
link "$SOURCE_DIR/.tmux.conf" ~/.tmux.conf

info "Setting up the bash prompt and aliases"
setup_bashrc

info "Setting up Caelestia themes"
setup_caelestia

info "Setting up Pear Desktop"
setup_pear
setup_pear_launcher

if [ ${#FAILED[@]} -gt 0 ]; then
    info "Finished with problems:"
    printf '  - %s\n' "${FAILED[@]}"
    exit 1
fi
info "Done. Open a new terminal to see the new prompt"
