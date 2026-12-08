# greatlem0n-os
#
# Build:
#   podman build -t greatlem0n-os:stable .
#
# Inspect (fast - no VM needed):
#   podman run --rm greatlem0n-os:stable rpm -qa | grep <package>
#   podman run --rm greatlem0n-os:stable ls /usr/lib/systemd/system/ | grep <service>
#   podman run --rm -it greatlem0n-os:stable bash
#
# Test (slow - builds VM):
#   just build-qcow2
#   just run-vm-qcow2

# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build /build
COPY custom /custom
COPY system_files /system_files

###############################################################################
# Base Image
###############################################################################
FROM ghcr.io/ublue-os/bluefin:stable@sha256:eb1b6bb2fcacb56f371fc84539e143a178f0654e5320eab9323932650daeb1cd

### /opt
## Some bootable images, like Fedora, have /opt symlinked to /var/opt, in order to
## make it mutable/writable for users. However, some packages write files to this directory,
## thus its contents might be wiped out when bootc deploys an image, making it troublesome for
## some packages. Eg, google-chrome, docker-desktop.
##
## Uncomment the following line if one desires to make /opt immutable and be able to be used
## by the package manager.

# RUN rm /opt && mkdir /opt

### MODIFICATIONS
## make modifications desired in your image and install packages by modifying the build scripts
## the following RUN directive does all the things required to run scripts as recommended.
## Scripts are run in numerical order (10-build.sh, 20-example.sh, etc.)

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh
    
### LINTING
## Verify final image and contents are correct.
RUN bootc container lint
