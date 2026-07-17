# Proton Bridge — ARM64 container (built from source)

This directory builds [Proton Bridge](https://github.com/ProtonMail/proton-bridge)
**v3.25.0** from source into a Docker image for **linux/arm64**, with no
precompiled Proton binaries and no third-party image.

It exists because Proton does not ship an official Linux ARM64 build. The image
compiles the `bridge` binary itself and runs it directly (the auto-updating
`proton-bridge` launcher is never used), so nothing tries to pull an amd64
binary at runtime.

## What gets built

- Build stage: `golang:1.26.2-bookworm` (pinned by arm64 digest), CGO on, with
  `libsecret`, `libfido2`, `libcbor`, `libssl` dev headers. Runs
  `make build-nogui` → produces `bridge` (the app) and `proton-bridge` (the
  launcher, discarded).
- Runtime stage: `debian:bookworm-slim` (pinned by arm64 digest) with `socat`,
  `pass`, `gnupg` and the shared libs. Only the `bridge` binary is kept.

Bridge stores its account/vault via `pass` (GPG). The keychain lives on the
named `protonmail` volume (`/root`), so it survives restarts. The GPG key is
generated without a passphrase so the daemon restarts unattended — security
therefore relies on access control to the Docker volume / host.

## Ports

Bridge listens on `127.0.0.1:1143` (IMAP) and `127.0.0.1:1025` (SMTP), STARTTLS,
with a self-signed certificate. `socat` inside the container forwards `143→1143`
and `25→1025`; docker-compose publishes them on the host **loopback only**:

- IMAP: `127.0.0.1:1143`
- SMTP: `127.0.0.1:1025`

## Usage

```sh
# 1. Build
docker compose -f container/docker-compose.yml build

# 2. Log in once (interactive). Bridge is single-instance, so this is a
#    one-off container, separate from the daemon.
docker compose -f container/docker-compose.yml run --rm -it bridge init
#    then, at the prompt:
#      login   -> Proton address, password, 2FA
#      info    -> note the IMAP username + generated bridge password
#      exit

# 3. Start the daemon (reuses the persisted account)
docker compose -f container/docker-compose.yml up -d
```

The IMAP username and Bridge-generated password from `info` are what IMAP
clients (and the `proton-mail` MCP) use — not your real Proton password.
