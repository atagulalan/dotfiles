#!/usr/bin/env bash
# /etc ve /opt altindaki uygulama konfiglerini yedekler
# (coolercontrol, ollama servis override'i, zapret, etc/root.list'teki
# sistem dosyalari, fstab ek satirlari, limine).
# Gizli dosyalar (.passwd, .tokens, *.key, *.crt) bilerek alinmaz.
# Kullanim: ./backup.sh [--no-push]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CC_FILES=(config.toml config-ui.json modes.json alerts.json calibrations.json overrides.toml)
if [[ -d /etc/coolercontrol ]]; then
    mkdir -p "$SCRIPT_DIR/coolercontrol"
    for f in "${CC_FILES[@]}"; do
        [[ -f /etc/coolercontrol/$f ]] && cp "/etc/coolercontrol/$f" "$SCRIPT_DIR/coolercontrol/"
    done
    echo "coolercontrol yedeklendi (${CC_FILES[*]})"
else
    echo "coolercontrol kurulu degil, atlandi."
fi

if [[ -f /etc/systemd/system/ollama.service.d/override.conf ]]; then
    mkdir -p "$SCRIPT_DIR/ollama"
    cp /etc/systemd/system/ollama.service.d/override.conf "$SCRIPT_DIR/ollama/"
    echo "ollama servis override'i yedeklendi"
else
    echo "ollama override yok, atlandi."
fi

# Sadece ana config alinir; hostlist'ler (ziyaret edilen alan adlari) bilerek alinmaz.
if [[ -f /opt/zapret/config ]]; then
    mkdir -p "$SCRIPT_DIR/zapret"
    cp /opt/zapret/config "$SCRIPT_DIR/zapret/"
    echo "zapret config yedeklendi"
else
    echo "zapret kurulu degil, atlandi."
fi

# Sistem dosyalari (etc/root.list): UUID, ev dizini ve kullanici adi
# yer tutucuya cevrilerek etc/root/<yol> altina alinir.
while read -r path _ <&3; do
    [[ -z $path || $path == \#* ]] && continue
    dst="$SCRIPT_DIR/root$path"
    if [[ ! -r $path ]]; then
        echo "$path yok ya da okunamiyor, atlandi."
        continue
    fi
    mkdir -p "$(dirname "$dst")"
    if "$SCRIPT_DIR/hwtemplate.sh" encode "$path" >"$dst.tmp"; then
        mv "$dst.tmp" "$dst"
    else
        rm -f "$dst.tmp"
        echo "UYARI: $path yedeklenemedi (yukaridaki hataya bak)."
    fi
done 3<"$SCRIPT_DIR/root.list"
echo "sistem dosyalari yedeklendi (etc/root.list)"

# fstab: sadece kurulumun kendi yazmadigi ek satirlar (ek diskler, bind mount'lar).
# /, /boot, /home, /tmp, swap her kurulumda yeniden uretildigi icin alinmaz.
# Ek disklerin UUID'si disk etiketine cevrilir ({{UUID:LABEL=immich}}).
fstab_tmp=$(mktemp)
awk '!/^[[:space:]]*(#|$)/ && $2 !~ /^\/(boot|boot\/efi|efi|home|tmp)?$/ && $3 != "swap"' /etc/fstab >"$fstab_tmp"
if "$SCRIPT_DIR/hwtemplate.sh" encode --by-label "$fstab_tmp" >"$SCRIPT_DIR/fstab.extra.tmp"; then
    mv "$SCRIPT_DIR/fstab.extra.tmp" "$SCRIPT_DIR/fstab.extra"
    echo "fstab ek satirlari yedeklendi ($(wc -l <"$SCRIPT_DIR/fstab.extra") satir)"
else
    rm -f "$SCRIPT_DIR/fstab.extra.tmp"
    echo "UYARI: fstab ek satirlari yedeklenemedi."
fi
rm -f "$fstab_tmp"

# Limine ayarlari: disk UUID'leri yer tutucuya cevrilir (hwtemplate.sh),
# geri yuklerken o makinenin degerleri doldurulur. limine.conf alinmaz
# (limine-update her seferinde /etc/default/limine'den yeniden uretiyor).
if [[ -r /etc/default/limine ]]; then
    mkdir -p "$SCRIPT_DIR/limine"
    if "$SCRIPT_DIR/hwtemplate.sh" encode /etc/default/limine >"$SCRIPT_DIR/limine/default.tmp"; then
        mv "$SCRIPT_DIR/limine/default.tmp" "$SCRIPT_DIR/limine/default"
        echo "limine ayarlari yedeklendi (UUID'ler yer tutucuya cevrildi)"
    else
        rm -f "$SCRIPT_DIR/limine/default.tmp"
        echo "UYARI: limine ayarlari yedeklenemedi (yukaridaki hataya bak)."
    fi
else
    echo "/etc/default/limine yok, atlandi."
fi

cd "$SCRIPT_DIR/.."
if ! git status --porcelain etc/ | grep -q .; then
    echo "Degisiklik yok."
    exit 0
fi
git status --short etc/
[[ ${1:-} == "--no-push" ]] && exit 0
git add etc/
git commit -m "chore: etc yedegi $(date +%Y-%m-%d)"
git push
