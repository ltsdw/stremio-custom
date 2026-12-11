# in-container: optional network checks selected by SMOKE_NETWORK_MODE.

section "network"

case "${SMOKE_NETWORK_MODE:-none}" in
    none)
        echo "* network tests skipped."
        ;;

    tor)
        command -v curl >/dev/null 2>&1 ||
            fail "curl is required for the Tor connectivity test"

        response="$(
            curl \
                --silent \
                --show-error \
                --fail \
                --connect-timeout 5 \
                --max-time 20 \
                https://check.torproject.org/api/ip
        )" ||
            fail "could not reach the tor check endpoint"

        printf '%s\n' "$response" |
            grep -Eq '"IsTor"[[:space:]]*:[[:space:]]*true' ||
            fail "the endpoint did not report a tor exit connection"

        pass "https connectivity through tor"
        ;;

    blocked)
        command -v curl >/dev/null 2>&1 ||
            fail "curl is required for the fail-closed test"

        if curl \
            --silent \
            --show-error \
            --fail \
            --connect-timeout 5 \
            --max-time 10 \
            https://check.torproject.org/api/ip \
            >/dev/null 2>&1; then

            fail "https connectivity succeeded while tor was expected to be stopped"
        fi

        pass "https egress blocked while tor is unavailable"
        ;;

    *)
        fail "unknown network test mode: ${SMOKE_NETWORK_MODE:-unset}"
        ;;
esac
