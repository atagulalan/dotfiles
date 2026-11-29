#!/usr/bin/env python3
"""Zen'i WebDriver BiDi ile uzaktan kontrol (Claude'un sayfaya bakıp JS çalıştırması için).

Zen şöyle başlatılmış olmalı (port yalnızca localhost'a açılır):
    zen-browser --remote-debugging-port 9222
Port açıkken yerel her program tarayıcıyı kontrol edebilir → iş bitince Zen'i normal aç.

Kullanım:
    bidi.py tabs                          # açık sekmeler (id, url)
    bidi.py eval  <hedef> '<js ifadesi>'  # sonucu yazdırır (Promise beklenir)
    bidi.py eval  <hedef> @dosya.js       # js dosyadan
    bidi.py shot  <hedef> cikti.png       # görünen alanın ekran görüntüsü
    bidi.py open  <hedef> <url>           # sekmede url aç (yükleme bitene kadar bekler)
    bidi.py hover <hedef> <css-seçici>    # gerçek fareyi öğenin üstüne getirir (tooltip vb.)
    bidi.py click <hedef> <css-seçici>    # gerçek fare tıklaması (menü açmak vb.)
      (hover/click'e 4. argüman olarak js verilirse durum sürerken çalıştırılır)
<hedef>: 'active' (görünen sekme), sekme id'si ya da url'nin bir parçası (ör. google.com).
"""
import asyncio, base64, json, os, sys

import websockets

PORT = int(os.environ.get("ZEN_BIDI_PORT", "9222"))


class Bidi:
    def __init__(self, ws):
        self.ws, self.n = ws, 0

    async def call(self, method, **params):
        self.n += 1
        mid = self.n
        await self.ws.send(json.dumps({"id": mid, "method": method, "params": params}))
        while True:
            msg = json.loads(await self.ws.recv())
            if msg.get("id") != mid:
                continue  # olay mesajları
            if msg.get("type") == "error":
                raise SystemExit(f"{method}: {msg.get('error')}: {msg.get('message')}")
            return msg["result"]

    async def evaluate(self, ctx, expr):
        r = await self.call("script.evaluate", expression=expr, target={"context": ctx},
                            awaitPromise=True, resultOwnership="none")
        if r["type"] == "exception":
            d = r["exceptionDetails"]
            raise SystemExit(f"JS hatası: {d.get('text')}")
        return r["result"].get("value")


def flatten(ctxs):
    for c in ctxs:
        yield c
        yield from flatten(c.get("children") or [])


async def resolve(b, target):
    tops = (await b.call("browsingContext.getTree", maxDepth=0))["contexts"]
    if target == "active":
        for c in tops:
            try:
                if await b.evaluate(c["context"], "document.visibilityState") == "visible":
                    return c["context"]
            except SystemExit:
                pass
        raise SystemExit("görünen sekme bulunamadı")
    for c in tops:
        if c["context"] == target:
            return target
    hits = [c for c in tops if target in c["url"]]
    if not hits:
        raise SystemExit(f"'{target}' ile eşleşen sekme yok")
    for c in hits:  # birden çok eşleşmede görünen olanı seç
        if await b.evaluate(c["context"], "document.visibilityState") == "visible":
            return c["context"]
    return hits[0]["context"]


async def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return
    try:
        ws = await websockets.connect(f"ws://127.0.0.1:{PORT}/session", max_size=None)
    except OSError:
        raise SystemExit(f"Zen'e bağlanılamadı (port {PORT}). Zen'i "
                         f"`zen-browser --remote-debugging-port {PORT}` ile başlat.")
    async with ws:
        b = Bidi(ws)
        await b.call("session.new", capabilities={})
        try:
            cmd = argv[0]
            if cmd == "tabs":
                for c in (await b.call("browsingContext.getTree", maxDepth=0))["contexts"]:
                    print(c["context"], c["url"])
            elif cmd == "eval":
                ctx = await resolve(b, argv[1])
                js = argv[2]
                if js.startswith("@"):
                    js = open(js[1:]).read()
                # sonucu her zaman metne çevir (nesne/dizi → JSON)
                wrapped = ("(async()=>{const __r=await (" + js + ");"
                           "return typeof __r==='string'?__r:JSON.stringify(__r,null,1)})()")
                print(await b.evaluate(ctx, wrapped))
            elif cmd == "shot":
                ctx = await resolve(b, argv[1])
                r = await b.call("browsingContext.captureScreenshot", context=ctx)
                with open(argv[2], "wb") as f:
                    f.write(base64.b64decode(r["data"]))
                print(argv[2])
            elif cmd in ("hover", "click"):  # <hedef> <css-seçici> → gerçek fare öğenin ortasına (+tık)
                ctx = await resolve(b, argv[1])
                sel = json.dumps(argv[2])
                pos = json.loads(await b.evaluate(ctx, (
                    f"(()=>{{const r=document.querySelector({sel}).getBoundingClientRect();"
                    "return JSON.stringify([Math.round(r.x+r.width/2),Math.round(r.y+r.height/2)])})()")))
                await b.call("input.performActions", context=ctx, actions=[{
                    "type": "pointer", "id": "mouse", "parameters": {"pointerType": "mouse"},
                    "actions": [{"type": "pointerMove", "x": pos[0], "y": pos[1], "duration": 100},
                                *([{"type": "pointerDown", "button": 0}, {"type": "pointerUp", "button": 0}]
                                  if cmd == "click" else []),
                                {"type": "pause", "duration": 1500}]}])
                print(cmd, pos)
                if len(argv) > 3:  # isteğe bağlı: hover/tık durumu sürerken aynı oturumda JS
                    js = argv[3][1:] and open(argv[3][1:]).read() if argv[3].startswith("@") else argv[3]
                    print(await b.evaluate(ctx, "(async()=>{const __r=await (" + js + ");"
                          "return typeof __r==='string'?__r:JSON.stringify(__r,null,1)})()"))
            elif cmd == "open":
                ctx = await resolve(b, argv[1])
                await b.call("browsingContext.navigate", context=ctx, url=argv[2], wait="complete")
                print("ok")
            else:
                raise SystemExit(f"bilinmeyen komut: {cmd}")
        finally:
            await b.call("session.end")


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1:]))
