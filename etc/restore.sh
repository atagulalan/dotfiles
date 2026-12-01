#!/usr/bin/env bash
# /etc ve /opt konfiglerini geri yukler (sudo ister):
# coolercontrol, ollama servis override'i, zapret config, etc/root.list'teki
# sistem dosyalari, fstab ek satirlari, servisler, gruplar, limine.
# Sablondan gelen her dosyanin farki gosterilir ve onay sorulur (Enter = evet;
# DOTFILES_YES=1 ise sormadan uygulanir, eskisi .bak-<tarih> olarak kalir).
# Bilesen secimi: DOTFILES_SKIP (ollama, zapret ... ) -> bkz. lib.sh
#
# Sira onemli: resolved'in DNS'i dnscrypt'e (127.0.0.1:5300) donmeden once
# dnscrypt-proxy reklam listesiyle birlikte calisir olmali; yoksa DNS kopar.
# Sonda DNS calismiyorsa hata kodu doner (bootstrap kullaniciyi durdurur).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib.sh"
HWT="$SCRIPT_DIR/hwtemplate.sh"
sum() { cksum <"$1" 2>/dev/null || true; }

# --- coolercontrol ---
if [[ -d $SCRIPT_DIR/coolercontrol ]] && pacman -T coolercontrol >/dev/null 2>&1; then
    echo "== coolercontrol"
    sudo mkdir -p /etc/coolercontrol
    sudo cp "$SCRIPT_DIR/coolercontrol/"* /etc/coolercontrol/
    sudo chown root:root /etc/coolercontrol/*.toml /etc/coolercontrol/*.json
    sudo systemctl enable coolercontrold
    sudo systemctl restart coolercontrold || note "coolercontrold baslamadi: systemctl status coolercontrold"
    note "CoolerControl: fan egrileri donanim UID'lerine bagli; farkli donanimda arayuzden eslestir."
fi

# --- ollama ---
if [[ -f $SCRIPT_DIR/ollama/override.conf ]] && ! skipped ollama; then
    echo "== ollama servis override'i"
    sudo mkdir -p /etc/systemd/system/ollama.service.d
    # Kullanici adi/home yolu yeni makineye uyarlanir (xava -> yeni ad).
    sed -e "s|^User=.*|User=$USER|" -e "s|^Group=.*|Group=$USER|" \
        -e "s|/home/[^/\"]*|$HOME|g" "$SCRIPT_DIR/ollama/override.conf" |
        sudo tee /etc/systemd/system/ollama.service.d/override.conf >/dev/null
fi

# --- zapret ---
if [[ -f $SCRIPT_DIR/zapret/config ]] && ! skipped zapret; then
    echo "== zapret"
    if [[ ! -d /opt/zapret ]] && ask "zapret kurulu degil. Simdi kurulsun mu (bol-van v72.12, repodaki config ile)?"; then
        "$SCRIPT_DIR/zapret/install.sh"
    fi
    if [[ -d /opt/zapret ]]; then
        sudo cp "$SCRIPT_DIR/zapret/config" /opt/zapret/config
        systemctl is-active --quiet zapret && sudo systemctl restart zapret
        echo "zapret config yerinde (hostlist'ler yedekte yok; otomatik liste kendini doldurur)."
    else
        note "zapret kurulmadi. Sonra: ./etc/zapret/install.sh"
    fi
fi

# --- Sistem dosyalari (etc/root.list): her biri icin fark + onay ---
changed_units=()
any_changed=0
if [[ -f $SCRIPT_DIR/root.list ]]; then
    echo
    echo "== Sistem dosyalari (etc/root.list)"
    while read -r path mode pkg unit <&3; do
        [[ -z $path || $path == \#* ]] && continue
        src="$SCRIPT_DIR/root$path"
        [[ -f $src ]] || continue
        if [[ $pkg != - ]] && ! pacman -T "$pkg" >/dev/null; then
            note "$path atlandi: '$pkg' kurulu degil."
            continue
        fi
        before=$(sum "$path")
        "$HWT" apply "$src" "$path" "$mode" || { note "$path uygulanamadi."; continue; }
        if [[ $(sum "$path") != "$before" ]]; then
            any_changed=1
            [[ $unit != - ]] && changed_units+=("$unit")
        fi
    done 3<"$SCRIPT_DIR/root.list"

    if ((any_changed)); then
        sudo systemctl daemon-reload
        sudo udevadm control --reload
        sudo sysctl --system >/dev/null
    fi

    # Reklam listesi repoda yok (4-5 MB, ucuncu parti). Toml ona isaret ediyor;
    # dosya yoksa dnscrypt-proxy baslamaz. resolved henuz eski DNS'te oldugu
    # icin indirme burada hala calisir.
    toml=/etc/dnscrypt-proxy/dnscrypt-proxy.toml
    list=$(grep -oP "^blocked_names_file\s*=\s*['\"]\K[^'\"]+" "$toml" 2>/dev/null || true)
    if [[ -n $list && ! -f $list ]]; then
        echo "dnscrypt-proxy reklam listesi ($list) yok, indiriliyor..."
        retry 3 sudo bash "$SCRIPT_DIR/../wireguard-iphone/reklam_kur.sh" ||
            note "Reklam listesi indirilemedi; dnscrypt-proxy baslamayabilir. Sonra: sudo bash ~/dotfiles/wireguard-iphone/reklam_kur.sh"
    fi
fi

# --- Servisler (etc/services.txt): resolved yeniden baslamadan once ---
if [[ -f $SCRIPT_DIR/services.txt ]]; then
    to_enable=()
    while read -r u; do
        [[ -z $u || $u == \#* ]] && continue
        systemctl list-unit-files "$u" --no-legend 2>/dev/null | grep -q . || continue
        systemctl is-enabled --quiet "$u" 2>/dev/null || to_enable+=("$u")
    done <"$SCRIPT_DIR/services.txt"
    if ((${#to_enable[@]})); then
        echo
        echo "== Kapali servisler: ${to_enable[*]}"
        if ask "Bunlar etkinlestirilip baslatilsin mi?"; then
            for u in "${to_enable[@]}"; do
                sudo systemctl enable --now "$u" || note "$u baslatilamadi: systemctl status $u"
            done
        fi
    fi
fi

# --- Ayari degisen servisleri yeniden baslat (resolved burada dnscrypt'e doner) ---
if ((${#changed_units[@]})); then
    mapfile -t changed_units < <(printf '%s\n' "${changed_units[@]}" | sort -u)
    if ask "Ayari degisen servisler yeniden baslatilsin mi (${changed_units[*]})?"; then
        for u in "${changed_units[@]}"; do
            if systemctl is-active --quiet "$u"; then
                sudo systemctl restart "$u" || note "$u yeniden baslatilamadi: systemctl status $u"
            fi
        done
    fi
fi

# --- fstab: eksik ek satirlar (immich diski, docker bind mount'lari) ---
if [[ -f $SCRIPT_DIR/fstab.extra ]]; then
    echo
    echo "== fstab ek satirlari"
    rendered=$(mktemp) cand=$(mktemp)
    if "$HWT" decode "$SCRIPT_DIR/fstab.extra" >"$rendered" 2>/dev/null; then
        cp /etc/fstab "$cand"
        added=()
        while read -r line; do
            mp=$(awk '{print $2}' <<<"$line")
            if ! awk -v m="$mp" '!/^[[:space:]]*#/ && $2 == m {f=1} END {exit !f}' /etc/fstab; then
                printf '%s\n' "$line" >>"$cand"
                added+=("$mp")
            fi
        done <"$rendered"
        if ((${#added[@]})); then
            before=$(sum /etc/fstab)
            "$HWT" apply "$cand" /etc/fstab 644
            if [[ $(sum /etc/fstab) != "$before" ]]; then
                sudo systemctl daemon-reload
                # docker calisirken /var/lib/docker'in uzerine bind mount yapilmaz
                docker_was_active=0
                if printf '%s\n' "${added[@]}" | grep -qE '^/var/lib/(docker|containerd)$' &&
                    systemctl is-active --quiet docker; then
                    docker_was_active=1
                    sudo systemctl stop docker.service docker.socket containerd.service
                fi
                for mp in "${added[@]}"; do
                    # bind mount kaynagi (/home/docker-data/...) yeni makinede yoksa olustur
                    src=$(awk -v m="$mp" '$2 == m && $4 ~ /bind/ {print $1}' "$rendered")
                    [[ -n $src ]] && sudo mkdir -p "$src"
                    sudo mount --mkdir "$mp" && echo "baglandi: $mp" || note "$mp baglanamadi (fstab'da duruyor)."
                done
                ((docker_was_active)) && sudo systemctl start docker.service
            fi
        else
            echo "fstab'da tum ek satirlar zaten var."
        fi
    else
        note "fstab ek satirlari atlandi: ek disk (immich, etiket 'immich') takili degil. Disk takilinca: ./etc/restore.sh"
    fi
    rm -f "$rendered" "$cand"
fi

# --- Gruplar (etc/groups.txt) ---
if [[ -f $SCRIPT_DIR/groups.txt ]]; then
    missing=()
    mine=" $(id -nG "$USER") "
    while read -r g; do
        [[ -z $g || $g == \#* ]] && continue
        getent group "$g" >/dev/null || continue
        [[ $mine == *" $g "* ]] || missing+=("$g")
    done <"$SCRIPT_DIR/groups.txt"
    if ((${#missing[@]})); then
        echo
        echo "== $USER su gruplarda degil: ${missing[*]}"
        if ask "Eklensin mi? (oturumu kapatip acinca gecerli olur)"; then
            sudo usermod -aG "$(
                IFS=,
                echo "${missing[*]}"
            )" "$USER"
            post "Grup uyelikleri (${missing[*]}) icin oturumu kapatip ac (ya da yeniden baslat)."
        fi
    fi
fi

# --- Limine ---
if [[ -f $SCRIPT_DIR/limine/default ]]; then
    if command -v limine-update &>/dev/null; then
        echo "== limine (bu makinenin disk UUID'leriyle)"
        before=$(sum /etc/default/limine)
        if "$HWT" apply "$SCRIPT_DIR/limine/default" /etc/default/limine; then
            if [[ $(sum /etc/default/limine) != "$before" ]]; then
                sudo limine-update || note "limine-update basarisiz; /boot/limine.conf'u kontrol et."
            fi
        else
            note "limine ayari uygulanamadi (/ bagli degil mi?)."
        fi
    else
        note "Limine yok (limine-mkinitcpio-hook kurulu degil); limine ayari atlandi."
    fi
fi

# --- DNS kontrolu: sonraki adimlar (AUR, docker, indirmeler) buna bagli ---
echo
echo "== DNS kontrolu"
if retry 3 getent hosts github.com >/dev/null; then
    echo "DNS calisiyor."
else
    echo "HATA: DNS calismiyor (resolved -> dnscrypt-proxy 127.0.0.1:5300)." >&2
    echo "  Bak: systemctl status dnscrypt-proxy systemd-resolved; resolvectl status" >&2
    exit 1
fi
