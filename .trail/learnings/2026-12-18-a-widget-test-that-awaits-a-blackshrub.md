---
title: A widget test that awaits a top-level future from an earlier test never resumes
author: Blackshrub
date: 2026-12-18
branch: feat/0414-speaker-guest
id: l-c6dd244b
scope: repo
status: active
src: agent
touches:
  - api/README.md
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/convert.rs
  - api/src/lib.rs
  - api/src/pb.rs
  - api/src/rundown.rs
  - api/src/server.rs
  - apps/myplan/e2e/service.spec.ts
  - apps/myplan/src/components/icons.ts
  - apps/myplan/src/features/rundowns/card-field.tsx
---

## Watch out
- A top-level `final Future` (here `previewTexturesAvailable` in the Live previews) completes inside the fake zone of the first testWidgets that reads it. Dart schedules the listeners of a completed future in the zone where it was created. A later testWidgets in the same file that awaits it therefore waits on a dead zone's microtask queue: the test sits idle (no CPU) until the runner gives up after minutes, with "did not complete".
- Alone, the same test passes. That is the sign.
- coturn closes the whole allocation, not only the permission, when it cannot send to a peer ("udp send: Network is
  unreachable"). Deny private, loopback, link-local and CGNAT peers, or a booth's LAN candidate kills the relay.
- str0m turns a queued keyframe request into RTCP only on Input::Timeout. Feed a timeout whenever the deadline is
  due, or nothing goes out while media keeps arriving.
- A lab NAT that accepts unsolicited packets is harsher than a real router: the first check holds the port, the other
  side's mapping loses port preservation, and direct P2P falls back to the relay. Drop unsolicited inbound on the
  lab router's WAN.
- An offer built while the network is down reaches a booth behind a filtering NAT never: the booth sends no check
  and the laptop's checks are filtered. Before the fix a 30 s outage took 18 s to recover; after it 1-3 s.

In the code: core/src/laptop.rs (public_address, binding_reply, Input::Timeout), gateway/laptop.js (connect: bare,
s.offline, AbortSignal.timeout(7000)), gateway/laptop.py (turn credentials), gateway/turn.sh (denied-peer-ip),
gateway/deploy.sh (runs turn.sh).
- On a network that lets only HTTPS out, the TLS relay is the page's only candidate and its UDP allocations never finish, so the page waits up to 3 s for a relay candidate (gateway/laptop.js gathered()).

In the code: gateway/laptop.py Laptop.servers and turn(), gateway/turn.sh (MP_TURN2_*), core/src/laptop.rs Turn::servers, gateway/laptop.js gathered().
- Never rewrite app_en.arb or app_id.arb with json.dump(indent=...). The committed EN file mixes one-line and multi-line metadata, so the whole file gets reformatted. Replace the entry lines as strings.
- In tests, find buttons with tipNamed(tooltip, name), not with exact tooltip equality. The full tooltip changes whenever the copy improves.
- In Indonesian, the STE check counts a capitalised word after a comma as an instruction. Use me- verb forms ("Membuka menu ...").
- The phrasal-verb rule also catches a split particle ("brings it back"). Use "restores" or "returns" instead.

In the code: core/src/help/tests.rs every_tooltip_follows_the_writing_rules, core/src/help/ste.rs phrasal(), ui/lib/design/widgets.dart MpButton, ui/test/tooltip_test.dart (every MpButton has a tooltip), ui/test/support.dart tipNamed, docs/ui/copy.md#tooltips.

## Decided
- Keep the laptop preview check inside the one existing test that awaits `Previews.start()`, with a comment, instead of changing the production future for a test artifact. ShowScreen calls `start()` without awaiting it, so other widget tests do not hang: after the first test in a file their previews just never start.

In the code: ui/test/previews_test.dart ("Live restores the three monitors ... adds a connected laptop"), ui/lib/show/previews.dart `previewTexturesAvailable`.
- The guest laptop sends straight to the booth PC over the church network (WebRTC, the booth answers ICE-lite with str0m). The gateway carries only the offer and the answer. Owner, 18 Dec: "model seperti anycast ... P2P agar throughput besar dan latency kecil".
- No TURN relay yet, although the owner allowed one. str0m has no TURN client, and a relay would carry 8 to 12 Mbit/s twice through the church's internet line. Build it only if the hand-run booth test shows the guest Wi-Fi cannot reach the booth PC.
- The operator sees the laptop's picture on its Live card before air: Live asks the core for one more preview, the laptop card drawn offscreen as Next (480x270, 15 fps), and only while the laptop is connected.
- The guest page does not retry by itself when another laptop is connected. The gateway allows 12 offers per 10 minutes per IP, and every guest at the church shares one public IP.
- The operator app clears the Stage message when the laptop connects, but only a message that holds both the code and the page's host. It never shows the code on Stage by itself: that stays the operator's choice.
- The guest page tells the speaker whether the hall sees the laptop. The booth sends "on" or "off" on a WebRTC data channel named "air" that the page opens before its offer, so it needs no new gateway message or protocol field. Until the first message the page claims neither. The two independent reviews ranked "a speaker reading email could go on air without knowing it" first.
- Watch out: the gateway reads laptop.html and laptop.js once at start. Restart a local gateway after editing the page, or the browser gets the old one.

In the code: core/src/laptop.rs (receive: ChannelOpen "air", set_on_air from the frame loop in core/src/bin/mypresenter.rs), gateway/laptop.js (createDataChannel('air')), gateway/laptop.py (spend "laptop-offer:"+ip, 12, 600), ui/lib/show/previews.dart `_laptop`, ui/lib/state/show.dart onTelemetry (stage code), research/guest-laptop/README.md for the measurements.
- Only the laptop's page uses TURN. The booth runs full ICE as the controlled agent and adds its public address
  (one STUN Binding request to the TURN server) to the answer. Chrome makes TURN permissions per IP only for
  candidates it knows, so that address must be in the answer; the booth's later ports on the same IP then pass.
- myPresenter's own coturn runs on our server, port 3480, with relay ports 41000-41999. Port 3478 there and all of
  The second address, ports 443 and 3478 belong to FaithFlow's TURN server.
- The page never sends an offer that has only mDNS host candidates right after a failed request: the network is
  still away. It waits a second and gathers again.
- A guest laptop gets a login for two TURN servers: ours (our server, port 3480,) first, and FaithFlow's coturn as the spare, which adds TLS on port 443 for networks that let only HTTPS out. The owner asked to "combine with FaithFlow's TURN" for 443 on 18 Dec 2026.
- FaithFlow's configuration is not changed. gateway/turn.sh reads its static-auth-secret from the running container (docker inspect faithflow-coturn, COTURN_CONFIG) and writes MP_TURN2_SECRET; it is never printed. If FaithFlow changes TURN_SECRET, run turn.sh again and restart mypresenter-web.
- No certificate reissue was needed: FaithFlow's certificate (CN api.flow.gkbj.org) already names turn.flow.gkbj.org, the second address. The edge nft table edge_specialist_ingress forwards .99:443 to coturn's TLS port 15349 and .99:3478 to 3478.
- The booth asks each turn: UDP URL in order for its public address, so it still finds it when our server is down. Without that address the page's relay has no permission for the booth and the relay path fails.
- The owner asked on 18 Dec 2026 that every button, above all short or icon-only ones, explain what happens before the operator clicks. Tooltips read "Name (key). What happens. How to undo it, or that it cannot be undone."
- Only the sentences after the name must pass ASD-STE100. The name sentence is the UI name and is not checked. A core test runs the same checker that the guide uses over every *Tip string in both languages.
- Undo claims must be true. They were checked against the Live undo in the core and the editor drafts. Stopping audio and undoing restarts the track from the start. Discard in the preset editor cannot be undone, so its tooltip says so.
- Row buttons keep the row in the name ("Move up · {name}.") so that a screen reader and the tests can tell the rows apart.
- When a button has no label, its accessible name is the first sentence of the tooltip, without the key.

## Tried and ruled out
- A TURN client in the booth (turn-client-proto). str0m 0.26's controlled agent sends on its highest-priority pair
  and ignores Chrome's renomination, so with relays on both sides the two ends used different pairs.
- Checking the network with the code lookup GET: it is limited to 30 per 10 minutes per IP.
- Our own coturn on 443: angie holds .101:443, FaithFlow holds .99:443, and this /29 has no spare public address.
- Testing .99:443 from this server itself: local traffic skips the prerouting DNAT and reaches angie. Test from a network namespace with a veth to the host instead (scratch lab ff443.sh).
