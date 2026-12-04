# Store screenshots

Not captured yet: the simulator's save dialog can't be driven without taking over
the whole screen. Capture these by hand.

## Setup

```bash
bash watch/build.sh --local fr970
"$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)/bin/connectiq" &
"$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)/bin/monkeydo" watch/bin/voice-fr970.prg fr970
```

For a connected look, also run the receiver locally with the same dev token
that `--local` writes into the app: `RECEIVER_TOKEN=devtoken00000000 python3 receiver/receiver.py`.

In the simulator, save each one with **File > Save Screen Capture** into this folder.

## The shots

1. `1-ready.png`: the main screen, idle. It should say "Ready", "Room for ~... min"
   and, after **hold UP > Test connection**, "Connected, ... ms".
2. `2-recording.png`: press START and wait about 10 seconds, so the red dot and a
   timer such as 0:10 show with "STOP to save". The simulator uses the Mac's
   microphone; allow it if macOS asks.
3. `3-sending.png` (optional): right after STOP, while it says "Sending 1 note...".
4. `4-glance.png`: the glance. The simulator may open the app in glance mode; to
   switch, use **Settings > Glance Launch Mode**. Fix the cut-off glance text
   first, see below.

Use the Forerunner 970 (454 x 454). One device is enough; the store shows the same
shots for all.

## Known issue to fix before capturing the glance

On the Forerunner 970 simulator the glance text is cut off at the right edge:
"WRISTVOICE" and "START to open" do not fit. `VoiceGlanceView` in
`watch/source/VoiceApp.mc` draws them with `FONT_GLANCE` after the icon without
checking the glance width.
