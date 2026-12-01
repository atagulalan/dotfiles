/*
 * xavaDiscordHandler — dışarıdan (GNOME kısayolu) gelen komutlarla ses kontrolü.
 * Wayland'de Discord'un kendi global kısayolları odak dışındayken çalışmadığı için
 * native.ts bir unix socket açar; komutlar buraya `handle()` ile düşer.
 */

import definePlugin, { PluginNative } from "@utils/types";
import { findByPropsLazy } from "@webpack";
import { MediaEngineStore } from "@webpack/common";

const Native = VencordNative.pluginHelpers.xavaDiscordHandler as PluginNative<typeof import("./native")>;

// Discord'un kendi ses aksiyonları (alttaki panelin mikrofon/kulaklık butonlarının çağırdığı)
const AudioActions = findByPropsLazy("toggleSelfMute", "toggleSelfDeaf");

function state() {
    const s = MediaEngineStore as any;
    if (s.isSelfDeaf()) return "deafened";
    return s.isSelfMute() ? "muted" : "unmuted";
}

export default definePlugin({
    name: "xavaDiscordHandler",
    description: "Unix socket üzerinden mute/deafen (GNOME Alt+X → discord-voice mute).",
    authors: [{ name: "xava", id: 0n }],
    enabledByDefault: true,

    start() {
        Native.listen();
    },

    stop() {
        Native.close();
    },

    handle(cmd: string) {
        if (cmd === "mute") AudioActions.toggleSelfMute();
        else if (cmd === "deafen") AudioActions.toggleSelfDeaf();
        return state();
    },
});
