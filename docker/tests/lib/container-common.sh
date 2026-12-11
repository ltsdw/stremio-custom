# helpers shared by the container-side tests.
#
# smoke-test.sh prepends this file to each test under container/ and feeds
# the result to /bin/sh inside the stremio container, so this file must stay
# posix sh compatible.

fail() {
    printf '[fail] %s\n' "$*" >&2
    exit 1
}

pass() {
    printf '[pass] %s\n' "$1"
}

section() {
    printf '\n= %s =\n' "$1"
}
