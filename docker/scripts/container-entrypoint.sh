#!/bin/sh
set -eu

: "${HOME:=/home/stremio}"

: "${XDG_DATA_HOME:=${HOME}/.local/share}"
: "${XDG_CONFIG_HOME:=${HOME}/.config}"
: "${XDG_CACHE_HOME:=${HOME}/.cache}"
: "${XDG_STATE_HOME:=${HOME}/.local/state}"
: "${XDG_RUNTIME_DIR:=/tmp/xdg-runtime}"

: "${SERVER_PATH:=/opt/stremio/server.js}"

export HOME \
    XDG_DATA_HOME \
    XDG_CONFIG_HOME \
    XDG_CACHE_HOME \
    XDG_STATE_HOME \
    XDG_RUNTIME_DIR \
    SERVER_PATH

if [ ! -x /usr/bin/stremio ]; then
    echo "container-entrypoint: /usr/bin/stremio is missing or not executable" >&2
    exit 127
fi

if [ ! -r "${SERVER_PATH}" ]; then
    echo "container-entrypoint: SERVER_PATH is not readable: ${SERVER_PATH}" >&2
    exit 1
fi

# all writable runtime state goes into the persistent home mount or /tmp
mkdir -p "${HOME}" "${XDG_DATA_HOME}" "${XDG_CONFIG_HOME}" "${XDG_CACHE_HOME}" "${XDG_STATE_HOME}" "${XDG_RUNTIME_DIR}"
chmod 0700 "${XDG_RUNTIME_DIR}"

# dynamic user/group database through nss_wrapper
. /usr/local/lib/stremio/nss-wrapper.sh
setup_nss_wrapper

socat \
    TCP4-LISTEN:18000,bind=127.0.0.1,reuseaddr,fork \
    TCP4:comet:8000 &

# give the app a private session bus. deliberately do not mount the host's
# /run/user/<uid>/bus, so the container cannot talk to the host user session
exec dbus-run-session -- /usr/bin/stremio "$@"
