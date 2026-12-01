#!/usr/bin/env bash
# Reklam/takip engelleme (HaGeZi Pro listesi) — dnscrypt-proxy üzerinden. Tekrar çalıştırınca listeyi günceller.
# Çalıştır:  sudo bash ~/wireguard-iphone/reklam_kur.sh      Geri al:  sudo bash ~/wireguard-iphone/reklam_geri_al.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır"; exit 1; }
D=/etc/dnscrypt-proxy; T=$D/dnscrypt-proxy.toml
URL=https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro-onlydomains.txt
[ -f $T.reklam-oncesi ] || cp -p $T $T.reklam-oncesi
TMP=$(mktemp); curl -fsSL --max-time 60 "$URL" -o "$TMP"
N=$(grep -cvE '^\s*(#|$)' "$TMP" || true)
[ "$N" -gt 10000 ] || { echo "Liste şüpheli kısa ($N satır), iptal."; rm -f "$TMP"; exit 1; }
install -m 644 "$TMP" $D/reklam-engel.txt; rm -f "$TMP"
grep -q '^\[blocked_names\]' $T || printf "\n[blocked_names]\nblocked_names_file = '%s/reklam-engel.txt'\n" "$D" >> $T
if ! dnscrypt-proxy -config $T -check >/dev/null 2>&1; then
  echo "Ayar hatalı, geri alınıyor."; cp -p $T.reklam-oncesi $T; systemctl restart dnscrypt-proxy; exit 1
fi
systemctl restart dnscrypt-proxy; sleep 2
echo "Liste: $N alan adı"
printf "doubleclick.net -> "; dig +short +time=3 @127.0.0.1 -p 5300 doubleclick.net | head -1; echo "(boş ya da 0.0.0.0 ise engelli)"
printf "google.com      -> "; dig +short +time=3 @127.0.0.1 -p 5300 google.com | head -1
