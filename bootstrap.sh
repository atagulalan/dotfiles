#!/usr/bin/env bash
# Bos bir CachyOS (GNOME) kurulumunu tek komutla bu makinenin haline getirir.
#
#   curl -fsSL https://raw.githubusercontent.com/atagulalan/dotfiles/main/bootstrap.sh | bash
#   ./bootstrap.sh            (repo zaten klonluysa)
#   ./bootstrap.sh --reset    (onceki ilerlemeyi unut, her adimi bastan calistir)
#
# Akis:
#   1. Basta tum sorular: sudo sifresi, bilesen secimi, onay modu, secrets arsivi
#      ve sifresi (hemen dogrulanir). Sonrasi gozetimsiz akar.
#   2. Adimlar bagimlilik sirasiyla calisir. Ag islemleri tekrar denenir.
#      - Baska adimlarin bagli oldugu bir adim (zorunlu) patlarsa HEMEN sorar:
#        tekrar dene / kabuk acip duzelt / atla / cik.
#      - Zorunlu olmayan adim patlarsa not alinir, devam edilir, sonda raporlanir.
#   3. Sonda ozet: adim durumlari, bilgi notlari, elle yapilacaklar listesi
#      (~/dotfiles-kurulum-ozeti.txt) ve yeniden baslatma teklifi.
#
# Tamamlanan adimlar ~/.local/state/dotfiles-bootstrap/done altinda isaretlenir;
# tekrar calistirinca kaldigi yerden devam eder. Tam log ayni klasorde.
set -uo pipefail

REPO=${DOTFILES_REPO:-https://github.com/atagulalan/dotfiles.git}
DIR="$HOME/dotfiles"

# curl | bash: stdin script'in kendisi; interaktif sorular kalan satirlari yer.
# Once klonla, sonra diskten tty ile yeniden calistir.
if [[ ! -t 0 ]]; then
    echo "==> Boru ile calistirildi; repo klonlanip diskten yeniden baslatiliyor"
    sudo pacman -S --needed --noconfirm git || exit 1
    if [[ ! -d $DIR/.git ]]; then
        for i in 1 2 3; do git clone "$REPO" "$DIR" && break; sleep $((i * 5)); done
        [[ -d $DIR/.git ]] || { echo "Klonlanamadi: $REPO" >&2; exit 1; }
    fi
    git -C "$DIR" pull --ff-only || true
    exec bash "$DIR/bootstrap.sh" "$@" </dev/tty
fi

if [[ ! -d $DIR/.git ]]; then
    sudo pacman -S --needed --noconfirm git || exit 1
    git clone "$REPO" "$DIR" || exit 1
fi
cd "$DIR" || exit 1
source ./lib.sh

# Clone bunlari tasimaz; her calismada kaydet (repo PUBLIC):
#  - coolercontrol filtresi: CoolerControl.conf'taki token'i commit'ten ayiklar
#  - githooks/pre-commit: her commit'te sir taramasi
git config filter.coolercontrol.clean "bash git-filters/coolercontrol-clean.sh"
git config filter.coolercontrol.smudge cat
git config core.hooksPath githooks

STATE=$HOME/.local/state/dotfiles-bootstrap
[[ ${1:-} == --reset ]] && rm -rf "$STATE"
mkdir -p "$STATE/done"
LOG=$STATE/bootstrap-$(date +%Y%m%d-%H%M%S).log
SUMMARY=$HOME/dotfiles-kurulum-ozeti.txt
export DOTFILES_INFO=$STATE/info.txt DOTFILES_POST=$STATE/post.txt
: >"$DOTFILES_INFO"
: >"$DOTFILES_POST"
exec > >(tee -a "$LOG") 2>&1

B=$'\e[1m' G=$'\e[32m' R=$'\e[31m' Y=$'\e[33m' D=$'\e[2m' N=$'\e[0m'
hr() { printf '%s\n' "${D}────────────────────────────────────────────────────────────${N}"; }

# ============================================================================
# 1. Basta sorulanlar
# ============================================================================
hr
echo "${B}dotfiles kurulumu${N}  (log: $LOG)"
hr

echo "sudo sifresi (kurulum boyunca bir kez):"
sudo -v || exit 1
# sudo zaman asimina ugramasin (paru, uzun derlemeler)
(while kill -0 $$ 2>/dev/null; do sudo -n true; sleep 50; done) &>/dev/null &

if [[ ${XDG_CURRENT_DESKTOP:-} != *GNOME* ]]; then
    echo "${Y}UYARI:${N} GNOME oturumunda degilsin; GNOME ayarlari sona (elle) birakilacak."
    echo "       En iyisi: GNOME'a giris yap, Terminal'den calistir."
fi

# --- Bilesenler ---
COMPONENTS=(discord zapret wireguard homeassistant immich ollama virt monochi)
declare -A CDESC=(
    [discord]="Discord + Vencord, Obel temasi, Alt+X mikrofon kisayolu"
    [zapret]="zapret: DPI atlatma (Discord vb.)"
    [wireguard]="WireGuard: iPhone tuneli (anahtar uretir, QR sonda)"
    [homeassistant]="Home Assistant konteyneri + Tapo koprusu"
    [immich]="immich konteynerleri (immich diski takili olmali)"
    [ollama]="ollama-cuda: yerel LLM"
    [virt]="Sanallastirma: libvirt, QEMU, virt-manager"
    [monochi]="monochi ikon temasi (private repo; gh/ssh erisimi gerekir)"
)
declare -A ON
if [[ -f $STATE/components ]]; then
    for c in "${COMPONENTS[@]}"; do ON[$c]=1; done
    for c in $(<"$STATE/components"); do ON[$c]=0; done
    echo "Onceki bilesen secimi kullaniliyor (sifirlamak icin --reset)."
else
    for c in "${COMPONENTS[@]}"; do ON[$c]=1; done
    if ! lsblk -rno LABEL 2>/dev/null | grep -qx immich; then
        ON[immich]=0
        echo "${D}immich diski (etiket 'immich') bulunamadi; immich varsayilan kapali.${N}"
    fi
    while :; do
        echo
        echo "${B}Bilesenler${N} (opsiyonel kisimlar):"
        i=1
        for c in "${COMPONENTS[@]}"; do
            ((ON[$c])) && mark="${G}[x]${N}" || mark="[ ]"
            printf '  %d) %s %s\n' "$i" "$mark" "${CDESC[$c]}"
            i=$((i + 1))
        done
        read -rp "Degistirmek icin numara(lar) yaz (or. 4 5), Enter = devam: " sel
        [[ -z $sel ]] && break
        for n in $sel; do
            [[ $n =~ ^[0-9]+$ ]] && ((n >= 1 && n <= ${#COMPONENTS[@]})) || continue
            c=${COMPONENTS[n - 1]}
            ON[$c]=$((1 - ON[$c]))
        done
    done
fi
DOTFILES_SKIP=""
for c in "${COMPONENTS[@]}"; do ((ON[$c])) || DOTFILES_SKIP+="$c "; done
export DOTFILES_SKIP
printf '%s\n' "$DOTFILES_SKIP" >"$STATE/components"

# --- Onay modu ---
echo
read -rp "Dosya degisiklikleri sormadan uygulansin mi? (farklar ekrana/log'a yazilir, eskiler .bak olarak kalir) [E/h] " a
if [[ $a =~ ^[hHnN] ]]; then
    export DOTFILES_YES=0
    echo "Her degisiklikte sorulacak; basinda beklemen gerekecek."
else
    export DOTFILES_YES=1
fi

# --- Secrets arsivi + sifre (hemen dogrulanir) ---
SECRETS_ARCHIVE="" SECRETS_PASS=""
if [[ ! -f $STATE/done/secrets ]]; then
    echo
    found=$(ls -t "$HOME"/secrets-*.tar.gpg /run/media/"$USER"/*/secrets-*.tar.gpg 2>/dev/null | head -1 || true)
    read -rp "Secrets arsivi${found:+ [$found]} (Enter = ${found:+bulunani kullan}${found:-atla}, '-' = atla): " sec
    [[ -z $sec ]] && sec=$found
    [[ $sec == - ]] && sec=""
    sec=${sec/#\~/$HOME}
    while [[ -n $sec ]]; do
        if [[ ! -f $sec ]]; then
            read -rp "Bulunamadi: $sec. Yol (Enter = atla): " sec
            sec=${sec/#\~/$HOME}
            continue
        fi
        read -rsp "Arsiv sifresi: " SECRETS_PASS
        echo
        if gpg --batch --quiet --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 \
            -d "$sec" 3<<<"$SECRETS_PASS" 2>/dev/null | tar -tf - >/dev/null 2>&1; then
            SECRETS_ARCHIVE=$sec
            echo "${G}Sifre dogru.${N}"
            break
        fi
        read -rp "${R}Sifre yanlis ya da arsiv bozuk.${N} [T]ekrar / [a]tla: " a
        [[ $a =~ ^[aA] ]] && sec=""
    done
fi

echo
echo "${B}Sorular bitti.${N} Bundan sonrasi gozetimsiz akar; sadece engelleyici bir hata olursa sorulur."

# ============================================================================
# 2. Adim motoru
# ============================================================================
declare -A ST TITLE
ORDER=()
STEP_NO=0
STEP_TOTAL=15

# run_step <id> <baslik> <bagimliliklar> <zorunlu 0/1> [bilesen]
# Adim fonksiyonu s_<id>: 0 = tamam, 99 = ertelendi (elle yapilacak), diger = hata
run_step() {
    local id=$1 title=$2 deps=$3 req=$4 comp=${5:-} d rc t0 c
    ORDER+=("$id")
    TITLE[$id]=$title
    STEP_NO=$((STEP_NO + 1))
    echo
    hr
    echo "${B}[$STEP_NO/$STEP_TOTAL] $title${N}"
    if [[ -n $comp ]] && skipped "$comp"; then
        ST[$id]=secilmedi
        echo "${D}secilmedi, atlandi${N}"
        return
    fi
    for d in $deps; do
        case ${ST[$d]:-} in
        tamam | onceden | ertelendi) ;;
        *)
            ST[$id]="engellendi ($d)"
            echo "${Y}atlandi: bagli oldugu '${TITLE[$d]:-$d}' tamamlanmadi${N}"
            return
            ;;
        esac
    done
    if [[ -f $STATE/done/$id ]]; then
        ST[$id]=onceden
        echo "${D}onceki calistirmada tamamlanmis${N}"
        return
    fi
    while :; do
        t0=$SECONDS
        (
            set -e
            "s_$id"
        )
        rc=$?
        if ((rc == 0)); then
            ST[$id]=tamam
            touch "$STATE/done/$id"
            echo "${G}✓ $title ($((SECONDS - t0)) sn)${N}"
            return
        elif ((rc == 99)); then
            ST[$id]=ertelendi
            echo "${Y}→ $title elle yapilacaklara eklendi${N}"
            return
        fi
        echo "${R}✗ $title basarisiz (kod $rc). Log: $LOG${N}"
        if ((!req)); then
            ST[$id]=hata
            note "Adim basarisiz: $title (log: $LOG). Tekrar: ./bootstrap.sh"
            return
        fi
        echo "Sonraki adimlar buna bagli."
        read -rp "[T]ekrar dene / [k]abuk ac (duzelt, 'exit' ile don) / [a]tla / [c]ik: " c </dev/tty
        case $c in
        k | K) echo "Kabuk aciliyor; isin bitince 'exit'."; bash -i </dev/tty ;;
        a | A)
            ST[$id]=hata
            note "Zorunlu adim atlandi: $title; bagli adimlar da atlandi."
            return
            ;;
        c | C | ç | Ç) summary; exit 1 ;;
        *) ;;
        esac
    done
}

# ============================================================================
# 3. Adimlar
# ============================================================================
s_system() {
    retry 3 sudo pacman -Syu --noconfirm
    retry 3 sudo pacman -S --needed --noconfirm git stow paru gnupg curl
}

s_secrets() {
    if [[ -z $SECRETS_ARCHIVE ]]; then
        post "Secrets arsivi yuklenmedi (ssh/gpg, token'lar, Wi-Fi, HA yedekleri, immich .env). Sonra: ./secrets/restore.sh <arsiv.tar.gpg>"
        return 99
    fi
    SECRETS_PASS_FD=3 ./secrets/restore.sh "$SECRETS_ARCHIVE" 3<<<"$SECRETS_PASS"
}

s_packages() {
    ./install-packages.sh --all
}

s_stow() {
    local packages=() d before after f
    for d in */; do
        d=${d%/}
        [[ $d == mimeapps || $d == monochi ]] && continue
        find "$d" -maxdepth 1 -name ".*" -print -quit | grep -q . && packages+=("$d")
    done
    echo "Stow paketleri: ${packages[*]}"
    # --adopt var olan hedef dosyayi repoya ceker; sonra SADECE adopt'un
    # degistirdigi dosyalar geri alinir (repodaki commit'lenmemis isler korunur).
    before=$(git diff --name-only)
    stow --adopt "${packages[@]}"
    after=$(git diff --name-only)
    while read -r f; do
        [[ -n $f ]] && git checkout -- "$f"
    done < <(comm -13 <(sort <<<"$before") <(sort <<<"$after"))
}

s_extras() {
    ./install.sh
}

s_monochi() {
    if retry 2 git submodule update --init monochi; then
        ./monochi/install.sh
    else
        post "monochi klonlanamadi (private). 'gh auth login' sonrasi: git -C ~/dotfiles submodule update --init monochi && ~/dotfiles/monochi/install.sh"
        return 99
    fi
}

s_shell() {
    if command -v mise &>/dev/null; then
        mise settings add idiomatic_version_file_enable_tools node
    fi
    if [[ ! -d $HOME/.local/share/omf ]] && command -v fish &>/dev/null; then
        local t
        t=$(mktemp)
        retry 3 curl -fsSL https://raw.githubusercontent.com/oh-my-fish/oh-my-fish/master/bin/install -o "$t"
        fish "$t" --noninteractive --yes
        rm -f "$t"
        fish -c "omf install" || note "omf eklentileri kurulamadi: fish -c 'omf install'"
        # omf installer conf.d/omf.fish'i korumasiz surumle ezebilir; geri al
        git checkout -- fish/.config/fish/conf.d/omf.fish 2>/dev/null || true
    fi
}

s_gnome() {
    if [[ ${XDG_CURRENT_DESKTOP:-} != *GNOME* ]] || ! command -v dconf &>/dev/null; then
        post "GNOME ayarlari: GNOME oturumunda ./gnome/install-extensions.sh && ./gnome/restore.sh"
        return 99
    fi
    ./gnome/install-extensions.sh
    ./gnome/restore.sh
}

s_discord() {
    ./discord/setup.sh
}

s_zapret() {
    retry 2 ./etc/zapret/install.sh
}

s_etc() {
    ./etc/restore.sh
}

s_wireguard() {
    sudo bash ./wireguard-iphone/kur.sh
    sudo bash ./wireguard-iphone/duzelt.sh
    post "WireGuard: iPhone'da eski tuneli sil, QR'i okut: sudo qrencode -t ansiutf8 -r /etc/wireguard/iphone.conf (ayri terminalde, anahtar icerir)"
}

s_usersvc() {
    local f u units=()
    for f in systemd/.config/systemd/user/*.service; do
        u=$(basename "$f")
        if [[ $u == tapo-ha-bridge.service ]]; then
            skipped homeassistant && continue
            if [[ ! -x $HOME/.config/tapo/ha_bridge.py ]]; then
                note "tapo-ha-bridge acilmadi: ~/.config/tapo yok (secrets arsivinden gelir)."
                continue
            fi
        fi
        units+=("$u")
    done
    systemctl --user daemon-reload
    for u in "${units[@]}"; do
        systemctl --user enable --now "$u" || note "Kullanici servisi baslamadi: $u (systemctl --user status $u)"
    done
}

s_docker() {
    local want=()
    skipped immich || want+=(immich)
    skipped homeassistant || want+=(homeassistant)
    ((${#want[@]})) || return 0
    ./docker/up.sh "${want[@]}"
}

s_zen() {
    if pgrep -f "zen-browser|zen-bin" &>/dev/null; then
        post "Zen profili: Zen'i kapatip ./zen/restore.sh"
        return 99
    fi
    ./zen/restore.sh
}

# ============================================================================
# 4. Ozet
# ============================================================================
summary() {
    local id s i=1
    {
        echo
        hr
        echo "${B}OZET${N}  ($(date '+%F %T'))"
        hr
        for id in "${ORDER[@]}"; do
            s=${ST[$id]}
            case $s in
            tamam | onceden) printf '  %s✓%s %-34s %s\n' "$G" "$N" "${TITLE[$id]}" "$s" ;;
            secilmedi) printf '  %s-%s %-34s %s\n' "$D" "$N" "${TITLE[$id]}" "$s" ;;
            ertelendi) printf '  %s→%s %-34s %s\n' "$Y" "$N" "${TITLE[$id]}" "elle (asagida)" ;;
            *) printf '  %s✗%s %-34s %s\n' "$R" "$N" "${TITLE[$id]}" "$s" ;;
            esac
        done
        if [[ -s $DOTFILES_INFO ]]; then
            echo
            echo "${B}Bilgi notlari${N}"
            sort -u "$DOTFILES_INFO" | sed 's/^/  • /'
        fi
        echo
        echo "${B}Elle yapilacaklar${N}"
        {
            sort -u "$DOTFILES_POST"
            echo "Dual boot: Windows/diger Linux'u Limine'e ekle (gerekirse; /boot/limine.conf)."
            echo "Yeniden baslat: gruplar, kernel modulleri (v4l2loopback) ve servisler icin."
        } | while IFS= read -r line; do
            printf '  %d. %s\n' "$i" "$line"
            i=$((i + 1))
        done
        echo
        echo "Tam log: $LOG"
    } | tee >(sed 's/\x1b\[[0-9;]*m//g' >"$SUMMARY")
    echo "Ozet kaydedildi: $SUMMARY"
}

run_step system "Sistem guncelleme + temel araclar" "" 1
run_step secrets "Secrets arsivi" "system" 1
run_step packages "Paketler" "system" 1
run_step stow "Config'ler (stow)" "system" 1
run_step extras "bin, kisayollar, mimeapps" "stow" 0
run_step monochi "monochi ikon temasi" "stow" 0 monochi
run_step shell "mise + oh-my-fish" "packages stow" 0
run_step gnome "GNOME eklentileri + ayarlar" "packages stow" 0
run_step discord "Discord + Vencord" "packages extras" 0 discord
run_step zapret "zapret" "packages" 0 zapret
run_step etc "Sistem ayarlari (/etc, fstab, servisler)" "packages" 1
run_step wireguard "WireGuard (iPhone)" "etc" 0 wireguard
run_step usersvc "Kullanici servisleri" "stow packages" 0
run_step docker "Docker konteynerleri" "etc" 0
run_step zen "Zen Browser profili" "packages" 0
unset SECRETS_PASS

summary
echo
read -rp "Simdi yeniden baslatilsin mi? [E/h] " a </dev/tty
[[ $a =~ ^[hHnN] ]] || systemctl reboot
