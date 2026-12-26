#!/bin/sh
set -eu

# Build HylaFAX+ for Debian Trixie, without installing packages or starting services.
# Usage: sudo sh ./build-hylafaxplus-trixie-client-server.sh hylafax-7.0.11.tar.gz
TARBALL="${1:-}"
[ -f "$TARBALL" ] || { echo "Usage: $0 hylafax-7.0.11.tar.gz" >&2; exit 2; }
TARBALL=$(realpath "$TARBALL")
BASE=$(basename "$TARBALL")
VERSION=$(printf '%s\n' "$BASE" | sed -n 's/^hylafax-\([0-9][0-9.]*\)\.tar\.gz$/\1/p')
[ "$VERSION" = 7.0.11 ] || { echo "Unsupported upstream version; review packaging and checksums first." >&2; exit 2; }
[ "$(wc -c < "$TARBALL")" -eq 1440406 ]
printf '%s  %s\n' 5c69915169456cd37d371470b3d6171f "$TARBALL" | md5sum -c -
printf '%s  %s\n' d696df653b1c59664fddd2c703edc77ed42766a16b2ce19c958933d76fd62287 "$TARBALL" | sha256sum -c -
[ "$(id -u)" -eq 0 ] || { echo "Run on a disposable Trixie build host as root." >&2; exit 2; }
. /etc/os-release
[ "$ID" = debian ] && [ "$VERSION_CODENAME" = trixie ] || { echo "Debian Trixie required." >&2; exit 2; }

PKG=hylafaxplus
DEBVER="$VERSION-1~trixie1"
SRC="hylafax-$VERSION"
WORKDIR="$PWD/build-$PKG-$VERSION"
# Never delete an existing build or source directory silently.
[ ! -e "$WORKDIR" ] || { echo "Build directory exists: $WORKDIR" >&2; exit 2; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  build-essential devscripts debhelper fakeroot pkg-config systemd \
  libtiff-dev libtiff-tools libjpeg-dev zlib1g-dev libssl-dev libpam0g-dev \
  libcap-dev libjbig-dev liblcms2-dev libldap-dev ghostscript \
  fonts-liberation gawk file bsd-mailx

mkdir "$WORKDIR"
cp "$TARBALL" "$WORKDIR/${PKG}_${VERSION}.orig.tar.gz"
cd "$WORKDIR"
tar xf "${PKG}_${VERSION}.orig.tar.gz"
cd "$SRC"
mkdir -p debian/source
printf '%s\n' '3.0 (quilt)' > debian/source/format
cat > debian/changelog <<EOF
$PKG ($DEBVER) trixie; urgency=medium

  * Build HylaFAX+ $VERSION with native systemd units for Debian Trixie.

 -- NeoTel packaging <packaging@neotel.invalid>  $(date -R)
EOF

cat > debian/control <<'EOF'
Source: hylafaxplus
Section: comm
Priority: optional
Maintainer: NeoTel packaging <packaging@neotel.invalid>
Build-Depends: debhelper-compat (= 13), pkg-config, libtiff-dev, libtiff-tools,
 libjpeg-dev, zlib1g-dev, libssl-dev, libpam0g-dev, libcap-dev, libjbig-dev,
 liblcms2-dev, libldap-dev, ghostscript, fonts-liberation, gawk, file, bsd-mailx
Standards-Version: 4.7.0
Rules-Requires-Root: binary-targets
Homepage: https://hylafax.sourceforge.io/

Package: hylafaxplus-common
Architecture: any
Depends: ${misc:Depends}, ${shlibs:Depends}
Conflicts: hylafax-client, hylafax-server, hylafax
Description: HylaFAX+ shared libraries and data
 Shared libraries and configuration templates used by HylaFAX+.

Package: hylafaxplus-client
Architecture: any
Depends: ${misc:Depends}, ${shlibs:Depends}, hylafaxplus-common (= ${binary:Version})
Conflicts: hylafax-client, hylafax
Description: HylaFAX+ client utilities
 Submit fax jobs and query or manage the server queue.

Package: hylafaxplus-server
Architecture: any
Depends: ${misc:Depends}, ${shlibs:Depends}, hylafaxplus-common (= ${binary:Version}),
 hylafaxplus-client (= ${binary:Version}), systemd, base-passwd, ghostscript, libtiff-tools
Conflicts: hylafax-server, hylafax
Description: HylaFAX+ server daemons and admin tools
 Fax queue, network service and modem support with native systemd units.
EOF

cat > debian/rules <<'EOF'
#!/usr/bin/make -f
export LC_ALL = C.UTF-8
%:
	dh $@

override_dh_auto_configure:
	./configure --nointeractive \
	  --with-DIR_BIN=/usr/bin \
	  --with-DIR_SBIN=/usr/sbin \
	  --with-DIR_LIBEXEC=/usr/sbin \
	  --with-DIR_LIB=/usr/lib \
	  --with-DIR_LIBDATA=/usr/lib/fax \
	  --with-DIR_MAN=/usr/share/man \
	  --with-DIR_SPOOL=/var/spool/hylafax \
	  --with-FAXUID=uucp \
	  --with-FAXGID=uucp \
	  --with-TIFFBIN=/usr/bin

override_dh_auto_build:
	$(MAKE)

override_dh_auto_install:
	$(MAKE) INSTALLROOT=$(CURDIR)/debian/tmp install
	# Keep existing server credentials and accounting data on upgrades.
	install -d debian/tmp/usr/share/hylafaxplus
	mv debian/tmp/var/spool/hylafax/etc/hosts.hfaxd debian/tmp/usr/share/hylafaxplus/hosts.hfaxd.default
	rm -f debian/tmp/var/spool/hylafax/etc/xferfaxlog
	test ! -d debian/tmp/usr/local

override_dh_installsystemd:
	# Leave services disabled and stopped until the administrator configures the server.
	dh_installsystemd --no-enable --no-start

override_dh_auto_clean:
	dh_auto_clean
	rm -f config.log port.h
EOF
chmod +x debian/rules
cp COPYRIGHT debian/copyright

cat > debian/not-installed <<'EOF'
etc/init.d/*
etc/rc0.d/*
etc/rc1.d/*
etc/rc2.d/*
etc/rc3.d/*
etc/rc4.d/*
etc/rc5.d/*
etc/rc6.d/*
EOF

cat > debian/hylafaxplus-common.install <<'EOF'
usr/lib/fax/*
usr/lib/libfax*.so*
usr/sbin/textfmt
usr/share/man/man5/*
EOF

cat > debian/hylafaxplus-client.install <<'EOF'
usr/bin/*
usr/share/man/man1/*
EOF

cat > debian/hylafaxplus-server.install <<'EOF'
usr/sbin/choptest
usr/sbin/cqtest
usr/sbin/dialtest
usr/sbin/edit-faxcover
usr/sbin/faxabort
usr/sbin/faxaddmodem
usr/sbin/faxadduser
usr/sbin/faxanswer
usr/sbin/faxconfig
usr/sbin/faxcron
usr/sbin/faxdeluser
usr/sbin/faxfetch
usr/sbin/faxgetty
usr/sbin/faxinfo
usr/sbin/faxlock
usr/sbin/faxmodem
usr/sbin/faxmsg
usr/sbin/faxq
usr/sbin/faxqclean
usr/sbin/faxquit
usr/sbin/faxsend
usr/sbin/faxsetup
usr/sbin/faxsetup.bsdi
usr/sbin/faxsetup.irix
usr/sbin/faxsetup.linux
usr/sbin/faxstate
usr/sbin/faxwatch
usr/sbin/hfaxd
usr/sbin/lockname
usr/sbin/ondelay
usr/sbin/pagesend
usr/sbin/probemodem
usr/sbin/recvstats
usr/sbin/tagtest
usr/sbin/tiffcheck
usr/sbin/tsitest
usr/sbin/typetest
usr/sbin/xferfaxstats
usr/share/man/man8/*
var/spool/hylafax/*
usr/share/hylafaxplus/*
debian/config.ttyTEMPLATE var/spool/hylafax/etc/
debian/hylafaxplus-server.tmpfiles.conf usr/lib/tmpfiles.d/
debian/hylafaxplus-server.faxq.service usr/lib/systemd/system/
debian/hylafaxplus-server.hfaxd.service usr/lib/systemd/system/
debian/hylafaxplus-server.faxgetty@.service usr/lib/systemd/system/
EOF

cat > debian/hylafaxplus-server.faxq.service <<'EOF'
[Unit]
Description=HylaFAX+ Queue Manager (faxq)
After=network.target

[Service]
Type=forking
ExecStart=/usr/sbin/faxq
WorkingDirectory=/var/spool/hylafax
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cat > debian/hylafaxplus-server.hfaxd.service <<'EOF'
[Unit]
Description=HylaFAX+ Network Daemon (hfaxd)
After=network.target hylafaxplus-server.faxq.service
Requires=hylafaxplus-server.faxq.service

[Service]
Type=simple
ExecStart=/usr/sbin/hfaxd -d -i 4559
WorkingDirectory=/var/spool/hylafax
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cat > debian/hylafaxplus-server.faxgetty@.service <<'EOF'
[Unit]
Description=HylaFAX+ faxgetty on %I
After=network.target hylafaxplus-server.faxq.service
Requires=hylafaxplus-server.faxq.service

[Service]
Type=simple
ExecStart=/usr/sbin/faxgetty /dev/%I
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cat > debian/hylafaxplus-server.tmpfiles.conf <<'EOF'
d /var/spool/hylafax 0750 uucp uucp -
d /var/log/hylafax 0750 uucp uucp -
d /var/spool/hylafax/etc 0750 uucp uucp -
d /var/spool/hylafax/client 0750 uucp uucp -
d /var/spool/hylafax/dev 0750 uucp uucp -
d /var/spool/hylafax/recvq 0750 uucp uucp -
d /var/spool/hylafax/sendq 0700 uucp uucp -
d /var/spool/hylafax/doneq 0700 uucp uucp -
d /var/spool/hylafax/docq 0700 uucp uucp -
d /var/spool/hylafax/log 0750 uucp uucp -
d /var/spool/hylafax/tmp 0700 uucp uucp -
d /var/spool/hylafax/info 0750 uucp uucp -
d /var/spool/hylafax/status 0750 uucp uucp -
d /var/spool/hylafax/archive 0700 uucp uucp -
d /var/spool/hylafax/pollq 0700 uucp uucp -
EOF

cat > debian/config.ttyTEMPLATE <<'EOF'
# Example IAXmodem configuration. Adapt before use.
CountryCode:            43
AreaCode:               000
FAXNumber:              +430000000000
LongDistancePrefix:     0
InternationalPrefix:    00
DialStringRules:        etc/dialrules
ServerTracing:          1
SessionTracing:         11
RecvFileMode:           0600
LogFileMode:            0600
DeviceMode:             0600
RingsBeforeAnswer:      1
SpeakerVolume:          off
GettyArgs:              "-h %l dx_%s"
LocalIdentifier:        "Faxserver"
TagLineFont:            etc/lutRS18.pcf
TagLineFormat:          "%%l|%c|Seite %%P/%%T"
TagLineLocale:          de_AT.UTF-8
MaxRecvPages:           50
LogRecv:                no
LogSend:                no
LogCalls:               no
# DynamicConfig:        etc/your-local-script.sh
# FaxRcvdCmd:           etc/your-receive-script.sh
UseJobTSI:              true
ModemSetOriginCmd:      "AT+VSID=%d"
ModemReadyState:        D
ModemType:              Class1
ModemResetCmds:         "ATH1\nAT+VCID=1"
ModemReadyCmds:         ATH0
Class1AdaptRecvCmd:     AT+FAR=1
Class1TMConnectDelay:   400
Class1RMQueryCmd:       "!24,48,72,96,121,122,145,146"
CallIDPattern:          "NMBR="
CallIDPattern:          "NAME="
CallIDPattern:          "ANID="
CallIDPattern:          "NDID="
EOF

cat > debian/hylafaxplus-server.postinst <<'EOF'
#!/bin/sh
set -e
case "$1" in
  configure)
    systemd-tmpfiles --create /usr/lib/tmpfiles.d/hylafaxplus-server.tmpfiles.conf
    if [ ! -e /var/spool/hylafax/etc/hosts.hfaxd ]; then
      # Default to local clients only. Review upstream syntax before exposing the server.
      install -o uucp -g uucp -m 0600 /dev/null /var/spool/hylafax/etc/hosts.hfaxd
      printf '%s\n' '^localhost
    fi
    if [ ! -e /var/spool/hylafax/etc/xferfaxlog ]; then
      install -o uucp -g uucp -m 0600 /dev/null /var/spool/hylafax/etc/xferfaxlog
    fi
    ;;
esac
#DEBHELPER#
exit 0
EOF
chmod +x debian/hylafaxplus-server.postinst

# Original upstream archive is already present under dpkg-source's required name.
debuild -us -uc
cd ..
ARCH=$(dpkg --print-architecture)
COMMON_DEB="${PKG}-common_${DEBVER}_${ARCH}.deb"
CLIENT_DEB="${PKG}-client_${DEBVER}_${ARCH}.deb"
SERVER_DEB="${PKG}-server_${DEBVER}_${ARCH}.deb"
for deb in "$COMMON_DEB" "$CLIENT_DEB" "$SERVER_DEB"; do
  test -s "$deb"
done
printf '\nBuild complete: %s\n' "$WORKDIR"
printf 'apt install ./%s ./%s ./%s\n' "$COMMON_DEB" "$CLIENT_DEB" "$SERVER_DEB"
printf '%s\n' 'After faxsetup and access control configuration:' \
  'systemctl enable --now hylafaxplus-server.faxq.service' \
  'systemctl enable --now hylafaxplus-server.hfaxd.service' \
  'systemctl enable --now hylafaxplus-server.faxgetty@ttyIAX00.service'
 '^127\\.0\\.0\\.1
    fi
    if [ ! -e /var/spool/hylafax/etc/xferfaxlog ]; then
      install -o uucp -g uucp -m 0600 /dev/null /var/spool/hylafax/etc/xferfaxlog
    fi
    ;;
esac
#DEBHELPER#
exit 0
EOF
chmod +x debian/hylafaxplus-server.postinst

# Original upstream archive is already present under dpkg-source's required name.
debuild -us -uc
cd ..
ARCH=$(dpkg --print-architecture)
COMMON_DEB="${PKG}-common_${DEBVER}_${ARCH}.deb"
CLIENT_DEB="${PKG}-client_${DEBVER}_${ARCH}.deb"
SERVER_DEB="${PKG}-server_${DEBVER}_${ARCH}.deb"
for deb in "$COMMON_DEB" "$CLIENT_DEB" "$SERVER_DEB"; do
  test -s "$deb"
done
printf '\nBuild complete: %s\n' "$WORKDIR"
printf 'apt install ./%s ./%s ./%s\n' "$COMMON_DEB" "$CLIENT_DEB" "$SERVER_DEB"
printf '%s\n' 'After faxsetup and access control configuration:' \
  'systemctl enable --now hylafaxplus-server.faxq.service' \
  'systemctl enable --now hylafaxplus-server.hfaxd.service' \
  'systemctl enable --now hylafaxplus-server.faxgetty@ttyIAX00.service'
 >> /var/spool/hylafax/etc/hosts.hfaxd
    fi
    if [ ! -e /var/spool/hylafax/etc/xferfaxlog ]; then
      install -o uucp -g uucp -m 0600 /dev/null /var/spool/hylafax/etc/xferfaxlog
    fi
    ;;
esac
#DEBHELPER#
exit 0
EOF
chmod +x debian/hylafaxplus-server.postinst

# Original upstream archive is already present under dpkg-source's required name.
debuild -us -uc
cd ..
ARCH=$(dpkg --print-architecture)
COMMON_DEB="${PKG}-common_${DEBVER}_${ARCH}.deb"
CLIENT_DEB="${PKG}-client_${DEBVER}_${ARCH}.deb"
SERVER_DEB="${PKG}-server_${DEBVER}_${ARCH}.deb"
for deb in "$COMMON_DEB" "$CLIENT_DEB" "$SERVER_DEB"; do
  test -s "$deb"
done
printf '\nBuild complete: %s\n' "$WORKDIR"
printf 'apt install ./%s ./%s ./%s\n' "$COMMON_DEB" "$CLIENT_DEB" "$SERVER_DEB"
printf '%s\n' 'After faxsetup and access control configuration:' \
  'systemctl enable --now hylafaxplus-server.faxq.service' \
  'systemctl enable --now hylafaxplus-server.hfaxd.service' \
  'systemctl enable --now hylafaxplus-server.faxgetty@ttyIAX00.service'
