# syntax=docker/dockerfile:1.8

# native Stremio Linux shell image.
# host-specific UID/GID, wayland/pulse sockets and gpu devices are supplied at runtime

FROM debian:forky-slim AS build_stage
ARG STREMIO_REF_TAG=v1.3.1
ARG TARGETARCH

ENV RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH=${CARGO_HOME}/bin:${PATH} \
    STREMIO_BIN_PATH=/opt/stremio/stremio \
    SERVER_PATH=/opt/stremio/server.js \
    GSETTINGS_SCHEMA_DIR=/opt/stremio/schemas \
    GETTEXT_DIR=/opt/stremio/locales

RUN apt-get update \
    &&  apt-get install -y --no-install-recommends \
        build-essential \
        pkg-config \
        git \
        ca-certificates \
        curl \
        rustup \
        libgtk-4-dev \
        libadwaita-1-dev \
        libwebkitgtk-6.0-dev \
        libmpv-dev \
        libepoxy-dev \
        gettext \
        nodejs \
        xz-utils \
 && rm -rf /var/lib/apt/lists/*

# follow the architecture-specific node versions and checksums used by the
# upstream stremio flatpak manifest.
# only the node runtime binary is needed.
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) \
        NODE_VERSION=22.15.0; \
        NODE_ARCH=x64; \
        NODE_SHA256=dafe2e8f82cb97de1bd10db9e2ec4c07bbf53389b0799b1e095a918951e78fd4; \
        ;; \
      arm64) \
        NODE_VERSION=22.23.1; \
        NODE_ARCH=arm64; \
        NODE_SHA256=0294e8b915ab75f92c7513d2fcb830ae06e10684e6c603e99a87dbf8835389c1; \
        ;; \
      *) echo "unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    NODE_ARCHIVE="node-v${NODE_VERSION}-linux-${NODE_ARCH}.tar.xz"; \
    curl --fail --silent --show-error --location \
      "https://nodejs.org/dist/v${NODE_VERSION}/${NODE_ARCHIVE}" \
      --output "/tmp/${NODE_ARCHIVE}"; \
    echo "${NODE_SHA256}  /tmp/${NODE_ARCHIVE}" | sha256sum --check -; \
    mkdir -p /opt/node; \
    tar -xJf "/tmp/${NODE_ARCHIVE}" --strip-components=1 \
      -C /opt/node "node-v${NODE_VERSION}-linux-${NODE_ARCH}/bin/node"; \
    test -x "/opt/node/bin/node"; \
    rm -f "/tmp/${NODE_ARCHIVE}"

RUN git clone --depth 1 --branch "${STREMIO_REF_TAG}" --recurse-submodules \
    https://github.com/Stremio/stremio-linux-shell.git /src
WORKDIR /src

# update the rust toochail before starting build
RUN rustup toolchain install stable \
    && rustup default stable \
    && rustc --version \
    && cargo --version

# build.rs consumes SERVER_PATH, GSETTINGS_SCHEMA_DIR and GETTEXT_DIR at build time
RUN mkdir -p /opt/stremio \
    && cargo build --release --locked \
    && test -x target/release/stremio-linux-shell \
    && test -s "${SERVER_PATH}" \
    && test -s "${SERVER_PATH%.*}.version" \
    && test -s "${GSETTINGS_SCHEMA_DIR}/gschemas.compiled" \
    && test -s "${GSETTINGS_SCHEMA_DIR}/com.stremio.Stremio.gschema.xml"

FROM debian:forky-slim AS runtime_stage

ARG ENABLE_INTEL_VAAPI=0

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    HOME=/home/stremio \
    XDG_DATA_HOME=/home/stremio/.local/share \
    XDG_CONFIG_HOME=/home/stremio/.config \
    XDG_CACHE_HOME=/home/stremio/.cache \
    XDG_STATE_HOME=/home/stremio/.local/state \
    XDG_RUNTIME_DIR=/tmp/xdg-runtime \
    SERVER_PATH=/opt/stremio/server.js

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        adwaita-icon-theme \
        ca-certificates \
        curl \
        dbus-daemon \
        libnss-wrapper \
        ffmpeg \
        fonts-dejavu-core \
        gstreamer1.0-gl \
        gstreamer1.0-libav \
        gstreamer1.0-plugins-bad \
        gstreamer1.0-plugins-base \
        gstreamer1.0-plugins-good \
        gstreamer1.0-plugins-ugly \
        hicolor-icon-theme \
        libadwaita-1-0 \
        libatomic1 \
        libepoxy0 \
        libgbm1 \
        libglib2.0-0t64 \
        libglib2.0-bin \
        libgtk-4-1 \
        libmpv2 \
        mpv \
        libstdc++6 \
        libva-drm2 \
        libva-wayland2 \
        libva2 \
        libvulkan1 \
        libwebkitgtk-6.0-4 \
        zlib1g \
        socat \
        fonts-noto-color-emoji \
    && if [ "${ENABLE_INTEL_VAAPI}" = "1" ]; then \
         apt-get install -y --no-install-recommends intel-media-va-driver; \
       fi \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p \
        /opt/stremio \
        /usr/share/doc/stremio \
        /usr/local/lib/stremio \
        /etc/stremio/mpv \
    && chmod 755 \
        /opt/stremio \
        /usr/share/doc/stremio \
        /usr/local/lib/stremio \
        /etc/stremio \
        /etc/stremio/mpv

COPY --from=build_stage --chmod=0755 /opt/node/bin/node /usr/local/bin/node
COPY --from=build_stage --chmod=0755 /src/target/release/stremio-linux-shell /usr/bin/stremio
COPY --from=build_stage /opt/stremio/server.js /opt/stremio/server.js
COPY --from=build_stage /opt/stremio/schemas/com.stremio.Stremio.gschema.xml /usr/share/glib-2.0/schemas/
COPY --from=build_stage /opt/stremio/locales/ /usr/share/locale/
COPY --from=build_stage /src/LICENSE /usr/share/doc/stremio/LICENSE
COPY --chmod=0755 docker/scripts/container-entrypoint.sh /usr/local/bin/container-entrypoint
COPY --chmod=0644 docker/scripts/nss-wrapper.sh /usr/local/lib/stremio/nss-wrapper.sh

# the image itself does not select a UID/GID.
# compose supplies the runtime identity.
RUN mkdir -p /home/stremio \
    && chmod 0755 /home/stremio \
    && glib-compile-schemas /usr/share/glib-2.0/schemas

ENTRYPOINT ["/usr/local/bin/container-entrypoint"]
