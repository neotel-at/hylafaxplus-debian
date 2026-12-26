# HylaFAX+ for Debian Trixie and Forky

Unofficial Debian packaging for **HylaFAX+** from [SourceForge](https://hylafax.sourceforge.io/), not the separate HylaFAX.org project shipped by Debian.

- Upstream: 7.0.12
- Debian 13 (Trixie), amd64: `7.0.12-2~trixie1`
- Debian 14 (Forky/testing), amd64: `7.0.12-2+forky1` (sorts above the Trixie version)
- Packages: `hylafaxplus-common` (shared libraries and data), `hylafaxplus-client`, `hylafaxplus-server`
- Native systemd units; no SysV init links. Daemons start as root; faxq manages its own privilege drop to uucp.
- No automatic installation or service start on the build host.

## Build locally

On a clean Debian 13 (Trixie) or Debian 14 (Forky) host, obtain the tarball from the [upstream release page](https://hylafax.sourceforge.io/news/7.0.12.php.html).

```sh
sudo sh ./build-hylafaxplus-trixie-client-server.sh hylafax-7.0.12.tar.gz
```

The build script verifies the published upstream size and MD5 for 7.0.12, plus a SHA-256 calculated from matching archives downloaded from three SourceForge mirrors. These checks do not constitute a signed authenticity proof. A new upstream release requires reviewing its checksums and packaging.

## CI

Open **Actions → Debian Trixie amd64** or **Debian Forky amd64** to run the build manually or download the distribution-specific artifact from a completed run. Each job builds against its own Debian container and library versions. Forky is a testing distribution; packages may need rebuilding as its dependencies evolve. Do not mix the artifacts from different distributions. The artifact includes binary packages, the source package when available, and checksums. Builds are unsigned.

## Install

On the target host (not the CI runner), install the desired packages using APT local paths. For client-only installations, the server package is not required.

```sh
apt install ./hylafaxplus-common_*_amd64.deb ./hylafaxplus-client_*_amd64.deb
apt install ./hylafaxplus-server_*_amd64.deb
```

The optional `netpbm-floyd` dithering mode introduced in 7.0.12 requires `netpbm` (suggested by the server package).

### Configuration defaults

Packages ship immutable defaults under `/usr/share/hylafaxplus-common-defaults/`, `/usr/share/hylafaxplus-client-defaults/` and `/usr/share/hylafaxplus/defaults-server/`. During installation, the maintainer scripts create the following live files **only if absent**:

| Package | Live configuration |
| --- | --- |
| common | `/usr/lib/fax/hyla.conf`, `pagesizes`, `typerules` |
| client | `/usr/lib/fax/sendfax.conf`, `faxmail.conf`, `sendpage.conf` |
| server | `/usr/lib/fax/hfaxd.conf`, `/var/spool/hylafax/etc/config`, `config.ttyTEMPLATE`, `dialrules*`, `cover.templ`, `hosts.hfaxd` |

The client files contain commented examples so that built-in defaults and environment variables still work. The queue-manager file contains the upstream `faxsetup` defaults (NANP); **edit the dialing plan before starting the server**. For Austria use CountryCode 43, your local AreaCode without a leading zero, LongDistancePrefix 0 and InternationalPrefix 00.

This packaging revision migrates the previously package-owned mutable files during upgrades. Existing live settings are kept, not replaced by revised defaults. These files are deliberately not dpkg conffiles: the live files survive removal/purge and can be removed manually after backup. Any migration copies that could not be restored are kept under `/var/lib/hylafaxplus/config-migration/`. To reset a file, back it up and explicitly copy the relevant pristine template.

For a new server, edit the scheduler configuration and initialize the spool with `faxsetup -server` before starting services. Because the scheduler file already exists, faxsetup will not prompt for its dialing parameters. `setup.cache` and `setup.modem` are generated on the target host, not packaged. Decline automatic service restart during setup until you have configured access control in `/var/spool/hylafax/etc/hosts.hfaxd` and reviewed the modem configuration. The example modem configuration requires local adaptation.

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
