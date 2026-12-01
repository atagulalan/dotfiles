#!/usr/bin/env bash
# Docker yiginlarini kurar/baslatir: immich (~/immich) ve Home Assistant.
# Zaten var olan konteynerlere dokunmaz. sudo ister (docker grubu yeni
# eklendiyse oturum kapanana kadar gecerli olmadigi icin docker'i sudo ile cagirir).
#
# Gizli olanlar repoda degil, secrets arsivinden gelir:
#   ~/immich/.env                 (veritabani sifresi)
#   ~/.homeassistant/backups/     (HA'nin kendi sifreli yedekleri)
#
# Kullanim: ./docker/up.sh [immich] [homeassistant]   (arg yoksa ikisi de)
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib.sh"
want=("$@")
((${#want[@]})) || want=(immich homeassistant)
wants() { [[ " ${want[*]} " == *" $1 "* ]]; }
dc() { sudo env "$@"; }
exists() { sudo docker container inspect "$1" &>/dev/null; }

systemctl is-active --quiet docker || sudo systemctl enable --now docker

# --- immich ---
IM=$HOME/immich
if ! wants immich; then
    :
elif exists immich_server; then
    echo "== immich: konteyner zaten var, dokunulmadi."
elif ! mountpoint -q /mnt/immich; then
    note "immich atlandi: /mnt/immich bagli degil (immich diski takili mi?). Disk takilinca: ./etc/restore.sh && ./docker/up.sh immich"
else
    echo "== immich"
    mkdir -p "$IM"
    for f in docker-compose.yml hwaccel.ml.yml hwaccel.transcoding.yml; do
        ln -sfn "$DIR/immich/$f" "$IM/$f"
    done
    fresh_db=0
    if [[ ! -f $IM/.env ]]; then
        note "$HOME/immich/.env secrets'tan gelmedi; yeni veritabani sifresiyle olusturuldu."
        sed -e "s|{{HOME}}|$HOME|g" \
            -e "s|^DB_PASSWORD=.*|DB_PASSWORD=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32)|" \
            "$DIR/immich/example.env" >"$IM/.env"
        chmod 600 "$IM/.env"
    else
        # Kullanici adi farkliysa veritabani yolunu bu makinenin ev dizinine cevir
        sed -i "s|^DB_DATA_LOCATION=/home/[^/]*/|DB_DATA_LOCATION=$HOME/|" "$IM/.env"
    fi
    db=$(sed -n 's/^DB_DATA_LOCATION=//p' "$IM/.env")
    [[ -d $db && -n $(sudo ls -A "$db" 2>/dev/null) ]] || fresh_db=1
    retry 3 bash -c 'cd "$1" && sudo docker compose pull' _ "$IM"
    (cd "$IM" && sudo docker compose up -d)
    if ((fresh_db)); then
        last=$(ls -t /mnt/immich/backups/immich-db-backup-*.sql.gz 2>/dev/null | head -1 || true)
        [[ -n $last ]] || last="yok (/mnt/immich/backups bos)"
        post "immich veritabani bos basladi; yedekten geri yukle (son yedek: $last). Rehber: https://docs.immich.app/administration/backup-and-restore"
    fi
fi

# --- Home Assistant ---
if ! wants homeassistant; then
    :
elif exists homeassistant; then
    echo "== Home Assistant: konteyner zaten var, dokunulmadi."
else
    echo "== Home Assistant"
    mkdir -p "$HOME/.homeassistant"
    ha_fresh=0
    [[ -f $HOME/.homeassistant/configuration.yaml ]] || ha_fresh=1
    retry 3 dc HA_CONFIG="$HOME/.homeassistant" docker compose -f "$DIR/homeassistant/docker-compose.yml" pull
    dc HA_CONFIG="$HOME/.homeassistant" docker compose -f "$DIR/homeassistant/docker-compose.yml" up -d
    if ((ha_fresh)); then
        last=$(ls -t "$HOME"/.homeassistant/backups/*.tar 2>/dev/null | head -1 || true)
        [[ -n $last ]] || last="yedek yok (~/.homeassistant/backups secrets arsivinden gelir)"
        post "Home Assistant: http://localhost:8123 -> Yedekten geri yukle -> $last + HA sifreleme anahtari (sifre yoneticisinde)."
    fi
fi
