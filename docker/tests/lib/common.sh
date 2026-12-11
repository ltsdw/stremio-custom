# host-side helpers, sourced by smoke-test.sh.
#
# run_container_test depends on COMPOSE, LIB_DIR, NSS_WRAPPER_SCRIPT and
# NETWORK_MODE being set by smoke-test.sh before the first call.

pass() {
    printf '[pass] %s\n' "$1"
}

fail() {
    printf '[fail] %s\n' "$*" >&2
    exit 1
}

section() {
    printf '\n=== %s ===\n' "$1"
}

# feed a container-side test to /bin/sh inside the stremio container.
# the shared helper file is prepended so each test only holds assertions.
run_container_test() {
    local test_file="$1"

    {
        cat "$LIB_DIR/container-common.sh"
        cat "$test_file"
    } | "${COMPOSE[@]}" exec -T \
        -e "NSS_WRAPPER_SCRIPT=$NSS_WRAPPER_SCRIPT" \
        -e "SMOKE_NETWORK_MODE=$NETWORK_MODE" \
        stremio \
        /bin/sh -eu -s
}
