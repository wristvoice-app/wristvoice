# Security

Please report security problems privately: use **Report a vulnerability** on this
repository's Security tab, not a public issue. You'll get an answer within a week.

What counts: anything that lets someone read, change or delete another person's notes,
get past the receiver's token, or make the watch app send audio somewhere the user
didn't set.

The receiver is meant to run behind a tunnel or reverse proxy on a computer you
control. Keep `RECEIVER_TOKEN` long and random (`openssl rand -hex 16`) and don't share
it; anyone with the token and your server address can send notes to your receiver.
