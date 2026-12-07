#!/bin/bash
# Run on the admin machine (Ubuntu). Receives alerts from the Debian server on port 5555
# and shows them as desktop notifications. Needs: netcat-openbsd, libnotify-bin
while true; do
  msg=$(nc -l 5555)
  notify-send "SSH ALERT" "$msg"
  echo "$msg"
done
