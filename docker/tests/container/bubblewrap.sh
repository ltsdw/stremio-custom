# in-container: bubblewrap must be able to build the namespaces used by the
# dbus proxy and by webkit web processes.

# never leak the temporary nss preload into bubblewrap's private /tmp
unset LD_PRELOAD NSS_WRAPPER_PASSWD NSS_WRAPPER_GROUP

section "bubblewrap"

command -v bwrap >/dev/null 2>&1 ||
    fail "bubblewrap executable not found"

[ -x /usr/bin/true ] ||
    fail "/usr/bin/true not found"

echo "** testing dbus proxy-like namespaces..."

bwrap \
    --unshare-user \
    --unshare-uts \
    --unshare-pid \
    --ro-bind / / \
    --dev /dev \
    --proc /proc \
    --tmpfs /tmp \
    -- /usr/bin/true ||
    fail "dbus proxy-like bubblewrap test failed"

pass "dbus proxy-like namespaces"

echo "** testing webkit web-process-like namespaces..."

bwrap \
    --unshare-user \
    --unshare-uts \
    --unshare-pid \
    --unshare-ipc \
    --unshare-net \
    --ro-bind / / \
    --dev /dev \
    --proc /proc \
    --tmpfs /tmp \
    -- /usr/bin/true ||
    fail "web-process-like bubblewrap test failed"

pass "web-process-like namespaces and mounts"
