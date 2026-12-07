#!/bin/bash
# Install to: /usr/local/bin/ssh-alert.sh   (chmod +x)
# Watches the SSH log and alerts the admin machine after MAX failed logins from one IP.
ALERT_IP="192.168.56.1"
ALERT_PORT=5555
MAX=3
declare -A count

journalctl -u ssh -f -n 0 -o cat | while read -r line; do
  ip=""
  if [[ "$line" =~ Invalid\ user\ ([^\ ]+)\ from\ ([0-9.]+) ]]; then
    ip="${BASH_REMATCH[2]}"
  elif [[ "$line" =~ authenticating\ user\ ([^\ ]+)\ ([0-9.]+) ]]; then
    ip="${BASH_REMATCH[2]}"
  fi

  if [ -n "$ip" ]; then
    count[$ip]=$(( ${count[$ip]:-0} + 1 ))
    if [ "${count[$ip]}" -ge "$MAX" ]; then
      echo "Someone from $ip failed SSH login ${count[$ip]} times" | nc -w 2 $ALERT_IP $ALERT_PORT
      count[$ip]=0
    fi
  fi
done
