#!/usr/bin/env bash
# Makineye/kullaniciya ozel degerleri yer tutucuya cevirir ve geri yuklerken
# o anki makinenin degerleriyle doldurur. Repoya gercek UUID/kullanici adi girmez.
#
#   encode [--by-label] <dosya>
#       UUID=e1b1...  -> UUID={{UUID:/}}            (bagli oldugu mount noktasina gore)
#       --by-label:   -> UUID={{UUID:LABEL=immich}} (etiketi varsa etikete gore; ek diskler icin)
#       /home/xava    -> {{HOME}},   xava (tam kelime) -> {{USER}}
#       Cozulemeyen kimlik varsa hata verir.
#   decode <sablon>                 Yer tutuculari bu makinenin degerleriyle doldurur (stdout)
#   diff   <sablon> <hedef>         Farki gosterir, hicbir seye dokunmaz
#   apply  <sablon> <hedef> [mod]   Farki gosterir, onay ister (Enter = evet; DOTFILES_YES=1 ise sormaz), eskisini
#                                   <hedef>.bak-<tarih> olarak saklayip sudo ile yazar
#
# Ornek: ./etc/hwtemplate.sh diff etc/limine/default /etc/default/limine
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

die() { echo "hwtemplate: $*" >&2; exit 1; }

# sed'de guvenli metin (hem desen hem degistirme tarafi icin)
sed_escape() { printf '%s' "$1" | sed -e 's/[][\\|&.*^$/]/\\&/g'; }

# Etiketi bu makinede tek olan dosya sistemi etiketi (yoksa bos)
unique_label() {
    local label
    label=$(lsblk -rno UUID,LABEL | awk -v u="$1" '$1 == u && $2 != "" {print $2; exit}')
    [[ -n $label ]] || return 0
    (($(lsblk -rno LABEL | grep -cxF -- "$label") == 1)) && printf '%s' "$label"
}

encode() {
    local by_label=0
    [[ ${1:-} == --by-label ]] && { by_label=1; shift; }
    local file=$1 expr=() m kind id target label
    [[ -r $file ]] || die "okunamiyor: $file"
    while read -r m; do
        [[ -n $m ]] || continue
        kind=${m%%=*} id=${m#*=}
        if ((by_label)) && [[ $kind == UUID ]] && label=$(unique_label "$id") && [[ -n $label ]]; then
            expr+=(-e "s|$kind=$id|$kind={{$kind:LABEL=$(sed_escape "$label")}}|g")
            continue
        fi
        # Kimligin bagli oldugu en kisa mount noktasi (bind mount'lar yerine asil olan)
        target=$(findmnt -rn -S "$kind=$id" -o TARGET 2>/dev/null | awk '{print length, $0}' | sort -n | head -1 | cut -d' ' -f2- || true)
        [[ -n $target ]] || die "$kind=$id bu makinede bagli bir dosya sistemine ait degil; elle duzelt."
        expr+=(-e "s|$kind=$id|$kind={{$kind:$(sed_escape "$target")}}|g")
    done < <(grep -oE '(PART)?UUID=[0-9A-Fa-f-]+' "$file" | sort -u)

    # Ev dizini ve kullanici adi (once uzun olan: /home/xava)
    expr+=(-e "s|$(sed_escape "$HOME")|{{HOME}}|g")
    expr+=(-e "s|\\b$(sed_escape "$USER")\\b|{{USER}}|g")

    # Gecici dosya uzerinden: sondaki satir sonu dahil dosya bayt bayt korunur
    local out
    out=$(mktemp)
    sed "${expr[@]}" "$file" >"$out"
    # Son kontrol: yer tutucuya cevrilmemis UUID kaldiysa repoya yazma
    if grep -qE '[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}' "$out"; then
        rm -f "$out"
        die "$file icinde hala acik UUID var (UUID=/PARTUUID= disinda bir bicim?); elle duzelt."
    fi
    cat "$out"
    rm -f "$out"
}

decode() {
    local file=$1 expr=() p kind ref val
    [[ -r $file ]] || die "okunamiyor: $file"
    while read -r p; do
        [[ -n $p ]] || continue
        kind=${p#\{\{} kind=${kind%%:*}
        ref=${p#*:} ref=${ref%\}\}}
        if [[ $ref == LABEL=* ]]; then
            val=$(lsblk -rno "$kind,LABEL" | awk -v l="${ref#LABEL=}" '$2 == l {print $1; exit}')
            [[ -n $val ]] || die "'${ref#LABEL=}' etiketli disk bu makinede takili degil ($p doldurulamadi)."
        else
            val=$(findmnt -rn -o "$kind" --mountpoint "$ref" 2>/dev/null | head -1 || true)
            [[ -n $val ]] || die "$ref bu makinede bagli degil ya da $kind'i yok ($p doldurulamadi)."
        fi
        expr+=(-e "s|$(sed_escape "$p")|$val|g")
    done < <(grep -oE '\{\{(PART)?UUID:[^}]+\}\}' "$file" | sort -u)
    expr+=(-e "s|{{HOME}}|$(sed_escape "$HOME")|g" -e "s|{{USER}}|$(sed_escape "$USER")|g")

    sed "${expr[@]}" "$file"
}

# 0 = fark yok, 1 = fark var (ve gosterildi)
show_diff() {
    local target=$1 rendered=$2 cur=$1
    [[ -e $target ]] || cur=/dev/null
    if cmp -s "$cur" "$rendered"; then
        echo "$target zaten guncel, degisiklik yok."
        return 0
    fi
    diff -u --color=always --label "$target (simdiki)" --label "$target (bu makineye gore doldurulmus sablon)" "$cur" "$rendered" || true
    return 1
}

cmd=${1:-}
case $cmd in
encode)
    shift
    [[ $# -ge 1 ]] || die "kullanim: $0 encode [--by-label] <dosya>"
    encode "$@"
    ;;
decode)
    [[ $# -eq 2 ]] || die "kullanim: $0 decode <sablon>"
    decode "$2"
    ;;
diff | apply)
    [[ $# -ge 3 ]] || die "kullanim: $0 $cmd <sablon> <hedef> [mod]"
    tmpl=$2 target=$3 mode=${4:-644}
    rendered=$(mktemp)
    trap 'rm -f "$rendered"' EXIT
    decode "$tmpl" >"$rendered"
    show_diff "$target" "$rendered" && exit 0
    [[ $cmd == diff ]] && exit 0
    if ! ask "Bu degisiklik $target dosyasina uygulansin mi?"; then
        echo "Atlandi, $target degismedi."
        exit 0
    fi
    if [[ -e $target ]]; then
        bak="$target.bak-$(date +%Y%m%d-%H%M%S)"
        sudo cp -a "$target" "$bak"
        echo "Eski dosya yedeklendi: $bak"
    fi
    sudo install -D -m "$mode" "$rendered" "$target"
    echo "$target guncellendi."
    ;;
*)
    sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
