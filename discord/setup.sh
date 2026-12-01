#!/usr/bin/env bash
# Discord + Vencord kurulumu (tek komut, tekrar çalıştırmak güvenli):
#   1. Vencord'u ~/.local/src/Vencord'a klonlar/günceller
#   2. xavaDiscordHandler eklentisini userplugins'e kopyalar (esbuild symlink'te
#      Vencord'un @utils/@webpack yol takma adlarını çözemiyor → kopya)
#   3. derler, Discord'a enjekte eder (inject.sh)
#   4. Obel temasını Vencord themes klasörüne bağlar ve açar
#   5. GNOME kısayolu: Alt+X → discord-voice mute
# Eklentiyi/temayı düzenledikten sonra: bu scripti tekrar çalıştır, Discord'u yeniden başlat
# (tema için yeniden başlatma gerekmez, Vencord dosyayı izliyor).
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HOME/.local/src/Vencord"

echo "==> Vencord kaynağı"
if [[ -d $SRC/.git ]]; then
    git -C "$SRC" pull --ff-only -q
else
    mkdir -p "$(dirname "$SRC")"
    git clone -q --depth 1 https://github.com/Vendicated/Vencord.git "$SRC"
fi

echo "==> xavaDiscordHandler eklentisi"
mkdir -p "$SRC/src/userplugins"
rm -rf "$SRC/src/userplugins/xavaDiscordHandler"
cp -r "$DIR/xavaDiscordHandler" "$SRC/src/userplugins/"

echo "==> Derleme"
(cd "$SRC" && pnpm install --frozen-lockfile --silent && pnpm build >/dev/null)

echo "==> Discord'a enjekte"
"$DIR/inject.sh"

echo "==> Obel teması"
mkdir -p "$HOME/.config/Vencord/themes" "$HOME/.config/Vencord/settings"
ln -sf "$DIR/obel.theme.css" "$HOME/.config/Vencord/themes/obel.theme.css"
python3 - "$HOME/.config/Vencord/settings/settings.json" <<'EOF'
import json, os, sys
p = sys.argv[1]
d = json.load(open(p)) if os.path.exists(p) else {}
themes = d.setdefault("enabledThemes", [])
if "obel.theme.css" not in themes:
    themes.append("obel.theme.css")
d.setdefault("plugins", {}).setdefault("xavaDiscordHandler", {})["enabled"] = True
json.dump(d, open(p, "w"), indent=4)
EOF

echo "==> GNOME kısayolu Alt+X"
MK=org.gnome.settings-daemon.plugins.media-keys
KP=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/discord-mute/
gsettings set "$MK.custom-keybinding:$KP" name 'Discord mikrofon aç/kapat'
gsettings set "$MK.custom-keybinding:$KP" command "$HOME/.local/bin/discord-voice mute"
gsettings set "$MK.custom-keybinding:$KP" binding '<Alt>x'
list=$(gsettings get $MK custom-keybindings)
if [[ $list != *"$KP"* ]]; then
    list=$(python3 -c "import ast,sys; l=ast.literal_eval(sys.argv[1].replace('@as ', '')); l.append(sys.argv[2]); print(l)" "$list" "$KP")
    gsettings set $MK custom-keybindings "$list"
fi

echo "Bitti. Discord açıksa yeniden başlat."
