# configures a dynamic passwd/group database for the runtime user.
# this script must be sourced by container-entrypoint.sh.

setup_nss_wrapper() {
    uid="$(id -u)"
    gid="$(id -g)"
    user_name="stremio"
    home="${HOME:-/home/stremio}"

    # temporary directory for synthetic nss databases
    nss_dir="$(mktemp -d /tmp/nss-wrapper.XXXXXX)"

    NSS_WRAPPER_PASSWD="${nss_dir}/passwd"
    NSS_WRAPPER_GROUP="${nss_dir}/group"

    # preserve system accounts, excluding conflicting uid/name
    awk -F: -v uid="${uid}" -v name="${user_name}" \
        '$1 != name && $3 != uid' \
        /etc/passwd > "${NSS_WRAPPER_PASSWD}"

    printf '%s:x:%s:%s:Stremio:%s:/bin/sh\n' \
        "${user_name}" "${uid}" "${gid}" "${home}" \
        >> "${NSS_WRAPPER_PASSWD}"

    # preserve existing groups
    awk -F: -v name="${user_name}" \
        '$1 != name' \
        /etc/group > "${NSS_WRAPPER_GROUP}"

    # ensure every docker-assigned group has an nss entry
    for group_id in $(id -G); do
        if ! awk -F: -v gid="${group_id}" \
            '$3 == gid { found=1 } END { exit !found }' \
            "${NSS_WRAPPER_GROUP}"; then

            if [ "${group_id}" = "${gid}" ]; then
                group_name="${user_name}"
            else
                group_name="nss_gid_${group_id}"
            fi

            printf '%s:x:%s:%s\n' \
                "${group_name}" "${group_id}" "${user_name}" \
                >> "${NSS_WRAPPER_GROUP}"
        fi
    done

    # locate the shared library
    NSS_WRAPPER_LIB=""

    for candidate in /usr/lib/*/libnss_wrapper.so /usr/lib/libnss_wrapper.so; do
        if [ -r "${candidate}" ]; then
            NSS_WRAPPER_LIB="${candidate}"
            break
        fi
    done

    if [ -z "${NSS_WRAPPER_LIB}" ]; then
        echo "ERROR: libnss_wrapper.so not found" >&2
        return 1
    fi

    export NSS_WRAPPER_PASSWD
    export NSS_WRAPPER_GROUP

    if [ -n "${LD_PRELOAD:-}" ]; then
        export LD_PRELOAD="${LD_PRELOAD}:${NSS_WRAPPER_LIB}"
    else
        export LD_PRELOAD="${NSS_WRAPPER_LIB}"
    fi

    # validate the generated identity
    if ! getent passwd "${uid}" >/dev/null; then
        echo "ERROR: NSS could not resolve UID ${uid}" >&2
        return 1
    fi

    if ! getent group "${gid}" >/dev/null; then
        echo "ERROR: NSS could not resolve GID ${gid}" >&2
        return 1
    fi

    echo "NSS identity: $(getent passwd "${uid}")"
    echo "NSS primary group: $(getent group "${gid}")"
}
