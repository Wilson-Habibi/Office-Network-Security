# Project 2: Break It, Diagnose It, Fix It

## Goal
Deliberately introduce controlled faults into a Debian 13 VM, recognize each one from its symptoms only, using the layer-by-layer method from Project 1, and then repair it.

## Lab Environment
- VirtualBox, Debian 13 (trixie), NAT mode, interface `enp0s3`
- Safety net: VirtualBox snapshot `before-project2` taken before any change
- All faults are temporary and reversible

## Healthy Baseline (from Project 1)
| Item | Value |
|---|---|
| VM IP | `10.0.2.15/24` |
| Default gateway | `10.0.2.2` (`proto dhcp`) |
| DNS server | `10.0.2.3` (managed by NetworkManager) |

---

## Fault 1: Default gateway removed

**Fault introduced:** `sudo ip route del default`

**Prediction:** `ping 8.8.8.8` fails with "Network is unreachable".

| Test | Result |
|---|---|
| `ping 10.0.2.2` (gateway) | Works |
| `ping 8.8.8.8` | `Network is unreachable` |

**Diagnosis:** `ip route` showed only the `10.0.2.0/24 dev enp0s3` line. The `default via 10.0.2.2` line was gone.

**Root cause:** Without a default route the system has no next hop for destinations outside the local subnet. The gateway itself is inside `10.0.2.0/24`, so it stays reachable through the connected-network route.

**Fix:** `sudo ip route add default via 10.0.2.2`

**Result:** `ping 8.8.8.8` works again. The new route has no `proto dhcp`, because it was added manually (the DHCP-created one was removed).

**Lesson:** Removing the default route cuts only traffic to other networks, not direct neighbours.

**Side observation:** Gateway ping times were 0.712 / 3.66 / 1.54 ms. The same variation appeared after the fix, so this was normal VM jitter and unrelated to the fault.

---

## Fault 2: Unreachable DNS server

**Backup first:** `sudo cp /etc/resolv.conf /etc/resolv.conf.bak`

**Fault introduced:** `echo "nameserver 10.0.2.99" | sudo tee /etc/resolv.conf` (an address no device uses)

**Prediction:** `ping 8.8.8.8` works, `ping google.com` fails after a delay.

| Test | Result |
|---|---|
| `ping 8.8.8.8` | Works (no DNS needed) |
| `ping google.com` | `Temporary failure in name resolution` |

**Diagnosis:** Layer-by-layer: NIC up, gateway reachable, internet by IP works, name-based ping fails. The first failing step is D (DNS), so the suspect is the DNS configuration in `/etc/resolv.conf`.

**Root cause:** The only `nameserver` entry pointed to `10.0.2.99`, which never answers. Each lookup waits for a timeout, then fails.

**Fix:** restore the backup with `sudo cp /etc/resolv.conf.bak /etc/resolv.conf` (done by command, not by reverting the VM snapshot).

**Verification:** `ping -c 1 google.com` resolves the name to `216.239.38.120` and gets a reply, so DNS works again.

**A measurement mistake I caught:** total `time` values (6.6 s and 11.4 s) were not reliable evidence. A control test on my host machine, with healthy DNS, also showed `real` about 10 s while the ping itself took 198 ms. The extra time came from the reverse DNS lookups `ping` does after the reply (the `PTR ... in-addr.arpa` queries seen in Wireshark). Re-measured with `time ping -n -c 1 google.com` (no reverse lookup): `real 0.278s`, which confirms DNS is healthy and the long times came from reverse DNS.

**Lesson:** The reliable sign of a broken DNS is the `Temporary failure in name resolution` error, together with a working `ping 8.8.8.8`. Total command time can be misleading.

---

## Fault 3: Network interface down
Planned for a later round; not done yet.

---

## Decision Table (draft; the first row is not tested yet)
| Observation | Likely cause | Check |
|---|---|---|
| `enp0s3` is DOWN | Layer 1/2 problem | `ip -br link` |
| Gateway ping fails | IP, subnet or gateway problem | `ip -br addr`, `ip route`, `ip neigh` |
| Gateway works, `8.8.8.8` fails, "Network is unreachable" | Missing default route | `ip route` |
| `8.8.8.8` works, `google.com` fails | DNS problem | `cat /etc/resolv.conf` |

## What I Learned
- Predicting a symptom first, then testing, shows where my mental model is wrong
- A missing default route and a broken DNS server look similar to users ("no internet") but have different symptoms
- Always take a backup or snapshot before changing network settings
- Run a control test before trusting a measurement: my timing numbers were inflated by reverse DNS, not only by the fault
