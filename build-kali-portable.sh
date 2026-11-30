#!/usr/bin/env bash
################################################################################
# Kali-Linux-OpenCode-Portable-Drive
# Build Script
#
# Builds all project components for the portable penetration testing environment:
#   1. Kali MCP Docker image
#   2. OpenCode Shannon Plugin (TypeScript build)
#   3. Shannon Tools Docker image
#   4. Verifies builds
#
# Usage:
#   ./build-kali-portable.sh [OPTIONS]
#
# Options:
#   --all                    Build all components (default)
#   --kali-mcp               Build only Kali MCP Docker image
#   --shannon-plugin         Build only Shannon Plugin (TypeScript)
#   --shannon-docker         Build only Shannon Tools Docker image
#   --clean                  Clean build artifacts before building
#   --verify                 Verify builds after completion
#   --help                   Show this help message
#
# Environment Variables:
#   KALI_MCP_TAG             Docker tag for Kali MCP (default: kali-mcp-server)
#   SHANNON_DOCKER_TAG       Docker tag for Shannon Tools (default: shannon-tools)
#   BUN_VERSION              Bun version to use (default: latest)
################################################################################

set -Eeuo pipefail

# ==============================================================================
# CONFIGURATION
# ==============================================================================

PROJECT_NAME="Kali-Linux-OpenCode-Portable-Drive"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="${SCRIPT_DIR}"

KALI_MCP_DIR="${PROJECT_ROOT}/kali-mcp"
SHANNON_PLUGIN_DIR="${PROJECT_ROOT}/opencode-shannon-plugin"

KALI_MCP_TAG="${KALI_MCP_TAG:-kali-mcp-server}"
SHANNON_DOCKER_TAG="${SHANNON_DOCKER_TAG:-shannon-tools}"

BUILD_ALL=1
BUILD_KALI_MCP=0
BUILD_SHANNON_PLUGIN=0
BUILD_SHANNON_DOCKER=0
CLEAN_BUILD=0
VERIFY_BUILDS=0

# ==============================================================================
# COLORS AND LOGGING
# ==============================================================================

if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    BLUE='\033[0;34m'
    YELLOW='\033[1;33m'
    CYAN='\033[1;36m'
    NC='\033[0m'
else
    RED=''
    GREEN=''
    BLUE=''
    YELLOW=''
    CYAN=''
    NC=''
fi

info() {
    printf '%b[INFO]%b %s\n' "$BLUE" "$NC" "$1"
}

success() {
    printf '%b[OK]%b %s\n' "$GREEN" "$NC" "$1"
}

warning() {
    printf '%b[WARNING]%b %s\n' "$YELLOW" "$NC" "$1"
}

error() {
    printf '%b[ERROR]%b %s\n' "$RED" "$NC" "$1" >&2
}

step() {
    printf '\n%b=== %s ===%b\n' "$CYAN" "$1" "$NC"
}

# ==============================================================================
# HELP
# ==============================================================================

usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Build all components for the Kali-Linux-OpenCode-Portable-Drive project.

Options:
  --all                    Build all components (default)
  --kali-mcp               Build only Kali MCP Docker image
  --shannon-plugin         Build only Shannon Plugin (TypeScript)
  --shannon-docker         Build only Shannon Tools Docker image
  --clean                  Clean build artifacts before building
  --verify                 Verify builds after completion
  --help                   Show this help message

Environment Variables:
  KALI_MCP_TAG             Docker tag for Kali MCP (default: kali-mcp-server)
  SHANNON_DOCKER_TAG       Docker tag for Shannon Tools (default: shannon-tools)

Examples:
  $0                       # Build all components
  $0 --kali-mcp --verify   # Build and verify Kali MCP only
  $0 --clean --all         # Clean and build all
  $0 --shannon-plugin      # Build Shannon Plugin only

EOF
}

# ==============================================================================
# ARGUMENT PARSING
# ==============================================================================

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --all)
                BUILD_ALL=1
                BUILD_KALI_MCP=0
                BUILD_SHANNON_PLUGIN=0
                BUILD_SHANNON_DOCKER=0
                shift
                ;;
            --kali-mcp)
                BUILD_ALL=0
                BUILD_KALI_MCP=1
                shift
                ;;
            --shannon-plugin)
                BUILD_ALL=0
                BUILD_SHANNON_PLUGIN=1
                shift
                ;;
            --shannon-docker)
                BUILD_ALL=0
                BUILD_SHANNON_DOCKER=1
                shift
                ;;
            --clean)
                CLEAN_BUILD=1
                shift
                ;;
            --verify)
                VERIFY_BUILDS=1
                shift
                ;;
            --help|-h)
                usage
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done

    if [[ $BUILD_ALL -eq 1 ]]; then
        BUILD_KALI_MCP=1
        BUILD_SHANNON_PLUGIN=1
        BUILD_SHANNON_DOCKER=1
    fi
}

# ==============================================================================
# DEPENDENCY CHECKS
# ==============================================================================

check_dependencies() {
    step "Checking dependencies"

    local missing=0

    if [[ $BUILD_KALI_MCP -eq 1 || $BUILD_SHANNON_DOCKER -eq 1 ]]; then
        if ! command -v docker >/dev/null 2>&1; then
            error "Docker is required but not installed"
            missing=1
        else
            info "Docker found: $(docker --version)"
        fi
    fi

    if [[ $BUILD_SHANNON_PLUGIN -eq 1 ]]; then
        if ! command -v bun >/dev/null 2>&1; then
            error "Bun is required but not installed"
            missing=1
        else
            info "Bun found: $(bun --version)"
        fi

if ! command -v tsc >/dev/null 2>&1; then
        info "TypeScript compiler (tsc) not found in PATH, will use bun's tsc via 'bunx tsc'"
    fi
    fi

    if [[ $missing -eq 1 ]]; then
        exit 1
    fi

    success "All required dependencies found"
}

# ==============================================================================
# CLEAN BUILD ARTIFACTS
# ==============================================================================

clean_artifacts() {
    step "Cleaning build artifacts"

    if [[ $BUILD_KALI_MCP -eq 1 ]]; then
        info "Removing Kali MCP Docker image: $KALI_MCP_TAG"
        docker rmi "$KALI_MCP_TAG" 2>/dev/null || true
    fi

    if [[ $BUILD_SHANNON_DOCKER -eq 1 ]]; then
        info "Removing Shannon Tools Docker image: $SHANNON_DOCKER_TAG"
        docker rmi "$SHANNON_DOCKER_TAG" 2>/dev/null || true
    fi

    if [[ $BUILD_SHANNON_PLUGIN -eq 1 ]]; then
        info "Removing Shannon Plugin dist directory"
        rm -rf "${SHANNON_PLUGIN_DIR}/dist"
    fi

    success "Clean completed"
}

# ==============================================================================
# BUILD KALI MCP
# ==============================================================================

build_kali_mcp() {
    step "Building Kali MCP Docker image: $KALI_MCP_TAG"

    if [[ ! -d "$KALI_MCP_DIR" ]]; then
        error "Kali MCP directory not found: $KALI_MCP_DIR"
        return 1
    fi

    if [[ ! -f "$KALI_MCP_DIR/Dockerfile" ]]; then
        error "Kali MCP Dockerfile not found"
        return 1
    fi

    cd "$KALI_MCP_DIR"

    info "Building Docker image (this may take several minutes)..."
    docker build -t "$KALI_MCP_TAG" .

    success "Kali MCP Docker image built: $KALI_MCP_TAG"
}

# ==============================================================================
# BUILD SHANNON PLUGIN
# ==============================================================================

build_shannon_plugin() {
    step "Building OpenCode Shannon Plugin"

    if [[ ! -d "$SHANNON_PLUGIN_DIR" ]]; then
        error "Shannon Plugin directory not found: $SHANNON_PLUGIN_DIR"
        return 1
    fi

    if [[ ! -f "$SHANNON_PLUGIN_DIR/package.json" ]]; then
        error "Shannon Plugin package.json not found"
        return 1
    fi

    cd "$SHANNON_PLUGIN_DIR"

    info "Installing dependencies..."
    bun install

    info "Running TypeScript build..."
    node ./node_modules/typescript/lib/tsc.js --emitDeclarationOnly
    node ./node_modules/typescript/lib/tsc.js --noEmit
    bun build src/index.ts --outdir dist --target bun --format esm

    if [[ ! -d "dist" ]]; then
        error "Build failed: dist directory not created"
        return 1
    fi

    success "Shannon Plugin built successfully"
}

# ==============================================================================
# BUILD SHANNON DOCKER
# ==============================================================================

build_shannon_docker() {
    step "Building Shannon Tools Docker image: $SHANNON_DOCKER_TAG"

    if [[ ! -d "$SHANNON_PLUGIN_DIR" ]]; then
        error "Shannon Plugin directory not found: $SHANNON_PLUGIN_DIR"
        return 1
    fi

    if [[ ! -f "$SHANNON_PLUGIN_DIR/Dockerfile" ]]; then
        error "Shannon Tools Dockerfile not found"
        return 1
    fi

    cd "$SHANNON_PLUGIN_DIR"

    info "Building Docker image (this may take several minutes)..."
    docker build -t "$SHANNON_DOCKER_TAG" .

    success "Shannon Tools Docker image built: $SHANNON_DOCKER_TAG"
}

# ==============================================================================
# VERIFY BUILDS
# ==============================================================================

verify_kali_mcp() {
    step "Verifying Kali MCP build"

    info "Checking Docker image exists..."
    if ! docker image inspect "$KALI_MCP_TAG" >/dev/null 2>&1; then
        error "Docker image not found: $KALI_MCP_TAG"
        return 1
    fi

    info "Running quick container test..."
    local output
    output=$(docker run --rm "$KALI_MCP_TAG" python -c "import kali_mcp_server; print('Kali MCP module loaded')" 2>&1)

    if echo "$output" | grep -q "Kali MCP module loaded"; then
        success "Kali MCP verification passed"
    else
        warning "Kali MCP verification output: $output"
        return 1
    fi
}

verify_shannon_plugin() {
    step "Verifying Shannon Plugin build"

    if [[ ! -d "${SHANNON_PLUGIN_DIR}/dist" ]]; then
        error "dist directory not found"
        return 1
    fi

    if [[ ! -f "${SHANNON_PLUGIN_DIR}/dist/index.js" ]]; then
        error "Main entry point not found: dist/index.js"
        return 1
    fi

    if [[ ! -f "${SHANNON_PLUGIN_DIR}/dist/index.d.ts" ]]; then
        warning "Type declarations not found: dist/index.d.ts"
    fi

    info "Running TypeScript type check..."
    cd "$SHANNON_PLUGIN_DIR"
    node ./node_modules/typescript/lib/tsc.js --noEmit >/dev/null 2>&1 && success "Shannon Plugin type check passed" || warning "TypeScript type check failed (non-blocking)"

    success "Shannon Plugin verification passed"
}

verify_shannon_docker() {
    step "Verifying Shannon Tools Docker build"

    info "Checking Docker image exists..."
    if ! docker image inspect "$SHANNON_DOCKER_TAG" >/dev/null 2>&1; then
        error "Docker image not found: $SHANNON_DOCKER_TAG"
        return 1
    fi

    info "Running quick container test..."
    local output
    output=$(docker run --rm "$SHANNON_DOCKER_TAG" which nmap nuclei httpx subfinder 2>&1)

    if echo "$output" | grep -q "nmap" && echo "$output" | grep -q "nuclei"; then
        success "Shannon Tools verification passed"
    else
        warning "Shannon Tools verification output: $output"
        return 1
    fi
}

verify_all() {
    local failed=0

    if [[ $BUILD_KALI_MCP -eq 1 ]]; then
        verify_kali_mcp || failed=1
    fi

    if [[ $BUILD_SHANNON_PLUGIN -eq 1 ]]; then
        verify_shannon_plugin || failed=1
    fi

    if [[ $BUILD_SHANNON_DOCKER -eq 1 ]]; then
        verify_shannon_docker || failed=1
    fi

    if [[ $failed -eq 0 ]]; then
        success "All verifications passed"
    else
        error "Some verifications failed"
        return 1
    fi
}

# ==============================================================================
# MAIN
# ==============================================================================

main() {
    echo ""
    printf '%b===========================================================%b\n' "$CYAN" "$NC"
    printf '%b %s%b\n' "$CYAN" "$PROJECT_NAME" "$NC"
    printf '%b BUILD SCRIPT%b\n' "$CYAN" "$NC"
    printf '%b===========================================================%b\n' "$CYAN" "$NC"
    echo ""

    parse_args "$@"

    info "Build configuration:"
    [[ $BUILD_KALI_MCP -eq 1 ]] && info "  - Kali MCP Docker: $KALI_MCP_TAG"
    [[ $BUILD_SHANNON_PLUGIN -eq 1 ]] && info "  - Shannon Plugin (TypeScript)"
    [[ $BUILD_SHANNON_DOCKER -eq 1 ]] && info "  - Shannon Tools Docker: $SHANNON_DOCKER_TAG"
    [[ $CLEAN_BUILD -eq 1 ]] && info "  - Clean before build: yes"
    [[ $VERIFY_BUILDS -eq 1 ]] && info "  - Verify after build: yes"

    check_dependencies

    if [[ $CLEAN_BUILD -eq 1 ]]; then
        clean_artifacts
    fi

    local start_time
    start_time=$(date +%s)

    if [[ $BUILD_KALI_MCP -eq 1 ]]; then
        build_kali_mcp
    fi

    if [[ $BUILD_SHANNON_PLUGIN -eq 1 ]]; then
        build_shannon_plugin
    fi

    if [[ $BUILD_SHANNON_DOCKER -eq 1 ]]; then
        build_shannon_docker
    fi

    if [[ $VERIFY_BUILDS -eq 1 ]]; then
        verify_all
    fi

    local end_time
    end_time=$(date +%s)
    local duration=$((end_time - start_time))

    echo ""
    printf '%b===========================================================%b\n' "$CYAN" "$NC"
    success "Build completed in ${duration}s"
    printf '%b===========================================================%b\n' "$CYAN" "$NC"
    echo ""

    if [[ $BUILD_KALI_MCP -eq 1 ]]; then
        info "Kali MCP: docker run -p 8000:8000 $KALI_MCP_TAG"
    fi

    if [[ $BUILD_SHANNON_DOCKER -eq 1 ]]; then
        info "Shannon Tools: docker run -d --name shannon-tools $SHANNON_DOCKER_TAG"
    fi

    if [[ $BUILD_SHANNON_PLUGIN -eq 1 ]]; then
        info "Shannon Plugin: built to ${SHANNON_PLUGIN_DIR}/dist/"
        info "  Register with: ./scripts/install-global.sh"
    fi
}

main "$@"