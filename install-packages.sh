#!/usr/bin/env bash
# Interactive package installer — reads packages.txt and prompts per group.
# Usage:
#   ./install-packages.sh          interactive install
#   ./install-packages.sh --all    install everything missing, no per-group prompts
#   ./install-packages.sh --list   show groups and installed status only
#
# A package line may carry component tags: "ollama-cuda  @ollama".
# Tagged packages are skipped when the component is in DOTFILES_SKIP.
# Repo packages go in one pacman transaction (retried); AUR packages are
# built one by one so a single failing build doesn't block the rest.
set -euo pipefail

cd "$(dirname "$0")"
source ./lib.sh
LIST_FILE="packages.txt"
LIST_ONLY=false
ALL=false
for arg in "$@"; do
    case $arg in
        --list) LIST_ONLY=true ;;
        --all) ALL=true ;;
    esac
done

[[ -f $LIST_FILE ]] || { echo "error: $LIST_FILE not found" >&2; exit 1; }

if ! $LIST_ONLY && ! command -v paru &>/dev/null; then
    echo "error: paru is required (install it first: https://github.com/Morganamilo/paru)" >&2
    exit 1
fi

# --- parse packages.txt into groups ---
declare -A groups
order=()
current=""
while IFS= read -r raw; do
    line="${raw%%#*}"
    line="$(echo "$line" | xargs)" # trim
    [[ -z $line ]] && continue
    if [[ $line == \[*\] ]]; then
        current="${line:1:-1}"
        order+=("$current")
        groups[$current]=""
    elif [[ -n $current ]]; then
        read -ra words <<<"$line"
        pkg=${words[0]} skip=0
        for w in "${words[@]:1}"; do
            [[ $w == @* ]] && skipped "${w#@}" && skip=1
        done
        ((skip)) && { echo "  - $pkg atlandi (bilesen secilmedi: ${words[*]:1})"; continue; }
        groups[$current]+="$pkg "
    fi
done <"$LIST_FILE"

# --- walk groups ---
selected=()
for group in "${order[@]}"; do
    read -ra pkgs <<<"${groups[$group]}"
    ((${#pkgs[@]})) || continue

    echo
    echo "── $group ──"
    missing=()
    for pkg in "${pkgs[@]}"; do
        if pacman -Qq "$pkg" &>/dev/null; then
            echo "  ✔ $pkg (installed)"
        else
            echo "  ✘ $pkg"
            missing+=("$pkg")
        fi
    done

    $LIST_ONLY && continue
    ((${#missing[@]})) || { echo "  → nothing to do"; continue; }

    if $ALL; then
        selected+=("${missing[@]}")
        continue
    fi

    read -rp "Install ${#missing[@]} missing from '$group'? [a]ll / [p]ick / [S]kip: " ans
    case $ans in
        a | A)
            selected+=("${missing[@]}")
            ;;
        p | P)
            for pkg in "${missing[@]}"; do
                read -rp "    install $pkg? [y/N] " yn
                [[ $yn =~ ^[yY] ]] && selected+=("$pkg")
            done
            ;;
        *) ;;
    esac
done

$LIST_ONLY && exit 0

echo
if ((${#selected[@]} == 0)); then
    echo "Nothing selected — done."
    exit 0
fi

# Pre-flight: split into repo / AUR; drop names found in neither so one
# stale name doesn't abort the whole transaction.
echo "Checking package availability..."
repo=() aur=() notfound=()
for pkg in "${selected[@]}"; do
    if pacman -Si "$pkg" &>/dev/null; then
        repo+=("$pkg")
    elif paru -Si -a "$pkg" &>/dev/null; then
        aur+=("$pkg")
    else
        notfound+=("$pkg")
    fi
done
if ((${#notfound[@]})); then
    note "Paket bulunamadi (repo/AUR), atlandi: ${notfound[*]} -> packages.txt'i duzelt"
fi
((${#repo[@]} + ${#aur[@]})) || { echo "Nothing available to install."; exit 0; }

echo "Repo: ${repo[*]:-—}"
echo "AUR:  ${aur[*]:-—}"
if ! $ALL; then
    read -rp "Proceed? [Y/n] " go
    [[ $go =~ ^[nN] ]] && { echo "Aborted."; exit 0; }
fi

# --noconfirm auto-selects the default provider when several match.
if ((${#repo[@]})); then
    retry 3 sudo pacman -S --needed --noconfirm "${repo[@]}" ||
        { echo "Repo paketleri kurulamadi." >&2; exit 1; }
fi

# --skipreview skips PKGBUILD review. One build failing must not stop the rest.
aur_failed=()
for pkg in "${aur[@]}"; do
    echo "==> AUR: $pkg"
    retry 2 paru -S --needed --noconfirm --skipreview "$pkg" || aur_failed+=("$pkg")
done
if ((${#aur_failed[@]})); then
    note "AUR paketleri kurulamadi: ${aur_failed[*]} -> sonra: paru -S ${aur_failed[*]}"
fi
echo "Paket kurulumu bitti."
