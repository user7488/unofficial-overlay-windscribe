# Copyright 2024 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit unpacker xdg-utils systemd

DESCRIPTION="Windscribe GUI tool for Linux"
HOMEPAGE="https://windscribe.com/guides/linux"
SRC_URI="https://deploy.totallyacdn.com/desktop-apps/${PV}/windscribe_${PV}_amd64.pkg.tar.zst"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="amd64"
RESTRICT="strip"

RDEPEND="
    acct-group/windscribe
    acct-user/windscribe
    sys-libs/libcap
    net-firewall/nftables
    net-dns/c-ares
    media-libs/freetype
    x11-themes/hicolor-icon-theme
    sys-apps/systemd
    >=sys-libs/glibc-2.28
    dev-libs/glib
    sys-libs/zlib
    sys-apps/dbus
    media-libs/libglvnd
    media-libs/fontconfig
    x11-libs/libX11
    x11-libs/libxkbcommon
    x11-libs/libxcb
    sys-apps/net-tools
    x11-libs/xcb-util-wm
    x11-libs/xcb-util-image
    x11-libs/xcb-util-keysyms
    x11-libs/xcb-util-renderutil
    app-admin/sudo
    sys-apps/shadow
"

DEPEND="${RDEPEND}"
BDEPEND="
    app-arch/zstd
    sys-libs/libcap
"

QA_PREBUILT="*"

S="${WORKDIR}"

src_install() {
    # Copy most directories preserving their structure
    cp -r "${S}"/{etc,opt} "${D}/" || die
    
    # Handle usr directory contents with correct paths
    dodir /usr/share
    cp -r "${S}"/usr/share/* "${D}"/usr/share/ || die

    # Fix polkit path
    dodir /usr/share/polkit-1
    mv "${S}"/usr/polkit-1/actions "${D}"/usr/share/polkit-1/ || die

    # Install systemd files
    systemd_dounit "${S}"/usr/lib/systemd/system/windscribe-helper.service
    systemd_dounit "${S}"/usr/lib/systemd/system-preset/69-windscribe-helper.preset

    # Fix permissions on systemd unit
    chmod -x "${D}"/usr/lib/systemd/system/windscribe-helper.service || die

    # Create required directories
    keepdir /var/run/windscribe || die
    fowners windscribe:windscribe /var/run/windscribe || die
    fperms 755 /var/run/windscribe || die

    # Ensure correct ownership and permissions for windscribe directory
    fowners -R windscribe:windscribe /opt/windscribe || die
    fperms 755 /opt/windscribe || die

    # Ensure binaries are executable
    local binaries=(
        "Windscribe"
        "helper"
        "windscribe-authhelper"
        "windscribe-cli"
        "windscribectrld"
        "windscribeopenvpn"
        "windscribewireguard"
        "windscribewstunnel"
    )

    for binary in "${binaries[@]}"; do
        fperms 755 "/opt/windscribe/${binary}" || die
        # Add capabilities to change user/group ID
        setcap cap_setgid,cap_setuid+ep "${D}/opt/windscribe/${binary}" || die
    done
}

pkg_postinst() {
    xdg_icon_cache_update

    # Enable and start the helper service
    systemd_reenable windscribe-helper.service
    if ! systemctl is-active --quiet windscribe-helper.service; then
        systemctl start windscribe-helper.service || elog "Failed to start windscribe-helper.service"
    fi

    elog "Windscribe has been installed with the necessary capabilities to change user/group."
    elog "The windscribe-helper service has been installed and started."
    elog "You can now run Windscribe as a regular user."
}

pkg_postrm() {
    xdg_icon_cache_update
    
    # Stop and disable the helper service
    if systemctl is-active --quiet windscribe-helper.service; then
        systemctl stop windscribe-helper.service
        systemctl disable windscribe-helper.service
    fi
}

