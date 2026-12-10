# Obsidian Bloom: custom Bazzite image (nvidia-open) with Hyprland + DMS.
# The base kernel, kmods and Secure Boot signing are NEVER modified (EAC v2 / Fortnite).

# Build context: scripts and files, not copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files
COPY plugins /plugins

# ---- Stage 1: build the pinned Hyprland stack from upstream tags ----
# Same base as the final image so the libraries match exactly.
FROM ghcr.io/ublue-os/bazzite-nvidia-open:stable AS hyprbuild
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache/libdnf5 \
    --mount=type=cache,dst=/var/cache/ccache \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build-hyprland.sh

# ---- Stage 2: final image ----
FROM ghcr.io/ublue-os/bazzite-nvidia-open:stable

# Hyprland, its libraries, hyprbars and our plugins, staged under /usr by stage 1
COPY --from=hyprbuild /staging/usr /usr

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build.sh

# Smoke test: fails the build (and so the publish) if Hyprland/plugins/DMS are broken
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/smoke-test.sh

RUN bootc container lint
