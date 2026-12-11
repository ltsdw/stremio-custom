# in-container: kernel security properties of the test process.

section "security properties"

status_value() {
    awk -v key="$1" '$1 == key ":" { print $2; exit }' /proc/self/status
}

cap_eff="$(status_value CapEff)"
no_new_privs="$(status_value NoNewPrivs)"
seccomp="$(status_value Seccomp)"

[ -n "$cap_eff" ] ||
    fail "could not read capeff"

case "$cap_eff" in
    *[!0]*)
        fail "effective capabilities are not empty: $cap_eff"
        ;;
esac

[ "$no_new_privs" = "1" ] ||
    fail "NoNewPrivs is not enabled: ${no_new_privs:-missing}"

[ "$seccomp" = "2" ] ||
    fail "seccomp filter is not active: ${seccomp:-missing}"

printf '    capeff: %s\n' "$cap_eff"
printf '    NoNewPrivs: %s\n' "$no_new_privs"
printf '    seccomp: %s\n' "$seccomp"

pass "container security properties"
