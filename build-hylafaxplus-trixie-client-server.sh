#!/bin/sh
set -eu

# Build HylaFAX+ for Debian Trixie or Forky, without installing packages or starting services.
# Usage: sudo sh ./build-hylafaxplus-trixie-client-server.sh hylafax-7.0.12.tar.gz
TARBALL="${1:-}"
[ -f "$TARBALL" ] || { echo "Usage: $0 hylafax-7.0.12.tar.gz" >&2; exit 2; }
TARBALL=$(realpath "$TARBALL")
BASE=$(basename "$TARBALL")
VERSION=$(printf '%s\n' "$BASE" | sed -n 's/^hylafax-\([0-9][0-9.]*\)\.tar\.gz$/\1/p')
[ "$VERSION" = 7.0.12 ] || { echo "Unsupported upstream version; review packaging and checksums first." >&2; exit 2; }
[ "$(wc -c < "$TARBALL")" -eq 1448202 ]
printf '%s  %s\n' 58c25f4c012590b4b60faf5fc60bddc1 "$TARBALL" | md5sum -c -
printf '%s  %s\n' 3c6584276dd70217da5744b3617084b55a367421a38598a415adaa590232d9f6 "$TARBALL" | sha256sum -c -
[ "$(id -u)" -eq 0 ] || { echo "Run on a disposable Debian build host as root." >&2; exit 2; }
SUITE=$( . /etc/os-release; [ "$ID" = debian ] && printf '%s' "${VERSION_CODENAME:-}" ) || { echo "Debian required." >&2; exit 2; }
PKG=hylafaxplus
case "$SUITE" in
  trixie) DEBVER="$VERSION-3~trixie1" ;;
  forky)  DEBVER="$VERSION-3+forky1" ;;
  *) echo "Debian Trixie or Forky required." >&2; exit 2 ;;
esac
SRC="hylafax-$VERSION"
WORKDIR="$PWD/build-$PKG-$VERSION"
# Never delete an existing build or source directory silently.
[ ! -e "$WORKDIR" ] || { echo "Build directory exists: $WORKDIR" >&2; exit 2; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  build-essential devscripts debhelper fakeroot pkg-config systemd \
  libtiff-dev libtiff-tools libjpeg-dev zlib1g-dev libssl-dev libpam0g-dev \
  libcap-dev libcrypt-dev libjbig-dev liblcms2-dev libldap-dev ghostscript \
  fonts-liberation gawk file bsd-mailx

mkdir "$WORKDIR"
cp "$TARBALL" "$WORKDIR/${PKG}_${VERSION}.orig.tar.gz"
cd "$WORKDIR"
tar xf "${PKG}_${VERSION}.orig.tar.gz"
cd "$SRC"
mkdir -p debian/source
printf '%s\n' '3.0 (quilt)' > debian/source/format
cat > debian/changelog <<EOF
$PKG ($DEBVER) $SUITE; urgency=medium

  * Add administrative configuration symlinks under /etc/hylafaxplus.
  * Keep native configuration paths and preserve local configurations.

 -- NeoTel packaging <packaging@neotel.invalid>  $(date -R)
EOF

cat > debian/control <<'EOF'
Source: hylafaxplus
Section: comm
Priority: optional
Maintainer: NeoTel packaging <packaging@neotel.invalid>
Build-Depends: debhelper-compat (= 13), pkg-config, libtiff-dev, libtiff-tools,
 libjpeg-dev, zlib1g-dev, libssl-dev, libpam0g-dev, libcap-dev, libcrypt-dev, libjbig-dev,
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
Suggests: netpbm
Description: HylaFAX+ server daemons and admin tools
 Fax queue, network service and modem support with native systemd units.
EOF

cat > debian/rules <<'EOF'
#!/usr/bin/make -f
export LC_ALL = C.UTF-8
# Legacy upstream C feature probes require pre-C23 function declarations.
export GCOPTS = $(shell dpkg-buildflags --get CFLAGS) -std=gnu17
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
	  --with-PATH_DPSRIP=/var/spool/hylafax/bin/ps2fax \
	  --with-FAXUID=uucp \
	  --with-FAXGID=uucp \
	  --with-TIFFBIN=/usr/bin

override_dh_auto_build:
	$(MAKE)

override_dh_auto_install:
	$(MAKE) INSTALLROOT=$(CURDIR)/debian/tmp install
	# Mutable config is seeded by postinst, not overwritten by dpkg on upgrades.
	install -d debian/tmp/usr/share/hylafaxplus/defaults-server debian/tmp/usr/share/hylafaxplus/defaults-common
	mv debian/tmp/usr/lib/fax/hfaxd.conf debian/tmp/usr/share/hylafaxplus/defaults-server/
	mv debian/tmp/usr/lib/fax/pagesizes debian/tmp/usr/lib/fax/typerules debian/tmp/usr/share/hylafaxplus/defaults-common/
	mv debian/tmp/var/spool/hylafax/etc/dialrules* debian/tmp/var/spool/hylafax/etc/cover.templ debian/tmp/usr/share/hylafaxplus/defaults-server/
	install -m 0644 debian/config.ttyTEMPLATE debian/defaults/server/config debian/tmp/usr/share/hylafaxplus/defaults-server/
	mv debian/tmp/usr/share/hylafaxplus/defaults-common debian/tmp/usr/share/hylafaxplus-common-defaults
	# Keep existing server credentials and accounting data on upgrades.
	install -d debian/tmp/usr/share/hylafaxplus
	mv debian/tmp/var/spool/hylafax/etc/hosts.hfaxd debian/tmp/usr/share/hylafaxplus/hosts.hfaxd.default
	rm -f debian/tmp/var/spool/hylafax/etc/xferfaxlog
	test ! -d debian/tmp/usr/local
	# Upstream faxsetup uses different systemd unit names.
	sed -i -e s/hylafax-faxq/hylafaxplus-server.faxq/g -e s/hylafax-hfaxd/hylafaxplus-server.hfaxd/g debian/tmp/usr/sbin/faxsetup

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
usr/share/hylafaxplus-common-defaults/*
debian/defaults/common/hyla.conf usr/share/hylafaxplus-common-defaults/
EOF

cat > debian/hylafaxplus-client.install <<'EOF'
usr/bin/*
usr/share/man/man1/*
debian/defaults/client/* usr/share/hylafaxplus-client-defaults/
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
debian/hylafaxplus-server.tmpfiles.conf usr/lib/tmpfiles.d/
debian/hylafaxplus-server.faxq.service usr/lib/systemd/system/
debian/hylafaxplus-server.hfaxd.service usr/lib/systemd/system/
debian/hylafaxplus-server.faxgetty@.service usr/lib/systemd/system/
EOF

# Administrative entry point only; keep live files at their upstream paths.
cat > debian/hylafaxplus-common.links <<'EOF'
usr/lib/fax/hyla.conf etc/hylafaxplus/hyla.conf
usr/lib/fax/pagesizes etc/hylafaxplus/pagesizes
usr/lib/fax/typerules etc/hylafaxplus/typerules
EOF

cat > debian/hylafaxplus-client.links <<'EOF'
usr/lib/fax/sendfax.conf etc/hylafaxplus/sendfax.conf
usr/lib/fax/faxmail.conf etc/hylafaxplus/faxmail.conf
usr/lib/fax/sendpage.conf etc/hylafaxplus/sendpage.conf
EOF

cat > debian/hylafaxplus-server.links <<'EOF'
usr/lib/fax/hfaxd.conf etc/hylafaxplus/hfaxd.conf
var/spool/hylafax/etc etc/hylafaxplus/spool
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

# Commented client settings retain upstream runtime defaults.
mkdir -p debian/defaults/common debian/defaults/client debian/defaults/server
cat > debian/defaults/common/hyla.conf <<'EOF'
# HylaFAX+ system-wide client configuration.
# See hylafax-client(1). Uncomment only to override the built-in defaults.
# Host: localhost
# Port: 4559
# Protocol: tcp
# Timeout: 3600
# FontMap and FontPath can be populated by faxsetup.
EOF
cat > debian/defaults/client/sendfax.conf <<'EOF'
# HylaFAX+ sendfax configuration. See sendfax(1).
# These are examples or built-in defaults; uncomment to override.
# PageSize: default
# MaxTries: 3
# MaxDials: 12
# Notify: none
# TagLine: "Example sender"
EOF
cat > debian/defaults/client/faxmail.conf <<'EOF'
# HylaFAX+ faxmail configuration. See faxmail(1).
# AutoCoverPage: yes
# FormatEnvHeaders: yes
# TrimText: no
# UseAlternativePart: 1
EOF
cat > debian/defaults/client/sendpage.conf <<'EOF'
# HylaFAX+ sendpage configuration. See sendpage(1).
# Host: localhost
# Port: 444
EOF
cat > debian/defaults/server/config <<'EOF'
# HylaFAX+ faxq configuration (hylafax-config(5)).
# Based on faxsetup defaults. REVIEW the dialing plan before starting faxq.
# The upstream defaults below use NANP (country code 1).
# For Austria, use CountryCode 43, local AreaCode without leading zero,
# LongDistancePrefix 0 and InternationalPrefix 00.
LogFacility:            daemon
CountryCode:            1
AreaCode:               000
LongDistancePrefix:     1
InternationalPrefix:    011
DialStringRules:        etc/dialrules
ServerTracing:          1
# SessionTracing:       0xFFF
EOF

# The old packages owned these mutable files directly. Save them before
# dpkg removes obsolete paths during unpack. Keep backups root-only.
# Separate preinst scripts avoid shared-file ownership between packages.
cat > debian/hylafaxplus-common.preinst <<'EOF'
#!/bin/sh
set -e
if [ "$1" = upgrade ] && dpkg --compare-versions "$2" lt 7.0.12-2~trixie1; then
  backup=/var/lib/hylafaxplus/config-migration/common
  install -d -m 0700 "$backup"
  for name in hfaxd.conf pagesizes typerules; do
    src=/usr/lib/fax/$name
    if { [ -e "$src" ] || [ -L "$src" ]; } &&
       [ ! -e "$backup/$name" ] && [ ! -L "$backup/$name" ]; then
      cp -a -- "$src" "$backup/$name"
    fi
  done
fi
#DEBHELPER#
exit 0
EOF

cat > debian/hylafaxplus-server.preinst <<'EOF'
#!/bin/sh
set -e
if [ "$1" = upgrade ] && dpkg --compare-versions "$2" lt 7.0.12-2~trixie1; then
  backup=/var/lib/hylafaxplus/config-migration/server
  install -d -m 0700 "$backup"
  for name in dialrules dialrules-pabx.be dialrules.europe dialrules.ext dialrules.sf-ba dialrules.uk dialrules.world cover.templ config.ttyTEMPLATE; do
    src=/var/spool/hylafax/etc/$name
    if { [ -e "$src" ] || [ -L "$src" ]; } &&
       [ ! -e "$backup/$name" ] && [ ! -L "$backup/$name" ]; then
      cp -a -- "$src" "$backup/$name"
    fi
  done
fi
#DEBHELPER#
exit 0
EOF

cat > debian/hylafaxplus-common.postinst <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
  backup=/var/lib/hylafaxplus/config-migration/common
  for name in hfaxd.conf pagesizes typerules; do
    dest=/usr/lib/fax/$name
    if { [ -e "$backup/$name" ] || [ -L "$backup/$name" ]; } &&
       [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
      mv -T -- "$backup/$name" "$dest"
    fi
  done
  for name in hyla.conf pagesizes typerules; do
    dest=/usr/lib/fax/$name
    if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
      install -m 0644 "/usr/share/hylafaxplus-common-defaults/$name" "$dest"
    fi
  done
fi
#DEBHELPER#
exit 0
EOF

cat > debian/hylafaxplus-client.postinst <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
  for name in sendfax.conf faxmail.conf sendpage.conf; do
    dest=/usr/lib/fax/$name
    if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
      install -m 0644 "/usr/share/hylafaxplus-client-defaults/$name" "$dest"
    fi
  done
fi
#DEBHELPER#
exit 0
EOF
chmod +x debian/hylafaxplus-common.preinst debian/hylafaxplus-server.preinst \
  debian/hylafaxplus-common.postinst debian/hylafaxplus-client.postinst

cat > debian/hylafaxplus-server.postinst <<'EOF'
#!/bin/sh
set -e
case "$1" in
  configure)
    systemd-tmpfiles --create /usr/lib/tmpfiles.d/hylafaxplus-server.tmpfiles.conf
    defaults=/usr/share/hylafaxplus/defaults-server
    backup=/var/lib/hylafaxplus/config-migration/server
    # Restore old live files first; shared package migrates hfaxd.conf.
    for src in "$defaults"/dialrules* "$defaults"/cover.templ "$defaults"/config.ttyTEMPLATE "$defaults"/config; do
      name=${src##*/}
      dest=/var/spool/hylafax/etc/$name
      if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
        if [ -e "$backup/$name" ] || [ -L "$backup/$name" ]; then
          mv -T -- "$backup/$name" "$dest"
        else
          install -o uucp -g uucp -m 0644 "$src" "$dest"
        fi
      fi
    done
    if [ ! -e /usr/lib/fax/hfaxd.conf ] && [ ! -L /usr/lib/fax/hfaxd.conf ]; then
      install -m 0644 "$defaults/hfaxd.conf" /usr/lib/fax/hfaxd.conf
    fi
    if [ ! -e /var/spool/hylafax/etc/hosts.hfaxd ] && [ ! -L /var/spool/hylafax/etc/hosts.hfaxd ]; then
      # Default to local clients only.
      install -o uucp -g uucp -m 0600 /dev/null /var/spool/hylafax/etc/hosts.hfaxd
      printf '%s\n' '^.*@localhost$' '^.*@127\.0\.0\.1$' >> /var/spool/hylafax/etc/hosts.hfaxd
    fi
    if [ ! -e /var/spool/hylafax/etc/xferfaxlog ] && [ ! -L /var/spool/hylafax/etc/xferfaxlog ]; then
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
