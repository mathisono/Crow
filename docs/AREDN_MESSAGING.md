# AREDN messaging: Crow MeshIP and supernode propagation

## Publishing a channel: direct answers

**Do I need to build or install an APK for each channel? No.** A channel-config
package is an optional convenience for provisioning several nodes with matching
settings, not a requirement for publishing, discovery or messaging.

**What does “publish” mean?** In current Crow, creating/joining a local channel
through its normal settings/event flow automatically updates the node's AREDN
service publication. Crow also publishes its local channel list at startup.
There is no separate APK-generation or manual “publish across supernodes” step.
Publication advertises channel membership; it does not push channel settings
onto everyone else's nodes.

**Why don't other operators see my room in their channel list?** Crow's normal
sidebar/tab list contains that node's **locally joined/configured channels**.
Discovered remote channel identifiers are tracked separately; discovery does
not automatically subscribe the operator or create a channel tab. Therefore,
“not in my sidebar” alone does not prove that publication failed.

For a simple AREDN-only room in **current Crow**, each participating Crow instance
can join the same channel, with matching spelling and case:

```text
/join %RoomOne
/join %RoomTwo
```

Those are Crow commands verified in this repository, **not a promise that an
installed Raven version supports the same commands**. On Raven, use that
version's channel settings to configure the matching full channel identifier
(name and key). An existing room may use a different identifier: join that exact
room rather than accidentally creating a new similarly named one. Multiple
browsers using the same Crow instance share its local channel configuration.

**Does my supernode need Crow/Raven installed?** For the intended **Crow/Raven
application-relay path**, yes: the supernode serving as that relay must run a
compatible instance with MeshIP forwarding enabled. A supernode that only routes
IP does not automatically become a chat relay. Not every intermediate router
needs Crow. Cross-region messaging also needs the relevant service discovery,
recipient subscription, IP reachability and return/admission conditions; merely
installing a package on one supernode is not an end-to-end delivery guarantee.
Direct delivery to an already discovered, reachable remote subscriber is a
separate case and need not involve a Crow relay for that packet.

**What about two users on the same local mesh?** They do not need a supernode
relay just to use a matching local channel. First have both instances join the
same identifier. If messages still do not arrive, check compatible publications,
channel membership, UDP4404 reachability and running software versions locally
before diagnosing the supernode path. This documentation does not diagnose a
specific operator's nodes without those observations.

In short: **publication is automatic; joining is explicit; an application relay
requires compatible software; distributing an APK is optional.**

## Discovering rooms: `/channels` versus `/channels world`

The sidebar and the public-channel command are different views. Discovery does
not create a sidebar tab, but `/channels` **does include discovered public
channels**, not only locally joined ones. Eligible custom entries contain join
links. You do not need a channel-configuration APK to discover or join a room.

| Command | What current Crow actually does |
| --- | --- |
| `/channels` or `/channels local` | Lists eligible public identifiers from the node's local-plus-discovered catalog, under “Public channels on local network”. This is a discovery view, not a geographic boundary guarantee. |
| `/channels world` with a discovered MeshIP forwarder | Selects the first eligible forwarder and sends a direct, zero-hop `get_public_channels` command. Its reply lists that forwarder's visible public catalog under “Public channels on world network”. |
| `/channels world` without a discovered MeshIP forwarder | Replies **“No MeshIP forwarder found.”** without substituting the local list. No remote catalog request is sent. |

“World” is **not** a query of every supernode or an authoritative worldwide
registry. It queries one forwarder's view. If that forwarder is selected but
never replies, there is no implemented timeout-to-local fallback. Identical
channel names under different local/world headers can also be legitimate when
the two catalogs overlap completely.

Older builds silently substituted the local list when no MeshIP forwarder was
found. On those builds, a screenshot headed “Public channels on local network”
cannot distinguish an ordinary `/channels` request from that fallback. Updated
builds report “No MeshIP forwarder found.” instead; use `/channels` explicitly
for the local view. Check the installed version, discovered MeshIP-forwarder
publications and actual reply header.
A room appearing in either catalog proves visibility of its identifier, not
successful end-to-end chat delivery. Matching full channel identifiers and a
working transport/admission path are still required. Display names alone are
not unique channel identities, so repeated names need not mean duplicate rooms.

These behaviors are implemented in `commands.uc`: `getPublicChannels()`,
`getBridge()`, `post()` and `process()`. The browser preserves the `world`
argument when submitting the slash command; it is not discarded by the parser.

## What this backend is

The **AREDN** channel in Crow uses the native **MeshIP** backend in
[`meship.uc`](../meship.uc). It is not the separate **MeshChat application**,
and it is not the MeshCore or Meshtastic radio protocol. “Mesh chat” is sometimes
used informally for any conversation on the mesh; identify the application and
transport before diagnosing its reach.

This page describes Crow source at `ad66e374c297b78b4a1caed4c54f207b80830bd0`,
with accompanying documentation/tests added afterward. Installed Crow/Raven
packages and AREDN firmware may differ. The tests below characterize this source;
they do not claim that every deployed node behaves identically.

| Component | Job |
| --- | --- |
| AREDN service publication/discovery | Announces compatible peers, joined channel identifiers, text stores and bridge capabilities. |
| Crow MeshIP, **UDP 4404** | Sends serialized Crow messages to selected peer IP addresses. |
| Crow browser WebSocket, normally **TCP 4404** | Connects the web interface to its Crow process; it is not the peer-to-peer UDP transport. |
| AREDN IP routing and tunnels | Carry those unicast datagrams across whatever reachable routed path exists. |
| Crow on an AREDN supernode | Advertises a MeshIP forwarder and performs the application forwarding described below. A network router and a Crow relay are different roles. |

The ordinary AREDN backend needs no attached LoRa radio. Enable it with
`"meship": {}`; the AREDN platform also accepts the legacy `arednmesh` alias.
The platform adds the public `AREDN og==` channel if missing. An AREDN-only
channel is an IP/radio routing distinction, **not a geographic “local mesh only” flag**.

## How a message travels

1. **Discover peers.** `platforms/aredn/platform.uc` publishes the Raven-compatible
   service ID `KN6PLV.raven.v1.1` on topic `KN6PLV.raven.v1`. Crow refreshes its
   peer/channel/store/forwarder indexes from `services.published()` when the
   service watcher changes, or on a one-minute timer when the watch API is absent.
   AREDN supplies the service view; Crow does not discover everyone by scanning IPs.
2. **Create a message.** Locally created messages carry an ID, sender, recipient,
   channel `namekey`, `transport: "native"`, payload and application `hop_limit`.
   The default hop budget is 7 unless configured otherwise.
3. **Select destinations.** For an application broadcast, Crow selects advertised
   subscribers to the exact channel identifier, plus applicable channel/wildcard
   text stores. With forwarding permitted it also adds discovered forwarders.
   A known direct recipient instead gets a single target.
4. **Send unicast.** MeshIP sends a JSON datagram to **each selected IP on UDP4404**,
   excluding targets whose ID equals the message's sender. A JSON
   `to: 4294967295` is an application broadcast identifier—not an IPv4 broadcast
   destination and not evidence of a broadcast flood through tunnels.
5. **Receive and process.** MeshIP records the UDP source in `ipaddress`. On a
   non-bridge receiver, native ingress is admitted if a MeshIP forwarder is
   discovered or the source matches the implementation's route-table-20 check.
   This check aims to avoid receiving native messages without a reply path; it
   is not an RF-origin check or a cryptographic sender-identity guarantee.
6. **Deliver before further forwarding.** The router gives accepted messages to
   its applications, then considers retransmission. Thus a zero-hop message can
   be displayed locally even though it cannot be relayed again. Duplicate message
   IDs are suppressed while present in the bounded 128-ID recent cache.

Messages are cleartext on the MeshIP transport. A channel name/key is not an
IP-reachability boundary. An unchanged display name alone also does not prove
that two nodes joined the same `namekey`.

## Why it crosses supernodes

Two independent conditions matter: **application target discovery** and **IP
reachability**. Neither the `AREDN` display label nor radio distance imposes a
regional boundary on an IP datagram.

On an AREDN node with its supernode flag enabled, Crow enables MeshIP bridge mode
and advertises `{meship:{}}` as a forwarding capability. Ordinary Crow senders
can add that discovered forwarder when the message's remaining hop budget allows
it. The forwarder can send to remote subscribers visible in its service view.
The destination's native receive-admission conditions must also be satisfied.

One possible application path is:

```mermaid
flowchart LR
    A["Crow sender A"] -->|"UDP4404; forwarding budget > 0"| S["Crow MeshIP forwarder on supernode A"]
    S -->|"UDP4404 unicast; application hop_limit = 0"| B["Discovered remote Crow receiver B"]
    N["AREDN routed links / tunnels / supernodes"] -. "carry IP packets on either leg" .-> B
```

The second arrow is an end-to-end IP delivery, **not a claim that every network
supernode runs Crow or retransmits the application message**. Crow's bridge
branch sets `hop_limit=0`; the final receiver can display it without re-forwarding
it. A remote site's Crow forwarder can provide the advertised reply-path condition
without being an extra Crow relay for that particular packet.

There is also a simpler case: if a remote subscriber is already visible in the
sender's service view, target selection can choose it directly. The selection
code has no geographic-distance test. Exactly which publications a node sees
is controlled by the installed AREDN service-distribution implementation and
network configuration; these tests deliberately supply synthetic service views
rather than claiming to reproduce that firmware distribution mechanism.

## Crow relay on a supernode: step by step

The relay is the normal Crow process running in **MeshIP bridge mode**, not a
separate relay daemon. Its receive-and-forward sequence is:

1. **Advertise and discover.** Crow detects the AREDN supernode flag, enables
   MeshIP bridge mode, and publishes its forwarding capability. It builds its
   recipient table from the compatible AREDN service publications visible on
   that node. A remote node being IP-reachable is not enough: Crow needs a
   matching advertised subscriber or known direct recipient to select it.
2. **Receive a datagram.** A sender selects the discovered forwarder and sends
   a Crow message to its IP on UDP4404. Crow reads the JSON and records the
   packet's source IP. A pure IP router on the path need not run Crow.
3. **Apply queue policy and deduplication.** Channel/ingress policy and any enabled
   Gatekeeper checks run before queuing. An ID already in the recent 128-ID cache
   is not queued again. This is a bounded duplicate cache, not a durable archive.
4. **Check whether forwarding is allowed.** Applications see the queued message
   first. A message addressed only to this Crow instance or marked encrypted is
   not forwarded. For a message from another node, Crow checks its forwarding
   role and decrements `hop_limit`; a negative result stops retransmission.
5. **Choose the relay path.** A known direct recipient uses its advertised IP.
   Otherwise, a native channel broadcast is eligible for the MeshIP bridge path
   unless it is a Meshtastic preset or the MeshCore public preset. For the
   eligible native path, Crow sets **`hop_limit=0`**.
6. **Fan out to recipients.** The relay sends a separate UDP4404 unicast to each
   advertised subscriber for that channel, excluding the original sender's ID.
   A direct message uses its single known recipient. With the hop budget now
   zero, the send does not append more forwarders as relay targets. A supernode
   that also advertises the channel can still be a subscriber, but it receives
   a zero-hop message, not permission to repeat the relay chain.
7. **Deliver at the far end.** An ordinary remote Crow receiver must pass its
   native receive-admission check. It can display the message, but a further
   forwarding attempt decrements zero to −1 and stops. Network routers still
   carry the UDP packet normally: this application budget is **not IP TTL**.

### Worked native AREDN-channel example

Assume Alice's Crow sees a local Crow forwarder, and that forwarder sees Bob's
channel subscription in another region. Bob's node has the required native
receive-admission/reply-path condition.

| Stage | Crow message ID / sender | Application hop budget | Action |
| --- | --- | --- | --- |
| Alice originates the message | New ID / Alice's Crow ID | Default 7 | Sends to channel peers and the selected forwarder. |
| Crow on supernode A receives it | Same ID / same sender | 7 → 6 → **0** | Checks forwarding eligibility, then unicasts to discovered subscribers such as Bob. |
| AREDN routers/tunnels carry it | Same Crow message | **0** | Forward the IP datagram; their network hops affect IP TTL, not Crow's field. |
| Bob's Crow receives it | Same ID / same sender | **0** | Delivers locally; no onward Crow relay. |

The relay's outgoing **IP source** identifies the sending relay, while the
Crow message's `from` and ID remain those of the message in this native relay
path. Do not mistake the packet source for the original human or RF sender.

Bob's reply is a **new message**, with its own ID and hop budget. It uses Bob's
current peer/forwarder view and a working return route; it is not carried back
by reversing an established session. This is UDP messaging, not a persistent
supernode-to-supernode chat connection or a guarantee of delivery to an offline
recipient. The supernode role disables Crow's text-store configuration.

### What the relay tests prove

The native propagation suite executes these production functions with inert
adapters. Checks **17–22** cover automatic supernode setup, forwarding publication,
remote-subscriber selection, original-sender exclusion and zeroing the hop
budget. Checks **23–25** cover local delivery at the destination, no onward relay,
and suppression of a duplicate. The remaining checks cover discovery, admission,
channel restrictions and cache limits. This validates the application decisions;
it does not establish which peers a particular live AREDN firmware/network will
advertise or trace the actual tunnel path.

## Forwarding boundaries

- **AREDN-only channels:** no forwarding to the Meshtastic/MeshCore backends in
  the native broadcast branch; not a promise of local-region-only IP delivery.
- **Preset channels:** the supernode MeshIP-bridge branch does not export native
  broadcasts on a Meshtastic preset or the MeshCore public preset. Do not turn
  this into an absolute rule for every packet: a known direct-ID route is handled
  earlier than that branch.
- **LoRa ingress:** joined-channel/local-direct filtering and optional Strict
  Gatekeeper run before forwarding. Accepted non-native traffic can be copied
  to discovered IP subscribers with zero hop budget; this path does not add
  unrelated forwarders or relay Meshtastic traffic into MeshCore (or vice versa).
  Remote visibility of a bridge-origin message is therefore not, by itself,
  proof that two distant radio meshes have been bridged together.
- **Role, encryption and hop budget:** non-forwarding roles, encrypted messages,
  or exhausted budgets suppress further forwarding. Local delivery is separate.
- **Supernode setup:** current source removes Meshtastic, MeshCore, text-store
  and message-store configuration, and promotes `client_mute` to `client` when
  MeshIP is enabled. The block does **not** explicitly remove APRS configuration;
  do not interpret the older “all bridges disabled” wording as a verified APRS
  guarantee. No runtime behavior is changed by this documentation update.
- **Deduplication:** recent-ID suppression is finite, not persistent exactly-once
  delivery. UDP delivery can be lost, and a send call is not an end-to-end receipt.

## Reproducible tests

From a Crow source checkout, with Node.js and the OpenWrt **ucode** interpreter:

```sh
node tests/run_aredn_propagation_tests.js --require-native
# Or select an interpreter explicitly:
UCODE=/path/to/ucode node tests/run_aredn_propagation_tests.js --require-native
```

The runner extracts the production function bodies from `meship.uc`, `router.uc`,
`channel.uc`, `node.uc` and `platforms/aredn/platform.uc`, then executes them in
ucode with mocked service discovery, UCI, route lookup and sockets. It does not
replace routing logic with a separately written routing model. All fixture IPs
are documentation addresses, and **no actual sockets, shell commands, RF sends,
service changes or live test messages are used**. `--require-native` fails if
ucode is unavailable; without that flag the normal development runner explicitly
reports a skip. `--emit` prints the inert generated fixture for inspection.

**Result on 2026-12-18: 35/35 native checks passed.** Runtime used:
ucode revision `a2c42eac6369a0bba0315007c7dc7b7130275340`.

| Checks | What they establish |
| --- | --- |
| 1–7 | Compatible discovery topic, UDP4404, subscribers vs forwarders, direct targeting, remote-visible subscribers and service withdrawal. |
| 8–13 | Native receive admission with/without discovered forwarder and route-table match; UDP source recording and rejection. |
| 14–16 | Application broadcast is multiple unicasts; AREDN-only broadcast does not enter LoRa backends. |
| 17–22 | Supernode setup/publication, forwarding to a discovered remote subscriber, original-sender exclusion and zeroed forwarding budget. |
| 23–25 | Receiver delivers a zero-hop message, does not re-forward it, and suppresses its duplicate. |
| 26–30 | Preset-broadcast exclusions, encrypted-message suppression, and the earlier known-direct-ID branch. |
| 31–35 | Joined LoRa ingress is not cross-bridged into another LoRa backend; unrelated forwarders are not added; duplicate cache is bounded. |

Related existing checks:

```sh
node tests/run_aredn_service_watch_tests.js
node tests/run_router_gatekeeper_matrix.js
```

These are **code-level propagation tests**, not a live multi-region acceptance
test. They do not simulate Babel, WireGuard, route convergence, firmware service
replication, RF reception, UDP loss or an actual remote recipient's screen.
The separate MeshChat application's synchronization protocol is not tested here.

## Checking a real deployment without sending a test message

On nodes you administer, distinguish these questions:

| Check | Expected evidence | What it does not prove |
| --- | --- | --- |
| Is Crow listening? | UDP4404 socket owned by the running Crow process. | That any remote peer is reachable. |
| Is the target/forwarder discovered? | Current compatible publication, relevant channel membership and MeshIP-forwarder capability. | That the advertisement is current on every node or that UDP is delivered. |
| Is a route available? | `ip route get PEER_IP` reports next hop/interface. | Entire path, application acceptance, or original message author. |
| Is traffic arriving? | Bounded passive capture shows UDP4404 source/destination/time/interface. | RF origin, first bridge, or a particular chat item without correlation. |
| Is the specific item delivered? | Correlate message ID and timestamp with that receiver's logs/UI. | That every message on the network follows the same route. |

For example, where the standard tools are installed:

```sh
ss -lunp | grep ':4404'
# Replace PEER_IP with a peer from your own current service inventory.
ip route get PEER_IP
# Metadata-only display; do not add payload-dump flags such as -A or -X.
timeout 30 tcpdump -ni any -nn -q -c 20 'udp dst port 4404'
```

A timeout or an empty capture window is not proof that the path never carries
traffic. A source IP identifies the observed packet source, not automatically
the first RF-to-IP bridge or original human sender. `transport: native` is an
application field, not an authenticated route history. IP TTL and Crow
`hop_limit` are different counters; TTL alone, without the starting TTL, does
not give the complete hop count. A packet can keep a unicast IP destination even
when its Crow `to` field is the broadcast ID.

To constrain reach, review the actual discovered-service scope and forwarding
configuration on your own nodes. Merely renaming a channel, setting an AREDN-only
label, or changing LoRa RF range is not a reliable geographic IP restriction.
Do not alter mesh-wide advertisements, routing or firewall rules just to run the
offline tests above.

## Source map

- [`meship.uc`](../meship.uc): bind, unicast send and native receive admission.
- [`platforms/aredn/platform.uc`](../platforms/aredn/platform.uc): `setup`,
  `mergePlatformConfig`, `publish`, `refreshTargets`,
  `getTargetsByIdAndNamekey`, `canAcceptIPAddress`.
- [`router.uc`](../router.uc): `queue`, ingress scope checks, `process`, `queueId`.
- [`channel.uc`](../channel.uc): AREDN-only and radio-preset classification.
- [`node.uc`](../node.uc), [`message.uc`](../message.uc): roles and message defaults.
- [`tests/run_aredn_propagation_tests.js`](../tests/run_aredn_propagation_tests.js)
  and [`tests/aredn_propagation_fixture.uc`](../tests/aredn_propagation_fixture.uc).
