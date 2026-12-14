# Stremio container stack — architecture

## 1. Purpose

This project runs the native Stremio Linux desktop client in Docker. The design keeps the application, Comet add-on service, and PostgreSQL in separate containers while routing Stremio and Comet's external traffic through the host's transparent Tor network.

The host remains responsible for the desktop session (Wayland and audio sockets), GPU device access, Docker networking, Tor, and the nftables policy that enforces fail-closed egress.

## 2. Services

### `stremio`

- Image: `local/local-linux:${STREMIO_REF_TAG:-1.3.1}`.
- Built locally from `Dockerfile`, using a Debian Forky slim multi-stage build.
- Runs as the numeric UID/GID supplied by `.env`; the image uses `libnss-wrapper` to provide a runtime passwd/group entry.
- `init: true`; root filesystem read-only; all Linux capabilities dropped; `no-new-privileges` enabled; temporary writable `/tmp`.
- Uses a 512 MiB `/dev/shm` and a PID limit of 512.
- Persistent home is bind-mounted at `/home/stremio`. The Compose default is `./data/stremio` (configured through `STREMIO_DATA_DIR`).
- Wayland and PulseAudio-compatible socket directories are bind-mounted read-only from the host.
- The Intel overlay passes `/dev/dri/renderD128` and sets `LIBVA_DRIVER_NAME=iHD`.
- The entrypoint prepares XDG directories and the synthetic NSS identity, starts `socat` in the background, then starts a private D-Bus session and Stremio.

The local add-on URL used by Stremio is `http://127.0.0.1:18000/...`. Inside the Stremio network namespace, `socat` listens only on IPv4 loopback port 18000 and forwards TCP to `comet:8000`.

### `comet`

- Image: `g0ldyy/comet:latest`.
- Listens on TCP port 8000 inside its container (`FASTAPI_HOST=0.0.0.0`).
- Uses PostgreSQL through `DATABASE_URL`, resolving the database service as `postgres` on the internal `comet-db` network.
- Persistent application data is stored in the named volume `comet_data`, mounted at `/app/data`.
- Depends on PostgreSQL becoming healthy before startup.
- Runs with a read-only root filesystem, dropped capabilities, `no-new-privileges`, a temporary `/tmp`, and an init process.
- Does not publish a host port during normal operation.

The Comet configuration page is exposed temporarily by `docker/comet-configure/compose.configure.yaml`, which binds host `127.0.0.1:18000` to Comet port 8000. The `comet-configure` CLI command applies this override only for configuration mode and recreates Comet without the override when it exits.

### `postgres`

- Image: `postgres:18-alpine`.
- Persistent database cluster is stored in `postgres_data`, mounted at `/var/lib/postgresql/`.
- Health is checked with `pg_isready` using the configured user and database.
- Connected only to the internal `comet-db` network; it is not attached to the Tor network.

## 3. Network topology

```text
                         HOST
              Tor transparent proxy + nftables
                           |
                    docker-tor (external)
                     /             \
                Stremio            Comet
                   \                |
                    \               |
               stremio-comet     comet-db
                (internal)       (internal)
                    \               |
                     \            PostgreSQL
                      \_____________/
                       (no direct link between
                        the two internal bridges)
```

### `docker-tor`

- Existing external Docker network; Compose does not create it.
- Connected to `stremio` and `comet`.
- Uses `gw_priority: 1` for both services so this network supplies their default gateway.
- `use_service_name_alias: false` is set on this network for both services. Internal service discovery is intentionally provided over the dedicated internal network instead.
- The network alone does not guarantee Tor-only egress. The host's transparent Tor setup and nftables firewall enforce the routing and fail-closed policy.

### `stremio-comet`

- Compose-managed bridge network, marked `internal: true`.
- Host bridge interface name: `br-stremiocomet`.
- Connects only Stremio and Comet.
- Provides service-name resolution for `comet` and the private path used by the Stremio-side `socat` forwarder.
- This network is for service-to-service traffic, not Internet egress.

### `comet-db`

- Compose-managed bridge network, marked `internal: true`.
- Host bridge interface name: `br-cometdb`.
- Connects Comet and PostgreSQL.
- Provides the private database connection; PostgreSQL has no attachment to `docker-tor`.

## 4. Request paths

### Stremio add-on traffic

```text
Stremio
  -> http://127.0.0.1:18000/<manifest path>
  -> socat (same network namespace as Stremio)
  -> DNS lookup: comet
  -> Comet:8000 over stremio-comet
```

The loopback URL is used because Stremio Desktop permits the local HTTP add-on exception for loopback addresses. The internal Docker hostname `comet` is the forwarding target, not the URL entered into Stremio.

### Host browser configuration traffic

```text
Host browser
  -> http://127.0.0.1:18000/configure
  -> temporary Docker port publication / docker-proxy path
  -> Comet:8000
```

### Comet database traffic

```text
Comet -> postgres:5432 over comet-db -> PostgreSQL
```

## 5. Persistent data and configuration

| Component  | Host-side data                               | Container destination  | Persistence  |
| ---------- | -------------------------------------------- | ---------------------- | ------------ |
| Stremio    | `${STREMIO_DATA_DIR}`                        | `/home/stremio`        | Bind mount   |
| Comet      | Docker volume `stremio-custom_comet_data`    | `/app/data`            | Named volume |
| PostgreSQL | Docker volume `stremio-custom_postgres_data` | `/var/lib/postgresql/` | Named volume |

The following host files configure the stack and must be protected as secrets where applicable:

- `.env`: Compose interpolation, runtime UID/GID, image tag, and host data/device paths.
- `.env.runtime`: desktop environment and runtime variables (for example display/backend selection).
- `.env.comet`: PostgreSQL credentials and Comet administrator/configuration passwords.

## 6. Compose overlays and security

- `compose.yaml`: services, networks, volumes, base build, environment and common security settings.
- `compose.intel.yaml`: Intel render device and VA-API driver configuration.
- `compose.security.yaml`: custom Stremio seccomp profile and the required `systempaths=unconfined` setting.
- `docker/comet-configure/compose.configure.yaml`: temporary Comet host-port publication.

The detailed rationale and limitations of the container security settings are documented in [`security.md`](security.md).
