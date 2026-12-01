# AWS VPN for Omarchy

Control AWS Client VPN from the Omarchy top bar, including browser SSO, without keeping the AWS VPN window open.

![AWS VPN popup in Omarchy showing profile status and a connection toggle](docs/screenshot-connected.png)

The widget uses AWS's official `aws-vpn-client` CLI. Authentication stays with AWS and your identity provider; the widget does not handle SAML tokens or store credentials.

## Requirements

- Omarchy with its Quickshell plugin system (tested on Omarchy 4.5).
- AWS VPN Client **6.0.1 or later**, with `aws-vpn-client` on PATH or installed at `/opt/awsvpnclient/aws-vpn-client` (tested with 6.2.0).
- Python 3.
- At least one profile configured in the AWS VPN Client and its daemon running.

## Install

```bash
omarchy plugin add https://github.com/thesems/omarchy-aws-vpn.git
omarchy plugin enable semir.aws-vpn --before omarchy.network
```

The shield appears beside the network icon. Install the AWS client and import your VPN profile separately; installing this plugin does not change connections.

## Use

| Action | Result |
| --- | --- |
| Left-click | Open profile status and connect/disconnect controls |
| Right-click | Connect or disconnect the first profile |
| Middle-click | Refresh status |
| Up / Down, Enter | Select and toggle a profile in the popup |
| R / Escape | Refresh / close the popup |

Connect opens your browser when SSO authentication is required. The shield is green while connected and gray while disconnected. Profile cards show a status dot and connection toggle; pending connections show an amber status. Only the selected profile is affected; the plugin does not turn other VPNs off.

Use **Open AWS VPN Client** in the popup to manage profiles. Status refreshes every five seconds; change it in Setup → Plugins or with:

```bash
omarchy bar set semir.aws-vpn refreshIntervalSec 10
```

## Update or remove

```bash
omarchy plugin update semir.aws-vpn
omarchy plugin disable semir.aws-vpn
# Or remove it entirely:
omarchy plugin remove semir.aws-vpn
```

Disabling or removing the widget leaves existing VPN connections running.

## AWS client on Arch

An optional local package recipe is provided in [`packaging/`](packaging/). It repackages AWS's official 6.2.0 Debian archive, verifies its published SHA256, and installs the CLI and systemd service. AWS binaries are not included in this repository. Review the recipe and install hooks before building:

```bash
cd packaging
makepkg -si
```

Upgrading restarts the VPN daemon and interrupts active tunnels. The new daemon attempts to migrate existing profiles. Back up `~/.config/AWSVPNClient/` before upgrading. The new service is `aws-client-vpn-daemon.service`.

See [AWS release notes](https://docs.aws.amazon.com/vpn/latest/clientvpn-user/client-vpn-connect-linux-release-notes.html) and [profile migration troubleshooting](https://docs.aws.amazon.com/vpn/latest/clientvpn-user/linux-troubleshooting.html). The AWS client remains subject to AWS's own license and platform support.

## Development

```bash
python -m unittest -v test_backend.py
omarchy plugin validate .
```

`Panel.qml` provides the native popup and bar icon. `backend.py` adapts the official CLI's JSON output, with bounded reads, timeouts, literal argument passing, and generic errors. Profile names render as plain text. The tests mock AWS commands and do not touch live VPN connections.

This is an independent community plugin, not an AWS or Omarchy product.

## License

[MIT](LICENSE). AWS VPN Client is distributed separately under its own terms.
