# Security review: pairing, TLS pin, secret scan

Reviewed against the code in this repository. Each item says what was found and what was done.

## Pairing

| Finding | Action |
| --- | --- |
| The QR secret worked once for five minutes. Closing and reopening the runner needed a new QR. | The QR and link now work for 24 hours (`--qr-hours 1-24`) and repeatedly, until the server stops or a new QR is made (`p`). `--single-use-qr` restores one use. |
| A reusable QR is a 24 hour password for the dev server. | Kept deliberately. It is printed only on the developer's screen, holds 256 bits, is checked in constant time, and every pairing prints `A phone connected from <ip>`. A new session replaces the old one, so a second device is visible as the first one being dropped. |
| Rate limit counted every attempt, so five rejoins in a minute locked out the owner. | Only wrong guesses count (5 per minute). |
| A QR could outlive the TLS certificate. | The certificate lasts 3 days and the QR is capped an hour short of that. |
| Sessions: 15 minutes, renewable to 12 hours, memory only. | No change. `rotate()` and `clear()` end them. |
| Typing an address instead of scanning (`/v1/connect`). | No change. It needs the person to compare a 6 digit code derived from the certificate the phone saw and type `y`; at most a few requests wait at a time. |

Residual risk: someone who sees the QR or link during its 24 hours, on the same network, can pair. Use `--qr-hours 1`, `--single-use-qr`, or type `p` after you pair on a shared network.

## TLS pin

* Each run makes a new EC P-256 root and server certificate with a SAN for the LAN address; the keys exist only in a private temporary folder that is deleted after loading.
* The phone trusts only that root (`withTrustedRoots: false`, TLS 1.2 minimum), and it comes from the QR, so it cannot be swapped by a network attacker.
* The server binds one local address and refuses non-local hosts.
* Residual risk: the QR is the trust anchor. An attacker who replaces the QR (physical or screen access) wins. This is the usual limit of QR pairing.

## Secret scan

* Looks in `lib/`, `assets/` and root files such as `.env`, and in `--dart-define` values, for server-side keys (Stripe secret, AWS, GitHub, Slack, SendGrid, OpenAI/Anthropic, private keys, service accounts, Supabase `service_role`). Public keys (Stripe publishable, Google Maps, Sentry DSN, Firebase API key) are not flagged.
* It works on the look of a value. A secret in an unusual form is not found. It is a safety net, not a guarantee.
* `--dart-define` values are compiled into the bytecode and sent to the phone. Use only keys that are safe in an app, or `--allow-secrets` knowingly.

## Reports and crashes

* The runner contains no crash reporting service of its own and sends nothing to a third party. Project output and errors go only to the developer's computer over the pinned connection.
* New: keys, tokens, bearer headers, JWTs, private keys and `key=value` secrets are hidden (`SecretRedactor`) in every log batch, on the phone before it is sent and again when the computer reads it.
* Limit: a secret in an unusual shape, or split across two 900 character lines, may not be matched.
* Packages a project bundles (Sentry, Crashlytics) are the project's own choice and send what the project configures.
