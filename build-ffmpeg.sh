#!/bin/bash
#
# FFmpeg LGPL Static Build Script for DockBuddy Converter
# Builds FFmpeg with VideoToolbox, libvpx, libopus, libaom
# WITHOUT GPL components (no x264, x265)
#
# Produces a Universal Binary (arm64 + x86_64) for App Store distribution.
#
# Repository: https://github.com/cyberryo/db-ffmpeg-build
#

set -e

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/BUILD_OUTPUT"
SOURCE_DIR="$BUILD_DIR/sources"

# Target deployment
MACOS_MIN_VERSION="13.0"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

# Build for both architectures
ARCHS=("arm64" "x86_64")

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

NUM_CORES=$(sysctl -n hw.ncpu)

# Create directories
mkdir -p "$BUILD_DIR" "$SOURCE_DIR"

# ============================================
# Clone sources (one time)
# ============================================
clone_sources() {
    cd "$SOURCE_DIR"
    if [ ! -d "libvpx" ]; then
        log_info "Cloning libvpx..."
        git clone --depth 1 https://chromium.googlesource.com/webm/libvpx
    fi
    if [ ! -d "opus" ]; then
        log_info "Cloning opus..."
        git clone --depth 1 https://github.com/xiph/opus.git
    fi
    if [ ! -d "aom" ]; then
        log_info "Cloning libaom..."
        git clone --depth 1 https://aomedia.googlesource.com/aom
    fi
    if [ ! -d "ffmpeg" ]; then
        log_info "Cloning FFmpeg..."
        git clone --depth 1 https://git.ffmpeg.org/ffmpeg.git ffmpeg
    fi
}

# ============================================
# Per-architecture setup
# ============================================
setup_arch() {
    local arch="$1"
    CURRENT_ARCH="$arch"
    DEPS_DIR="$BUILD_DIR/deps-$arch"
    FFMPEG_DIR="$BUILD_DIR/ffmpeg-$arch"
    mkdir -p "$DEPS_DIR/lib" "$DEPS_DIR/include" "$FFMPEG_DIR"

    BASE_CFLAGS="-arch $arch -mmacosx-version-min=$MACOS_MIN_VERSION"
    BASE_LDFLAGS="-arch $arch -mmacosx-version-min=$MACOS_MIN_VERSION"

    export CFLAGS="$BASE_CFLAGS"
    export CXXFLAGS="$BASE_CFLAGS"
    export LDFLAGS="$BASE_LDFLAGS"
    export PKG_CONFIG_PATH="$DEPS_DIR/lib/pkgconfig"

    # Host triple for autotools
    if [ "$arch" = "x86_64" ]; then
        HOST_TRIPLE="x86_64-apple-darwin"
    else
        HOST_TRIPLE="aarch64-apple-darwin"
    fi
}

# ============================================
# Build libvpx (VP9)
# ============================================
build_libvpx() {
    log_info "Building libvpx (VP9) for $CURRENT_ARCH..."

    cd "$SOURCE_DIR/libvpx"

    # Full clean
    make distclean 2>/dev/null || make clean 2>/dev/null || true

    # For arm64 (native): build without --target to let libvpx auto-detect
    # the correct macOS platform. Using --target=arm64-darwin-gcc produces
    # iOS-tagged binaries. For x86_64: must specify --target for cross-compile.
    local vpx_configure_args=(
        --prefix="$DEPS_DIR"
        --disable-shared
        --enable-static
        --disable-examples
        --disable-tools
        --disable-docs
        --disable-unit-tests
        --enable-vp9-highbitdepth
        --enable-pic
    )

    if [ "$CURRENT_ARCH" = "x86_64" ]; then
        vpx_configure_args+=(--target=x86_64-darwin20-gcc)
    fi

    # Clear CFLAGS to avoid -arch conflicts with libvpx's own detection.
    # MACOSX_DEPLOYMENT_TARGET tells clang to target macOS.
    CFLAGS="" CXXFLAGS="" LDFLAGS="" \
    MACOSX_DEPLOYMENT_TARGET="$MACOS_MIN_VERSION" \
    ./configure "${vpx_configure_args[@]}"

    MACOSX_DEPLOYMENT_TARGET="$MACOS_MIN_VERSION" make -j$NUM_CORES
    make install

    # Restore flags
    export CFLAGS="$BASE_CFLAGS"
    export CXXFLAGS="$BASE_CFLAGS"
    export LDFLAGS="$BASE_LDFLAGS"

    log_info "libvpx built successfully for $CURRENT_ARCH"
}

# ============================================
# Build libopus (Opus audio)
# ============================================
build_libopus() {
    log_info "Building libopus (Opus) for $CURRENT_ARCH..."

    cd "$SOURCE_DIR/opus"

    # Generate configure if needed
    if [ ! -f "configure" ]; then
        ./autogen.sh
    fi

    make distclean 2>/dev/null || make clean 2>/dev/null || true

    ./configure \
        --prefix="$DEPS_DIR" \
        --host="$HOST_TRIPLE" \
        --disable-shared \
        --enable-static \
        --disable-doc \
        --disable-extra-programs \
        CFLAGS="$BASE_CFLAGS" \
        LDFLAGS="$BASE_LDFLAGS"

    make -j$NUM_CORES
    make install

    log_info "libopus built successfully for $CURRENT_ARCH"
}

# ============================================
# Build libaom (AV1)
# ============================================
build_libaom() {
    log_info "Building libaom (AV1) for $CURRENT_ARCH..."

    cd "$SOURCE_DIR/aom"
    rm -rf build_dir
    mkdir -p build_dir
    cd build_dir

    local aom_cmake_args=(
        -DCMAKE_INSTALL_PREFIX="$DEPS_DIR"
        -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_MIN_VERSION"
        -DCMAKE_OSX_ARCHITECTURES="$CURRENT_ARCH"
        -DBUILD_SHARED_LIBS=OFF
        -DENABLE_TESTS=OFF
        -DENABLE_EXAMPLES=OFF
        -DENABLE_TOOLS=OFF
        -DENABLE_DOCS=OFF
        -DCONFIG_PIC=1
    )

    # Cross-compile x86_64: explicitly set target CPU and disable ARM NEON
    if [ "$CURRENT_ARCH" = "x86_64" ]; then
        aom_cmake_args+=(
            -DAOM_TARGET_CPU=x86_64
            -DCMAKE_SYSTEM_PROCESSOR=x86_64
            -DENABLE_NEON=OFF
        )
    fi

    cmake .. "${aom_cmake_args[@]}"

    make -j$NUM_CORES
    make install

    log_info "libaom built successfully for $CURRENT_ARCH"
}

# ============================================
# Build FFmpeg
# ============================================
build_ffmpeg() {
    log_info "Building FFmpeg (LGPL, static) for $CURRENT_ARCH..."

    cd "$SOURCE_DIR/ffmpeg"
    make distclean 2>/dev/null || make clean 2>/dev/null || true

    # Reset PKG_CONFIG_PATH for this arch's deps only
    export PKG_CONFIG_PATH="$DEPS_DIR/lib/pkgconfig"
    log_info "PKG_CONFIG_PATH=$PKG_CONFIG_PATH"

    # Verify dependencies
    log_info "Checking dependencies via pkg-config..."
    pkg-config --modversion vpx || log_warn "vpx not found"
    pkg-config --modversion opus || log_warn "opus not found"
    pkg-config --modversion aom || log_warn "aom not found"

    ./configure \
        --prefix="$FFMPEG_DIR" \
        --enable-static \
        --disable-shared \
        --disable-gpl \
        --disable-nonfree \
        --enable-videotoolbox \
        --enable-audiotoolbox \
        --enable-libvpx \
        --enable-libopus \
        --enable-libaom \
        --disable-doc \
        --disable-htmlpages \
        --disable-manpages \
        --disable-podpages \
        --disable-txtpages \
        --disable-ffplay \
        --disable-debug \
        --enable-pic \
        --disable-xlib \
        --disable-libxcb \
        --disable-libxcb-shm \
        --disable-libxcb-xfixes \
        --disable-libxcb-shape \
        --disable-opengl \
        --disable-sdl2 \
        --arch="$CURRENT_ARCH" \
        --enable-cross-compile \
        --cc="clang" \
        --extra-cflags="-I$DEPS_DIR/include -arch $CURRENT_ARCH -mmacosx-version-min=$MACOS_MIN_VERSION" \
        --extra-ldflags="-L$DEPS_DIR/lib -arch $CURRENT_ARCH -mmacosx-version-min=$MACOS_MIN_VERSION" \
        --pkg-config-flags="--static"

    make -j$NUM_CORES
    make install

    log_info "FFmpeg built successfully for $CURRENT_ARCH"
}

# ============================================
# Verify build (per-arch)
# ============================================
verify_build() {
    local arch="$1"
    local ffmpeg_dir="$BUILD_DIR/ffmpeg-$arch"

    log_info "Verifying FFmpeg build ($arch)..."

    FFMPEG_BIN="$ffmpeg_dir/bin/ffmpeg"
    FFPROBE_BIN="$ffmpeg_dir/bin/ffprobe"

    if [ ! -f "$FFMPEG_BIN" ] || [ ! -f "$FFPROBE_BIN" ]; then
        log_error "FFmpeg binaries not found for $arch!"
        exit 1
    fi

    # Check architecture
    log_info "Architecture check:"
    lipo -info "$FFMPEG_BIN"

    # Check it's NOT GPL
    if "$FFMPEG_BIN" -hide_banner -version 2>/dev/null | grep -q "enable-gpl"; then
        log_error "WARNING: FFmpeg was built with GPL! This is not LGPL compliant."
        exit 1
    fi

    # Check there are no X11/XCB dynamic dependencies
    if otool -L "$FFMPEG_BIN" 2>/dev/null | grep -qiE "libx11|libxcb|libXau|libXdmcp"; then
        log_error "FFmpeg still has X11/XCB dynamic dependencies!"
        exit 1
    fi

    # Show dynamic dependencies for inspection
    log_info "Dynamic dependencies ($arch):"
    otool -L "$FFMPEG_BIN"

    log_info "Build verification passed ($arch) — LGPL compliant, no X11 deps!"
}

# ============================================
# Create Universal Binary
# ============================================
create_universal() {
    log_info "Creating Universal Binary (arm64 + x86_64)..."

    UNIVERSAL_DIR="$BUILD_DIR/universal"
    mkdir -p "$UNIVERSAL_DIR"

    lipo -create \
        "$BUILD_DIR/ffmpeg-arm64/bin/ffmpeg" \
        "$BUILD_DIR/ffmpeg-x86_64/bin/ffmpeg" \
        -output "$UNIVERSAL_DIR/ffmpeg"

    lipo -create \
        "$BUILD_DIR/ffmpeg-arm64/bin/ffprobe" \
        "$BUILD_DIR/ffmpeg-x86_64/bin/ffprobe" \
        -output "$UNIVERSAL_DIR/ffprobe"

    chmod +x "$UNIVERSAL_DIR/ffmpeg" "$UNIVERSAL_DIR/ffprobe"

    log_info "Universal Binary architectures:"
    lipo -info "$UNIVERSAL_DIR/ffmpeg"
    lipo -info "$UNIVERSAL_DIR/ffprobe"

    echo ""
    log_info "Binary sizes:"
    ls -lh "$UNIVERSAL_DIR/ffmpeg" "$UNIVERSAL_DIR/ffprobe"

    echo ""
    log_info "Dynamic dependencies (should have NO X11/XCB):"
    otool -L "$UNIVERSAL_DIR/ffmpeg" | head -20
}

# ============================================
# Build all for a single architecture
# ============================================
build_all_for_arch() {
    local arch="$1"

    # Skip if already built successfully
    if [ -f "$BUILD_DIR/ffmpeg-$arch/bin/ffmpeg" ] && [ -f "$BUILD_DIR/ffmpeg-$arch/bin/ffprobe" ]; then
        log_info "Skipping $arch — already built (remove BUILD_OUTPUT/ffmpeg-$arch to force rebuild)"
        return 0
    fi

    log_info "========================================"
    log_info "Building for architecture: $arch"
    log_info "========================================"

    setup_arch "$arch"

    build_libvpx
    build_libopus
    build_libaom
    build_ffmpeg

    verify_build "$arch"
}

# ============================================
# Main
# ============================================
main() {
    echo "=========================================="
    echo " FFmpeg LGPL Static Build (Universal)"
    echo " Target: macOS $MACOS_MIN_VERSION+"
    echo " Archs: ${ARCHS[*]}"
    echo " SDK: $SDK_PATH"
    echo "=========================================="
    echo ""

    # Check prerequisites
    for cmd in git cmake pkg-config; do
        if ! command -v $cmd &> /dev/null; then
            log_error "$cmd is required"
            exit 1
        fi
    done

    if ! command -v nasm &> /dev/null; then
        log_warn "nasm not found, installing via Homebrew..."
        brew install nasm
    fi

    if ! command -v autoconf &> /dev/null; then
        log_warn "autoconf not found, installing via Homebrew..."
        brew install autoconf automake libtool
    fi

    # Clone all sources first
    clone_sources

    # Build for each architecture
    for arch in "${ARCHS[@]}"; do
        build_all_for_arch "$arch"
    done

    # Create Universal Binary
    create_universal

    echo ""
    echo "=========================================="
    log_info "Universal build complete!"
    echo "=========================================="
    echo ""
    echo "Universal binaries at:"
    echo "  BUILD_OUTPUT/universal/ffmpeg"
    echo "  BUILD_OUTPUT/universal/ffprobe"
    echo ""
}

main "$@"
