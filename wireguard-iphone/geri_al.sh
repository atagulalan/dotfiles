#!/usr/bin/env bash
# GERİ AL: iPhone WireGuard kurulumunu tamamen kaldırır.
# Çalıştır:  sudo bash ~/wireguard-iphone/geri_al.sh
set -u
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır"; exit 1; }
# Ev agi bilgileri otomatik bulunur (varsayilan rota); bulunamazsa eski degerler.
read -r WAN LANIP < <(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<NF;i++){if($i=="dev")d=$(i+1); if($i=="src")s=$(i+1)}} END{print d, s}')
WAN=${WAN:-eno1}; LANIP=${LANIP:-192.168.1.152}
LANNET=$(ip -4 route show dev "$WAN" scope link 2>/dev/null | awk '{print $1; exit}')
LANNET=${LANNET:-192.168.1.0/24}
echo "WAN=$WAN LANIP=$LANIP LANNET=$LANNET"
systemctl disable --now wg-quick@wg0 2>/dev/null
nft delete table ip wgnat 2>/dev/null
ufw delete allow from "$LANNET" to any port 51820 proto udp comment wg-iphone 2>/dev/null
ufw delete allow in on wg0 to any port 53 comment wg-iphone-dns 2>/dev/null
ufw route delete allow in on wg0 out on "$WAN" comment wg-iphone 2>/dev/null
rm -f /etc/systemd/resolved.conf.d/wg-iphone-dns.conf
systemctl restart systemd-resolved
rm -rf /etc/wireguard
echo "Kaldırıldı. (wireguard-tools paketi duruyor; istersen: sudo pacman -R wireguard-tools)"
