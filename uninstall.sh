#!/bin/bash
set -euo pipefail
[[ $EUID != 0 ]] || { echo 'Run as desktop user'; exit 1; }
export PAGER=cat SYSTEMD_PAGER=cat
plugin="$HOME/.config/omarchy/plugins/local.vpn-selector"
backup="$HOME/Development/omarchy-vpn-selector/backups/uninstall-$(date +%Y%m%d-%H%M%S)"
sudo -v
if [[ -d "$plugin" ]]; then
  omarchy-shell shell setPluginEnabled local.vpn-selector false
  mkdir -p "$(dirname "$backup")"
  mv -- "$plugin" "$backup"
fi
if sudo nft list table inet omarchy_vpn_killswitch >/dev/null 2>&1; then
  sudo nft delete table inet omarchy_vpn_killswitch
fi
sudo rm -f /etc/sudoers.d/omarchy-vpn-guard /usr/local/libexec/omarchy-vpn-guard
omarchy-shell shell rescanPlugins
printf 'Plugin removed. Settings, keyring, VPN profiles and IPv6 guard retained. Backup: %s\n' "$backup"
printf 'To remove the dedicated IPv6 guard too, see README.\n'
