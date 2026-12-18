import * as struct from "struct";
import * as channel from "channel";
import * as router from "router";
import * as message from "message";
import * as textmessage from "textmessage";
import * as node from "node";
import * as crypto from "crypto.crypto";
import * as groups from "groups";
import * as aprs from "aprs";
import * as meshcore_backend from "meshcore_backend";
import * as meshtastic_backend from "meshtastic_backend";
import * as gatekeeper from "gatekeeper";
import * as channel_export from "channel_export";

function fmtBytes(n)
{
    if (n == null) {
        return "unknown";
    }
    if (n > 1024 * 1024 * 1024) {
        return sprintf("%.1f GB", n / (1024 * 1024 * 1024));
    }
    if (n > 1024 * 1024) {
        return sprintf("%.1f MB", n / (1024 * 1024));
    }
    if (n > 1024) {
        return sprintf("%.1f KB", n / 1024);
    }
    return `${n} B`;
}

function getPublicChannels()
{
    const channels = [];
    const all = channel.getAllChannelNamekeys();
    for (let i = 0; i < length(all); i++) {
        const namekey = all[i];
        if (channel.isMeshtasticPreset(namekey) || channel.isMeshcorePreset(namekey) || channel.isAREDNPreset(namekey)) {
            push(channels, `<div class="cj">${split(namekey, " ")[0]}</div>`);
        }
        else if (ord(namekey) === 35 /* # */ || ord(namekey) === 37 /* % */ || channel.isAREDNOnly(namekey)) {
            push(channels, `<div class="cj" onclick='cmd("/channels join ${namekey}")'>${namekey}</div>`);
        }
    }
    return sort(channels);
}

function getBridge()
{
    const services = platform.getTargetsByIdAndNamekey(null, null, true);
    for (let i = 0; i < length(services); i++) {
        const bridges = services[i].bridge;
        for (let j = 0; j < length(bridges); j++) {
            if (bridges[j].meship) {
                return services[i].id;
            }
        }
    }
    return null;
}

function currentChannelsAsSettings()
{
    return map(channel.getAllLocalChannels(), c => {
        const s = textmessage.state(c.namekey);
        return { namekey: c.namekey, max: s.max, badge: s.badge, images: s.images, telemetry: c.telemetry, winlink: s.winlink, backend: c.backend ?? "" };
    });
}

function storageSupported(id, fn)
{
    if (!platform || !platform[fn]) {
        event.queue({ cmd: "/reply", reply: [ "Storage management is not supported on this platform." ], socket: id });
        return false;
    }
    return true;
}

function deriveKeyFromPassphrase(passphrase)
{
    return crypto.sha256hash(passphrase);
}

function keyBytesToBase64(keyBytes)
{
    let keyStr = "";
    for (let i = 0; i < length(keyBytes); i++) {
        keyStr += chr(keyBytes[i]);
    }
    return b64enc(keyStr);
}

function exportMessages(id, namekey, format)
{
    if (!namekey) {
        event.queue({ cmd: "/reply", reply: [ "No channel selected." ], socket: id });
        return;
    }

    const messages = textmessage.getMessages(namekey) ?? [];
    if (length(messages) === 0) {
        event.queue({ cmd: "/reply", reply: [ "The selected channel has no messages to export." ], socket: id });
        return;
    }

    const result = channel_export.build(namekey, messages, format);
    event.queue({ cmd: "/export", filename: result.filename, data: result.data, socket: id });
}

function backendBadge(state)
{
    if (state === "connected" || state === "listening") {
        return "🟢";
    }
    if (state === "connecting") {
        return "🟡";
    }
    if (state === "waiting") {
        return "🟠";
    }
    if (state === "configured-inactive") {
        return "⚫";
    }
    if (state === "disconnected" || state === "enabled-no-socket") {
        return "🔴";
    }
    return "⚪";
}

function pushBackendStatus(reply, b)
{
    const state = b.state ?? (b.active ? "active" : "configured");
    const badge = backendBadge(state);
    const active = b.active ? " <i>(active)</i>" : "";

    push(reply, `${badge} <b>${b.key}</b> &mdash; ${b.label}${active}`);
    if (b.family) {
        push(reply, `Family: ${b.family}`);
    }
    if (b.transport) {
        push(reply, `Transport: ${b.transport}`);
    }
    push(reply, `State: ${state}`);
    if (exists(b, "host") && b.host !== null && exists(b, "port") && b.port !== null) {
        push(reply, `Target: ${b.host}:${b.port}`);
    }
    if (exists(b, "pending_rx")) {
        push(reply, `Pending RX: ${b.pending_rx}`);
    }
    if (exists(b, "connects")) {
        push(reply, `TCP: connects=${b.connects ?? 0} disconnects=${b.disconnects ?? 0} hellos=${b.handshakes_sent ?? 0}`);
    }
    if (exists(b, "bytes_rx")) {
        push(reply, `RX: bytes=${b.bytes_rx ?? 0} frames=${b.frames_in ?? 0} decoded=${b.frames_decoded ?? 0} self_info=${b.self_info ?? 0}`);
    }
    if (exists(b, "message_waiting")) {
        push(reply, `MeshCore API: waiting=${b.message_waiting ?? 0} commands=${b.commands_sent ?? 0} cached=${b.responses_cached ?? 0}`);
    }
    if (exists(b, "sync_requests") || exists(b, "no_more_messages") || exists(b, "syncing_messages")) {
        push(reply, `MeshCore API: syncing=${b.syncing_messages ? "yes" : "no"} sync_requests=${b.sync_requests ?? 0} no_more_messages=${b.no_more_messages ?? 0}`);
    }
    if (b.last_rx_time != null || b.last_cmd != null) {
        push(reply, `Last RX: time=${b.last_rx_time ?? "none"} cmd=${b.last_cmd ?? "none"}`);
    }
    if (b.reconnect_in_seconds > 0) {
        push(reply, `Reconnect in: ${b.reconnect_in_seconds}s`);
    }
    if (b.reconnect_delay_seconds > 0 && state !== "connected") {
        push(reply, `Retry delay: ${b.reconnect_delay_seconds}s`);
    }
    push(reply, "&nbsp;");
}

function backendStatusReply()
{
    const reply = [ "Backend status:", "&nbsp;" ];

    if (!aprs.enabled) {
        push(reply, "⚪ <b>aprs</b> &mdash; APRS is not enabled");
        push(reply, "&nbsp;");
    }
    else {
        const bes = aprs.getBackendStatus ? aprs.getBackendStatus() : aprs.getBackendNames();
        if (!bes || length(bes) === 0) {
            push(reply, "⚪ <b>aprs</b> &mdash; No APRS backends configured");
            push(reply, "&nbsp;");
        }
        else {
            for (let i = 0; i < length(bes); i++) {
                const b = bes[i];
                b.family = "aprs";
                if (substr(b.key ?? "", 0, 5) !== "aprs.") {
                    b.key = `aprs.${b.key}`;
                }
                pushBackendStatus(reply, b);
            }
        }
    }

    const meshcore = meshcore_backend.backendStatus ? meshcore_backend.backendStatus() : [];
    for (let i = 0; i < length(meshcore); i++) {
        pushBackendStatus(reply, meshcore[i]);
    }

    const meshtastic = meshtastic_backend.backendStatus ? meshtastic_backend.backendStatus() : [];
    for (let i = 0; i < length(meshtastic); i++) {
        pushBackendStatus(reply, meshtastic[i]);
    }

    return reply;
}

function compactBackendStatus(b)
{
    return {
        family: b.family ?? "",
        key: b.key ?? "",
        label: b.label ?? "",
        transport: b.transport ?? "",
        state: b.state ?? "disconnected",
        configured: b.configured === true,
        active: b.active === true,
        device: b.device ?? "",
        host: b.host ?? "",
        port: b.port,
        error: b.last_error ?? ""
    };
}

export function backendStatusSnapshot()
{
    const out = [];

    if (aprs.enabled) {
        const statuses = aprs.getBackendStatus ? aprs.getBackendStatus() : [];
        for (let i = 0; i < length(statuses); i++) {
            statuses[i].family = "aprs";
            push(out, compactBackendStatus(statuses[i]));
        }
    }

    const meshcore = meshcore_backend.backendStatus ? meshcore_backend.backendStatus() : [];
    for (let i = 0; i < length(meshcore); i++) {
        if (meshcore[i].configured) {
            push(out, compactBackendStatus(meshcore[i]));
        }
    }

    const meshtastic = meshtastic_backend.backendStatus ? meshtastic_backend.backendStatus() : [];
    for (let i = 0; i < length(meshtastic); i++) {
        if (meshtastic[i].configured) {
            push(out, compactBackendStatus(meshtastic[i]));
        }
    }

    return out;
};

export function channelBackendBinding(c)
{
    const aprsName = aprs.enabled && aprs.backendNameForChannel
        ? aprs.backendNameForChannel(c?.namekey)
        : null;
    if (aprsName) {
        return { family: "aprs", key: aprsName };
    }

    if (channel.isMeshcorePreset(c?.namekey) || channel.isMeshcoreSlotChannel(c?.namekey)) {
        const name = meshcore_backend.backendName ? meshcore_backend.backendName() : null;
        return name ? { family: "meshcore", key: `meshcore.${name}` } : null;
    }

    if (channel.isMeshtasticPreset(c?.namekey)) {
        const name = meshtastic_backend.backendName ? meshtastic_backend.backendName() : null;
        return name ? { family: "meshtastic", key: `meshtastic.${name}` } : null;
    }

    return null;
};

export function post(cmd, id, namekey)
{
    switch (cmd[0]) {
        // ----- New short‑form join commands (MeshCore / Meshtastic) -----
        case "MC":
            {
                const name = cmd[1];
                if (!name) { break; }
                // Build the key as for a standard MeshCore channel
                const key = b64enc(struct.pack("16B", ...crypto.sha256hash(name)));
                const namekey = `${name} ${key}`;
                // Reuse existing logic to add channel if not present
                const currchannels = currentChannelsAsSettings();
                let exists = false;
                for (let i=0; i<length(currchannels); i++) {
                    if (currchannels[i].namekey === namekey) { exists=true; break; }
                }
                if (!exists) {
                    event.queue({ cmd: "newchannels", channels: [...currchannels, { namekey, max:100, badge:true, images:false, telemetry:false, winlink:false } ] });
                    event.queue({ cmd: "/reply", reply: [ `Joined MeshCore channel ${name}` ], socket: id });
                }
            }
            break;
        case "MT":
            {
                const name = cmd[1];
                if (!name) { break; }
                // For Meshtastic we use the same key generation as MeshCore
                const key = b64enc(struct.pack("16B", ...crypto.sha256hash(name)));
                const namekey = `${name} ${key}`;
                const currchannels = currentChannelsAsSettings();
                let exists = false;
                for (let i=0; i<length(currchannels); i++) {
                    if (currchannels[i].namekey === namekey) { exists=true; break; }
                }
                if (!exists) {
                    event.queue({ cmd: "newchannels", channels: [...currchannels, { namekey, max:100, badge:true, images:false, telemetry:false, winlink:false } ] });
                    event.queue({ cmd: "/reply", reply: [ `Joined Meshtastic channel ${name}` ], socket: id });
                }
            }
            break;
        case "leave":
            {
                const name = cmd[1];
                if (!name) { break; }
                // Support leaving via MC or MT as well
                let key = null;
                if (cmd.length > 2 && cmd[2] === "MC") {
                    key = b64enc(struct.pack("16B", ...crypto.sha256hash(name)));
                } else if (cmd.length > 2 && cmd[2] === "MT") {
                    key = b64enc(struct.pack("16B", ...crypto.sha256hash(name)));
                }
                const namekey = `${name} ${key}`;
                const currchannels = channel.getAllLocalChannels();
                const newchannels = filter(currchannels, c => !c.namekey.startsWith(`${name} `));
                if (length(currchannels) !== length(newchannels)) {
                    event.queue({ cmd: "newchannels", channels: map(newchannels, c=>{ const s=textmessage.state(c.namekey); return { namekey:c.namekey,max:s.max,badge:s.badge,images:s.images,telemetry:s.telemetry,winlink:s.winlink } }) });
                    event.queue({ cmd: "/reply", reply: [ `Left channel ${name}` ], socket: id });
                }
            }
            break;
        case "join":
        {
            const parsed = groups.parseJoinArgs(slice(cmd, 1));
            if (!parsed) {
                event.queue({ cmd: "/reply", reply: [
                    "Usage:",
                    "/join #name &mdash; join/create shared-key channel (Meshtastic+MeshCore+AREDN)",
                    "/join #name key=passphrase &mdash; join with derived key from passphrase",
                    "/join %name &mdash; join/create AREDN-only channel",
                    "/join #name CALL1 CALL2 message &mdash; create APRS group + channel + send",
                    "/join #name backend=NAME CALL1 message &mdash; APRS group on specific backend"
                ], socket: id });
                break;
            }

            let keyDropUsed = false;
            if (parsed.keyDrop) {
                const derivedKeyBytes = deriveKeyFromPassphrase(parsed.keyDrop);
                const base64Key = keyBytesToBase64(derivedKeyBytes);
                parsed.symmetricKey = base64Key;
                keyDropUsed = true;
                DEBUG0("commands: key drop used for passphrase (not logged)\n");
            }

            const namekey = groups.createGroupChannel(parsed.name, parsed.arednOnly, parsed.backendName, parsed.symmetricKey);
            if (length(parsed.members) > 0) {
                groups.putGroup(parsed.name, parsed.members, {
                    backend: parsed.backendName,
                    repeat_member_messages: false,
                    rate_limit_seconds: 20,
                    max_members: 10
                });
                if (namekey && aprs.enabled) {
                    aprs.updateChannelBackend(namekey, parsed.backendName);
                }
                if (parsed.messageText && aprs.enabled) {
                    aprs.sendToGroup(groups.getGroup(parsed.name), parsed.messageText, namekey);
                }
                const reply = [
                    `Created group ${parsed.name} (${length(parsed.members)} member${length(parsed.members) > 1 ? "s" : ""})`,
                    `Channel: ${namekey}`
                ];
                if (parsed.backendName) {
                    push(reply, `Backend: ${parsed.backendName}`);
                }
                if (keyDropUsed) {
                    push(reply, "⚠️ <i>Key derived from passphrase (not stored)</i>");
                }
                if (parsed.messageText) {
                    push(reply, `Sent: &ldquo;${parsed.messageText}&rdquo;`);
                }
                event.queue({ cmd: "/reply", reply: reply, socket: id });
            }
            else {
                const reply = [ `Joined channel ${parsed.name}` ];
                if (keyDropUsed) {
                    push(reply, "⚠️ <i>Key derived from passphrase (not stored)</i>");
                }
                event.queue({ cmd: "/reply", reply: reply, socket: id });
            }
            break;
        }
        case "leave":
        {
            const name = cmd[1];
            if (!name) {
                event.queue({ cmd: "/reply", reply: [ "Usage:", "/leave #name &mdash; leave channel and remove APRS group if present" ], socket: id });
                break;
            }
            groups.removeGroup(name);
            const currchannels = channel.getAllLocalChannels();
            const baseName = substr(name, 1);
            const newchannels = map(filter(currchannels, c => {
                const cn = split(c.namekey, " ")[0];
                const cnBase = substr(cn, 1);
                return cnBase !== baseName;
            }), c => {
                const s = textmessage.state(c.namekey);
                return { namekey: c.namekey, max: s.max, badge: s.badge, images: s.images, telemetry: c.telemetry, winlink: s.winlink, backend: c.backend ?? "" };
            });
            if (length(currchannels) !== length(newchannels)) {
                event.queue({ cmd: "newchannels", channels: newchannels });
                event.queue({ cmd: "/reply", reply: [ `Left ${name}` ], socket: id });
            }
            else {
                event.queue({ cmd: "/reply", reply: [ `Not in ${name}` ], socket: id });
            }
            break;
        }
        case "groups":
        {
            const all = groups.allGroups();
            if (length(all) === 0) {
                event.queue({ cmd: "/reply", reply: [ "No APRS groups defined" ], socket: id });
            }
            else {
                const reply = [ "APRS groups:", "&nbsp;" ];
                for (let i = 0; i < length(all); i++) {
                    const g = all[i];
                    const mems = join(", ", g.members ?? []);
                    const be = g.backend ? ` [backend=${g.backend}]` : "";
                    const rpt = g.repeat_member_messages ? " [repeat]" : "";
                    push(reply, `<b>${g.name}</b>${be}${rpt}: ${mems}`);
                }
                event.queue({ cmd: "/reply", reply: reply, socket: id });
            }
            break;
        }
        case "cmd":
        {
            switch (cmd[1]) {
                case "discover":
                {
                    const backend = cmd[2] ?? "all";
                    const reply = [ "<b>Discovered Channels</b>", "&nbsp;" ];

                    if (backend === "all" || backend === "meshcore") {
                        push(reply, "<b>MeshCore discovery disabled</b>");
                        push(reply, "Configure MeshCore channel slots in Crow to use them.");
                        push(reply, "&nbsp;");
                    }

                    if (backend === "all" || backend === "meshtastic") {
                        const all_channels = channel.getAllChannelNamekeys();
                        let meshtastic_count = 0;
                        for (let i = 0; i < length(all_channels); i++) {
                            const nk = all_channels[i];
                            if (channel.isMeshtasticPreset(nk)) continue;
                            const parts = split(nk, " ");
                            if (ord(parts[0]) !== 35) continue;

                            if (meshtastic_count === 0) {
                                push(reply, "<b>═══ Meshtastic Channels ═══</b>");
                            }
                            meshtastic_count++;
                            push(reply, `<b>${parts[0]}</b>`);
                            push(reply, `<div class="cj" onclick='cmd("/join ${parts[0]}")'>/join ${parts[0]}</div>`);
                        }
                        if (meshtastic_count > 0) {
                            push(reply, "&nbsp;");
                        }
                    }

                    push(reply, "<b>═══ Summary ═══</b>");
                    push(reply, "MeshCore: discovery disabled; no groups retained");
                    push(reply, "");
                    push(reply, "<i>Use /join &lt;channel_name&gt; to join</i>");

                    event.queue({ cmd: "/reply", reply: reply, socket: id });
                    break;
                }
                case "info":
                {
                    const namekey = cmd[2];
                    if (!namekey) {
                        event.queue({ cmd: "/reply", reply: [ "Usage: /cmd info &lt;namekey&gt;" ], socket: id });
                        break;
                    }
                    const chan = channel.getChannelByNameKey(namekey);
                    if (!chan) {
                        event.queue({ cmd: "/reply", reply: [ `Channel not found: ${namekey}` ], socket: id });
                        break;
                    }
                    const reply = [
                        `<b>Channel:</b> ${chan.namekey}`,
                        `<b>Key size:</b> ${length(chan.symmetrickey)} bytes`,
                        `<b>Backend:</b> ${chan.backend ?? "unknown"}`,
                        `<b>Telemetry:</b> ${chan.telemetry ? "yes" : "no"}`
                    ];
                    if (exists(chan, "slot_index") && chan.slot_index !== null) {
                        push(reply, `<b>MeshCore Slot:</b> ${chan.slot_index}`);
                    }
                    event.queue({ cmd: "/reply", reply: reply, socket: id });
                    break;
                }
                case "meshcore":
                {
                    switch (cmd[2] ?? "") {
                        case "room":
                        {
                            switch (cmd[3] ?? "") {
                                case "add":
                                {
                                    const name = cmd[4];
                                    const publicKey = cmd[5];
                                    const password = cmd[6];
                                    const ok = name && publicKey && meshcore_backend.addRoomServer(name, publicKey, password);
                                    event.queue({ cmd: "/reply", reply: [ ok
                                        ? `MeshCore room server added: ${name}`
                                        : "Unable to add room server. Use: /cmd meshcore room add <name> <public-key-base64> [password]" ], socket: id });
                                    break;
                                }
                                case "login":
                                {
                                    const target = cmd[4];
                                    const ok = target && meshcore_backend.loginRoomServer(target);
                                    event.queue({ cmd: "/reply", reply: [ ok
                                        ? `Room server login sent: ${target}`
                                        : "Unable to send room-server login. Add the server first and use: /cmd meshcore room login <name-or-id>" ], socket: id });
                                    break;
                                }
                                default:
                                    event.queue({ cmd: "/reply", reply: [
                                        "Usage:",
                                        "/cmd meshcore room add <name> <public-key-base64> [password]",
                                        "/cmd meshcore room login <name-or-id>",
                                        "The default room guest password is used when [password] is omitted."
                                    ], socket: id });
                                    break;
                            }
                            break;
                        }
                        case "private":
                        {
                            const slot = cmd[3];
                            const name = cmd[4];
                            const key = cmd[5];
                            const ok = slot && name && key && meshcore_backend.provisionPrivateChannel(slot, name, key);
                            event.queue({ cmd: "/reply", reply: [ ok
                                ? `MeshCore private channel create sent: slot ${slot}, ${name}`
                                : "Unable to create private channel. Use: /cmd meshcore private <slot 1-7> <name> <16-byte-key-base64>" ], socket: id });
                            break;
                        }
                        default:
                            event.queue({ cmd: "/reply", reply: [
                                "Usage:",
                                "/cmd meshcore room add <name> <public-key-base64> [password]",
                                "/cmd meshcore room login <name-or-id>",
                                "/cmd meshcore private <slot 1-7> <name> <16-byte-key-base64>"
                            ], socket: id });
                            break;
                    }
                    break;
                }
                default:
                {
                    event.queue({ cmd: "/reply", reply: [
                        "Usage:",
                        "/cmd discover — List all discovered channels",
                        "/cmd discover meshcore — MeshCore groups only",
                        "/cmd discover meshtastic — Meshtastic channels only",
                        "/cmd info &lt;namekey&gt; — Channel details",
                        "/cmd meshcore room ... — Add/login to a MeshCore room server",
                        "/cmd meshcore private ... — Provision a MeshCore private channel"
                    ], socket: id });
                    break;
                }
            }
            break;
        }
        case "channels":
        {
            switch (cmd[1] ?? "local") {
                case "world":
                {
                    const bridge = getBridge();
                    if (bridge) {
                        router.queue(message.createMessage(bridge, null, null, "command", {
                            id: id,
                            cmd: "get_public_channels"
                        }, {
                            hop_limit: 0
                        }));
                        break;
                    }
                    event.queue({ cmd: "/reply", reply: ["No MeshIP forwarder found."], socket: id });
                    break;
                }
                case "local":
                {
                    const reply = [
                        "Public channels on local network", "&nbsp;",
                        ...getPublicChannels()
                    ];
                    event.queue({ cmd: "/reply", reply: reply, socket: id });
                    break;
                }
                case "join":
                {
                    const name = cmd[2];
                    let key;
                    if (ord(name) === 35) {
                        key = b64enc(struct.pack("16B", ...crypto.sha256hash(name)));
                    }
                    else if (ord(name) === 37) {
                        key = "og==";
                    }
                    else {
                        key = cmd[3];
                    }
                    if (name && key) {
                        let join = true;
                        const namekey = `${name} ${key}`;
                        const newchannel = { namekey: namekey, max: 100, badge: true, images: false, telemetry: false, winlink: false };
                        const currchannels = currentChannelsAsSettings();
                        for (let i = 0; i < length(currchannels); i++) {
                            if (currchannels[i].namekey === namekey) {
                                join = false;
                                break;
                            }
                        }
                        if (join) {
                            event.queue({ cmd: "newchannels", channels: [ ...currchannels, newchannel ] });
                            event.queue({ cmd: "/reply", reply: [ `Joined channel ${name}` ], socket: id });
                        }
                    }
                    break;
                }
                case "leave":
                {
                    if (cmd[2]) {
                        const name = `${cmd[2]} `;
                        const currchannels = channel.getAllLocalChannels();
                        const newchannels = map(filter(currchannels, c => index(c.namekey, name) !== 0), c => {
                            const s = textmessage.state(c.namekey);
                            return { namekey: c.namekey, max: s.max, badge: s.badge, images: s.images, telemetry: c.telemetry, winlink: s.winlink, backend: c.backend ?? "" };
                        });
                        if (length(currchannels) !== length(newchannels)) {
                            event.queue({ cmd: "newchannels", channels: newchannels });
                            event.queue({ cmd: "/reply", reply: [ `Left channel ${name}` ], socket: id });
                        }
                    }
                    break;
                }
                default:
                    break;
            }
            break;
        }
        case "export":
        {
            const format = lc(cmd[1] ?? "text");
            if (format !== "text" && format !== "csv") {
                event.queue({ cmd: "/reply", reply: [
                    "Usage:",
                    "/export &mdash; download the selected channel as plain text",
                    "/export text &mdash; download the selected channel as plain text",
                    "/export csv &mdash; download the selected channel as CSV"
                ], socket: id });
                break;
            }
            exportMessages(id, namekey, format);
            break;
        }
        case "backend":
        case "backends":
        {
            event.queue({ cmd: "/reply", reply: backendStatusReply(), socket: id });
            break;
        }
        case "storage":
        {
            switch (cmd[1] ?? "status") {
                case "status":
                {
                    if (!storageSupported(id, "storageStatus")) {
                        break;
                    }
                    const s = platform.storageStatus();
                    const reply = [
                        `<b>Crow storage:</b> ${s.state}`,
                        `Mode: ${s.mode}`,
                        `Root: ${s.root}`,
                        `Images: ${s.image_root}`
                    ];
                    if (s.mountpoint) {
                        push(reply, `Mountpoint: ${s.mountpoint}`);
                    }
                    if (!s.usb_port) {
                        push(reply, "USB: no port on this device");
                    }
                    if (s.reason) {
                        push(reply, `Reason: ${s.reason}`);
                        push(reply, "Core service is still running from node storage; persistence may be limited until USB storage is restored.");
                    }
                    event.queue({ cmd: "/reply", reply: reply, socket: id });
                    break;
                }
                case "usb":
                {
                    switch (cmd[2] ?? "scan") {
                        case "scan":
                        {
                            if (!storageSupported(id, "storageScan")) {
                                break;
                            }
                            const candidates = platform.storageScan();
                            if (!candidates || length(candidates) === 0) {
                                event.queue({ cmd: "/reply", reply: [ "No removable USB storage candidates found." ], socket: id });
                                break;
                            }
                            const reply = [ "USB storage candidates:", "&nbsp;" ];
                            for (let i = 0; i < length(candidates); i++) {
                                const d = candidates[i];
                                const identity = d.label ? ` label=${d.label}` : "";
                                const filesystem = d.filesystem ? ` fs=${d.filesystem}` : "";
                                push(reply, `<b>${d.device}</b> ${d.model ?? ""} ${fmtBytes(d.size_bytes)}${identity}${filesystem}${d.mounted ? " [mounted]" : ""}`);
                            }
                            event.queue({ cmd: "/reply", reply: reply, socket: id });
                            break;
                        }
                        case "enable":
                        case "mount":
                        {
                            if (!storageSupported(id, "storageMount")) {
                                break;
                            }
                            const result = platform.storageMount();
                            event.queue({ cmd: "/reply", reply: [ result.ok ? "USB storage active." : result.active ? "USB storage active but not persistent." : "USB storage degraded.", result.message ?? "" ], socket: id });
                            break;
                        }
                        case "disable":
                        {
                            if (!storageSupported(id, "storageDisable")) {
                                break;
                            }
                            const result = platform.storageDisable();
                            event.queue({ cmd: "/reply", reply: [ result.message ?? "Crow storage returned to internal node storage." ], socket: id });
                            break;
                        }
                        default:
                            event.queue({ cmd: "/reply", reply: [ "Usage:", "/storage usb scan", "/storage usb enable", "/storage usb disable" ], socket: id });
                            break;
                    }
                    break;
                }
                case "assimilate":
                {
                    if (!storageSupported(id, "storageAssimilate")) {
                        break;
                    }
                    const result = platform.storageAssimilate();
                    const reply = [ result.ok ? "USB storage assimilated." : result.active ? "USB storage active but not persistent." : "USB assimilation failed.", result.message ?? "" ];
                    if (result.device) {
                        push(reply, `Device: ${result.device}${result.label ? ` label=${result.label}` : ""}${result.filesystem ? ` fs=${result.filesystem}` : ""}`);
                    }
                    if (result.discovery_run) {
                        push(reply, "USB storage discovery/support setup was run.");
                    }
                    event.queue({ cmd: "/reply", reply: reply, socket: id });
                    break;
                }
                case "quota":
                {
                    if (cmd[2] === "images" && cmd[3]) {
                        if (!storageSupported(id, "storageImageQuota")) {
                            break;
                        }
                        const result = platform.storageImageQuota(+cmd[3]);
                        event.queue({ cmd: "/reply", reply: [ result.message ?? "Image quota updated." ], socket: id });
                    }
                    else {
                        event.queue({ cmd: "/reply", reply: [ "Usage: /storage quota images <mb>" ], socket: id });
                    }
                    break;
                }
                default:
                    event.queue({ cmd: "/reply", reply: [ "Usage:", "/storage status", "/storage assimilate", "/storage usb scan", "/storage usb enable", "/storage usb disable", "/storage quota images <mb>" ], socket: id });
                    break;
            }
            break;
        }
        case "help":
        {
            event.queue({ cmd: "/reply", reply: [
                "<b>Crow Slash Commands</b>", "&nbsp;",
                "<b>/join</b> #name &mdash; join/create shared-key channel (Meshtastic+MeshCore+AREDN)",
                "<b>/join</b> %name &mdash; join/create AREDN-only channel",
                "<b>/join</b> #name CALL1 CALL2 message &mdash; create APRS group + channel + send message",
                "<b>/join</b> #name backend=NAME CALL1 msg &mdash; APRS group on a specific backend",
                "<b>/leave</b> #name &mdash; leave channel and remove APRS group",
                "<b>/groups</b> &mdash; list all APRS groups and members",
                "<b>/backends</b> &mdash; show APRS, MeshCore, and Meshtastic backend status",
                "<b>/export</b> [text|csv] &mdash; download the selected channel log",
                "<b>/cmd meshcore room ...</b> &mdash; add/login to a MeshCore room server",
                "<b>/cmd meshcore private ...</b> &mdash; provision a MeshCore private channel",
                "<b>/storage</b> status &mdash; show active storage state",
                "<b>/storage assimilate</b> &mdash; discover and activate an existing USB data drive (never formats)",
                "<b>/channels</b> &mdash; list public channels on local network"
            ], socket: id });
            break;
        }
        default:
            event.queue({ cmd: "/reply", reply: [ `Unknown command: <b>/${cmd[0]}</b>. Type <b>/help</b> for a list of commands.` ], socket: id });
            break;
    }
};

export function setup(config)
{
};

export function tick()
{
};

export function process(msg)
{
    if (msg.data?.command && node.toMe(msg)) {
        switch (msg.data.command.cmd) {
            case "get_public_channels":
            {
                router.queue(message.createMessage(msg.from, null, null, "command", {
                    id: msg.data.command.id,
                    cmd: "reply_public_channels",
                    channels: getPublicChannels(),
                }, {
                    hop_limit: 0
                }));
                break;
            }
            case "reply_public_channels":
            {
                const reply = [
                    "Public channels on world network", "&nbsp;",
                    ...msg.data.command.channels
                ];
                event.queue({ cmd: "/reply", reply: reply, socket: msg.data.command.id });
                break;
            }
            default:
                break;
        }
    }
};
