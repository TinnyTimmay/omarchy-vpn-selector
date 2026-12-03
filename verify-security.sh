#!/bin/bash
# Read-only checks and network probes; does not disconnect or change firewall rules.
set -euo pipefail
export PAGER=cat SYSTEMD_PAGER=cat
helper=/usr/local/libexec/omarchy-vpn-guard
sudo -v
sudo "$helper" status
nmcli -f NAME,TYPE,DEVICE connection show --active | cat
ip -4 route show
resolvectl status
sudo nft list table inet omarchy_vpn_killswitch
sudo nft list table inet omarchy_vpn_guard || true
printf '\nVPN public IPv4: '
curl --noproxy '*' -4 -fsS --max-time 10 https://api.ipify.org; echo
printf '\nIPv6 probe (failure expected when IPv6 guard enabled):\n'
if curl --noproxy '*' -6 -fsS --max-time 5 https://api64.ipify.org; then echo ' IPv6 reachable'; else echo 'IPv6 probe failed (not proof of firewall enforcement alone)'; fi
if [[ $# == 2 ]]; then
  wan=$1; dns=$2
  command -v dig >/dev/null || { echo 'Install bind for direct DNS probes'; exit 1; }
  src=$(ip -j -4 addr show dev "$wan" | python3 -c 'import sys,json; print(next(a["local"] for i in json.load(sys.stdin) for a in i["addr_info"] if a["family"]=="inet"))')
  echo 'Direct DNS probes using physical-interface source address; compare counters before/after.'
  for proto in +notcp +tcp; do
    if dig -b "$src" @"$dns" example.com A "$proto" +time=2 +tries=1; then echo 'DNS response or DNS error received: investigate'; else echo 'No successful DNS exchange'; fi
  done
  sudo nft list table inet omarchy_vpn_killswitch
else
  echo 'Optional: bash verify-security.sh <physical-interface> <local-DNS-IP>'
fi
