#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Containerized ISO Build Runner
# Path: scripts/run-container-build.sh
# Runs livemedia-creator and build pipelines inside an isolated Podman/Docker container
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CONTAINER_FILE="${WORKSPACE_ROOT}/Containerfile.builder"
IMAGE_NAME="apex-iso-builder:latest"
OUT_DIR="${WORKSPACE_ROOT}/out"
CACHE_DIR="${APEX_CACHE_DIR:-/var/cache/apex-build}"

show_help() {
    cat << EOF
Apex OS Containerized Build Appliance Runner
Usage: ./scripts/run-container-build.sh [OPTIONS] [-- BUILD_ISO_ARGS]

Options:
  --build-image        Rebuild the apex-iso-builder container image
  --outdir  <dir>      Host output directory for generated ISOs (default: ./out)
  --shell              Launch an interactive bash shell inside the build appliance
  -h, --help           Show this help message

All additional arguments are forwarded directly to ./scripts/build-iso.sh inside the container.

Examples:
  ./scripts/run-container-build.sh --distro fedora --spin ai --use-cache --gpg-sign
  ./scripts/run-container-build.sh --distro rocky  --spin server --use-cache
  ./scripts/run-container-build.sh --build-image
  ./scripts/run-container-build.sh --shell
EOF
    exit 0
}

# 1. Detect Container Engine (Podman preferred, Docker fallback)
if command -v podman >/dev/null 2>&1; then
    ENGINE="podman"
elif command -v docker >/dev/null 2>&1; then
    ENGINE="docker"
else
    echo "Error: Neither 'podman' nor 'docker' was found on host." >&2
    exit 1
fi

REBUILD_IMAGE=false
INTERACTIVE_SHELL=false
FORWARD_ARGS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build-image)
            REBUILD_IMAGE=true
            shift
            ;;
        --outdir)
            OUT_DIR="$2"
            shift 2
            ;;
        --shell)
            INTERACTIVE_SHELL=true
            shift
            ;;
        -h|--help)
            show_help
            ;;
        --)
            shift
            FORWARD_ARGS+=("$@")
            break
            ;;
        *)
            FORWARD_ARGS+=("$1")
            shift
            ;;
    esac
done

# 2. Build Container Image if requested or missing
IMAGE_EXISTS=$(${ENGINE} images -q "${IMAGE_NAME}" 2>/dev/null || true)
if [ "${REBUILD_IMAGE}" = true ] || [ -z "${IMAGE_EXISTS}" ]; then
    echo "=== Building Apex OS Container Appliance (${IMAGE_NAME}) ==="
    echo "Engine: ${ENGINE}"
    echo "File:   ${CONTAINER_FILE}"
    ${ENGINE} build -t "${IMAGE_NAME}" -f "${CONTAINER_FILE}" "${WORKSPACE_ROOT}"
    echo "Container image built successfully."
    if [ "${REBUILD_IMAGE}" = true ] && [ ${#FORWARD_ARGS[@]} -eq 0 ] && [ "${INTERACTIVE_SHELL}" = false ]; then
        exit 0
    fi
fi

# 3. Pre-flight Host Checks (Loop Devices & Outdir)
mkdir -p "${OUT_DIR}"
sudo mkdir -p "${CACHE_DIR}/dnf" 2>/dev/null || true

if [ -f "${SCRIPT_DIR}/setup-cache.sh" ]; then
    "${SCRIPT_DIR}/setup-cache.sh" --init >/dev/null 2>&1 || true
fi

echo "=========================================================="
echo " Launching Apex OS Container Appliance"
echo " Engine:     ${ENGINE}"
echo " Image:      ${IMAGE_NAME}"
echo " Workspace:  ${WORKSPACE_ROOT}"
echo " Output Dir: ${OUT_DIR}"
echo " Cache Dir:  ${CACHE_DIR}"
echo "=========================================================="

# 4. Construct Mount and Privilege Flags
RUN_FLAGS=(
    --rm
    --privileged
    --net=host
    -v /dev:/dev
    -v "${WORKSPACE_ROOT}:/workspace:z"
    -v "${OUT_DIR}:/out:z"
    -v "${CACHE_DIR}:/var/cache/apex-build:z"
    -w /workspace
)

if [ "${INTERACTIVE_SHELL}" = true ]; then
    echo "Starting interactive build appliance shell..."
    ${ENGINE} run -it "${RUN_FLAGS[@]}" "${IMAGE_NAME}" /bin/bash
else
    # Default to workstation if no args
    if [ ${#FORWARD_ARGS[@]} -eq 0 ]; then
        FORWARD_ARGS=(--distro fedora --spin workstation --use-cache --gpg-sign)
    fi
    echo "Executing build-iso.sh inside appliance:"
    echo "  ./scripts/build-iso.sh ${FORWARD_ARGS[*]} --outdir /out"
    ${ENGINE} run -it "${RUN_FLAGS[@]}" "${IMAGE_NAME}" \
        /bin/bash -c "./scripts/build-iso.sh ${FORWARD_ARGS[*]} --outdir /out"
fi
