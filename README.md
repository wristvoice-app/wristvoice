# WristVoice: voice notes from your Garmin to your own server

Press START, talk, press STOP. The note is saved on the watch at once and sent through
your phone to a server **you** choose: a one-file Python receiver, Home Assistant, n8n,
or anything that speaks a three-request [protocol](PROTOCOL.md). Nothing goes to us.

- Works offline: notes wait on the watch (about 45 minutes of room) and send when the
  phone is back.
- Nothing is lost: a piece is deleted from the watch only after your server confirms it.
- Ogg/Opus, 16 kHz mono, about 3.7 KB a second. Sending takes about half as long as the
  note (the phone link carries ~8 KB/s), and starts when you press STOP.
- Recording works only while the app is on screen (a Garmin rule for the microphone).
- Watches with Connect IQ 6.0.3 and a microphone: Forerunner 70/170/570/970, fēnix 8,
  9 and E, Enduro 3/4, Venu 4/X1, vívoactive 6, MARQ Gen 3, D2 Mach 2, Approach S72
  (full list in [store/listing.md](store/listing.md)). Tested on a Forerunner 970.

WristVoice was extracted from the author's personal voice-notes setup and is used daily
on a Forerunner 970.

<!-- TODO: decide whether to say here that WristVoice was built with help from
     Claude (an AI assistant), e.g. "Built with help from Claude." Delete this comment
     either way. -->

## Try it in 10 minutes

1. **Run the receiver** on any computer with Python 3. Make a random token once, then
   start it:
   ```bash
   openssl rand -hex 16 > .token
   RECEIVER_TOKEN=$(cat .token) python3 receiver/receiver.py
   ```
   Notes appear as `.ogg` files in `./notes`, readable only by you. The receiver
   listens on this computer only; the tunnel below is what the watch reaches.
2. **Give it a public https address.** Garmin only talks to `https://` with a valid
   certificate. Quickest, no account:
   ```bash
   cloudflared tunnel --url http://localhost:8787
   ```
   It prints a `https://….trycloudflare.com` address (it changes every run; for a
   lasting one use a named Cloudflare Tunnel or Tailscale Funnel).
3. **Install the app** from the Connect IQ Store, then in the Garmin Connect app open
   its settings: **Server URL** = the https address, **Token** = the same token.
4. On the watch: hold UP → **Test connection** → "Connected". Then START, talk, STOP.

**Docker:** `docker build -t voice-receiver receiver`, then run it as shown at the top
of [receiver/Dockerfile](receiver/Dockerfile).

**Transcripts:** `pip install faster-whisper`, then add `RECEIVER_WHISPER=base` and a
`.txt` appears next to each `.ogg`. **Forward the text** anywhere with
`RECEIVER_FORWARD=https://…` (Home Assistant webhook, n8n, ntfy).

## Troubleshooting

| Watch says | Check |
|---|---|
| Set up | No Server URL yet: Garmin Connect → the app → Settings |
| Token refused | Token differs between the watch settings and `RECEIVER_TOKEN` |
| No connection (-300 / -104) | Phone not connected, or the URL isn't public https |
| Send failed (404) | URL has a path the receiver doesn't serve; use the bare tunnel address |

## Build it yourself

Connect IQ SDK 9.3+, Java 17+, a developer key. `bash watch/build.sh fr970` (any device
id from `watch/manifest.xml`), or `bash watch/build.sh export` for the store package.
The script uses `JAVA_HOME` (or `java` on PATH), the key at `GARMIN_DEV_KEY` (default
`~/garmin_developer_key.der`) and the newest SDK from the SDK Manager (or `CIQ_SDK`).

Receiver test: `python3 receiver/test_receiver.py clip.ogg` with any short Ogg/Opus clip,
for example `ffmpeg -f lavfi -i sine=duration=3 -ac 1 -ar 16000 -c:a libopus clip.ogg`.

## Support

Best effort, through [GitHub issues](https://github.com/wristvoice-app/wristvoice/issues).
There is no guaranteed response time. Security problems: see [SECURITY.md](SECURITY.md).

## Licence

MIT, see [LICENSE](LICENSE).

WristVoice is an independent project. It is not affiliated with, sponsored or endorsed
by Garmin. Garmin, Connect IQ and the watch names are trademarks of Garmin Ltd. or its
subsidiaries.
