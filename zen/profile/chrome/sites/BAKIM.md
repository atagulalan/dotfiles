# Obel site temaları — bakım notları

Zen `chrome/userContent.css` → `sites/*.css` dosyalarını `@import` eder.
Değişiklikler **Zen tamamen kapatılıp açılınca** uygulanır (canlı yenileme yok).
Dotfiles kopyası: `~/dotfiles/zen/profile/chrome/` (zen/backup.sh ile de alınır).

| Dosya | Kapsam |
|---|---|
| `youtube.css` | youtube.com |
| `whatsapp.css` | web.whatsapp.com |
| `chatgpt.css` | chatgpt.com |
| `google.css` | google.com(.tr) ana sayfa + /search (Maps/Gmail hariç), ayrıca Görseller bloğu |
| `twitter.css` | x.com / twitter.com — atomik `.r-…` renk sınıfları + inline `style` renkleri → palet |
| `reddit.css` | reddit.com (yeni arayüz) — `--color-*` / `--radius-*` değişkenleri her öğede ezilir; reklam, Oyunlar, Reklam ver gizli |
| `common.css` | ortak hover/seçili/odak çerçevesi kuralı (4 site) |
| `font.css` | Space Grotesk (5 site) |

Palet: bg `#000` · yüzey `#0a0a0a` / `#161616` · kenarlık `#333` (silik `#202020`, `#1a1a1a`)
· yazı `#f1f1ef` / `#bdbdbb` / soluk `#6a6a68` · vurgu `#ff3c05` (koyu `#a8300a`) · köşe 0.

## Yorum etiketleri (her bloğun üstünde)

- **ETKİ** — sayfada neyi değiştiriyor.
- **KANCA** — seçici neye tutunuyor ve ne kadar kalıcı:
  - `KALICI` → id, `aria-*`, `role`, `data-testid` / `data-*`, URL parametresi, özel element adı
    (`ytd-*`, `yt-*`, `g-*`). Yıllarca değişmez.
  - `ORTA` → okunabilir sınıf adı (`yt-spec-…`, `ytp-…`, `ytSpecButton…`, `sidebar-item`,
    `aim-lhs-panel-container`, `app-shell-left-panel`). Büyük tasarım değişikliğinde kırılır.
  - `KIRILGAN` → anlamsız kısa sınıf (`.RNNXgb`, `.b3puKe`, `.KFFQ0c`, `x1n2onr6`…). Her deploy'da değişebilir.
  - `GENEL` → sınıfa bağlı değil (`body *`, `:empty`, değişken ezme). Kırılmaz ama fazla şeye dokunabilir.
- **KIRILIRSA** — bozulunca ne aranacak.

## Bir şey bozulduğunda genel yöntem

1. Sorunlu öğeye sağ tık → **İncele**. Panelde yukarı çıkıp sayfada **görünen kutuyu tam
   kaplayan** satırı bul (mavi vurgu kutunun kenarına oturmalı).
2. O satırda kalıcı bir kanca ara, sırayla: `id` → `data-testid` / `data-*` → `aria-label` /
   `role` → özel element adı → okunabilir sınıf → (son çare) kısa sınıf.
3. **Rengi/gri zemini veren katmanı bul**: Styles panelinde `background` nereden geliyor?
   - Öğenin kendisi mi, bir üst katman mı, yoksa `::before` / `::after` mı? (Google çoğu gri
     kutuyu pseudo-element'le çiziyor; `body *` şeffaflaştırması pseudo'ya ulaşmaz.)
   - Çerçeve `border` mı, `box-shadow: inset` mi, `outline` mı?
4. Kenarlık/zemin **padding'i olan katmana** verilmeli; aksi hâlde yazıya yapışık çerçeve çıkar.
5. Bizim kuralımız ezilmiyorsa özgüllük ekle: `html body …:not(#_)` deseni bunun için.
6. Sınıf adına bakmadan renge göre düzeltmek için Tampermonkey scripti var:
   `~/dotfiles/zen/userscripts/obel-remap.user.js` (Google griler, WhatsApp yeşili, ChatGPT mavisi).

## Bilinen kırılgan noktalar (ilk bakılacak yerler)

- Google: `.RNNXgb` (arama kutusu), `.b3puKe` (Hakkında satırı), `.KFFQ0c/.akqY6`, `.Fgyi2e/.ym1pid`
  (ayraçlar), `.PpHF4/.LGKDTe` (AI menü popup/tooltip), `#hdtb-sc` içi, `.w8qArf`.
- WhatsApp: tamamen `x…` sınıflı; tüm kurallar `data-testid` / `aria-label` / `data-icon`'a dayanıyor.
  "You:" / "Siz:" etiketi dil değişirse giden balon kuralı kırılır.
- ChatGPT: CSS-module sınıfları (`LeftPanel-e8ghK3` gibi son eki değişir) → `[class*="LeftPanel"]` ile tutuldu.
- X: `.r-xxxx` sınıfları değerin hash'i (aynı renk = aynı sınıf), deploy'da değişmez ama X paletini
  değiştirirse yeni sınıf çıkar → styleSheets'ten `rgb(...)` değeriyle ara. Bazı renkler inline `style`'da.
- Reddit: renkler `--color-*` değişkenleri (koyu tema iç öğelerde yeniden tanımlı → `*` üzerinde ezildi).
  Bileşenler shadow DOM'da: `html body …` ataya bağlı seçiciler shadow içine ulaşmaz → düz `*` / element adı kullan.
- YouTube: eski `yt-spec-button-shape-next--tonal` ↔ yeni `ytSpecButtonShapeNextTonal` ikisi de yazıldı.

## Gri tarayıcı (konsol snippet'i)

Sayfadaki (shadow DOM dahil) gri zeminli/gradyanlı/pseudo-katmanlı her öğeyi sınıf, rol, data-*
ve 4 üst atasıyla listeler, sonucu panoya kopyalar. Bir yer griyse önce bunu çalıştır.

```js
copy((()=>{const out=[],gray=s=>{const m=s.match(/rgba?\(([^)]+)\)/);if(!m)return 0;const[r,g,b,a=1]=m[1].split(/[\s,/]+/).map(Number);return a>.5&&Math.max(r,g,b)-Math.min(r,g,b)<=24&&Math.max(r,g,b)>12&&Math.max(r,g,b)<90},d=e=>`${e.tagName.toLowerCase()}${e.id?'#'+e.id:''}.${[...e.classList].join('.')} role=${e.getAttribute('role')} jsname=${e.getAttribute('jsname')} [${[...e.attributes].filter(x=>/^(data-|aria-)/.test(x.name)).map(x=>x.name+'='+x.value.slice(0,25)).join(' ')}]`;const walk=(root,sh)=>root.querySelectorAll('*').forEach(e=>{if(e.shadowRoot)walk(e.shadowRoot,1);const r=e.getBoundingClientRect();if(r.width<40||r.height<20)return;const c=getComputedStyle(e),hits=[];if(gray(c.backgroundColor))hits.push('bg='+c.backgroundColor);if(/gradient/.test(c.backgroundImage))hits.push('img='+c.backgroundImage.slice(0,80));for(const p of['::before','::after']){const q=getComputedStyle(e,p);if(q.content!=='none'&&gray(q.backgroundColor))hits.push(p+'='+q.backgroundColor)}if(hits.length){const anc=[];let x=e.parentElement;for(let i=0;i<4&&x;i++,x=x.parentElement)anc.push(`${x.tagName.toLowerCase()}.${[...x.classList].join('.')}${x.getAttribute('role')?'[role='+x.getAttribute('role')+']':''}`);out.push(`${sh?'[SHADOW] ':''}${d(e)} ${Math.round(r.width)}x${Math.round(r.height)} | ${hits.join(' | ')} | text="${e.innerText?.trim().slice(0,30).replace(/\n/g,' ')}"\n   ↑ ${anc.join(' < ')}`)}});walk(document,0);return out.join('\n')||'gri bulunamadı'})())
```

**Tuzak:** `:not(...)` içine pseudo-element (`::after`) yazılırsa Firefox kuralın tamamını sessizce
atar. Google'daki ana "zeminler şeffaf" kuralı bu yüzden bir süre hiç çalışmadı.

## Claude ile canlı bakım (bidi.py)

`zen-browser --remote-debugging-port 9222` ile açılan Zen'e `~/dotfiles/zen/bidi.py` bağlanır:
`tabs`, `eval <hedef> <js|@dosya>`, `shot <hedef> out.png`, `open <hedef> <url>`.
Sayfaya `<style id="obel-dev">` enjekte edip önizleme yapılabilir — ama yazar stili
userContent'in `!important` kurallarını ezemez; kesin sonuç için Zen yeniden başlatılır.
Port açıkken yerel her program tarayıcıyı kontrol edebilir → iş bitince Zen'i normal aç.

**Özgüllük:** Bazı genel kurallar `:not()` listesindeki id'ler yüzünden 3 id ağırlığında
(örn. `#rso:not(#_) *:not(#tw-main…)`). Kendi kutu/buton kurallarımız onları yenemezse
`:not(#_):not(#_):not(#_):not(#_)` (4 id) deseni kullanılır.
