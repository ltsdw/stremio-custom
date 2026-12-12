This project builds the native Stremio Linux GTK4/WebKitGTK/libmpv client from the official `Stremio/stremio-linux-shell` source. It keeps host-specific identity, sockets, GPU devices and persistent data outside the image.

## Design

- Image: Debian Forky runtime + native Stremio shell + matching Stremio server script + Node runtime.
- Desktop: only the shared Wayland and PulseAudio-compatible socket directories are bind-mounted.
- GPU: optional Intel VA-API overlay, exposing only the selected render node.
- Hardening: non-root numeric identity, no added capabilities, read-only root filesystem, private `/tmp`, no-new-privileges.
- The container gets a private D-Bus session; the host user's D-Bus session socket is not mounted.

The Stremio Linux shell embeds libmpv for its integrated player. The image also includes the standalone `/usr/bin/mpv` executable.

## 1. Prepare local configuration

```sh
cp .env.example .env
```

```sh
cp .env.runtime.example .env.runtime
```

```sh
cp .env.comet.example .env.comet
```

Edit `.env` and set `STREMIO_GID` to a dedicated primary GID.

Choose/create a dedicated primary group and ensure the selected UID/GID are unused or intentionally assigned to the Stremio service identity.

Create the persistent directory and assign it to the chosen numeric identity. Substitute the actual values from `.env`.

Confirm the shared sockets exist and their directory/socket permissions grant access to the configured supplemental groups.

## 2. Build the Intel-enabled image

```sh
docker compose --progress=plain \
    --env-file .env \
    --env-file .env.runtime \
    --env-file .env.comet \
    -f compose.yaml \
    -f compose.intel.yaml \
    -f compose.security.yaml \
    build stremio
```

## 4. Start the GUI app

```sh
docker compose \
    --env-file .env \
    --env-file .env.runtime \
    --env-file .env.comet \
    -f compose.yaml \
    -f compose.intel.yaml \
    -f compose.security.yaml \
    up
```
