# Stremio Container Security

## 1. Purpose and Scope

This document describes the security configuration used to run Stremio inside a Docker container.

The goal is to run a desktop application with the minimum practical privileges while preserving the functionality required by GTK, WebKitGTK, Bubblewrap, D-Bus, hardware video decoding, and the host desktop session.

The configuration is designed around the following principles:

- Run Stremio as a non-root user.
- Drop all Linux capabilities.
- Prevent processes from acquiring additional privileges.
- Keep seccomp filtering enabled.
- Permit only the additional kernel operations required by the application's sandbox, subject to the limitations documented below.
- Keep the container root filesystem read-only.
- Restrict network access to the dedicated Tor network and enforce fail-closed behavior at the host firewall level.
- Make runtime identity independent of a fixed UID/GID baked into the image.

This is a practical application-specific security configuration, not a claim that the container is immune to kernel vulnerabilities or application compromise.

## 2. Runtime Identity

### 2.1 Dynamic UID and GID

The container runs Stremio using a UID and GID supplied by Docker Compose.

The image does not require a user with a predetermined UID/GID to exist in `/etc/passwd` or `/etc/group`.

This allows the same image to be reused with different runtime identities without rebuilding it.

### 2.2 NSS Wrapper

The `libnss-wrapper` library provides synthetic passwd and group databases at runtime.

The `nss-wrapper.sh` helper:

1. Reads the process UID, primary GID, and supplementary groups.
2. Generates temporary passwd and group files under `/tmp`.
3. Adds an NSS entry for the runtime user and any missing group IDs.
4. Exports `NSS_WRAPPER_PASSWD`, `NSS_WRAPPER_GROUP`, and `LD_PRELOAD`.
5. Verifies that the current UID and primary GID can be resolved through NSS.

The entrypoint sources this helper before starting the private D-Bus session and Stremio.

NSS Wrapper does not change the process credentials or grant privileges. It only provides user and group information to applications that query NSS.

The generated files are temporary and do not modify the image's `/etc/passwd` or `/etc/group`.

## 3. Linux Process Restrictions

### 3.1 Non-root Execution

Stremio runs under the configured non-root UID/GID.

The application does not need to run as root to access the explicitly configured devices, sockets, and persistent directories.

### 3.2 Linux Capabilities

The container drops all Linux capabilities:

`cap_drop: ALL`

This prevents the application from receiving the normal set of permitted container capabilities.

In particular, the container does not receive `CAP_SYS_ADMIN`.

Some system calls required by Bubblewrap are nevertheless allowed by the custom seccomp profile. Allowing a system call does not itself grant the capabilities or kernel permissions needed to perform the requested operation.

### 3.3 No New Privileges

The container enables:

`no-new-privileges:true`

This sets the `no_new_privs` process attribute and prevents subsequent `execve()` operations from granting additional privileges through mechanisms such as set-user-ID executables or file capabilities.

### 3.4 Read-only Root Filesystem

The container root filesystem is mounted read-only.

Writable application data is stored in explicitly configured persistent or temporary locations, rather than by allowing unrestricted writes to the image filesystem.

`/tmp` is backed by a temporary filesystem.

The persistent Stremio home/data directory is an intentional writable mount.

## 4. Custom Seccomp Profile

### 4.1 Base Profile

`docker/seccomp-stremio.json` is derived from the Docker/Moby default seccomp profile shipped with Docker Engine 29.9.3.

The upstream profile uses an allowlist model. Syscalls not allowed by the profile are denied by its default action.

The custom profile retains the upstream rules and adds application-specific permissions required by Bubblewrap.

The profile was prepared and tested for Linux AMD64.

Upstream base profile:

https://raw.githubusercontent.com/moby/moby/docker-v29.9.3/vendor/github.com/moby/profiles/seccomp/default.json

### 4.2 Why Additional Rules Are Necessary

WebKitGTK uses Bubblewrap to create sandboxed processes.

Bubblewrap relies on Linux namespaces and mount operations to construct an isolated filesystem and process environment.

Docker's default seccomp profile does not permit all of the operations required by this nested sandbox.

The custom rules permit the operations observed during Bubblewrap tracing and subsequent tests.

### 4.3 Additional Syscall Rules

The custom profile adds rules for the following operations:

- `clone`: permits matching calls according to an argument mask.
- `unshare`: permits the tested user-namespace operation.
- `mount`: permits a finite set of observed mount flag combinations.
- `mount_setattr`: restricts the relevant mount attribute flags and structure size.
- `pivot_root`: permits the syscall on AMD64.
- `umount2`: permits the observed `MNT_DETACH` operation.

These rules do not add Linux capabilities.

The kernel still enforces its own namespace, mount, ownership, and capability restrictions.

### 4.4 Important Seccomp Limitations

Seccomp filters inspect syscall numbers and syscall argument values. They cannot dereference pointers to inspect arbitrary data structures or strings in process memory.

Consequently:

- The `mount` rules constrain the flags argument, but cannot inspect the source path, target path, filesystem type, or mount data.
- The `mount_setattr` rule constrains syscall arguments, but cannot inspect the contents of the structure passed through a pointer.
- The `pivot_root` rule does not constrain its path arguments.
- The `umount2` rule restricts the flags argument to the tested detach operation.

The current custom `clone` rule uses `SCMP_CMP_MASKED_EQ` with:

- Mask: `33554560` (`0x02000080`)
- Expected value: `0`

This mask excludes `CLONE_NEWCGROUP` and `CLONE_NEWTIME`.

Other `clone` flags are not restricted by this particular rule. Therefore, it is broader than a policy that explicitly permits only the namespace combinations observed during tracing.

This is a known compatibility trade-off in the current working profile. The rule should be revisited if a stricter least-privilege policy is desired.

The custom rules are AMD64-specific. Do not assume that the profile is portable to other architectures.

### 4.5 Clone3 Behavior

The inherited Docker profile returns `ENOSYS` for `clone3` when the process does not have `CAP_SYS_ADMIN`.

This permits compatible applications and libraries to fall back to the older `clone` syscall.

The custom profile does not disable seccomp or replace the upstream profile with an unconfined policy.

## 5. Docker System Paths

The service uses:

`systempaths=unconfined`

This option is necessary because Bubblewrap needs to construct its own `/proc` filesystem inside its nested mount namespace.

Without this option, the Bubblewrap test fails when attempting to mount `/proc`, returning:

`bwrap: Can't mount proc on /proc: Operation not permitted`

In the installed Docker CLI, this option is handled client-side. It causes the container creation request to use empty `MaskedPaths` and `ReadonlyPaths` lists instead of Docker's default lists.

This removes Docker's default path-level masking and read-only restrictions for selected paths under `/proc` and `/sys`.

Important distinctions:

- This option does not disable seccomp.
- It does not add Linux capabilities.
- It does not enable privileged mode.
- It does not make the container root filesystem writable.
- Filesystem mount flags and other independent access restrictions still apply.

This is an intentional security exception required by the nested Bubblewrap sandbox.

It should not be confused with `seccomp=unconfined`.

## 6. Network Isolation

The Stremio service is attached to the dedicated external Docker network:

`docker-tor`

The network is designed to route application traffic through the host's transparent Tor configuration.

The host firewall enforces the routing policy and prevents direct Internet access when the Tor service is unavailable.

This is an external security boundary: Docker network membership alone does not guarantee Tor-only routing.

The expected behavior is fail-closed:

- With Tor operational, application traffic can reach the Internet through Tor.
- With Tor unavailable, the container must not obtain direct Internet access through the host's normal network connection.

The host firewall and Tor configuration are therefore part of the container's security design and must be maintained and tested separately.

## 7. Desktop Integration

The container receives access to explicitly configured host desktop resources, including the Wayland and audio sockets.

These mounts are intentional exceptions to the container's filesystem isolation.

They allow Stremio to display its graphical interface and communicate with the host audio service.

Access to these sockets should be treated as access to host services, not as an ordinary read-only file mount.

Only the required sockets and devices should be exposed.

## 8. Validation

The configuration has been manually tested with the following results:

- Stremio 1.3.1 starts and displays its graphical interface.
- The runtime UID/GID can be resolved through NSS Wrapper.
- The process has no effective Linux capabilities.
- `NoNewPrivs` is enabled.
- Seccomp remains active.
- Bubblewrap can create the tested user, UTS, PID, IPC, and network namespaces.
- Bubblewrap can construct its nested `/proc` environment when `systempaths=unconfined` is enabled.
- The application starts without disabling seccomp or granting `CAP_SYS_ADMIN`.

Automated regression checks are provided by:

`docker/tests/smoke-test.sh`

The smoke tests validate the current runtime configuration. They do not replace manual GUI, playback, or full network-isolation tests.

## 9. Reference Sources

- Docker/Moby 29.9.3 default seccomp profile:
  https://raw.githubusercontent.com/moby/moby/docker-v29.9.3/vendor/github.com/moby/profiles/seccomp/default.json

- Docker CLI 29.10.1 system-path handling:
  https://github.com/docker/cli/blob/v29.10.1/cli/command/container/opts.go

- Docker seccomp documentation:
  https://docs.docker.com/engine/security/seccomp/

- Docker Engine HostConfig API:
  https://docs.docker.com/reference/api/engine/version/v1.57/schemas/HostConfig/
