#!/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
[[ $EUID != 0 ]] || { echo 'Run as desktop user, not root'; exit 1; }
user=$(id -un)
[[ $user =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]] || exit 1
plugin="$HOME/.config/omarchy/plugins/local.vpn-selector"
backup="$HOME/Development/omarchy-vpn-selector/backups/security-$(date +%Y%m%d-%H%M%S)"
for cmd in python3 nmcli secret-tool nft systemctl resolvectl curl omarchy omarchy-shell; do
  command -v "$cmd" >/dev/null || { echo "Missing dependency: $cmd"; exit 1; }
done
profiles="$HOME/Development/omarchy-vpn-selector/profiles"
[[ -d "$profiles" ]] || { echo "Place provider OpenVPN profiles in $profiles (see README)."; exit 1; }
python3 -m py_compile local.vpn-selector/ui_bridge.py local.vpn-selector/secure_backend.py vpn-guard
omarchy plugin validate "$PWD/local.vpn-selector"
sudo -v
if sudo nft list table inet omarchy_vpn_killswitch >/dev/null 2>&1; then
  echo "Disarm the existing IPv4 guard before installing."; exit 1
fi
if ! systemctl cat omarchy-vpn-ipv6-guard.service >/dev/null 2>&1; then
  if [[ -e /etc/omarchy-vpn-ipv6-guard.nft ]] || sudo nft list table inet omarchy_vpn_guard >/dev/null 2>&1; then
    echo 'Existing IPv6 configuration without service; resolve manually.'; exit 1
  fi
  sudo nft -c -f security/omarchy-vpn-ipv6-guard.nft
  sudo install -o root -g root -m 0644 security/omarchy-vpn-ipv6-guard.nft /etc/omarchy-vpn-ipv6-guard.nft
  sudo install -o root -g root -m 0644 security/omarchy-vpn-ipv6-guard.service /etc/systemd/system/omarchy-vpn-ipv6-guard.service
  sudo systemctl daemon-reload
  sudo systemctl enable --now omarchy-vpn-ipv6-guard.service
fi
sudo install -d -o root -g root -m 0755 /usr/local/libexec
sudo install -o root -g root -m 0755 vpn-guard /usr/local/libexec/omarchy-vpn-guard
policy=$(mktemp); trap 'rm -f "$policy"' EXIT
printf '%s ALL=(root) NOPASSWD: /usr/local/libexec/omarchy-vpn-guard arm, /usr/local/libexec/omarchy-vpn-guard disarm, /usr/local/libexec/omarchy-vpn-guard status, /usr/local/libexec/omarchy-vpn-guard ipv6-enable, /usr/local/libexec/omarchy-vpn-guard ipv6-disable, /usr/local/libexec/omarchy-vpn-guard prepare *\n' "$user" > "$policy"
sudo visudo -cf "$policy"
sudo install -o root -g root -m 0440 "$policy" /etc/sudoers.d/omarchy-vpn-guard
sudo -n /usr/local/libexec/omarchy-vpn-guard status
mkdir -p "$(dirname "$backup")"
if [[ -d "$plugin" ]]; then
  cp -a "$plugin" "$backup"
  omarchy-shell shell setPluginEnabled local.vpn-selector false
fi
mkdir -p "$plugin"
cp -a local.vpn-selector/. "$plugin/"
cmp local.vpn-selector/secure_backend.py "$plugin/secure_backend.py"
cmp local.vpn-selector/Panel.qml "$plugin/Panel.qml"
cmp local.vpn-selector/ui_bridge.py "$plugin/ui_bridge.py"
cmp local.vpn-selector/manifest.json "$plugin/manifest.json"
omarchy plugin validate "$plugin"
omarchy-shell shell rescanPlugins
omarchy-shell shell setPluginEnabled local.vpn-selector true
printf 'Installed. Backup: %s\n' "$backup"
