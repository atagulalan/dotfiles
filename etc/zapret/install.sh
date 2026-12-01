#!/usr/bin/env bash
# zapret'i (bol-van/zapret, DPI atlatma) /opt/zapret'e kurar. sudo ister.
#
# Neden keift/zapret install.sh degil: o script her calistiginda
#   - dnscrypt-proxy.toml'un uzerine kendi ayarini yazar / keift/dnsd kurar
#     (bizim dnscrypt + resolved + reklam engelleme duzenimizi bozar),
#   - blockcheck ile yeniden strateji arar, metrik gondermeyi sorar.
# Biz zaten calisan NFQWS ayarini etc/zapret/config'te tutuyoruz; burada sadece
# ayni surumu indirip binary'leri ve systemd birimlerini kuruyoruz.
#
# Kullanim: ./etc/zapret/install.sh   (sonra: etc/restore.sh config'i koyar)
set -euo pipefail

VERSION=72.12
SHA256=5a461c4cddb87bb8a9f1de5e222e3423f8f0d656a7520f529cf1f66d8d585a68
URL="https://github.com/bol-van/zapret/releases/download/v$VERSION/zapret-v$VERSION.tar.gz"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ -x /opt/zapret/nfq/nfqws ]] && systemctl list-unit-files zapret.service --no-legend 2>/dev/null | grep -q .; then
    echo "zapret zaten kurulu; atlandi. (Yeniden kurmak icin once: sudo /opt/zapret/uninstall_easy.sh)"
    exit 0
fi
if [[ -d /opt/zapret ]]; then
    # Yarim kalmis onceki deneme: kenara al, bastan kur
    old="/opt/zapret.yarim-$(date +%Y%m%d-%H%M%S)"
    echo "/opt/zapret yarim kurulu gorunuyor; $old olarak kenara aliniyor."
    sudo mv /opt/zapret "$old"
fi

sudo pacman -S --needed --noconfirm nftables curl

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo "zapret v$VERSION indiriliyor..."
curl -fsSL "$URL" -o "$tmp/zapret.tar.gz"
echo "$SHA256  $tmp/zapret.tar.gz" | sha256sum -c --quiet - ||
    { echo "SHA256 tutmadi, iptal." >&2; exit 1; }
tar -C "$tmp" -xzf "$tmp/zapret.tar.gz"

sudo cp -a "$tmp/zapret-v$VERSION" /opt/zapret
sudo chown -R root:root /opt/zapret
# Mimariye uygun nfqws/tpws/ip2net/mdig binary'lerini bagla
sudo /opt/zapret/install_bin.sh

# Ayar: repodaki calisan config (yoksa varsayilan kalir)
[[ -f $SCRIPT_DIR/config ]] && sudo cp "$SCRIPT_DIR/config" /opt/zapret/config

# install_easy.sh'in systemd'de yaptigi gibi birimleri kur
for u in zapret.service zapret-list-update.service zapret-list-update.timer; do
    sudo install -m 644 "/opt/zapret/init.d/systemd/$u" "/etc/systemd/system/$u"
done
sudo systemctl daemon-reload
sudo systemctl enable --now zapret.service zapret-list-update.timer
echo "zapret v$VERSION kuruldu ve baslatildi."
