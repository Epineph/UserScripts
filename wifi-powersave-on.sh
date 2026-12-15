#!/usr/bin/env bash
set -euo pipefail

interface=${1:-wlan0}
connection_uuid=$(nmcli -g GENERAL.CON-UUID device show "$interface")
if [[ -z "$connection_uuid" || "$connection_uuid" == "--" ]]; then
  printf 'No active NetworkManager connection found on %s.\n' "$interface" >&2
  exit 1
fi

sudo -v
nmcli connection modify "$connection_uuid" 802-11-wireless.powersave 0
sudo iw dev "$interface" set power_save on

printf 'Wi-Fi power saving restored to the NetworkManager default on %s.\n' "$interface"
iw dev "$interface" get power_save
