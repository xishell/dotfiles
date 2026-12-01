#!/usr/bin/env bash
# Bootstrap this repo on CachyOS (Hyprland "Hearth" desktop) or macOS.
#   ./install.sh            packages, theme, links, user services
#   ./install.sh --no-pkgs  skip the paru sync
#   ./install.sh --link     stow, dir links, claude settings merge (hooks/post-merge)
set -euo pipefail
cd "$(dirname "$0")"

SHARED=(zsh nvim tmux git kitty ghostty lazygit bat btop scripts claude latexmk markdownlint)
case "$(uname -s)" in
Linux)
    OS=linux
    PKGS=("${SHARED[@]}" hypr ironbar walker elephant mako swayosd mangohud gtk qt6ct quickshell audio couch verimark)
    # apps that save by rename-over-file get their whole config dir linked
    DIRLINK=(openxlr/.config/openxlr opendeck/.config/opendeck)
    ;;
Darwin)
    OS=macos
    PKGS=("${SHARED[@]}" aerospace sketchybar)
    DIRLINK=(karabiner/.config/karabiner)
    ;;
*) echo "unsupported OS: $(uname -s)" >&2; exit 1 ;;
esac

link() {
    for pkg in "${PKGS[@]}"; do
        [[ -d $pkg ]] && stow --restow "$pkg"
    done
    for src in "${DIRLINK[@]}"; do
        dst="$HOME/${src#*/}"
        [[ -L $dst ]] && continue
        [[ -e $dst ]] && mv "$dst" "$dst.pre-dotfiles"
        mkdir -p "$(dirname "$dst")" && ln -s "$PWD/$src" "$dst"
    done
    merge_claude_settings
}

# claude renames over settings.json, so a stow link would break on save
merge_claude_settings() {
    local src=claude/.claude/settings.json dst=$HOME/.claude/settings.json
    command -v jq >/dev/null || { echo "jq missing: skipping claude settings merge" >&2; return; }
    mkdir -p "$(dirname "$dst")"
    # old installs still have the stow link, start from its target
    if [[ -L $dst ]]; then cp "$dst" "$dst.tmp" && mv "$dst.tmp" "$dst"; fi
    [[ -e $dst ]] || echo '{}' >"$dst"
    # repo only fills missing keys so ui changes survive a pull
    jq -s '.[1] * .[0]' "$dst" "$src" >"$dst.tmp" && mv "$dst.tmp" "$dst"
    # surface keys the live file overrides so they get synced by hand
    jq -rn --slurpfile live "$dst" --slurpfile repo "$src" '
        $repo[0] | paths(type | IN("object", "array") | not) as $p
        | ($live[0] | getpath($p)) as $l
        | select($l != getpath($p))
        | "claude settings drift: \($p | map(tostring) | join(".")) (live \($l | tojson), repo \(getpath($p) | tojson))"
    ' >&2
}

if [[ ${1:-} == --link ]]; then
    link
    exit 0
fi

if [[ $OS == linux && ${1:-} != --no-pkgs ]]; then
    command -v paru >/dev/null || { echo "install paru first (CachyOS: pacman -S paru)"; exit 1; }
    grep -hv '^\s*\(#\|$\)' pkglist.txt | sudo pacman -S --needed -
    grep -hv '^\s*\(#\|$\)' pkglist-aur.txt | paru -S --needed --aur -
fi

# generated files are committed, so a machine without cargo still gets the theme
if command -v cargo >/dev/null; then theme/ember; else echo "cargo missing: using committed theme files"; fi

link
git config core.hooksPath hooks

# bat reads themes from a cache
command -v bat >/dev/null && bat cache --build >/dev/null

if [[ $OS == linux ]]; then
    # btop.conf is untracked and picks the theme
    [ -f "$HOME/.config/btop/btop.conf" ] && sed -i 's/^color_theme = .*/color_theme = "ember"/' "$HOME/.config/btop/btop.conf"

    # hud rewrites MangoHud.conf from layouts/, start with "off"
    [ -e "$HOME/.config/MangoHud/MangoHud.conf" ] || scripts/.local/bin/hud off

    systemctl --user daemon-reload
    for unit in hyprpolkitagent.service elephant.service walker.service \
                keyring-tpm-unlock.service shairport-sync.service wave-xlr-recover.service \
                ironbar.service mako.service swayosd-server.service hyprpaper.service \
                hyprsunset.service couch-listen.service \
                quickshell@mixer.service quickshell@media.service; do
        systemctl --user list-unit-files "$unit" >/dev/null 2>&1 && systemctl --user enable "$unit" || true
    done
    systemctl --user start hyprpolkitagent.service elephant.service walker.service || true
    echo "done. Root-owned files: system/install.sh (diff), then --apply. Log out and pick the Hyprland (uwsm) session."
fi
