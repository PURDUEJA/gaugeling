# Security

To report a security problem, use **Report a vulnerability** on this repository's **Security** tab. That keeps it private until it's fixed. Please don't open a public issue for it.

Only the latest release gets fixes.

## What the app can access

- It reads usage, temperature, battery and network counters from macOS. It never writes to the hardware.
- It makes no internet connections and collects nothing. Network speed comes from counters macOS already keeps.
- It needs no admin password and asks for no permissions.
- Your settings are stored only on your Mac.
- It isn't sandboxed, because macOS doesn't let sandboxed apps read the temperature sensors.

Releases are built by GitHub from the public source, using [this workflow](.github/workflows/build.yml).
