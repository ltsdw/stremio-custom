# host-side: the seccomp profile must be well-formed json.

python3 -m json.tool "$ROOT_DIR/docker/security/seccomp-stremio.json" >/dev/null
pass "seccomp json syntax"
