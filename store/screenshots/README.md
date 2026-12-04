# Store screenshots

`1-ready.png` to `4-glance.png` are from the Forerunner 970 simulator.
`devices/` holds one set per screen size, used to check the layout:

| Group | Device | Shots |
|---|---|---|
| round 390 (AMOLED) | fr57042mm | ready, recording, sending, glance |
| round 416 (AMOLED) | fenix843mm | ready, recording, sending, glance |
| 448 x 486 (AMOLED) | venux1 | ready, recording, sending, glance |
| round 454 (AMOLED) | fr970 | ready, recording, sending, glance, error |
| round 466 (AMOLED) | fenix9pro51mm | ready, recording, sending, glance |
| round 260 (MIP) | fenix8solar47mm | ready, recording, sending, glance |
| round 280 (MIP) | enduro3 | ready, recording, sending, glance |

Enduro 3 is no longer in the product list; its screen (280 px, MIP) is the same as
the fenix 8 Solar 51 mm and fenix 9 Pro Solar 51 mm, so its shots still cover them.

The shots are cropped from simulator window captures, so they are slightly soft.
`4-glance.png` moves the glance from the top of the screen, where the simulator
draws it and the round edge cuts the icon, to the middle, where a real Forerunner 970
shows the selected glance; the icon there is the app's own 65 px launcher icon file.
"Saved" in green is where "Connected, ... ms" appears after Test connection.

## Not captured

- The menu (hold UP), on any device: the simulator can't hold a button down
  without taking over the whole screen.

Tip: `bash watch/build.sh --auto --local <device>` records 10 s on launch and then
sends, which gives the recording and sending screens without pressing anything. If
the simulator kept older app settings, use File > Reset All App Data first.

The captures below are how to make or replace them.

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
   switch, use **Settings > Glance Launch Mode**.

Use the Forerunner 970 (454 x 454). One device is enough; the store shows the same
shots for all.
