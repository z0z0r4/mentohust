#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:?Usage: $0 <version> <arch> <binary_path> <output_dir>}"
VERSION="${VERSION#v}"
ARCH="${2:?Missing arch (x86_64 or aarch64)}"
BIN_PATH="$(realpath "${3:?Missing binary_path}")"
OUT_DIR="$(realpath -m "${4:?Missing output_dir}")"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

mkdir -p "$OUT_DIR"

case "$ARCH" in
    x86_64|amd64)
        DEB_ARCH="amd64"
        RPM_ARCH="x86_64"
        ;;
    aarch64|arm64)
        DEB_ARCH="arm64"
        RPM_ARCH="aarch64"
        ;;
    *)
        echo "Unsupported arch: $ARCH" >&2
        exit 1
        ;;
esac

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ---------------- 1. Build .deb ----------------
DEB_ROOT="$WORK/deb"
mkdir -p "$DEB_ROOT/DEBIAN" \
         "$DEB_ROOT/usr/bin" \
         "$DEB_ROOT/etc" \
         "$DEB_ROOT/usr/lib/systemd/system" \
         "$DEB_ROOT/usr/share/man/man1" \
         "$DEB_ROOT/usr/share/doc/mentohust"

install -m 0755 "$BIN_PATH" "$DEB_ROOT/usr/bin/mentohust"
install -m 0600 "$REPO_ROOT/src/mentohust.conf" "$DEB_ROOT/etc/mentohust.conf"
install -m 0644 "$REPO_ROOT/packaging/systemd/mentohust.service" "$DEB_ROOT/usr/lib/systemd/system/mentohust.service"
install -m 0644 "$REPO_ROOT/packaging/systemd/mentohust@.service" "$DEB_ROOT/usr/lib/systemd/system/mentohust@.service"
gzip -9nc "$REPO_ROOT/mentohust.1" > "$DEB_ROOT/usr/share/man/man1/mentohust.1.gz"
chmod 0644 "$DEB_ROOT/usr/share/man/man1/mentohust.1.gz"

cat > "$DEB_ROOT/DEBIAN/control" <<EOF
Package: mentohust
Version: ${VERSION}-1
Section: net
Priority: optional
Architecture: ${DEB_ARCH}
Depends: libc6, libpcap0.8t64 | libpcap0.8
Maintainer: z0z0r4 <z0z0r4@outlook.com>
Homepage: https://github.com/z0z0r4/mentohust
Description: Ruijie V2/V3/V4 and Cernet 802.1X campus network supplicant
 Modernized MentoHUST 802.1X supplicant with Ruijie V4 (--service) support,
 zero-dependency GBK-to-UTF-8 message decoding, and native systemd supervision.
EOF

cat > "$DEB_ROOT/DEBIAN/conffiles" <<EOF
/etc/mentohust.conf
EOF

cat > "$DEB_ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ -d /run/systemd/system ]; then
    systemctl --system daemon-reload >/dev/null 2>&1 || true
fi
exit 0
EOF

cat > "$DEB_ROOT/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "remove" ] && [ -d /run/systemd/system ]; then
    systemctl --no-reload disable --now mentohust.service >/dev/null 2>&1 || true
fi
exit 0
EOF

chmod 0755 "$DEB_ROOT/DEBIAN/postinst" "$DEB_ROOT/DEBIAN/prerm"

DEB_OUT="$OUT_DIR/mentohust_${VERSION}-1_${DEB_ARCH}.deb"
dpkg-deb --build --root-owner-group "$DEB_ROOT" "$DEB_OUT"
echo "Built DEB: $DEB_OUT"

# ---------------- 2. Build .rpm ----------------
RPM_TOP="$WORK/rpmbuild"
mkdir -p "$RPM_TOP"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}

cat > "$RPM_TOP/SPECS/mentohust.spec" <<EOF
%global debug_package %{nil}
%define _build_id_links none

Name:           mentohust
Version:        ${VERSION}
Release:        1
Summary:        Ruijie V2/V3/V4 and Cernet 802.1X campus network supplicant
License:        GPL-3.0-only
URL:            https://github.com/z0z0r4/mentohust
Requires:       libpcap

%description
Modernized MentoHUST 802.1X supplicant with Ruijie V4 (--service) support,
zero-dependency GBK-to-UTF-8 message decoding, and native systemd supervision.

%install
rm -rf %{buildroot}
install -d %{buildroot}/usr/bin
install -d %{buildroot}/etc
install -d %{buildroot}/usr/lib/systemd/system
install -d %{buildroot}/usr/share/man/man1
install -m 0755 "${BIN_PATH}" %{buildroot}/usr/bin/mentohust
install -m 0600 "${REPO_ROOT}/src/mentohust.conf" %{buildroot}/etc/mentohust.conf
install -m 0644 "${REPO_ROOT}/packaging/systemd/mentohust.service" %{buildroot}/usr/lib/systemd/system/mentohust.service
install -m 0644 "${REPO_ROOT}/packaging/systemd/mentohust@.service" %{buildroot}/usr/lib/systemd/system/mentohust@.service
gzip -9nc "${REPO_ROOT}/mentohust.1" > %{buildroot}/usr/share/man/man1/mentohust.1.gz
chmod 0644 %{buildroot}/usr/share/man/man1/mentohust.1.gz

%post
if [ -d /run/systemd/system ]; then
    systemctl --system daemon-reload >/dev/null 2>&1 || true
fi

%preun
if [ \$1 -eq 0 ] && [ -d /run/systemd/system ]; then
    systemctl --no-reload disable --now mentohust.service >/dev/null 2>&1 || true
fi

%files
%attr(0755,root,root) /usr/bin/mentohust
%config(noreplace) %attr(0600,root,root) /etc/mentohust.conf
%attr(0644,root,root) /usr/lib/systemd/system/mentohust.service
%attr(0644,root,root) /usr/lib/systemd/system/mentohust@.service
%attr(0644,root,root) /usr/share/man/man1/mentohust.1.gz
EOF

rpmbuild --define "_topdir $RPM_TOP" --target "$RPM_ARCH" -bb "$RPM_TOP/SPECS/mentohust.spec"
find "$RPM_TOP/RPMS" -name "*.rpm" -exec cp -v {} "$OUT_DIR/" \;
