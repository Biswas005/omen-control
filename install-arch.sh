#!/usr/bin/env bash
# Install OMEN Control as a pacman package on Arch, CachyOS, EndeavourOS,
# Manjaro and other Arch-based systems, without the AUR.
#
#   bash install-arch.sh           add the OMEN Control pacman repository and
#                                  install from it: updates then come with
#                                  `sudo pacman -Syu`
#   bash install-arch.sh --build   build the package here with makepkg instead
#                                  (inside a clone: builds that checkout;
#                                  otherwise the latest release)
#
# Run it as your user; it asks for sudo where needed. Then it starts the
# daemon and adds you to the "omen" group. The same steps by hand are in the
# README (Install → Arch).
set -euo pipefail

REPO="Biswas005/omen-control"
REPO_NAME="omen-control"
REPO_URL="https://github.com/$REPO/releases/download/arch-repo"
MODE=repo
[[ ${1:-} == --build ]] && MODE=build
[[ ${1:-} == -h || ${1:-} == --help ]] && { sed -n '2,15p' "$0"; exit 0; }

C_R=$'\e[0m' C_B=$'\e[1m' C_G=$'\e[32m' C_Y=$'\e[33m' C_E=$'\e[31m'
log() { printf '%s==>%s %s\n' "$C_B" "$C_R" "$*"; }
ok() { printf '%s ✓%s %s\n' "$C_G" "$C_R" "$*"; }
warn() { printf '%s !%s %s\n' "$C_Y" "$C_R" "$*" >&2; }
die() { printf '%s ✗%s %s\n' "$C_E" "$C_R" "$*" >&2; exit 1; }

command -v pacman >/dev/null || die "no pacman here: on other distros use setup.sh"
[[ $EUID -ne 0 ]] || die "run this as your user, not root (makepkg refuses root; it uses sudo itself)"
command -v sudo >/dev/null || die "sudo is needed"

# A setup.sh install owns the same files; remove it first (settings stay).
if [[ -f /etc/omen-control/install.conf || -f /etc/omen-fan/install.conf ]] &&
    ! pacman -Qqo /usr/bin/omen-daemon >/dev/null 2>&1; then
    warn "OMEN Control is installed with setup.sh; the package would clash with it."
    read -rp "Remove that install first (your settings are kept)? [Y/n] " a
    [[ ${a:-y} =~ ^[Yy] ]] || die "stopped; remove it with: sudo omen-control-setup uninstall"
    if command -v omen-control-setup >/dev/null; then
        sudo omen-control-setup uninstall --yes
    else
        sudo omen-fan-setup uninstall --yes
    fi
fi

install_from_repo() {
    if grep -q "^\[$REPO_NAME\]" /etc/pacman.conf; then
        ok "The [$REPO_NAME] repository is already in /etc/pacman.conf"
    else
        log "Adding the [$REPO_NAME] repository to /etc/pacman.conf"
        # The packages aren't GPG-signed: they're built by the project's GitHub
        # Actions and downloaded over HTTPS from its releases.
        printf '\n[%s]\nSigLevel = Optional TrustAll\nServer = %s\n' "$REPO_NAME" "$REPO_URL" |
            sudo tee -a /etc/pacman.conf >/dev/null
    fi
    log "Installing (pacman asks before replacing anything that conflicts)"
    sudo pacman -Syu "$REPO_NAME"
}

install_by_building() {
    log "Installing build tools if missing"
    sudo pacman -S --needed base-devel git rust
    local here work
    here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    if [[ -f $here/packaging/aur/PKGBUILD && -d $here/.git ]]; then
        # Inside a clone: build exactly this checkout.
        local ver
        ver="$(grep -m1 '^version' "$here/Cargo.toml" | cut -d'"' -f2)"
        log "Building OMEN Control $ver from $here"
        git -C "$here" archive --prefix="omen-control-$ver/" -o "$work/omen-control-$ver.tar.gz" HEAD
        cp "$here/packaging/aur/omen-control.install" "$work/"
        sed -e "s/^pkgver=.*/pkgver=$ver/" \
            -e "s|^source=.*|source=(\"omen-control-$ver.tar.gz\")|" \
            "$here/packaging/aur/PKGBUILD" > "$work/PKGBUILD"
    else
        local tag ver
        tag="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" |
            sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)"
        [[ -n $tag ]] || die "couldn't find the latest release"
        ver="${tag#v}"
        log "Building OMEN Control $ver (latest release)"
        local raw="https://raw.githubusercontent.com/$REPO/$tag/packaging/aur"
        curl -fsSL "$raw/PKGBUILD" -o "$work/PKGBUILD"
        curl -fsSL "$raw/omen-control.install" -o "$work/omen-control.install"
        sed -i "s/^pkgver=.*/pkgver=$ver/" "$work/PKGBUILD"
    fi
    (cd "$work" && makepkg -si)
}

if [[ $MODE == repo ]]; then install_from_repo; else install_by_building; fi

pacman -Qq "$REPO_NAME" >/dev/null 2>&1 || die "the package didn't get installed"
ok "$(pacman -Q "$REPO_NAME") installed"

log "Starting the daemon (now and at every boot)"
sudo systemctl enable --now omen-daemon
if ! id -nG "$USER" | tr ' ' '\n' | grep -qx omen; then
    sudo usermod -aG omen "$USER"
    ok "Added $USER to the omen group: log out and back in to use the app without sudo"
fi
echo
ok "Done. Reboot once so the hp-wmi / hp-omen-extra drivers DKMS built replace the kernel's."
echo "   Check your laptop:  omen-cli board      After the reboot:  omen-cli doctor"
[[ $MODE == repo ]] && echo "   Updates come with:  sudo pacman -Syu"
exit 0
