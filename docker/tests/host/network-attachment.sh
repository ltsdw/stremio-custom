# host-side: the stremio container must be attached to docker-tor, stremio-comet only.

CONTAINER_ID="$("${COMPOSE[@]}" ps -q stremio)"

if [[ -z "$CONTAINER_ID" ]]; then
    fail "stremio container is not running"
fi

ACTUAL_NETWORKS="$(
    docker inspect "$CONTAINER_ID" \
        --format '{{range $name, $_ := .NetworkSettings.Networks}}{{println $name}}{{end}}' |
        sed '/^$/d' |
        sort
)"

EXPECTED_NETWORKS="$(
    printf '%s\n' docker-tor stremio-comet | sort
)"

if [[ "$ACTUAL_NETWORKS" != "$EXPECTED_NETWORKS" ]]; then
    echo "expected:" >&2
    printf '%s\n' "$EXPECTED_NETWORKS" >&2
    echo "actual:" >&2
    printf '%s\n' "${ACTUAL_NETWORKS:-<none>}" >&2
    fail "unexpected container network attachment"
fi

echo "** networks: $ACTUAL_NETWORKS"
pass "container network attachment"
