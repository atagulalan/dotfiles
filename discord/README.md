# Discord + Vencord

Stock Discord'a Vencord enjekte edilir (oturum Discord'un kendi profilinde kalır).

| Dosya | Ne yapar |
|---|---|
| `setup.sh` | Tek komut kurulum: Vencord'u `~/.local/src/Vencord`'a klonla/güncelle, eklentiyi kopyala, derle, enjekte et, temayı aç, GNOME Alt+X kısayolunu kur. Tekrar çalıştırmak güvenli. |
| `inject.sh` | `~/.config/discord/app-*/resources/app.asar` → `_app.asar` + Vencord patcher'ı. Zaten enjekteyse dokunmaz. |
| `xavaDiscordHandler/` | Vencord userplugin: `$XDG_RUNTIME_DIR/xava-discord.sock` (0600) dinler; `mute` / `deafen` / `state`. |
| `obel.theme.css` | Obel teması (siyah, #0a0a0a/#161616, #333, turuncu #ff3c05, keskin köşeler, Space Grotesk). `~/.config/Vencord/themes/`'e symlink. |
| `../bin/discord-voice` | Sokete komut yollar. GNOME Alt+X → `discord-voice mute`. |
| `../bin/discord-launch` + `../desktop/discord.desktop` | Discord'u açmadan önce `inject.sh` çalıştırır (Discord güncellemesi Vencord'u söker). |

Notlar:
- Eklenti symlink değil **kopya** olarak userplugins'e girer: esbuild symlink'i gerçek yola
  çözünce Vencord'un `@utils`/`@webpack` takma adları bulunamıyor. Eklentiyi düzenleyince `setup.sh`.
- Discord uygulama içinden güncellenip kendini yeniden başlatırsa o oturumda Vencord olmaz;
  bir sonraki açılışta `discord-launch` yeniden enjekte eder.
- Tema canlı inceleme: Discord'u tek seferlik `discord --remote-debugging-port=9223` ile aç
  (port oturum token'ına erişim demek → iş bitince normal aç).
