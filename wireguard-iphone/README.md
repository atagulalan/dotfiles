# iPhone için ev içi WireGuard tüneli + reklam engelleme

iPhone'un tüm trafiğini bu PC üzerinden geçiren, **sadece ev ağında çalışan**
bir WireGuard sunucusu. Amaç: PC'de Discord'u açan DNS şifreleme
(dnscrypt-proxy) ve DPI aşma (zapret) iPhone için de geçerli olsun. Üstüne
dnscrypt-proxy'de HaGeZi Pro listesiyle reklam/takip engelleme var (PC ve iPhone).

Anahtarlar repoda **yok**. Yeni kurulumda `kur.sh` yeni anahtar üretir ve
iPhone'a QR kodu yeniden okutulur.

## Nasıl çalışıyor

```
iPhone (10.66.66.2) ──WireGuard, UDP 51820──▶ PC wg0 (10.66.66.1)
   │                                              │
   │ DNS = 10.66.66.1                             ├─ NAT (nft tablo wgnat) ─▶ eno1 ─▶ internet
   ▼                                              │      (zapret yönlendirilen trafiğe de uygulanıyor)
systemd-resolved (DNSStubListenerExtra=10.66.66.1)
   ▼
dnscrypt-proxy 127.0.0.1:5300 (şifreli DNS + reklam-engel.txt)
```

- Tünel tam tünel: iPhone'da `AllowedIPs = 0.0.0.0/0, ::/0`. IPv6 tünele alınıyor
  ama adres verilmiyor, böylece IPv6 sızıntısı olmuyor.
- Port 51820 sadece `192.168.1.0/24`'ten açık. Türk Telekom CGNAT arkasında
  olduğumuz için dışarıdan zaten erişilemiyor.
- Endpoint, PC'nin LAN IP'si (şu an `192.168.1.152`). `kur.sh` bunu kurulum
  anında varsayılan rotadan bulur. DHCP'den geliyor, modemde sabit değil; IP
  değişirse iPhone bağlanamaz (aşağıya bak).

## Dosyalar

| Script | Ne yapar |
|---|---|
| `kur.sh` | wireguard-tools kurar, anahtarları ve `/etc/wireguard/{wg0,iphone}.conf` dosyalarını üretir, resolved drop-in'ini, ufw kurallarını ve ip_forward'ı ayarlar, `wg-quick@wg0`'ı açar |
| `duzelt.sh` | `wg0.conf`'a `PostUp = systemctl try-restart systemd-resolved` ekler (aşağıdaki tuzağa bak), ardından DNS, NAT, ufw ve el sıkışma teşhisi yapar. Tekrar tekrar çalıştırılabilir |
| `geri_al.sh` | Hepsini kaldırır: servis, nft tablosu, ufw kuralları, resolved drop-in'i ve `/etc/wireguard` |
| `reklam_kur.sh` | HaGeZi Pro listesini `/etc/dnscrypt-proxy/reklam-engel.txt`'ye indirir, toml'a `[blocked_names]` ekler. Tekrar çalıştırmak listeyi günceller |
| `reklam_geri_al.sh` | Toml'u `.reklam-oncesi` yedeğinden geri yükler, listeyi siler |

Sistemde dokunulan yerler:
- `/etc/wireguard/`: anahtarlar ve iki config (700, sadece root okuyabilir)
- `/etc/systemd/resolved.conf.d/wg-iphone-dns.conf`
- ufw kuralları (`wg-iphone`, `wg-iphone-dns` yorumlu)
- `/etc/dnscrypt-proxy/dnscrypt-proxy.toml` ve `reklam-engel.txt`

## Yeni makinede kurulum

Önce olması gerekenler: dnscrypt-proxy, systemd-resolved'ın ona yönlenmesi ve
ufw. Bunları `etc/restore.sh` getiriyor (`etc/root.list`). Reklam listesi
yoksa onu da indirmeyi teklif ediyor.

`bootstrap.sh` "WireGuard" bileşeni seçiliyse 1. ve 2. adımı kendisi yapar,
QR'ı sondaki "elle yapılacaklar" listesine yazar. Elle:

```fish
# 1) Kur (LAN IP, ağ kartı ve alt ağ varsayılan rotadan otomatik bulunur)
sudo bash ~/dotfiles/wireguard-iphone/kur.sh
# 2) DNS düzeltmesi
sudo bash ~/dotfiles/wireguard-iphone/duzelt.sh
# 3) QR kodu (AYRI bir terminalde, ekranda private key görünür)
sudo qrencode -t ansiutf8 -r /etc/wireguard/iphone.conf
```

iPhone'da WireGuard uygulamasında eski tüneli sil, "QR koddan oluştur" ile yenisini ekle.

Reklam engelleme `etc/restore.sh` ile gelmediyse: `sudo bash ~/dotfiles/wireguard-iphone/reklam_kur.sh`.

## Teşhis

`sudo bash ~/dotfiles/wireguard-iphone/duzelt.sh` şunları kontrol eder:
- `10.66.66.1:53` dinleniyor mu
- DNS testi
- NAT kuralı
- ufw kuralları
- son el sıkışma
- aktarılan veri

Engelleme testi: `dig @127.0.0.1 -p 5300 doubleclick.net` boş ya da `0.0.0.0` dönmeli.

## Tuzaklar (kurarken başımıza gelenler)

- **resolved, wg0'dan önce başlarsa `10.66.66.1`'i dinleyemez.** O yüzden
  `duzelt.sh` PostUp'a `try-restart systemd-resolved` ekliyor. `kur.sh`'tan
  sonra mutlaka çalıştır.
- **`kur.sh` içinde `umask 077` var.** Resolved drop-in'i bu yüzden okunamaz
  oluyordu; script dosyayı açıkça `chmod 644` yapıyor. Elle dosya eklersen buna dikkat et.
- **PC'nin IP'si değişirse iPhone bağlanamaz.** Kalıcı çözüm: modemde
  (Zyxel, 192.168.1.1) PC'nin MAC adresine sabit DHCP kaydı açmak. Geçici
  çözüm: `kur.sh`'ı yeniden çalıştırmak (yeni IP'yi kendisi bulur), ardından
  `duzelt.sh` (kur.sh `wg0.conf`'u yeniden yazdığı için PostUp düzeltmesi gider). Anahtarlar
  `/etc/wireguard`'da durduğu sürece yeniden üretilmez, yine de iPhone'daki
  Endpoint elle güncellenmeli ya da QR yeniden okutulmalı.
- **Restore akışında `reklam_geri_al.sh`'a dikkat.** `etc/restore.sh` ile
  gelen toml zaten `[blocked_names]` içeriyor. Bu yüzden `reklam_kur.sh`'ın
  aldığı `.reklam-oncesi` yedeği de onu içerir. Bu durumda `reklam_geri_al.sh`
  sonrası toml'daki `[blocked_names]` bölümünü elle silmen gerekir, yoksa
  dnscrypt-proxy listeyi bulamayıp başlamaz.
