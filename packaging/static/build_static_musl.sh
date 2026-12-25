#!/usr/bin/env bash
set -euo pipefail

# Cross-compiles a fully static musl mentohust binary (including static libpcap)
# and verifies it under QEMU user-mode emulation!
#
# Usage: build_static_musl.sh <version> <arch_name> <zig_target> <zig_cpu_flags> <qemu_bin> <out_dir>

VERSION="${1:?Missing version}"
ARCH_NAME="${2:?Missing arch_name}"
ZIG_TARGET="${3:?Missing zig_target}"
ZIG_EXTRA="${4:-}"
QEMU_BIN="${5:-}"
OUT_DIR="$(realpath -m "${6:?Missing out_dir}")"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

mkdir -p "$OUT_DIR"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

LIBPCAP_VER="1.10.5"
CACHE_DIR="${TMPDIR:-/tmp}/mentohust-deps-cache"
mkdir -p "$CACHE_DIR"

PCAP_TAR="$CACHE_DIR/libpcap-${LIBPCAP_VER}.tar.gz"
if [ ! -s "$PCAP_TAR" ]; then
    curl -fsSL --retry 3 \
        "https://github.com/the-tcpdump-group/libpcap/archive/refs/tags/libpcap-${LIBPCAP_VER}.tar.gz" \
        -o "$PCAP_TAR"
fi

tar -xzf "$PCAP_TAR" -C "$WORK"
PCAP_SRC="$WORK/libpcap-libpcap-${LIBPCAP_VER}"

# Create compiler wrappers for CMake
cat > "$WORK/zcc" <<EOF
#!/usr/bin/env bash
exec zig cc -target ${ZIG_TARGET} ${ZIG_EXTRA} "\$@"
EOF
cat > "$WORK/zar" <<'EOF'
#!/usr/bin/env bash
exec zig ar "$@"
EOF
cat > "$WORK/zranlib" <<'EOF'
#!/usr/bin/env bash
exec zig ranlib "$@"
EOF
chmod +x "$WORK/zcc" "$WORK/zar" "$WORK/zranlib"

echo "=== [1/3] Building static libpcap for ${ARCH_NAME} (${ZIG_TARGET} ${ZIG_EXTRA}) ==="
cmake -S "$PCAP_SRC" -B "$WORK/pcap-build" \
    -DCMAKE_SYSTEM_NAME=Linux \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER="$WORK/zcc" \
    -DCMAKE_AR="$WORK/zar" \
    -DCMAKE_RANLIB="$WORK/zranlib" \
    -DCMAKE_INSTALL_PREFIX="$WORK/sysroot" \
    -DBUILD_SHARED_LIBS=OFF \
    -DDISABLE_DBUS=ON \
    -DDISABLE_RDMA=ON \
    -DDISABLE_BLUETOOTH=ON \
    -DDISABLE_USB=ON \
    -DDISABLE_NETMAP=ON \
    -DDISABLE_DPDK=ON \
    -DDISABLE_DAG=ON \
    -DDISABLE_SEPTEL=ON \
    -DDISABLE_SNF=ON \
    -DDISABLE_TC=ON \
    -DBUILD_WITH_LIBNL=OFF \
    -DENABLE_REMOTE=OFF \
    -DPCAP_TYPE=linux

cmake --build "$WORK/pcap-build" --target pcap_static -j"$(nproc)"
mkdir -p "$WORK/sysroot/lib" "$WORK/sysroot/include"
cp -a "$WORK/pcap-build/libpcap.a" "$WORK/sysroot/lib/libpcap.a"
cp -a "$PCAP_SRC/pcap.h" "$PCAP_SRC/pcap-bpf.h" "$PCAP_SRC/pcap-namedb.h" "$WORK/sysroot/include/"
cp -a "$PCAP_SRC/pcap" "$WORK/sysroot/include/"

echo "=== [2/3] Building static mentohust & test_core for ${ARCH_NAME} ==="
cmake -S "$REPO_ROOT" -B "$WORK/mh-build" \
    -DCMAKE_SYSTEM_NAME=Linux \
    -DCMAKE_BUILD_TYPE=MinSizeRel \
    -DCMAKE_C_COMPILER="$WORK/zcc" \
    -DCMAKE_AR="$WORK/zar" \
    -DCMAKE_RANLIB="$WORK/zranlib" \
    -DSTATIC_BUILD=ON \
    -DPCAP_INCLUDE_DIR="$WORK/sysroot/include" \
    -DPCAP_LIBRARY="$WORK/sysroot/lib/libpcap.a" \
    -DBUILD_TESTING=ON

cmake --build "$WORK/mh-build" -j"$(nproc)"
"$WORK/zcc" --version >/dev/null
llvm-strip "$WORK/mh-build/mentohust" 2>/dev/null || strip "$WORK/mh-build/mentohust" 2>/dev/null || true

file "$WORK/mh-build/mentohust"

echo "=== [3/3] Running QEMU smoke, crypto/GBK & interactive PTY tests for ${ARCH_NAME} ==="
if [ -n "$QEMU_BIN" ] && command -v "$QEMU_BIN" >/dev/null 2>&1; then
    "$QEMU_BIN" "$WORK/mh-build/mentohust" --version
    "$QEMU_BIN" "$WORK/mh-build/test_core"
    python3 "$REPO_ROOT/tests/test_interactive_pty.py" "$QEMU_BIN" "$WORK/mh-build/mentohust"
elif [ "$ARCH_NAME" = "linux-x86_64" ] || [ "$ARCH_NAME" = "linux-i686" ]; then
    "$WORK/mh-build/mentohust" --version
    "$WORK/mh-build/test_core"
    python3 "$REPO_ROOT/tests/test_interactive_pty.py" --with-nic-discovery "$WORK/mh-build/mentohust"
fi

# Package both raw binary and .tar.gz bundle (with service files & sample config)
STAGE="$WORK/mentohust-${VERSION}-${ARCH_NAME}-static"
mkdir -p "$STAGE"
cp -a "$WORK/mh-build/mentohust" "$STAGE/mentohust"
cp -a "$REPO_ROOT/src/mentohust.conf" "$STAGE/mentohust.conf"
cp -a "$REPO_ROOT/packaging/systemd/mentohust.service" "$STAGE/mentohust.service"
cp -a "$REPO_ROOT/packaging/openwrt/files/mentohust.init" "$STAGE/openwrt-mentohust.init"
cp -a "$REPO_ROOT/README.md" "$STAGE/README.md"

cp -a "$WORK/mh-build/mentohust" "$OUT_DIR/mentohust-${VERSION}-${ARCH_NAME}-static"
tar -C "$WORK" -czf "$OUT_DIR/mentohust-${VERSION}-${ARCH_NAME}-static.tar.gz" "$(basename "$STAGE")"
echo "Successfully packaged: $OUT_DIR/mentohust-${VERSION}-${ARCH_NAME}-static(.tar.gz)"
