# dotfiles

CachyOS (GNOME) kişisel kurulum ve yapılandırma deposu. Sıfır makineden tam
kuruluma tek komut:

```bash
curl -fsSL https://raw.githubusercontent.com/atagulalan/dotfiles/main/bootstrap.sh | bash
```

Akış:

1. **Başta bütün sorular:** sudo şifresi, opsiyonel bileşenler (Discord +
   Vencord, zapret, WireGuard, Home Assistant, immich, ollama, sanallaştırma,
   monochi), onay modu
   ve secrets arşivi + şifresi (hemen doğrulanır). Sonrası gözetimsiz akar.
2. **Adımlar bağımlılık sırasıyla:** sistem güncelleme → secrets → paketler →
   stow → bin/kısayollar → monochi → mise/omf → GNOME → Discord (`discord/setup.sh`) → zapret → /etc
   (`etc/restore.sh`, sonunda DNS kontrolü) → WireGuard → kullanıcı servisleri
   → docker (`docker/up.sh`) → Zen. Ağ işlemleri tekrar denenir.
   - Başka adımların bağlı olduğu bir adım patlarsa **hemen sorar**: tekrar
     dene / kabuk açıp düzelt / atla / çık.
   - Opsiyonel adım patlarsa not alır, devam eder.
3. **Sonda özet:** adım durumları, bilgi notları ve elle yapılacaklar (WireGuard
   QR, HA yedeği + anahtarı, immich veritabanı, dual boot), yeniden başlatma
   teklifi. Özet `~/dotfiles-kurulum-ozeti.txt`'ye, tam log
   `~/.local/state/dotfiles-bootstrap/`'a yazılır.

Tamamlanan adımlar işaretlenir; tekrar çalıştırınca kaldığı yerden devam eder
(`./bootstrap.sh --reset` baştan). GNOME oturumundaki Terminal'den çalıştır.
Paket satırlarındaki `@bileşen` etiketi (ör. `ollama-cuda @ollama`), o bileşen
seçilmezse paketi atlar. Ortak yardımcılar (`ask`, `note`, `post`, `retry`):
`lib.sh`.

## Scriptler

| Script | Ne yapar |
|---|---|
| `bootstrap.sh` | Sıfır makinede uçtan uca kurulum (yukarıdaki tek komut) |
| `backup.sh` | **Ana makinede**: GNOME + Zen + etc + paket listesi yedeğini alıp tek commit ile pushlar |
| `install-packages.sh` | `packages.txt`'ten paket kurar (`--all` sormadan, `--list` sadece durum) |
| `install.sh` | Stow dışı ekstralar: `bin/` scriptleri, desktop entry'leri, mimeapps |
| `gnome/backup.sh` | dconf dump + duvar kağıdı + user-dirs + kenar çubuğu bookmarks |
| `gnome/restore.sh` | Yukarıdakileri yeni makineye uygular (yolları `$HOME`'a çevirir) |
| `gnome/install-extensions.sh` | GNOME eklentilerini EGO'dan indirir; özel olanları repo'dan kopyalar |
| `gnome/sync-extensions.sh` | Özel (fork) eklentileri lokalden repo'ya senkronlar (`--commit`) |
| `zen/backup.sh` | Zen profili: eklentiler, ayarlar, zen mod/kısayolları, yer imi yedekleri |
| `zen/restore.sh` | Zen profilini yeni makineye kurar (Zen kapalıyken) |
| `etc/backup.sh` | /etc ve /opt konfigleri: coolercontrol, ollama override'ı, zapret config, `etc/root.list`'teki sistem dosyaları, fstab ek satırları, `/etc/default/limine` (UUID, ev dizini ve kullanıcı adı yer tutucuya çevrilir) |
| `etc/restore.sh` | Yukarıdakileri geri yükler (sudo). Şablonlu her dosyada yer tutucular o makineye göre doldurulur, fark gösterilip onay sorulur (Enter = evet, eskisi `.bak-<tarih>`); ardından servisler, gruplar, fstab mount'ları, `limine-update` |
| `etc/root.list` | Repoya alınan sistem dosyaları (dnscrypt, resolved, keyd, docker, samba, gdm, ufw, udev, v4l2loopback, Pi paylaşımı): yol, mod, gereken paket, değişince yeniden başlayacak servis |
| `etc/services.txt`, `etc/groups.txt` | Restore'un açtığı servisler ve kullanıcıyı eklediği gruplar |
| `etc/fstab.extra` | fstab'ın kurulumun yazmadığı ek satırları (immich diski etiketle, docker bind mount'ları) |
| `etc/zapret/install.sh` | zapret'i bol-van'ın v72.12 sürümünden (SHA256 sabit) `/opt/zapret`'e kurar, repodaki config'i koyar, servisleri açar. `etc/restore.sh` zapret yoksa bunu teklif eder. keift kurulum script'i bilerek kullanılmaz: dnscrypt ayarının üzerine yazıp dnsd kuruyor |
| `docker/up.sh` | Konteynerleri kurar: immich (`~/immich`'e compose symlink'leri, `.env` secrets'tan) ve Home Assistant (`~/.homeassistant`). Var olan konteynere dokunmaz; veritabanı/HA boş başlarsa geri yükleme adımlarını yazar |
| `wireguard-iphone/` | iPhone WireGuard tüneli + reklam engelleme scriptleri ve README'si (anahtarlar repoda yok) |
| `etc/hwtemplate.sh` | `UUID=`/`PARTUUID=` ↔ `{{UUID:/mount}}` / `{{UUID:LABEL=x}}`, `$HOME` ↔ `{{HOME}}`, kullanıcı ↔ `{{USER}}` çevirici: `encode [--by-label]`, `decode`, `diff <şablon> <hedef>` (dokunmaz), `apply` (fark + onay + `.bak` yedek) |
| `secrets/backup.sh` | Repoya girmeyenleri (`secrets/paths.txt`: ssh/gpg, token'lar, Zen şifre/çerez/geçmiş, wifi) şifreli `~/secrets-<tarih>.tar.gpg` yapar |
| `secrets/restore.sh` | Arşivi açıp yerine koyar (`--list` sadece içeriği gösterir); `bootstrap.sh` yolunu sorar |

## Yapı

- **Stow paketleri** (kökte gizli dosya/`.config` içeren her klasör):
  `alacritty`, `bash`, `fish`, `ghostty`, `git`, `gtk`, `icons` (monoc,
  WhiteSur-cursors), `themes` (MacTahoe), `fonts` (Victor Mono, PP Fraktion
  Mono), `mpv`, `micro`, `obs-studio`, `openrgb`, `qbittorrent`, `sunshine`,
  `syncplay`, `systemd` (kullanıcı servisleri: sunshine, qbittorrent) vb.
  `bootstrap.sh` bunları otomatik algılayıp stow'lar.
- `monochi/` — **private** submodule (atagulalan/monochi): Hugeicons Pro
  ikon teması, scraper ve build. Stow'lanmaz; `bootstrap.sh` erişim varsa
  klonlayıp `monochi/install.sh` ile `~/.icons/monochi`'yi linkler. Pro
  ikonları içerdiği için bu public repoya hiçbir dosyası kopyalanmamalı.
- `packages.txt` — grup grup küratörlü paket listesi (repo + AUR karışık)
- `packages-snapshot.txt` — `backup.sh`'ın ürettiği tam paket listesi
  (`pacman -Qqe` + AUR); kurulum için değil, format sonrası referans için
- `gnome/` — dconf.ini, user-dirs, bookmarks, `extensions/` altında özel/
  fork eklentiler: `codexbar@xava.local`, `dtp-inactive-opacity@xava.local`,
  `qs-columns@xava.local`, `quick-settings-tray@xava.local`,
  `reminders@xava.local`, `rounded-window-corners@fxgn`
- `zen/profile/` — Zen Browser profil yedeği (beyaz liste)
- `backgrounds/wallpaper/` — dconf'un referans verdiği aktif duvar kağıdı
- `bin/`, `desktop/` — `install.sh`'ın bağladığı script ve launcher'lar
- `mimeapps` — stow'lanmaz, kopyalanır (uygulamalar dosyayı yeniden yazıyor)

## Notlar

- **Repo public** — secret içeren hiçbir şey commit'lenmez. `githooks/pre-commit` her commit'te
  (backup.sh dahil) hassas dosya adlarını ve token/anahtar kalıplarını tarar,
  bulursa commit'i durdurur (`bootstrap.sh` `core.hooksPath`'i kaydeder).
  Stow'lanan klasörlere uygulamaların yazdığı gizli dosyalar `.gitignore`'da. Zen yedeği beyaz
  liste ile alınır: şifreler, geçmiş, çerezler, site verileri, yer imleri,
  açık tabler/space'ler ve ziyaret edilen alan adlarını içeren dosyalar
  (`content-prefs.sqlite`, `permissions.sqlite`) **hariçtir**.
- Ayar değiştirdikçe ana makinede `./backup.sh` çalıştırmak yeterli.
- Gizli dosyalar `./secrets/backup.sh` ile **ayrı**, gpg (AES256) şifreli bir
  arşive alınır; arşiv repo dışında (USB / bulut) durur, `*.tar.gpg` gitignore'da.
  Şifre unutulursa kurtarma yolu yok.
- Fork eklenti güncelleme akışı: fork'u build edip lokale kur →
  `./gnome/sync-extensions.sh --commit`.
