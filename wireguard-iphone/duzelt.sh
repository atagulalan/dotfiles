#!/usr/bin/env bash
# DNS düzeltmesi + teşhis. Çalıştır:  sudo bash ~/wireguard-iphone/duzelt.sh
set -u
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştır"; exit 1; }
C=/etc/wireguard/wg0.conf
grep -q 'try-restart systemd-resolved' $C || sed -i '/^PostUp = nft/a PostUp = systemctl try-restart systemd-resolved' $C
systemctl restart systemd-resolved; sleep 1
echo "== DNS 10.66.66.1:53 dinleniyor mu?"; ss -lun | grep -q '10.66.66.1:53' && echo EVET || echo HAYIR
echo "== DNS testi"; dig +short +time=2 +tries=1 @10.66.66.1 google.com | head -1
echo "== NAT"; nft list table ip wgnat 2>&1 | grep -E 'masquerade|Error'
echo "== FORWARD politikası"; iptables -S FORWARD 2>/dev/null | head -1
echo "== UFW wg kuralları"; ufw status | grep -iE 'wg|51820'
echo "== el sıkışma"; wg show wg0 latest-handshakes | awk '{print "son el sıkışma:", (systemd=strftime("%H:%M:%S",$2))}'
echo "== iPhone'dan gelen/giden"; wg show wg0 transfer | awk '{print "alınan:",$2," gönderilen:",$3}'
