#!/usr/bin/env bash
#
# Proton Bridge container entrypoint.
#
# Two modes (Bridge is single-instance, so never run the daemon and a CLI at
# the same time on the same vault):
#
#   init  -> one-off interactive login. Runs `bridge --cli` in the foreground.
#            Type:  login   (enter Proton user + password + 2FA)
#                   info    (note the IMAP username + bridge-generated password)
#                   exit
#            The account + keychain are persisted to the /root volume.
#
#   (none)-> daemon. Ensures the keychain exists, starts the socat forwarders
#            and runs `bridge --noninteractive`, reusing the persisted account.
#
set -euo pipefail

BRIDGE=/protonmail/bridge
export GNUPGHOME="${GNUPGHOME:-/root/.gnupg}"
export PASSWORD_STORE_DIR="${PASSWORD_STORE_DIR:-/root/.password-store}"

log() { echo "[entrypoint] $*" >&2; }

ensure_keyring() {
    mkdir -p "$GNUPGHOME"
    chmod 700 "$GNUPGHOME"

    if ! gpg --list-secret-keys --with-colons 2>/dev/null | grep -q '^sec:'; then
        log "Generating GPG key for pass (no passphrase, unattended restart)…"
        gpg --batch --gen-key /protonmail/gpgparams
    fi

    local fpr
    fpr=$(gpg --list-secret-keys --with-colons | awk -F: '/^fpr:/{print $10; exit}')

    if [ ! -f "$PASSWORD_STORE_DIR/.gpg-id" ]; then
        log "Initialising pass store with key ${fpr}…"
        pass init "$fpr" >/dev/null
    fi
}

start_forwarders() {
    # Bridge binds IMAP on 127.0.0.1:1143 and SMTP on 127.0.0.1:1025 (STARTTLS)
    # and refuses non-loopback clients. Forward the container-facing ports to
    # those loopback listeners so the published ports work.
    log "socat: 143 -> 127.0.0.1:1143 , 25 -> 127.0.0.1:1025"
    socat TCP-LISTEN:143,fork,reuseaddr TCP:127.0.0.1:1143 &
    socat TCP-LISTEN:25,fork,reuseaddr TCP:127.0.0.1:1025 &
}

case "${1:-}" in
    init | cli)
        ensure_keyring
        log "Interactive Bridge CLI. Use: login → info → exit"
        exec "$BRIDGE" --cli
        ;;
    *)
        ensure_keyring
        start_forwarders
        log "Starting Bridge (noninteractive daemon)…"
        exec "$BRIDGE" --noninteractive
        ;;
esac
