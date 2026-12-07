# Project 1: Layer-by-Layer Network Troubleshooting

## Goal
Verify that the network of a Debian 13 virtual machine works, by testing from the bottom layer up, and observe the traffic with Wireshark.

## Lab Environment
- Hypervisor: VirtualBox
- Guest OS: Debian 13 (trixie)
- Network mode: NAT
- Interface: `enp0s3`
- Tools: `ip`, `ping`, Wireshark

## Network Information (VirtualBox NAT defaults)
| Item | Value |
|---|---|
| VM IP | `10.0.2.15/24` |
| Gateway | `10.0.2.2` |
| DNS / DHCP server | `10.0.2.3` |
| Address source | DHCP (`proto dhcp`) |
| Network address | `10.0.2.0` |
| Broadcast | `10.0.2.255` |
| Usable hosts | 254 (`10.0.2.1` to `10.0.2.254`) |

## Method
Four tests from the bottom layer up. Each successful step rules out one part of the path.

| Step | Test | Command | Result |
|---|---|---|---|
| A | Network card is up | `ip -br link` | `enp0s3` is UP ✅ |
| B | Gateway reachable | `ping -c 3 10.0.2.2` | 3 sent, 3 received, 0% loss ✅ |
| C | Internet by IP | `ping -c 3 8.8.8.8` | 3 sent, 3 received, 0% loss ✅ |
| D | DNS works | `ping -c 3 google.com` | 3 sent, 3 received, 0% loss ✅ |

### Reading the results
- A passed: the NIC (layer 1 and 2) is healthy.
- B passed: IP configuration, ARP and the path to the gateway work.
- C passed: the gateway forwards traffic to the internet. DNS is not involved here because an IP was used, not a name.
- D passed: name resolution works, because the name was translated to an IP before the ping.

If C had passed and D had failed, the suspect would be DNS only.

## ARP Table (`ip neigh`)
| IP | MAC | State |
|---|---|---|
| `10.0.2.2` (Gateway) | `52:55:0a:00:02:02` | REACHABLE |
| `10.0.2.3` (DNS) | `52:55:0a:00:02:03` | REACHABLE |

ARP maps an IP address to a MAC address on the local network.

## Wireshark Analysis
Capture on `enp0s3` with display filter `dns || icmp`, while running `ping -c 2 google.com`.

### DNS (packets 1 to 4)
- The VM asked `10.0.2.3` for the `A` (IPv4) and `AAAA` (IPv6) records of `google.com`.
- `10.0.2.3` answered; the IPv4 answer was `216.239.38.120`.
- The DNS server is in the same subnet, so the frames went directly to its MAC (`52:55:0a:00:02:03`).

### ICMP (packets 5 and 6)
- Echo request from `10.0.2.15` to `216.239.38.120`, and an Echo reply came back.
- The destination IP is the one returned by DNS, so the order was: DNS first, then ICMP.

### Key observation
For the frame going to Google (`216.239.38.120`):

| Field | Value |
|---|---|
| Destination IP (inside the packet) | `216.239.38.120` (final destination) |
| Destination MAC (on the frame) | `52:55:0a:00:02:02` (the gateway, next hop) |

The destination is outside the local subnet, so the VM sends the frame to the gateway's MAC. The IP stays the final destination. The gateway forwards it onward.

For the DNS query (same subnet), the destination MAC was the DNS server's own MAC.

### Extra note
After the ping, `PTR ... in-addr.arpa` queries appear. These are reverse DNS lookups made by `ping` to display a name for the IP. They are not an error.

## Conclusion
The network is healthy from the network card up to DNS. The Wireshark capture confirmed the rule: same-subnet traffic uses the destination's MAC, while traffic to other networks uses the gateway's MAC.

## What I Learned
- Reading `ip -br addr`, `ip route` and `ip neigh`
- `/24` means 3 network octets and 1 host octet (254 usable addresses)
- Network address, broadcast address, first and last usable host
- The difference between IP (layer 3) and MAC (layer 2), and how ARP links them
- Layer-by-layer troubleshooting: every successful step removes one suspect
- Capturing and reading DNS and ICMP packets in Wireshark
