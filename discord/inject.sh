#!/usr/bin/env bash
# Vencord'u Discord'a enjekte eder (VencordInstaller'ın Linux'ta yaptığının aynısı):
#   resources/app.asar → _app.asar,  app.asar/ klasörü → Vencord patcher'ını yükler.
# Discord'un yeni başlatıcısı her güncellemede ~/.config/discord/app-<sürüm>/ açıyor;
# bin/discord-launch her açılışta bunu çalıştırıp yeni klasörü yeniden enjekte eder.
set -euo pipefail

DIST="${VENCORD_DIST:-$HOME/.local/src/Vencord/dist}"
[[ -f $DIST/patcher.js ]] || { echo "Vencord derlenmemiş: $DIST/patcher.js yok" >&2; exit 1; }

shopt -s nullglob
for res in "$HOME"/.config/discord/app-*/resources; do
    if [[ -d $res/app.asar && -f $res/_app.asar ]]; then
        echo "zaten enjekte: $res"
        continue
    fi
    [[ -f $res/app.asar ]] || continue
    mv "$res/app.asar" "$res/_app.asar"
    mkdir "$res/app.asar"
    printf 'require(%s);\n' "\"$DIST/patcher.js\"" > "$res/app.asar/index.js"
    printf '{"name":"discord","main":"index.js"}\n' > "$res/app.asar/package.json"
    echo "enjekte edildi: $res"
done
