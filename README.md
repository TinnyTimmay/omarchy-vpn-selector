# Omarchy VPN Selector 0.5.0-rc.1

An Omarchy/Quickshell bar widget for SmartDNS Proxy OpenVPN profiles, using NetworkManager and GNOME Keyring. Unofficial; provider subscription required.

## Install / upgrade
Run locally as your desktop user, not root. Dependencies: Omarchy with plugin support, Python 3, NetworkManager with networkmanager-openvpn, OpenVPN, libsecret/secret-tool with an unlocked keyring, nftables, systemd, systemd-resolved and curl. Install missing dependencies with your system package manager.

Obtain OpenVPN profiles directly from the provider. Extract them under `~/Development/omarchy-vpn-selector/profiles/` with folders such as `UDP-1194` and `TCP-443` and filenames such as `Australia-Sydney_UDP1194_SMART.ovpn`. Profiles and credentials are not bundled. Store your VPN password (not necessarily the web login password) with:

```sh
secret-tool store --label='Omarchy VPN - SmartDNS Proxy' application omarchy-vpn-selector provider smartdns credential password
```

Disarm the IPv4 guard before upgrading. From the extracted package run `bash install.sh`. Enable/add VPN Selector in Omarchy if not already visible. Enter your VPN username in Settings; choose protocol and port. The installer backs up existing plugin files outside plugin discovery. On fresh installs it creates a persistent host IPv6 guard; existing IPv6 service is retained. Existing profiles/settings/keyring are retained. The backend is bundled, so the older development backend is no longer required. Profiles still use the directory above.

## Security modes
Manual: arm a connected session explicitly; disarm before switching. Automatic: arms before plugin-managed VPN activation and updates the firewall atomically before switching; manual disconnect releases protection. Existing preferences are retained; select Automatic explicitly. Emergency recovery disarms IPv4 protection. Failed activation after arming stays blocked; recovery may be needed to resolve a new endpoint. IPv6 can be enabled/disabled from Security while disconnected and IPv4 guard disarmed. This is a host-wide IPv6 block, including when VPN is disconnected. Disabling it allows IPv6 outside the VPN. Automatic mode sets imported VPN DNS priority to -100; manual mode resets it to 0.

## Test
`python3 -m unittest -v test_alpha4 test_rc1` exercises mocked controller operations. `bash verify-security.sh` while connected and armed shows rules, routes and DNS configuration and performs connectivity probes. Optional local DNS test: `bash verify-security.sh wlan0 192.168.1.1` (replace both values with your actual interface and resolver). Inspect rejection counters and use packet capture on the physical interface to verify DNS and switching; a failed probe alone does not establish no leaks. Test emergency recovery locally before relying on the guard.

## Emergency recovery / uninstall
`sudo /usr/local/libexec/omarchy-vpn-guard disarm` or `sudo nft delete table inet omarchy_vpn_killswitch` removes only IPv4 protection. `bash uninstall.sh` removes the plugin and privileged helper/policy, retaining a plugin backup, profiles, settings, keyring and IPv6 guard. To explicitly remove the dedicated IPv6 guard too (this restores IPv6 egress):

```sh
sudo systemctl disable --now omarchy-vpn-ipv6-guard.service
sudo rm -f /etc/systemd/system/omarchy-vpn-ipv6-guard.service /etc/omarchy-vpn-ipv6-guard.nft
sudo systemctl daemon-reload
```

Neither operation changes UFW. Imported NetworkManager VPN profiles remain; delete only those you no longer need using NetworkManager. Keyring entry can be removed separately using `secret-tool clear application omarchy-vpn-selector provider smartdns credential password`.

## Limitations
Release candidate, not audited. IPv4 protection is session-only and not restored at reboot. No always-on mode, unattended reconnection or startup VPN connection. Host output only; forwarded/container traffic, LAN proxies, tunnel-interface reuse and permitted endpoint traffic are not fully protected. DNS rules block conventional external DNS outside the tunnel except allowed endpoint traffic; no comprehensive DoH/DoT leak guarantee. Negative DNS priority helps resolver selection but does not prove leak prevention. IPv6 indicator checks table presence, not rule correctness. Multiple WAN routes or ambiguous endpoints can cause safe refusal. Network changes while armed can require recovery. Live QML, nftables and packet-level tests must be completed before public stable release.

See SECURITY.md and CHANGELOG.md. Licensed under MIT. No provider profiles are included.

## Licence

MIT — see [LICENSE](LICENSE).

This is an independent community project and is not affiliated with
Omarchy or SmartDNS Proxy.
