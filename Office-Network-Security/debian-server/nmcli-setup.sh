#!/bin/bash
# Network profiles for the Debian server (NetworkManager).
# Each profile is bound to one interface (ifname) so it cannot attach to the wrong card after a reboot.
#   enp0s3 = NAT (internet)   enp0s8 = Host-only (admin, outside)   enp0s9 = Internal Network "office-lan"
sudo nmcli con add type ethernet ifname enp0s3 con-name wan-nat ipv4.method auto
sudo nmcli con add type ethernet ifname enp0s8 con-name outside ipv4.method manual ipv4.addresses 192.168.56.101/24 connection.autoconnect yes
sudo nmcli con add type ethernet ifname enp0s9 con-name office-lan ipv4.method manual ipv4.addresses 192.168.83.1/24 connection.autoconnect yes
sudo nmcli con up wan-nat
sudo nmcli con up outside
sudo nmcli con up office-lan
