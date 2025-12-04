# Copyright 1999-2024 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DOTNET_PKG_COMPAT=8.0
NUGETS="
microsoft.csharp@4.7.0
microsoft.dotnet.upgradeassistant.extensions.default.analyzers@0.2.222702
microsoft.netcore.app.crossgen2.linux-x64@8.0.8
microsoft.win32.registry@5.0.0
"

inherit desktop dotnet-pkg xdg

DESCRIPTION="Eddie - VPN tunnel - UI"
HOMEPAGE="https://eddie.website"
SRC_URI="
	https://github.com/AirVPN/Eddie/archive/${PV}.tar.gz -> ${P}.tar.gz
	https://eddie.website/changelog/?software=client&format=debian&hidden=yes -> ${P}-changelog.txt
	https://api.nuget.org/v3-flatcontainer/microsoft.csharp/4.7.0/microsoft.csharp.4.7.0.nupkg
	https://api.nuget.org/v3-flatcontainer/microsoft.dotnet.upgradeassistant.extensions.default.analyzers/0.2.222702/microsoft.dotnet.upgradeassistant.extensions.default.analyzers.0.2.222702.nupkg
	https://api.nuget.org/v3-flatcontainer/microsoft.netcore.app.crossgen2.linux-x64/8.0.8/microsoft.netcore.app.crossgen2.linux-x64.8.0.8.nupkg
	https://api.nuget.org/v3-flatcontainer/microsoft.win32.registry/5.0.0/microsoft.win32.registry.5.0.0.nupkg
"

S="${WORKDIR}/Eddie-${PV}"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="amd64 ~arm64"
IUSE="appindicator"

RDEPEND="
	dev-lang/mono
	net-misc/curl
	net-vpn/openvpn
	app-admin/sudo
	sys-auth/polkit
	x11-libs/libnotify
	appindicator? ( dev-libs/libayatana-appindicator )
"

DEPEND="${RDEPEND}"
BDEPEND="
	dev-lang/mono
	dev-util/patchelf
"

PDEPEND="
	net-misc/stunnel
	net-misc/openssh
"

src_prepare() {
	dotnet-pkg_src_prepare
	
	# Make scripts executable
	chmod +x src/App.CLI.Linux/postbuild.sh || die
	chmod +x src/Lib.Platform.Linux.Native/build.sh || die
}

src_compile() {
	# Use dotnet-pkg for CLI component
	dotnet-pkg_src_compile
	
	# Build UI manually (using Mono)
	local CONFIG="Release"
	local ARCH="${CHOST%%-*}"
	
	case "${ARCH}" in
		x86_64) ARCH="x64" ;;
		aarch64) ARCH="arm64" ;;
		armv7*) ARCH="arm" ;;
	esac

	einfo "Building UI component with Mono/xbuild"
	export TERM=xterm
	# Fix locale warnings
	export LC_ALL=C.UTF-8
	local SOLUTIONPATH="src/App.Forms.Linux/App.Forms.Linux.sln"
	
	# Clean temporary files from net8 compilation
	rm -rf src/Lib.Core/bin src/Lib.Core/obj || die
	rm -rf src/Lib.Platform.Linux/bin src/Lib.Platform.Linux/obj || die
	
	# Use xbuild (Mono's build tool) instead of msbuild
	xbuild /verbosity:minimal \
		/p:Configuration="${CONFIG}" \
		/p:Platform=x64 \
		/t:Rebuild "${SOLUTIONPATH}" \
		/p:DefineConstants="EDDIEMONO4LINUX" || die "UI build failed"
	
	# Run postbuild
	src/App.Forms.Linux/postbuild.sh \
		"src/App.Forms.Linux/bin/x64/${CONFIG}/" \
		"${ARCH}" "${CONFIG}" || die "Postbuild failed"
	
	# Prepare changelog from DISTDIR
	cp "${DISTDIR}/${P}-changelog.txt" "changelog" || die
	gzip -n -9 -f "changelog" || die
}

src_install() {
	# Let dotnet-pkg handle .NET CLI artifacts
	dotnet-pkg_src_install
	
	local ARCH="${CHOST%%-*}"
	local RID="linux-${ARCH}"
	
	case "${ARCH}" in
		x86_64)
			ARCH="x64"
			RID="linux-x64"
			;;
		aarch64)
			RID="linux-arm64"
			;;
		armv7*)
			RID="linux-arm"
			;;
	esac
	
	# Install UI executable and libraries
	exeinto /usr/lib/eddie-ui
	doexe "src/App.Forms.Linux/bin/x64/Release/App.Forms.Linux.exe"
	doexe "src/App.Forms.Linux/bin/x64/Release/"*.dll
	
	# Create wrapper script for eddie-ui
	cat > "${T}/eddie-ui" <<-EOF || die
	#!/bin/bash
	exec /usr/bin/mono /usr/lib/eddie-ui/App.Forms.Linux.exe "\$@"
	EOF
	dobin "${T}/eddie-ui"
	
	# Install resources
	insinto /usr/share/eddie-ui
	doins resources/eddie-vpn.txt
	doins resources/manifest.json
	doins resources/libraries.txt
	doins resources/gpl3.txt
	doins resources/cacert.pem
	doins resources/iso-3166.json
	
	insinto /usr/share/eddie-ui/lang
	doins resources/lang/inv.json
	
	insinto /usr/share/eddie-ui/icons
	doins resources/icons/*.png
	doins resources/icons/*.ico
	
	insinto /usr/share/eddie-ui/providers
	doins resources/providers/*.json
	
	dodoc "repository/linux_arch/bundle/eddie-ui/usr/share/doc/eddie-ui/copyright"
	dodoc "changelog.gz"
	
	insinto /usr/share/polkit-1/actions
	doins "repository/linux_arch/bundle/eddie-ui/usr/share/polkit-1/actions/org.airvpn.eddie.ui.elevated.policy"
	
	# Install CLI and native libraries
	exeinto /usr/lib/eddie-ui
	doexe "src/App.CLI.Linux/bin/Release/net8.0/${RID}/libLib.Platform.Linux.Native.so"
	doexe "src/App.CLI.Linux/bin/Release/net8.0/${RID}/eddie-cli-elevated"
	doexe "src/App.CLI.Linux/bin/Release/net8.0/${RID}/eddie-cli-elevated-service"
	
	# Install UI-specific files
	doexe "src/App.Forms.Linux.Tray/bin/eddie-tray"
	
	doicon "repository/linux_arch/bundle/eddie-ui/usr/share/pixmaps/eddie-ui.png"
	domenu "repository/linux_arch/bundle/eddie-ui/usr/share/applications/eddie-ui.desktop"
}

pkg_postinst() {
	xdg_pkg_postinst
	
	elog "Eddie UI has been installed."
	elog "This is a VPN client that supports OpenVPN and WireGuard protocols."
	elog ""
	elog "To use Eddie UI, configure it with your VPN provider's settings."
	elog "The application can be started from the applications menu or by running 'eddie-ui'."
	elog ""
	elog "Note: The UI runs via Mono runtime. Make sure dev-lang/mono is installed."
	
	if use appindicator; then
		elog ""
		elog "System tray support enabled via libayatana-appindicator."
	fi
}