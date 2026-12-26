# HylaFAX+ for Debian Trixie

Unofficial Debian packaging for **HylaFAX+** from [SourceForge](https://hylafax.sourceforge.io/), not the separate HylaFAX.org project shipped by Debian.

- Upstream: 7.0.12
- Target: Debian 13 (Trixie), amd64
- Packages: `hylafaxplus-common` (shared libraries and data), `hylafaxplus-client`, `hylafaxplus-server`
- Native systemd units; no SysV init links. Daemons start as root; faxq manages its own privilege drop to uucp.
- No automatic installation or service start on the build host.

## Build locally

On a clean Debian 13 host, obtain the tarball from the [upstream release page](https://hylafax.sourceforge.io/news/7.0.12.php.html).

```sh
sudo sh ./build-hylafaxplus-trixie-client-server.sh hylafax-7.0.12.tar.gz
```

The build script verifies the published upstream size and MD5 for 7.0.12, plus a SHA-256 calculated from matching archives downloaded from three SourceForge mirrors. These checks do not constitute a signed authenticity proof. A new upstream release requires reviewing its checksums and packaging.

## CI

Open **Actions → Debian Trixie amd64** to run the build manually or download the artifact from a completed run. The job builds in a fresh Debian Trixie container. The artifact includes binary packages, the source package when available, and checksums. Builds are unsigned.

## Install

On the target host (not the CI runner), install the desired packages using APT local paths. For client-only installations, the server package is not required.

```sh
apt install ./hylafaxplus-common_*_amd64.deb ./hylafaxplus-client_*_amd64.deb
apt install ./hylafaxplus-server_*_amd64.deb
```

The optional `netpbm-floyd` dithering mode introduced in 7.0.12 requires `netpbm` (suggested by the server package).

For a new server, review the upstream configuration and initialize the spool with `faxsetup` before starting services. Do not select automatic SysV service startup. Configure access control in `/var/spool/hylafax/etc/hosts.hfaxd` before exposing TCP port 4559. The example modem configuration requires local adaptation.

```sh
cd /var/spool/hylafax
cp -n etc/config.ttyTEMPLATE etc/config.ttyIAX00
# Edit the modem config and configure iaxmodem separately.
systemctl daemon-reload
systemctl enable --now hylafaxplus-server.faxq.service
systemctl enable --now hylafaxplus-server.hfaxd.service
systemctl enable --now hylafaxplus-server.faxgetty@ttyIAX00.service
```

On an existing installation, back up configuration, spool and queued jobs before replacing any packages. These packages conflict with the Debian HylaFAX packages with overlapping paths. No real fax number, credentials or site-specific scripts are included. Upstream code and its license are provided by the original tarball; see its COPYRIGHT file.
