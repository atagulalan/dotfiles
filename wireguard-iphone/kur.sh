#!/usr/bin/env bash
# iPhone için WireGuard sunucusu (sadece ev ağı, tüm trafik bu PC'den çıkar).
# Çalıştır:  sudo bash ~/wireguard-iphone/kur.sh      Geri al:  sudo bash ~/wireguard-iphone/geri_al.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır"; exit 1; }
# Ev agi bilgileri otomatik bulunur (varsayilan rota); bulunamazsa eski degerler.
read -r WAN LANIP < <(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<NF;i++){if($i=="dev")d=$(i+1); if($i=="src")s=$(i+1)}} END{print d, s}')
WAN=${WAN:-eno1}; LANIP=${LANIP:-192.168.1.152}
LANNET=$(ip -4 route show dev "$WAN" scope link 2>/dev/null | awk '{print $1; exit}')
LANNET=${LANNET:-192.168.1.0/24}
echo "WAN=$WAN LANIP=$LANIP LANNET=$LANNET"
pacman -S --needed --noconfirm wireguard-tools
install -d -m 700 /etc/wireguard; cd /etc/wireguard; umask 077
[ -f server.key ] || wg genkey > server.key; wg pubkey < server.key > server.pub
[ -f iphone.key ] || wg genkey > iphone.key; wg pubkey < iphone.key > iphone.pub
cat > wg0.conf <<CONF
[Interface]
Address = 10.66.66.1/24
ListenPort = 51820
PrivateKey = $(cat server.key)
PostUp = nft add table ip wgnat; nft add chain ip wgnat post '{ type nat hook postrouting priority 100 ; }'; nft add rule ip wgnat post ip saddr 10.66.66.0/24 oifname "$WAN" masquerade
PostDown = nft delete table ip wgnat

[Peer]
# iPhone
PublicKey = $(cat iphone.pub)
AllowedIPs = 10.66.66.2/32
CONF
cat > iphone.conf <<CONF
[Interface]
PrivateKey = $(cat iphone.key)
Address = 10.66.66.2/32
DNS = 10.66.66.1

[Peer]
PublicKey = $(cat server.pub)
Endpoint = $LANIP:51820
# ::/0 de tünele alınır ama IPv6 verilmez -> IPv6 sızıntısı olmaz, iPhone IPv4 kullanır
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
CONF
# iPhone'un DNS'i: 10.66.66.1 -> systemd-resolved -> dnscrypt-proxy (şifreli)
install -d /etc/systemd/resolved.conf.d
printf '[Resolve]\nDNSStubListenerExtra=10.66.66.1\n' > /etc/systemd/resolved.conf.d/wg-iphone-dns.conf
chmod 644 /etc/systemd/resolved.conf.d/wg-iphone-dns.conf
systemctl restart systemd-resolved
ufw allow from "$LANNET" to any port 51820 proto udp comment wg-iphone
ufw allow in on wg0 to any port 53 comment wg-iphone-dns
ufw route allow in on wg0 out on $WAN comment wg-iphone
sysctl -qw net.ipv4.ip_forward=1
systemctl enable --now wg-quick@wg0
wg show wg0 | head -5
echo; echo "KURULDU. QR kodu görmek için AYRI bir terminalde çalıştır (anahtar içerir):"
echo "  sudo qrencode -t ansiutf8 -r /etc/wireguard/iphone.conf"
