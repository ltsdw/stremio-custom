# in-container: nss resolves the container user and its groups.

section "runtime identity"

: "${NSS_WRAPPER_SCRIPT:?NSS_WRAPPER_SCRIPT is not set}"

[ -r "$NSS_WRAPPER_SCRIPT" ] ||
    fail "nss wrapper script not found: $NSS_WRAPPER_SCRIPT"

. "$NSS_WRAPPER_SCRIPT"

command -v setup_nss_wrapper >/dev/null 2>&1 ||
    fail "setup_nss_wrapper function not found"

setup_nss_wrapper ||
    fail "nss wrapper initialization failed"

uid="$(id -u)"
gid="$(id -g)"

[ "$uid" -ne 0 ] ||
    fail "container process is running as root"

passwd_entry="$(getent passwd "$uid")" ||
    fail "nss cannot resolve uid $uid"

username="$(printf '%s\n' "$passwd_entry" | cut -d: -f1)"

[ "$username" = "stremio" ] ||
    fail "unexpected username: $username"

getent group "$gid" >/dev/null ||
    fail "nss cannot resolve primary GID $gid"

for group_id in $(id -G); do
    getent group "$group_id" >/dev/null ||
        fail "nss cannot resolve supplementary GID $group_id"
done

printf '    user: %s\n' "$passwd_entry"
printf '    groups: %s\n' "$(id -G)"

pass "runtime identity and nss"
