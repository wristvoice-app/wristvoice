# Connect IQ Store listing

Text to paste into the store form at upload. The description below is plain text
(the store shows it without formatting), so it uses no Markdown inside the block.

## App name

WristVoice

## Category

Watch app

## Description

```text
Voice notes from your wrist to your own server. Press START, talk, press STOP.

BEFORE YOU INSTALL, YOU NEED:
- Your own server reachable at a public https:// address. This can be the free
  WristVoice receiver (a one-file Python program), Home Assistant, n8n, or anything
  else that implements the WristVoice protocol (three simple HTTP requests). The app
  does nothing useful without one.
- The Garmin Connect app on your phone. Notes travel from the watch through it to
  your server, and you enter the server address and token in its app settings.

LIMITS:
- Recording only works while the app is on screen. If you leave the app, the
  recording stops (a Garmin rule for the microphone). What was recorded so far is kept.
- About 45 minutes of audio fit on the watch while they wait to be sent.

HOW IT WORKS:
- Each note is saved on the watch as you speak (Ogg/Opus, 16 kHz mono).
- When the phone is connected, the note is sent in small pieces. A piece is deleted
  from the watch only after your server confirms it, so nothing is lost if the phone
  is out of range: notes wait and send later.
- Hold UP for the menu: test the connection, or start recording as soon as the app
  opens.

SUPPORTED WATCHES:
Approach S72 (43 and 47 mm), D2 Mach 2, D2 Mach 2 Pro, D2 Air X15, Enduro 3,
Enduro 4, fenix 8 (43, 47 and 51 mm, Solar, Pro, MicroLED), fenix 9 (43, 47 and
51 mm, Pro, Pro Solar), fenix E, Forerunner 70, Forerunner 170, Forerunner 170 Music,
Forerunner 570 (42 and 47 mm), Forerunner 970, MARQ (Gen 3), quatix 8, quatix 8 Pro,
tactix 8, Venu 4 (41 and 45 mm), Venu X1, vivoactive 6.

FREE AND OPEN SOURCE:
Free, MIT licence, source code and setup guide at
https://github.com/wristvoice-app/wristvoice
No data goes to the developer. Recordings go only to the server you set.

Privacy policy: https://github.com/wristvoice-app/wristvoice/blob/main/PRIVACY.md

SUPPORT:
Best effort, through GitHub issues:
https://github.com/wristvoice-app/wristvoice/issues
There is no guaranteed response time.

WristVoice is an independent project, not affiliated with or endorsed by Garmin.
```

## Links for the form

- Privacy policy: https://github.com/wristvoice-app/wristvoice/blob/main/PRIVACY.md
- Support / website: https://github.com/wristvoice-app/wristvoice/issues

## Images

- App icon: `store/icon-500-glass.png` (500 x 500)
- Hero image: `store/hero-1440x720-glass.png` (1440 x 720)
- Screenshots: `store/screenshots/` (see the README there if it is empty)

## Notes for whoever uploads

- The device names above come from the Connect IQ SDK 9.3 device files for the 30
  products in `watch/manifest.xml`. If the manifest changes, update this list.
- Only the Forerunner 970 has been tested on a real watch. The others are listed
  because their device API includes the microphone module (Toybox.Audio.Capture).
