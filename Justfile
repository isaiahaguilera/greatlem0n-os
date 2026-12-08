export image_name := env("IMAGE_NAME", "greatlem0n-os")
export default_tag := env("DEFAULT_TAG", "stable")
export bib_image := env("BIB_IMAGE", "quay.io/centos-bootc/bootc-image-builder:latest@sha256:b928804ca5b4c221d420ce6c41e30874513175031a14da2226ea0f2f33ccf1e5")

alias build-vm := build-qcow2
alias rebuild-vm := rebuild-qcow2
alias run-vm := run-vm-qcow2

[private]
default:
    @just --list

# Check Just Syntax
[group('Just')]
check:
    #!/usr/bin/bash
    find . -type f -name "*.just" | while read -r file; do
    	echo "Checking syntax: $file"
    	just --unstable --fmt --check -f $file
    done
    echo "Checking syntax: Justfile"
    just --unstable --fmt --check -f Justfile

# Fix Just Syntax
[group('Just')]
fix:
    #!/usr/bin/bash
    find . -type f -name "*.just" | while read -r file; do
    	echo "Checking syntax: $file"
    	just --unstable --fmt -f $file
    done
    echo "Checking syntax: Justfile"
    just --unstable --fmt -f Justfile || { exit 1; }

# Clean Repo
[group('Utility')]
clean:
    #!/usr/bin/bash
    set -eoux pipefail
    touch _build
    find *_build* -exec rm -rf {} \;
    rm -f previous.manifest.json
    rm -f changelog.md
    rm -f output.env
    rm -f output/

# Sudo Clean Repo
[group('Utility')]
[private]
sudo-clean:
    just sudoif just clean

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

# This Justfile recipe builds a container image using Podman.
#
# Arguments:
#   $target_image - The tag you want to apply to the image (default: $image_name).
#   $tag - The tag for the image (default: $default_tag).
#
# The script constructs the version string using the tag and the current date.
# If the git working directory is clean, it also includes the short SHA of the current HEAD.
#
# just build $target_image $tag
#
# Example usage:
#   just build aurora lts
#
# This will build an image 'aurora:lts' with DX and GDX enabled.
#

# Build the image using the specified parameters
build $target_image=image_name $tag=default_tag:
    #!/usr/bin/env bash

    BUILD_ARGS=()
    if [[ -z "$(git status -s)" ]]; then
        BUILD_ARGS+=("--build-arg" "SHA_HEAD_SHORT=$(git rev-parse --short HEAD)")
    fi

    podman build \
        "${BUILD_ARGS[@]}" \
        --pull=newer \
        --tag "${target_image}:${tag}" \
        .

# Build the experimental :zest image (vanilla Silverblue 45) from Containerfile.zest
# After a successful build, the image :zest pointed to before is removed: each
# build otherwise leaves a ~10 GB untagged copy behind (134 GB by chunk 4).
# Layers the new build reuses stay, so the build cache keeps working.
[group('Zest')]
build-zest:
    #!/usr/bin/env bash
    set -euo pipefail
    image=localhost/greatlem0n-os:zest
    old="$(podman image inspect "$image" 2>/dev/null | jq -r '.[0].Id // empty' || true)"
    podman build --pull=newer -f Containerfile.zest -t "$image" .
    new="$(podman image inspect "$image" | jq -r '.[0].Id')"
    if [[ -n "$old" && "$old" != "$new" ]]; then
        podman rmi "$old" >/dev/null 2>&1 && echo "Removed the previous build (${old:0:12})." || true
    fi

# Build the zest VM disk (output/qcow2/disk.qcow2) from localhost/greatlem0n-os:zest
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
    {{ just_executable() }} _build-bib localhost/greatlem0n-os zest qcow2 iso/zest-vm.local.toml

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
    # discard=unmap: space freed inside the VM (fstrim, run by zest-vm-update
    # and weekly by fstrim.timer) shrinks the disk file instead of staying used
    sudo virt-install --connect qemu:///system \
        --name greatlem0n-zest \
        --memory 8192 --vcpus 4 --cpu host-passthrough \
        --osinfo fedora-unknown \
        --import --disk "$disk",bus=virtio,discard=unmap \
        --network network=default,model=virtio,mac=52:54:00:6e:78:45 \
        --boot firmware=efi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=yes,firmware.feature1.name=enrolled-keys,firmware.feature1.enabled=yes \
        --tpm backend.type=emulator,model=tpm-crb \
        --graphics spice --video virtio \
        --autostart --noautoconsole

# Stop and delete the greatlem0n-zest VM and its disk (to rebuild from a fresh disk)
[group('Zest')]
zest-vm-destroy:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo virsh --connect qemu:///system destroy greatlem0n-zest 2>/dev/null || true
    sudo virsh --connect qemu:///system undefine greatlem0n-zest --nvram --remove-all-storage

# One test round for milestone 3: build with `just build-zest`, then run this.
# It streams the image over SSH into the VM's root Podman storage, then points
# bootc at it (a one-time `bootc switch --transport containers-storage`, after
# that `bootc upgrade`), reboots and shows `bootc status`. No sudo on the host;
# the VM's user has passwordless sudo. The VM keeps one copy of the image
# (older ones are pruned). Undo a bad round in the VM: `sudo bootc rollback`
# and reboot. Override the target with ZEST_VM=user@host and ZEST_VM_KEY=path.
#
# Copy localhost/greatlem0n-os:zest into the zest VM and update it to that image (reboots the VM)
[group('Zest')]
zest-vm-update:
    #!/usr/bin/env bash
    set -euo pipefail
    image=localhost/greatlem0n-os:zest
    vm="${ZEST_VM:-isaiahaguilera@192.168.122.45}"
    key="${ZEST_VM_KEY:-$HOME/.ssh/greatlem0n-zest_ed25519}"
    ssh_vm() { ssh -i "$key" -o BatchMode=yes -o ConnectTimeout=5 "$vm" "$@"; }
    if ! podman image exists "$image"; then
        echo "No $image here: run 'just build-zest' first." >&2
        exit 1
    fi
    if ! ssh_vm true; then
        echo "Can't reach the VM over SSH ($vm, key $key)." >&2
        exit 1
    fi
    echo "Copying $image into the VM..."
    podman save "$image" | ssh_vm 'sudo podman load'
    booted="$(ssh_vm 'sudo bootc status --json' | jq -r '.status.booted.image.image | "\(.transport // "") \(.image // "")"')"
    if [[ "$booted" == "containers-storage $image" ]]; then
        ssh_vm 'sudo bootc upgrade'
    else
        echo "VM isn't booted from the local image: switching it to $image (one time)."
        ssh_vm "sudo bootc switch --transport containers-storage $image"
    fi
    ssh_vm 'sudo podman image prune -f'
    # Hand the space the old copy used back to the host: with discard=unmap on
    # the VM's disk (zest-vm-create) the qcow2 file shrinks instead of growing
    # every round. Without it (a VM made before 2026-12-05) this changes nothing.
    ssh_vm 'sudo fstrim --listed-in /proc/self/mountinfo --quiet-unsupported' || true
    echo "Rebooting the VM..."
    ssh_vm 'sudo systemctl reboot' || true
    sleep 10
    for _ in $(seq 1 34); do
        if ssh_vm true 2>/dev/null; then
            ssh_vm 'sudo bootc status --format=humanreadable'
            exit 0
        fi
        sleep 5
    done
    echo "The VM didn't come back over SSH within 3 minutes." >&2
    exit 1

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

# Runs shell check on all Bash scripts
lint:
    #!/usr/bin/env bash
    set -eoux pipefail
    # Check if shellcheck is installed
    if ! command -v shellcheck &> /dev/null; then
        echo "shellcheck could not be found. Please install it."
        exit 1
    fi
    # Run shellcheck on all Bash scripts
    /usr/bin/find . -iname "*.sh" -type f -exec shellcheck "{}" ';'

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

# Audit installed tools from a live brew dump against repo-managed lists.
[group('Utility')]
audit-brew-dump:
    #!/usr/bin/env bash
    set -euo pipefail

    # Create a temp working directory inside the repo so it is ignored by git.
    # This keeps the dump local and makes cleanup predictable.
    TMPDIR=$(mktemp -p "${PWD}" -d -t _build-brew.XXXXXXXXXX)

    # Always remove the temp directory on exit (success or failure).
    trap 'rm -rf "${TMPDIR}"' EXIT

    # Dump the current Brew bundle to a temp Brewfile.
    # --force avoids prompts if the file already exists.
    brew bundle dump --force --file "${TMPDIR}/Brewfile"

    # Extract Flatpak IDs from the dump and compare to repo preinstall list.
    rg '^flatpak "' "${TMPDIR}/Brewfile" \
      | sed -E 's/^flatpak "([^"]+)".*/\1/' \
      | sort -u > "${TMPDIR}/flatpaks.dump"
    rg '^\[Flatpak Preinstall ' custom/flatpaks/default.preinstall \
      | sed -E 's/^\[Flatpak Preinstall ([^]]+)\].*/\1/' \
      | sort -u > "${TMPDIR}/flatpaks.repo"

    section() {
      echo
      echo "== $1 =="
    }

    section "Flatpaks missing from image (custom/flatpaks/default.preinstall)"
    comm -23 "${TMPDIR}/flatpaks.dump" "${TMPDIR}/flatpaks.repo" > "${TMPDIR}/flatpaks.missing"
    if [[ -s "${TMPDIR}/flatpaks.missing" ]]; then
      cat "${TMPDIR}/flatpaks.missing"
    else
      echo "(none)"
    fi

    # Extract brew/cask packages from the dump and compare to repo Brewfiles.
    rg '^(brew|cask) "' "${TMPDIR}/Brewfile" \
      | sed -E 's/^(brew|cask) "([^"]+)".*/\2/' \
      | sort -u > "${TMPDIR}/brew.dump"
    rg --no-filename '^(brew|cask) "' custom/brew/*.Brewfile \
      | sed -E 's/^(brew|cask) "([^"]+)".*/\2/' \
      | sort -u > "${TMPDIR}/brew.repo"

    section "Brew/cask missing from image (custom/brew/*.Brewfile)"
    comm -23 "${TMPDIR}/brew.dump" "${TMPDIR}/brew.repo" > "${TMPDIR}/brew.missing"
    if [[ -s "${TMPDIR}/brew.missing" ]]; then
      cat "${TMPDIR}/brew.missing"
    else
      echo "(none)"
    fi

    # Extract VS Code extensions from the dump and compare to repo Brewfiles.
    rg '^vscode "' "${TMPDIR}/Brewfile" \
      | sed -E 's/^vscode "([^"]+)".*/\1/' \
      | sort -u > "${TMPDIR}/vscode.dump"
    rg --no-filename '^vscode "' custom/brew/*.Brewfile \
      | sed -E 's/^vscode "([^"]+)".*/\1/' \
      | sort -u > "${TMPDIR}/vscode.repo"

    section "VS Code extensions missing from image (custom/brew/*.Brewfile)"
    comm -23 "${TMPDIR}/vscode.dump" "${TMPDIR}/vscode.repo" > "${TMPDIR}/vscode.missing"
    if [[ -s "${TMPDIR}/vscode.missing" ]]; then
      cat "${TMPDIR}/vscode.missing"
    else
      echo "(none)"
    fi
