# IP plan

Network: `192.168.83.0/24`

| Range | Use |
|---|---|
| `.1` | Router / gateway (Debian server) |
| `.2 - .10` | Servers (static) |
| `.11 - .50` | Future devices (CCTV, printer) |
| `.100 - .200` | Employees (DHCP) |

Outside link (Host-only): `192.168.56.0/24` (admin Ubuntu `.1`, Debian server `.101`)
