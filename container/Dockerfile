# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Proton Bridge — ARM64, built entirely from source (no precompiled Proton
# binaries, no third-party image). Target: v3.25.0
# (commit f1f599e97167265cb0d10ad3d169269c324d9cc7).
#
# Base images are pinned by their linux/arm64/v8 image digests for
# reproducibility on this aarch64 host.
# ---------------------------------------------------------------------------

# golang:1.26.2-bookworm (linux/arm64/v8)
FROM golang@sha256:3fc85666d679424f406bbe27d9ffb24df50d5d800380f365c9e7cf6778072a75 AS build

# Version metadata is injected as build args so the build context does not
# need the .git directory (see utils/get_revision.sh). Defaults match v3.25.0.
ARG REVISION=f1f599e971
ARG TAG=v3.25.0

# CGO deps for the Linux build: libsecret (keychain), libfido2 + libcbor
# (FIDO2/U2F), libssl (crypto). build-essential/make/git come with the golang
# image, but install them defensively.
RUN apt-get update && apt-get install --no-install-recommends -y \
        build-essential \
        make \
        pkg-config \
        libsecret-1-dev \
        libfido2-dev \
        libcbor-dev \
        libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build

# Prime the module cache first for faster rebuilds.
COPY go.mod go.sum ./
RUN go mod download

# Then the full source tree (repo root is the build context; .git excluded via
# .dockerignore).
COPY . .

# build-nogui produces two binaries at the repo root:
#   * bridge         — the real app (what we run)
#   * proton-bridge  — the launcher/auto-updater (NOT used at runtime)
# vault-editor is handy for debugging the vault.
RUN make build-nogui REVISION=${REVISION} TAG=${TAG} \
    && make vault-editor \
    && ./bridge --version

# ---------------------------------------------------------------------------
# Runtime
# ---------------------------------------------------------------------------

# debian:bookworm-slim (linux/arm64/v8)
FROM debian@sha256:9b67294679b30e5d6ab257b40594feeb4a4b81f7fcf4131f4decf0d6a212a9b0

# Runtime deps:
#   socat         — forward container ports to Bridge's loopback listeners
#   pass + gnupg  — the keychain backend Bridge auto-selects (no D-Bus needed)
#   libsecret/libfido2/libssl — shared libs the bridge binary links against
#   procps        — pgrep for the healthcheck
RUN apt-get update && apt-get install --no-install-recommends -y \
        socat \
        pass \
        gnupg \
        libsecret-1-0 \
        libfido2-1 \
        libssl3 \
        ca-certificates \
        procps \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /protonmail

# Only the app binary (not the launcher) + vault-editor for debugging.
COPY --from=build /build/bridge        /protonmail/bridge
COPY --from=build /build/vault-editor  /protonmail/vault-editor
COPY container/entrypoint.sh           /protonmail/entrypoint.sh
COPY container/gpgparams               /protonmail/gpgparams

# Defense-in-depth: binaries are read-only. We run `bridge` directly and never
# invoke the launcher, so auto-update is disabled regardless.
RUN chmod +x /protonmail/entrypoint.sh \
    && chmod a-w /protonmail/bridge /protonmail/vault-editor

# IMAP / SMTP (forwarded by socat to Bridge's 127.0.0.1:1143 / :1025).
EXPOSE 143 25

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD pgrep -f '/protonmail/bridge' >/dev/null || exit 1

ENTRYPOINT ["bash", "/protonmail/entrypoint.sh"]
