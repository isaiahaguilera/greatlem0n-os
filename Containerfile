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
FROM ghcr.io/ublue-os/bluefin:stable@sha256:b2230a7880550c5fd8c873484240b1bc45656f19d231659cf10585ee05707b83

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
