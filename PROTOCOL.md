# Protocol

The watch sends each note in pieces, oldest note first, one request at a time, and only
while it is not recording. All requests go to the **Server URL** from the app settings
(through the phone's Garmin Connect app), so the URL must be public `https://` with a
valid certificate.

Every request carries:

| Header | Value |
|---|---|
| `Authorization` | `Bearer <token>` (the token from the settings, letters and digits) |
| `X-Utc-Offset` | the watch's offset from UTC in minutes, e.g. `60` |

## `POST /chunk?note=<id>&seq=<n>`

Body: raw bytes (`application/octet-stream`), one piece of an Ogg/Opus stream, 16 kHz
mono, at most 16 KB. `seq` counts from 0.

Answer `200` once the piece is stored. Any other status, or no answer within 10 s, and
the watch keeps the piece and retries after 2, 4, 8 … up to 60 s. A piece can arrive
more than once: keep one copy per `seq`. Answering `{"seq": n}` is optional and helps
the watch ignore late replies.

## `POST /done?note=<id>&count=<n>`

Body: `{}`. All pieces `0 … n-1` have been accepted. Join them in order: the result is
a playable `.ogg` file.

Answer `200` with optional JSON `{"line": "Saved"}`; the watch shows `line` (keep it
short). Answer `409` if pieces are missing. The watch retries `done` up to 5 times
(30 s timeout each), then drops the note from its outbox: by then every piece was
already accepted.

## `GET /ping`

Used by the menu's **Test connection**. Answer `200` when the token is right, `401`
when it isn't.

## Note ids

`<unix seconds>-<random 0–9999>`, e.g. `1796162765-42`. The first part is when the
recording started (UTC); with `X-Utc-Offset` you get local time.
