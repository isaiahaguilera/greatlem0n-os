export image_name := env("IMAGE_NAME", "greatlem0n-os")
export default_tag := env("DEFAULT_TAG", "stable")
export bib_image := env("BIB_IMAGE", "quay.io/centos-bootc/bootc-image-builder:latest@sha256:705513cdf429c3c02828b213a40ae37990499dcd95870ba70a64c505b2a43e5d")

alias build-vm := build-qcow2
alias rebuild-vm := rebuild-qcow2
alias run-vm := run-vm-qcow2

[private]
default:
    @just --list

# Check the formatting of the Justfile and every .just file; fails if any is wrong
[group('Just')]
check:
    #!/usr/bin/env bash
    set -euo pipefail
    mapfile -d '' files < <(git ls-files -z --cached --others --exclude-standard '*.just')
    failed=0
    for file in Justfile "${files[@]}"; do
        echo "Checking syntax: $file"
        just --unstable --fmt --check -f "$file" || failed=1
    done
    exit "$failed"

# Fix the formatting of the Justfile and every .just file
[group('Just')]
fix:
    #!/usr/bin/env bash
    set -euo pipefail
    mapfile -d '' files < <(git ls-files -z --cached --others --exclude-standard '*.just')
    failed=0
    for file in Justfile "${files[@]}"; do
        echo "Fixing syntax: $file"
        just --unstable --fmt -f "$file" || failed=1
    done
    exit "$failed"

# sudoif bash function
[group('Utility')]
[private]
sudoif command *args:
    #!/usr/bin/bash
    function sudoif(){
        if [[ "${UID}" -eq 0 ]]; then
            "$@"
        elif [[ "$(command -v sudo)" && -n "${SSH_ASKPASS:-}" ]] && [[ -n "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" ]]; then
            /usr/bin/sudo --askpass "$@" || exit 1
        elif [[ "$(command -v sudo)" ]]; then
            /usr/bin/sudo "$@" || exit 1
        else
            exit 1
        fi
    }
    sudoif {{ command }} {{ args }}

# Build the image from Containerfile (vanilla Silverblue 45) as
# ${target_image}:${tag}, by default greatlem0n-os:stable (podman stores it as
# localhost/greatlem0n-os:stable). _rebuild-bib calls this with its own
# image and tag before building a disk image.
# After a successful build, the image the tag pointed to before is removed:
# each build otherwise leaves a ~10 GB untagged copy behind (134 GB by CI
# chunk 4). Layers the new build reuses stay, so the build cache keeps working.
#
# Examples: `just build` builds greatlem0n-os:stable;
# `just build localhost/test dev` builds localhost/test:dev.
build $target_image=image_name $tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    image="${target_image}:${tag}"
    old="$(podman image inspect "$image" 2>/dev/null | jq -r '.[0].Id // empty' || true)"
    podman build --pull=newer -f Containerfile -t "$image" .
    new="$(podman image inspect "$image" | jq -r '.[0].Id')"
    if [[ -n "$old" && "$old" != "$new" ]]; then
        podman rmi "$old" >/dev/null 2>&1 && echo "Removed the previous build (${old:0:12})." || true
    fi

# Build the zest VM disk (output/qcow2/disk.qcow2) from localhost/greatlem0n-os:stable
[group('Zest')]
zest-vm-disk:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ ! -f iso/zest-vm.local.toml ]]; then
        echo "Missing iso/zest-vm.local.toml: copy iso/zest-vm.toml.example and fill it in." >&2
        exit 1
    fi
    # _build-bib can't move its result over a non-empty output/qcow2/
    if [[ -n "$(ls -A output/qcow2 2>/dev/null)" ]]; then
        echo "output/qcow2/ isn't empty: move or delete what's there first." >&2
        exit 1
    fi
    {{ just_executable() }} _build-bib localhost/greatlem0n-os stable qcow2 iso/zest-vm.local.toml

# Create and start the greatlem0n-zest libvirt VM from output/qcow2/disk.qcow2
[group('Zest')]
zest-vm-create:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ ! -f output/qcow2/disk.qcow2 ]]; then
        echo "Missing output/qcow2/disk.qcow2: run 'just zest-vm-disk' first." >&2
        exit 1
    fi
    # Stop before touching anything if a VM or disk is already there: the move
    # below would overwrite a running VM's disk before virt-install failed
    disk=/var/lib/libvirt/images/greatlem0n-zest.qcow2
    if sudo virsh --connect qemu:///system dominfo greatlem0n-zest >/dev/null 2>&1 || sudo test -e "$disk"; then
        echo "The greatlem0n-zest VM or its disk already exists: run 'just zest-vm-destroy' first." >&2
        exit 1
    fi
    # Move, not copy: no 4.7 GB duplicate left behind, and output/qcow2/ is empty
    # again for the next zest-vm-disk. A move keeps the file's owner and SELinux
    # label from the repo folder, so give it libvirt's.
    sudo mv output/qcow2/disk.qcow2 "$disk"
    sudo chown root:root "$disk"
    sudo restorecon "$disk"
    # discard=unmap: space freed inside the VM (weekly, by its fstrim.timer)
    # shrinks the disk file instead of staying used. No --autostart: the VM runs
    # only for a test (maintainer, 2026-12-16; AGENTS.md "Testing")
    sudo virt-install --connect qemu:///system \
        --name greatlem0n-zest \
        --memory 8192 --vcpus 4 --cpu host-passthrough \
        --osinfo fedora-unknown \
        --import --disk "$disk",bus=virtio,discard=unmap \
        --network network=default,model=virtio,mac=52:54:00:6e:78:45 \
        --boot firmware=efi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=yes,firmware.feature1.name=enrolled-keys,firmware.feature1.enabled=yes \
        --tpm backend.type=emulator,model=tpm-crb \
        --graphics spice --video virtio \
        --noautoconsole
    # The disk was made from a local image, which gets no updates. The image's
    # own policy is already in place, so the switch can demand the signature
    echo "To make it follow the published image, run this in the VM and reboot it:"
    echo "  sudo bootc switch --enforce-container-sigpolicy ghcr.io/isaiahaguilera/greatlem0n-os:stable"

# Stop and delete the greatlem0n-zest VM and its disk (to rebuild from a fresh disk)
[group('Zest')]
zest-vm-destroy:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo virsh --connect qemu:///system destroy greatlem0n-zest 2>/dev/null || true
    sudo virsh --connect qemu:///system undefine greatlem0n-zest --nvram --remove-all-storage

# Command: _rootful_load_image
# Description: This script checks if the current user is root or running under sudo. If not, it attempts to resolve the image tag using podman inspect.
#              If the image is found, it loads it into rootful podman. If the image is not found, it pulls it from the repository.
#
# Parameters:
#   $target_image - The name of the target image to be loaded or pulled.
#   $tag - The tag of the target image to be loaded or pulled. Default is 'default_tag'.
#
# Example usage:
#   _rootful_load_image my_image latest
#
# Steps:
# 1. Check if the script is already running as root or under sudo.
# 2. Check if target image is in the non-root podman container storage)
# 3. If the image is found, load it into rootful podman using podman scp.
# 4. If the image is not found, pull it from the remote repository into reootful podman.

_rootful_load_image $target_image=image_name $tag=default_tag:
    #!/usr/bin/bash
    set -eoux pipefail

    # Check if already running as root or under sudo
    if [[ -n "${SUDO_USER:-}" || "${UID}" -eq "0" ]]; then
        echo "Already root or running under sudo, no need to load image from user podman."
        exit 0
    fi

    # Try to resolve the image tag using podman inspect
    set +e
    resolved_tag=$(podman inspect -t image "${target_image}:${tag}" | jq -r '.[].RepoTags.[0]')
    return_code=$?
    set -e

    USER_IMG_ID=$(podman images --filter reference="${target_image}:${tag}" --format "'{{{{.ID}}}}'")

    if [[ $return_code -eq 0 ]]; then
        # If the image is found, load it into rootful podman
        ID=$(just sudoif podman images --filter reference="${target_image}:${tag}" --format "'{{{{.ID}}}}'")
        if [[ "$ID" != "$USER_IMG_ID" ]]; then
            # If the image ID is not found or different from user, copy the image from user podman to root podman
            COPYTMP=$(mktemp -p "${PWD}" -d -t _build_podman_scp.XXXXXXXXXX)
            just sudoif TMPDIR=${COPYTMP} podman image scp ${UID}@localhost::"${target_image}:${tag}" root@localhost::"${target_image}:${tag}"
            rm -rf "${COPYTMP}"
        fi
    else
        # If the image is not found, pull it from the repository
        just sudoif podman pull "${target_image}:${tag}"
    fi

# Build a bootc bootable image using Bootc Image Builder (BIB)
# Converts a container image to a bootable image
# Parameters:
#   target_image: The name of the image to build (ex. localhost/fedora)
#   tag: The tag of the image to build (ex. latest)
#   type: The type of image to build (ex. qcow2, raw, iso)
#   config: The configuration file to use for the build (default: iso/disk.toml)

# Example: just _rebuild-bib localhost/fedora latest qcow2 iso/disk.toml
_build-bib $target_image $tag $type $config: (_rootful_load_image target_image tag)
    #!/usr/bin/env bash
    set -euo pipefail

    args="--type ${type} "
    args+="--use-librepo=True "
    args+="--rootfs=btrfs"

    BUILDTMP=$(mktemp -p "${PWD}" -d -t _build-bib.XXXXXXXXXX)

    sudo podman run \
      --rm \
      -it \
      --privileged \
      --pull=newer \
      --net=host \
      --security-opt label=type:unconfined_t \
      -v $(pwd)/${config}:/config.toml:ro \
      -v $BUILDTMP:/output \
      -v /var/lib/containers/storage:/var/lib/containers/storage \
      "${bib_image}" \
      ${args} \
      "${target_image}:${tag}"

    mkdir -p output
    sudo mv -f $BUILDTMP/* output/
    sudo rmdir $BUILDTMP
    sudo chown -R $USER:$USER output/

# Podman builds the image from the Containerfile and creates a bootable image
# Parameters:
#   target_image: The name of the image to build (ex. localhost/fedora)
#   tag: The tag of the image to build (ex. latest)
#   type: The type of image to build (ex. qcow2, raw, iso)
#   config: The configuration file to use for the build (deafult: iso/disk.toml)

# Example: just _rebuild-bib localhost/fedora latest qcow2 iso/disk.toml
_rebuild-bib $target_image $tag $type $config: (build target_image tag) && (_build-bib target_image tag type config)

# Build a QCOW2 virtual machine image
[group('Build Virtal Machine Image')]
build-qcow2 $target_image=("localhost/" + image_name) $tag=default_tag: && (_build-bib target_image tag "qcow2" "iso/disk.toml")

# Build a RAW virtual machine image
[group('Build Virtal Machine Image')]
build-raw $target_image=("localhost/" + image_name) $tag=default_tag: && (_build-bib target_image tag "raw" "iso/disk.toml")

# Build an ISO virtual machine image
[group('Build Virtal Machine Image')]
build-iso $target_image=("localhost/" + image_name) $tag=default_tag: && (_build-bib target_image tag "iso" "iso/iso.toml")

# Rebuild a QCOW2 virtual machine image
[group('Build Virtal Machine Image')]
rebuild-qcow2 $target_image=("localhost/" + image_name) $tag=default_tag: && (_rebuild-bib target_image tag "qcow2" "iso/disk.toml")

# Rebuild a RAW virtual machine image
[group('Build Virtal Machine Image')]
rebuild-raw $target_image=("localhost/" + image_name) $tag=default_tag: && (_rebuild-bib target_image tag "raw" "iso/disk.toml")

# Rebuild an ISO virtual machine image
[group('Build Virtal Machine Image')]
rebuild-iso $target_image=("localhost/" + image_name) $tag=default_tag: && (_rebuild-bib target_image tag "iso" "iso/iso.toml")

# Run a virtual machine with the specified image type and configuration
_run-vm $target_image $tag $type $config:
    #!/usr/bin/bash
    set -eoux pipefail

    # Determine the image file based on the type
    image_file="output/${type}/disk.${type}"
    if [[ $type == iso ]]; then
        image_file="output/bootiso/install.iso"
    fi

    # Build the image if it does not exist
    if [[ ! -f "${image_file}" ]]; then
        just "build-${type}" "$target_image" "$tag"
    fi

    # Determine an available port to use
    port=8006
    while grep -q :${port} <<< $(ss -tunalp); do
        port=$(( port + 1 ))
    done
    echo "Using Port: ${port}"
    echo "Connect to http://localhost:${port}"

    # Set up the arguments for running the VM
    run_args=()
    run_args+=(--rm --privileged)
    run_args+=(--pull=newer)
    run_args+=(--publish "127.0.0.1:${port}:8006")
    run_args+=(--env "CPU_CORES=4")
    run_args+=(--env "RAM_SIZE=8G")
    run_args+=(--env "DISK_SIZE=64G")
    run_args+=(--env "TPM=Y")
    run_args+=(--env "GPU=Y")
    run_args+=(--device=/dev/kvm)
    run_args+=(--volume "${PWD}/${image_file}":"/boot.${type}")
    run_args+=(docker.io/qemux/qemu)

    # Run the VM and open the browser to connect
    (sleep 30 && xdg-open http://localhost:"$port") &
    podman run "${run_args[@]}"

# Run a virtual machine from a QCOW2 image
[group('Run Virtal Machine')]
run-vm-qcow2 $target_image=("localhost/" + image_name) $tag=default_tag: && (_run-vm target_image tag "qcow2" "iso/disk.toml")

# Run a virtual machine from a RAW image
[group('Run Virtal Machine')]
run-vm-raw $target_image=("localhost/" + image_name) $tag=default_tag: && (_run-vm target_image tag "raw" "iso/disk.toml")

# Run a virtual machine from an ISO
[group('Run Virtal Machine')]
run-vm-iso $target_image=("localhost/" + image_name) $tag=default_tag: && (_run-vm target_image tag "iso" "iso/iso.toml")

# Run a virtual machine using systemd-vmspawn
[group('Run Virtal Machine')]
spawn-vm rebuild="0" type="qcow2" ram="6G":
    #!/usr/bin/env bash

    set -euo pipefail

    [ "{{ rebuild }}" -eq 1 ] && echo "Rebuilding the ISO" && just build-vm {{ rebuild }} {{ type }}

    systemd-vmspawn \
      -M "bootc-image" \
      --console=gui \
      --cpus=2 \
      --ram=$(echo {{ ram }}| /usr/bin/numfmt --from=iec) \
      --network-user-mode \
      --vsock=false --pass-ssh-key=false \
      -i ./output/**/*.{{ type }}

# Run ShellCheck on every shell script, the same way CI does
lint:
    bash .github/scripts/lint-shell.sh

# Runs shfmt on all Bash scripts
format:
    #!/usr/bin/env bash
    set -eoux pipefail
    # Check if shfmt is installed
    if ! command -v shfmt &> /dev/null; then
        echo "shellcheck could not be found. Please install it."
        exit 1
    fi
    # Run shfmt on all Bash scripts
    /usr/bin/find . -iname "*.sh" -type f -exec shfmt --write "{}" ';'
