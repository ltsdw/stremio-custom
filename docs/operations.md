# Stremio container stack — operations

## 1. Prerequisites

Before running the project, ensure:

- Docker Engine and the Docker Compose plugin are available.
- The external Docker network `docker-tor` exists.
- The host transparent Tor service is configured.
- The required host Wayland and PulseAudio-compatible socket directories exist and are accessible to the configured supplementary groups.
- The Intel render node exists when using `compose.intel.yaml`.
- `.env`, `.env.runtime`, and `.env.comet` are present and readable.
- `docker/security/seccomp-stremio.json` exists and is valid JSON.

The project CLI checks required environment and Compose files, the seccomp profile, Python 3, and Docker Compose availability.

## 2. Configuration files

| File                                            | Purpose                                                                                            | Git policy                                       |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------- | ------------------------------------------------ |
| `.env`                                          | Compose interpolation, UID/GID, image tag, bind-mount and device paths                             | Ignore; never commit secrets                     |
| `.env.runtime`                                  | Desktop/runtime environment such as `DISPLAY`/`WAYLAND_DISPLAY`, `GDK_BACKEND`, and `GSK_RENDERER` | Ignore; commit only a sanitized example template |
| `.env.comet`                                    | PostgreSQL credentials and Comet admin/configuration passwords                                     | Ignore; never commit secrets                     |
| `compose.yaml`                                  | Main service and network definitions                                                               | Commit                                           |
| `compose.intel.yaml`                            | Intel VA-API overlay                                                                               | Commit                                           |
| `compose.security.yaml`                         | Stremio seccomp/system-path overlay                                                                | Commit                                           |
| `docker/comet-configure/compose.configure.yaml` | Temporary port publication for Comet configuration                                                 | Commit                                           |

The Compose project is configured by `scripts/stremio`, which supplies all three env files and the three normal Compose files explicitly.

### Important Compose variables

- `.env`: `STREMIO_UID`, `STREMIO_GID`, `STREMIO_REF_TAG`, `STREMIO_DATA_DIR`, and host-specific device/socket paths.
- `.env.runtime`: at least one of `DISPLAY` or `WAYLAND_DISPLAY`, plus `GDK_BACKEND` and `GSK_RENDERER`.
- `.env.comet`: `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, `COMET_ADMIN_PASSWORD`, and `COMET_CONFIGURE_PAGE_PASSWORD`.

## 3. CLI commands

Run commands from the project checkout. The script changes to its own project root, so the working directory does not affect Compose path resolution.

```sh
./scripts/stremio help
```

### Lifecycle

```sh
./scripts/stremio launch
./scripts/stremio stop
./scripts/stremio down
```

- `launch`: starts the application stack in the foreground. When Stremio exits, Compose aborts the remaining services. This is the normal interactive session.
- `stop`: stops project containers but preserves containers, networks, and volumes for a later start.
- `down`: removes project containers and project-managed networks. Named volumes are preserved because the command does not use `-v`.

### Images

```sh
./scripts/stremio build
./scripts/stremio pull
```

- `build`: builds the local Stremio image.
- `pull`: pulls the external Comet and PostgreSQL images.

### Diagnostics

```sh
./scripts/stremio ps
./scripts/stremio logs
./scripts/stremio logs comet
./scripts/stremio config
```

- `ps`: show project containers, including stopped ones.
- `logs`: follow logs; optional service names restrict output.
- `config`: validate the Compose model and parse the custom seccomp JSON.

### Tests

```sh
./scripts/stremio test
./scripts/stremio test-tor
./scripts/stremio test-tor-blocked
```

- `test`: host and container checks for Compose, network attachment, identity, security, Bubblewrap and container networking.
- `test-tor`: additionally checks HTTPS connectivity through Tor.
- `test-tor-blocked`: checks that HTTPS connectivity fails when Tor is stopped. Use only when deliberately testing the fail-closed behavior and be ready to restore Tor immediately afterward.

### Execute a command inside a container

```sh
./scripts/stremio exec postgres psql -U comet -d comet
./scripts/stremio exec comet sh
```

### Comet configuration mode

```sh
./scripts/stremio comet-configure
```

This command requires an interactive terminal and refuses to run while the Stremio container is running. It temporarily applies `docker/comet-configure/compose.configure.yaml`, starts PostgreSQL and Comet, and opens or prints:

```text
http://127.0.0.1:18000/configure
```

## 4. Routine operating procedure

1. Run `./scripts/stremio test` after changes to the image, security profile, or networks.
2. Run `./scripts/stremio launch` to start a normal viewing session.
3. Close Stremio to end the stack.
4. Use `ps` and `logs` to diagnose unexpected exits.

## 5. Updating images

1. Back up persistent data before updating Comet or PostgreSQL.
2. Record the currently deployed image tags and digests.
3. Pull the desired external image updates with `./scripts/stremio pull`.
4. Rebuild Stremio with `./scripts/stremio build` when its Dockerfile or build arguments change.
5. Run the configuration and smoke tests.
6. Start the application and verify add-on access, Tor routing, GUI, audio and video playback.

## 6. Related documentation

- [`architecture.md`](architecture.md): services, request paths, networks and persistent mounts.
- [`security.md`](security.md): container security settings, seccomp rationale and known limitations.
- [`backup-restore.md`](backup-restore.md): backup and recovery procedure (to be finalized and tested).
