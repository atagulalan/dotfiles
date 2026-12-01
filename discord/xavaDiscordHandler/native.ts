/*
 * xavaDiscordHandler — main process tarafı.
 * $XDG_RUNTIME_DIR/xava-discord.sock (0600, sadece bu kullanıcı) dinler; gelen satır
 * komutunu ("mute" / "deafen" / "state") renderer'daki eklentiye iletir, cevabı geri yazar.
 * İstemci: ~/.local/bin/discord-voice (GNOME kısayolu Alt+X → `discord-voice mute`).
 */

import { IpcMainInvokeEvent, WebContents } from "electron";
import { chmodSync, unlinkSync } from "fs";
import { createServer, Server } from "net";
import { join } from "path";

const SOCK = join(process.env.XDG_RUNTIME_DIR || "/tmp", "xava-discord.sock");
const COMMANDS = new Set(["mute", "deafen", "state"]);

let server: Server | null = null;
let target: WebContents | null = null;

function run(cmd: string): Promise<string> {
    if (!target || target.isDestroyed()) return Promise.resolve("error: no renderer");
    return target
        .executeJavaScript(`Vencord.Plugins.plugins.xavaDiscordHandler.handle(${JSON.stringify(cmd)})`)
        .then(String, err => `error: ${err?.message ?? err}`);
}

export function listen(e: IpcMainInvokeEvent) {
    target = e.sender;
    if (server) return SOCK;

    try { unlinkSync(SOCK); } catch { }
    server = createServer(conn => {
        conn.setEncoding("utf8");
        let buf = "";
        conn.on("data", async chunk => {
            buf += chunk;
            let nl: number;
            while ((nl = buf.indexOf("\n")) !== -1) {
                const cmd = buf.slice(0, nl).trim();
                buf = buf.slice(nl + 1);
                const reply = COMMANDS.has(cmd) ? await run(cmd) : `error: unknown command "${cmd}"`;
                conn.write(reply + "\n");
            }
        });
        conn.on("error", () => { });
    });
    server.on("error", err => console.error("[xavaDiscordHandler]", err));
    server.listen(SOCK, () => {
        try { chmodSync(SOCK, 0o600); } catch { }
    });
    return SOCK;
}

export function close() {
    server?.close();
    server = null;
    target = null;
    try { unlinkSync(SOCK); } catch { }
}
