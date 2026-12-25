#!/usr/bin/env bash
set -euo pipefail

# Builds OpenWrt .ipk (24.10 / <=24.10) or .apk (SNAPSHOT / 25.12+) using official ghcr.io/openwrt/sdk containers
# Usage: build_openwrt_pkg.sh <version> <arch> <openwrt_branch> <out_dir>

VERSION="${1:?Missing version}"
VER_CLEAN="${VERSION#v}"
ARCH="${2:?Missing OpenWrt arch (e.g. mipsel_24kc, x86_64, aarch64_cortex-a53)}"
BRANCH="${3:?Missing OpenWrt branch (e.g. 24.10 or SNAPSHOT)}"
OUT_DIR="$(realpath -m "${4:?Missing out_dir}")"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

mkdir -p "$OUT_DIR"
chmod 777 "$OUT_DIR"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

STAGE_PKG="$WORK/mentohust-pkg"
mkdir -p "$STAGE_PKG/src" "$STAGE_PKG/files"
cp -a "$REPO_ROOT/packaging/openwrt/Makefile" "$STAGE_PKG/Makefile"
sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=${VER_CLEAN}/" "$STAGE_PKG/Makefile"
cp -a "$REPO_ROOT/Makefile" "$STAGE_PKG/Makefile.standalone"
cp -a "$REPO_ROOT/src/"* "$STAGE_PKG/src/"
cp -a "$REPO_ROOT/packaging/openwrt/files/"* "$STAGE_PKG/files/"
chmod -R a+rX "$WORK"

IMAGE="ghcr.io/openwrt/sdk:${ARCH}-${BRANCH}"
echo "=== Building OpenWrt (${BRANCH}) package for ${ARCH} using ${IMAGE} ==="

docker run --rm \
    -v "$STAGE_PKG":/tmp/mentohust-pkg:ro \
    -v "$OUT_DIR":/out \
    "$IMAGE" \
    /bin/bash -exc "
        if [ -f ./setup.sh ] && [ ! -d ./scripts ]; then
            bash ./setup.sh
        fi
        ./scripts/feeds update base
        ./scripts/feeds install libpcap
        mkdir -p package/mentohust
        cp -a /tmp/mentohust-pkg/. package/mentohust/
        make defconfig
        make package/mentohust/compile V=s -j\$(nproc)
        echo '--- Built package files ---'
        find bin/packages -type f \( -name 'mentohust*.ipk' -o -name 'mentohust*.apk' \) -print
        FOUND=0
        while IFS= read -r pkg; do
            FOUND=1
            base=\$(basename \"\$pkg\")
            case \"\$base\" in
                *.apk)
                    cp -v \"\$pkg\" \"/out/mentohust-${VER_CLEAN}-r1-openwrt-${ARCH}.apk\"
                    ;;
                *.ipk)
                    cp -v \"\$pkg\" \"/out/\$base\"
                    ;;
            esac
        done < <(find bin/packages -type f \( -name 'mentohust_*.ipk' -o -name 'mentohust-*.apk' \))
        if [ \"\$FOUND\" -ne 1 ]; then
            echo 'ERROR: No mentohust package produced!' >&2
            exit 1
        fi
    "
