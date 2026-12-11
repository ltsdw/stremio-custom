#!/usr/bin/env bash

set -Eeuo pipefail

# smoke test runner. every check lives in its own file:
#
#   host/      sourced on the host, in the order listed below
#   container/ piped to /bin/sh inside the stremio container
#   lib/       shared helpers for each side
#
# this script only parses arguments, wires the files together and reports
# the overall result.

TESTS_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "$TESTS_DIR/../.." && pwd)"
LIB_DIR="$TESTS_DIR/lib"
HOST_DIR="$TESTS_DIR/host"
CONTAINER_DIR="$TESTS_DIR/container"

cd "$ROOT_DIR"

# path inside the container, not on the host
NSS_WRAPPER_SCRIPT="${NSS_WRAPPER_SCRIPT:-/usr/local/lib/stremio/nss-wrapper.sh}"

NETWORK_MODE="none"

usage() {
    cat <<'EOF'
Usage:
    docker/tests/smoke-test.sh
    docker/tests/smoke-test.sh --tor
    docker/tests/smoke-test.sh --tor-blocked

Modes:
    default       run identity, security and bubblewrap tests.
    --tor         also verify https connectivity through tor.
    --tor-blocked verify that https connectivity fails when Tor is stopped.
EOF
}

case "${1:-}" in
    "")
        ;;
    --tor)
        NETWORK_MODE="tor"
        ;;
    --tor-blocked)
        NETWORK_MODE="blocked"
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

if [[ $# -gt 1 ]]; then
    usage >&2
    exit 2
fi

# docker compose configuration

COMPOSE=(
    docker compose
    --env-file .env
    --env-file .env.runtime
    -f compose.yaml
    -f compose.intel.yaml
    -f compose.security.yaml
)

. "$LIB_DIR/common.sh"

# host-side tests

section "host-side validation"

. "$HOST_DIR/seccomp.sh"
. "$HOST_DIR/compose.sh"

section "network attachment"

. "$HOST_DIR/network-attachment.sh"

# container-side tests

section "container-side validation"

for test_name in identity security bubblewrap network; do
    run_container_test "$CONTAINER_DIR/$test_name.sh"
done

echo
echo "smoke tests completed successfully."
