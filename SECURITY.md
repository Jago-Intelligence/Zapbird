# Reporting a vulnerability

Please do not open a public issue for a security problem.

Use GitHub's private reporting: on this repository open **Security**, then
**Report a vulnerability**. Say what you found, how to reproduce it, and which
version (`zapbird --version`, and the runner's build id under Settings,
Diagnostics) it affects.

The parts that matter most:

- pairing a phone with a computer (the QR code, the link, the TLS pin);
- the signed SDK index and the SDK archives the CLI downloads;
- anything that runs code on the computer or the phone on behalf of a project.

`docs/security/review.md` describes what has been reviewed and its limits.
