#!/usr/bin/env bash
# GERİ AL: Reklam engellemeyi kaldırır, dnscrypt-proxy ayarını yedekten geri yükler.
# Çalıştır:  sudo bash ~/wireguard-iphone/reklam_geri_al.sh
set -u
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır"; exit 1; }
D=/etc/dnscrypt-proxy
[ -f $D/dnscrypt-proxy.toml.reklam-oncesi ] && cp -p $D/dnscrypt-proxy.toml.reklam-oncesi $D/dnscrypt-proxy.toml
rm -f $D/reklam-engel.txt
systemctl restart dnscrypt-proxy && echo "Reklam engelleme kaldırıldı."
