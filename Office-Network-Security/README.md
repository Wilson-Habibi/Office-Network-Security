# Office Network and Security

A small-office network built from scratch with Linux and VirtualBox. It simulates a company with **12 employees** and covers addressing, secure remote access, user permissions, a security alert, DHCP, NAT and a firewall.

## Scenario

A company needs systems, internet access and passwords for 12 employees. The administrator works from **outside** the company network and connects to the server over SSH using public-key authentication. If someone from outside fails to log in repeatedly, the administrator's machine gets an alert.

## Lab setup

| Machine | Role |
|---|---|
| Ubuntu (host) | Administrator, outside the company (`192.168.56.1`) |
| Debian 13 (VM) | Company server: router, DHCP, DNS, SSH, firewall |
| Ubuntu (VM) | Employee workstation, used as a test client |

```
 Ubuntu host (admin)                Debian 13 (server)                 Employee VM
 192.168.56.1  --- Host-only --->  enp0s8  192.168.56.101
                                   enp0s9  192.168.83.1  --- office-lan --->  192.168.83.100-.200 (DHCP)
                                   enp0s3  10.0.2.15 (NAT) ---> Internet
```

## Phases

### Phase 1: Network address
- Network: `192.168.83.0/24` (network `.0`, first host `.1`, last host `.254`, broadcast `.255`)
- Installed: nothing (planning on paper)

### Phase 2: IP plan

| Range | Use |
|---|---|
| `.1` | Router / gateway |
| `.2 - .10` | Servers (static) |
| `.11 - .50` | Future devices (CCTV, printer) |
| `.100 - .200` | Employees (DHCP) |

- Installed: nothing. The administrator is outside the LAN.

### Phase 3: Network interfaces on Debian
- Three VirtualBox adapters: NAT (`enp0s3`), Host-only (`enp0s8`), Internal Network `office-lan` (`enp0s9`)
- Tool: `nmcli` (NetworkManager)
- Files changed: NetworkManager profiles in `/etc/NetworkManager/system-connections/`

```bash
sudo nmcli con add type ethernet ifname enp0s3 con-name wan-nat ipv4.method auto
sudo nmcli con add type ethernet ifname enp0s8 con-name outside ipv4.method manual ipv4.addresses 192.168.56.101/24
sudo nmcli con add type ethernet ifname enp0s9 con-name office-lan ipv4.method manual ipv4.addresses 192.168.83.1/24
```

### Phase 4: SSH with public key
- Installed: `openssh-server` (already present)
- Files changed: `/etc/ssh/sshd_config` (`Port 44444`, `PubkeyAuthentication yes`), `~/.ssh/authorized_keys` on Debian
- The key pair is created on Ubuntu with a passphrase. The private key never leaves that machine.

```bash
ssh-keygen -t ed25519
ssh-copy-id -p 44444 user@192.168.56.101
sudo sshd -t && sudo systemctl restart ssh
```

### Phase 5: Disable password login
- Files changed: `/etc/ssh/sshd_config` (`PasswordAuthentication no`)
- Test: logging in without the key returns `Permission denied (publickey)`.

### Phase 6: Users and permissions
- Three departments with four users each: `it` (`IT01-IT04`), `support` (`Support01-Support04`), `finance` (`Finance01-Finance04`)
- Files changed: `/etc/passwd`, `/etc/group`, `/etc/shadow`, `/home/*`, and the folders `/srv/it`, `/srv/support`, `/srv/finance`
- Folder mode `2770`: only the department group can read and write. The setgid bit keeps the group on new files.
- Employees have no `sudo`.

```bash
sudo groupadd it
sudo mkdir /srv/it
sudo chown root:it /srv/it
sudo chmod 2770 /srv/it
sudo useradd -m -s /bin/bash -g it IT01
sudo passwd IT01
```

- Test: `IT01` can write to `/srv/it` but gets `Permission denied` on `/srv/finance`.

### Phase 7: SSH failed-login alert
- Installed: `netcat-openbsd`
- Files created: `/usr/local/bin/ssh-alert.sh`, `/etc/systemd/system/ssh-alert.service`
- The script reads the SSH log, counts failed attempts per IP, and after 3 failures sends a message to the admin machine (`192.168.56.1:5555`). On Ubuntu, a `nc` listener shows it as a desktop notification.

`/usr/local/bin/ssh-alert.sh`:

```bash
#!/bin/bash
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
```

`/etc/systemd/system/ssh-alert.service`:

```ini
[Unit]
Description=SSH failed login alert
After=network.target ssh.service

[Service]
ExecStart=/usr/local/bin/ssh-alert.sh
Restart=always

[Install]
WantedBy=multi-user.target
```

Listener on the admin machine (Ubuntu):

```bash
while true; do
  msg=$(nc -l 5555)
  notify-send "SSH ALERT" "$msg"
done
```

### Phase 8: DHCP server
- Installed: `dnsmasq`
- Files changed: `/etc/dnsmasq.d/office.conf`

```
interface=enp0s9
bind-interfaces
dhcp-range=192.168.83.100,192.168.83.200,255.255.255.0,12h
dhcp-option=option:router,192.168.83.1
dhcp-option=option:dns-server,192.168.83.1
server=10.0.2.3
server=8.8.8.8
```

- Test: the employee VM received `192.168.83.144` with default route `192.168.83.1`.

### Phase 9: Router and NAT
- Installed: `nftables`
- Files changed: `/etc/sysctl.d/99-forward.conf` (`net.ipv4.ip_forward=1`), `/etc/nftables.conf` (masquerade on `enp0s3`)
- The `server=` lines in `dnsmasq` give clients name resolution.
- Test: the employee VM can `ping 8.8.8.8` and `ping google.com`.

### Phase 10: Firewall (nftables)
- Default policy is `drop` on `input` and `forward`.
- Files changed: `/etc/nftables.conf`

```
#!/usr/sbin/nft -f
flush ruleset

table inet filter {
  chain input {
    type filter hook input priority filter; policy drop;
    iif lo accept
    ct state established,related accept
    ct state invalid drop
    icmp type echo-request accept
    iifname "enp0s8" ip saddr 192.168.56.0/24 tcp dport 44444 accept
    iifname "enp0s9" udp dport { 53, 67 } accept
    iifname "enp0s9" tcp dport 53 accept
  }
  chain forward {
    type filter hook forward priority filter; policy drop;
    ct state established,related accept
    iifname "enp0s9" oifname "enp0s3" accept
  }
  chain output {
    type filter hook output priority filter; policy accept;
  }
}

table ip nat {
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    oifname "enp0s3" masquerade
  }
}
```

- Tests: SSH works from the admin machine, employees reach the internet, and `nc 192.168.83.1 44444` from the LAN times out (blocked).

## Problems solved

- A leftover static address in a NetworkManager/netplan file conflicted with DHCP on the client.
- DNS did not work until `dnsmasq` was given upstream servers (`server=`).
- A NetworkManager profile that was not bound to an interface attached to the wrong network card after a reboot. Fixed by binding each profile to its interface (`ifname`).

## What I learned

`nmcli`, `netplan`, SSH keys and `sshd_config`, users, groups and file permissions (`chmod 2770`), `systemd` services, `dnsmasq`, `nftables`, NAT, and network troubleshooting.

## Security note

Private keys and passwords are **not** included in this repository. Only configuration files and scripts are.

## Repository files

```
Office-Network-Security/
├── README.md
├── .gitignore
├── docs/
│   └── ip-plan.md
├── debian-server/
│   ├── nmcli-setup.sh            # phase 3: network profiles
│   ├── sshd_config-changes.txt   # phases 4-5: SSH settings
│   ├── users-setup.sh            # phase 6: groups, users, folders
│   ├── ssh-alert.sh              # phase 7: failed-login alert
│   ├── ssh-alert.service         # phase 7: systemd service
│   ├── dnsmasq-office.conf       # phases 8-9: DHCP and DNS
│   ├── 99-forward.conf           # phase 9: IP forwarding
│   └── nftables.conf             # phases 9-10: NAT and firewall
└── admin-ubuntu/
    ├── ssh-key-setup.txt         # phase 4: key creation
    └── alert-listener.sh         # phase 7: receives alerts
```
