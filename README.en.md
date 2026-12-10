<p align="center"><img src="docs/img/logo.svg" width="140" alt="Chaos Lab logo: a terminal split by a red crack"></p>

<p align="center"><a href="README.md">🇪🇸 Español</a> · <b>🇬🇧 English</b></p>

# Chaos Lab — Linux, networking, and SRE incident arena

Local lab for real incidents (*Break & Fix*): deploy one or more containers with an injected fault (or a task to complete), get a browser terminal in each one, and check live, layer by layer, whether you fixed it.

Designed for real troubleshooting practice (LPIC-1/2, CCNA, AZ-104, SRE on-call) without breaking your system: everything runs in isolated containers that are destroyed when you finish.

![Chaos Lab halfway through solving “Triple Cascade”: the diagram shows working parts in green and broken parts in red](docs/img/captura-cascada.png)

## What's included

- **180 scenarios** in two types:
  - **Incidents** (79): arrive broken and you fix them. Proxies and 502s, firewalls, DNS (12 from the dns-lab pack), routing, VPN and MTU, TLS, permissions and ACLs, sudo, cron, Blue Team (SSH brute force, port scanning, DNS exfiltration), 10 real-world LPIC-2 incidents (Samba, passive FTP, Squid, Apache TLS, mail queue, fail2ban, OpenVPN, DHCP relay, asymmetric routing with rp_filter, SSSD against LDAP), 4 single-machine ones (tracking down a process that saturates the disk with `pidstat`, a corrupted ext4 with exhausted inodes in unmounted images, a production Bash script, broken SSH key access, a CUPS printer that won't print, and broken remote desktop access `ssh -X`/VNC), 8 full-VM incidents for LPIC-2 201-450 (kernel modules, sysctl, systemd targets/drop-ins, GRUB rescue, `.mount` unit and swap, ext4 superblock, RAID1, and LVM), and 8 IPv6 operation incidents (IPv4-only dual-stack firewall, stateful DHCPv6 and RA flags, two default routers without RFC 4191 preference, a delegated DHCPv6-PD prefix without a return route, an IPv6-only OSPFv3 router without a router-id, an established IPv6 BGP session with no prefix exchange, dual-ISP multihoming with BCP38 filtering, and RDNSS DNS advertisement with BIND not listening on IPv6) and 7 TLS incidents (incomplete chain, SNI, not-yet-valid certificate, trust stores, mTLS, versions and suites, post-quantum hybrid).
  - **Tasks** (101): configure from scratch and a checker verifies each step. They come in *packs* by certification: Linux Essentials, LPIC-1 (101 and 102), and LPIC-2 (201 and 202: building from source 206.1, networking, VLAN, DNS with TSIG and DNSSEC, DHCP, web with HTTPS, Squid, Samba, email, SSH/VPN and tunnels, LDAP, booting from USB, CD, and PXE, and 201-450 VM tasks).
- **Real terminal in every node** (xterm.js over WebSocket): `vim`, `nano`, `Tab`, `Ctrl+C`… Each node ships with nano, vim, less, curl, ss, dig, and ps, and the UI tells you which tools it has.
- **Topology diagram** (Cytoscape.js) with each network as a box, its machines inside, and the request path; after “Verify” it turns green where it works and red where it doesn't. Click a node to open its terminal.
- **Network diagram** (“🖼 Network diagram”, in labs with 2+ nodes): each machine with its `ethN` ports and IPs, drawn by our own engine (`chaos_lab/diagramas_red`, MIT); it is coloured like the one above after “Verify”, can be opened from the catalog card without deploying the lab, and downloaded as `.svg`.
- **Interface in Spanish and English** (ES | EN selector in the header; no reload, choice is remembered). Scenarios can include their English translation (`i18n.en`).
- **Catalog with filters** (incident or task, certification, category, level) and a preview page for each scenario before deploying.
- **Random seed**: each deployment changes ports, passwords, process names, or subnets, so you diagnose instead of memorizing.
- **Spoiler-free probes**: they say *what* must work, never what is broken or the answer. Hints are gradual.
- **3:00 AM On-Call mode**: random incident with only a PagerDuty-style alert; no title, no detailed diagram, and no probe labels.
- **Socratic mentor** (optional, with local [Ollama](https://ollama.com)) that reads the commands you already tried, and a Markdown post-mortem with the timeline.

## Installation

One command installs whatever is missing (Git, Python, Podman or Docker), downloads Chaos Lab, and starts it. Copy the **whole** line.

### Linux

Debian, Ubuntu and derivatives, or Fedora, RHEL, Rocky, and Alma. Open a terminal as your normal user (not root) and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar.sh | bash
```

- It will ask for your `sudo` password.
- The first run downloads the prebuilt images (from GHCR): it takes a while and uses about 3.5 GB.
- When it finishes, open `http://127.0.0.1:7820/`.
- If it adds you to the `docker` or `kvm` groups, **log out and back in** so `arrancar.sh` and `docker` work without `sudo` (otherwise Docker will say "permission denied"). The lab it just started already works.

### Windows 10 and 11

Chaos Lab runs inside **WSL2** (Linux built into Windows). The installer sets everything up. Open **PowerShell as administrator** (right-click Start → "Terminal (Admin)") and paste:

```powershell
irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar-windows.ps1 | iex
```

1. If WSL wasn't installed, it will ask you to **restart Windows**. Then paste **the same line** again: it picks up where it left off.
2. It will ask for a **Linux username and password** (they can differ from your Windows ones).
3. It installs Ubuntu 24.04, Docker, and Chaos Lab, and puts a **"Chaos Lab"** shortcut on your desktop.
4. The shortcut opens an Ubuntu window and the browser. **Keep that window open while you practice**: if you close it, Windows shuts Linux down and the lab stops.

Do it from **your own** Windows account, which must be an administrator: if it elevates a different account, Chaos Lab installs into that other account. Virtualization must be enabled in the BIOS/UEFI (Intel VT-x or AMD-V). If Windows is itself a virtual machine, it needs nested virtualization.

### Uninstall

Removes **only what the installer added**: if you already had Docker, Podman, or Ubuntu, they stay. It shows the list and asks for confirmation before deleting anything.

- **Linux**: `chaos-*` containers, networks, and images, the `~/chaos-lab` folder and, if Chaos Lab installed them, Docker or Podman, the groups, and the `8021q` module.
  ```bash
  curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/desinstalar.sh | bash
  ```
- **Windows** (PowerShell as administrator): deletes the Ubuntu the installer created (or, if it was already yours, only removes Chaos Lab from it) and the shortcut. If Chaos Lab installed WSL, it asks separately whether to remove it too.
  ```powershell
  irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/desinstalar-windows.ps1 | iex
  ```

### Requirements (for a manual install)

- Linux with **Podman 4+** (rootless) **or Docker** 24+. Tested on Debian 13 with Podman 5.4 and Ubuntu 24.04 with Docker 29 (also inside WSL2). If you have both, use Podman; to force one: `CHAOS_RUNTIME=docker` in `.env`.
- The VLAN lab needs the `8021q` module loaded on the host (an unprivileged container cannot load it): `sudo modprobe 8021q` and, to make it permanent, `echo 8021q | sudo tee /etc/modules-load.d/8021q.conf`.
- The boot pack uses QEMU: with `/dev/kvm` it's fast; without it, it works but slower.
- **Python 3.11+** with the `venv` module (`apt install python3-venv` on Debian/Ubuntu).
- ~3.5 GB free for images and an **internet connection the first time**.

## Usage

```bash
git clone https://github.com/vladimircarpiomorales/chaos-lab.git
cd chaos-lab
./arrancar.sh              # first run sets up .venv and images; then open http://127.0.0.1:7820/
./arrancar.sh --seguir     # same, but stays in the foreground (Ctrl+C to stop); the Windows shortcut uses it
./arrancar.sh --estado     # server and container engine health
./arrancar.sh --red        # listens on this machine's IP (detected automatically) so you can connect from another computer
./arrancar.sh --local      # undoes --red: listens on 127.0.0.1 only again
./arrancar.sh --reiniciar  # restarts the server (destroys the running lab!)
./arrancar.sh --parar      # stops the server and removes the chaoslab-* containers
```

Pick a scenario, click **▶ Deploy**, investigate in the terminals, and click **Verify** when you think it's fixed.

### Connecting from another computer (machine without a browser)

By default Chaos Lab only listens **inside the machine** (`127.0.0.1`). To use it from another computer, for example a lab VM without a desktop and your laptop:

```bash
./arrancar.sh --red        # detects the IP, sets it to automatic, and restarts
```

It prints the address to open on the other computer, e.g. `http://192.168.122.29:7820/`. To go back to local only: `./arrancar.sh --local`.

**Where the setting lives.** In `~/chaos-lab/.env`, on the `CHAOS_HOST` line:

| Value | What it does |
|---|---|
| (no line) or `CHAOS_HOST=127.0.0.1` | Only from the machine itself (the default) |
| `CHAOS_HOST=auto` | Detects the network IP **on every start** (what `--red` sets). If DHCP changes your IP, just run `./arrancar.sh --reiniciar` |
| `CHAOS_HOST=192.168.1.50` | A fixed IP you choose. If the machine no longer has that IP, Chaos Lab won't start: change it here |

**Changing it by hand**:

```bash
ip -4 addr                       # check your IP (or: hostname -I)
nano ~/chaos-lab/.env            # keep a single CHAOS_HOST=… line with the value you want
./arrancar.sh --reiniciar        # apply the change
./arrancar.sh --estado           # check it's running and on which address
```

**If it doesn't connect**:
- *Won't load / connection refused*: is it listening on the right IP? `ss -ltn | grep 7820` should show your IP, not `127.0.0.1`. Is there a firewall? With `ufw`: `sudo ufw allow 7820/tcp`.
- *"403 Origen no permitido"* (origin not allowed): you're connecting with a name or IP different from `CHAOS_HOST` (NAT, port forwarding, a DNS name). Add it to `.env`: `CHAOS_ALLOWED_HOSTS=name-or-ip` (comma-separated) and restart.
- *The IP changed*: with `auto`, `./arrancar.sh --reiniciar`; with a fixed IP, edit it in `.env`.

**Without opening anything to the network** (safer): an SSH tunnel from your computer, `ssh -N -L 7821:127.0.0.1:7820 user@machine`, then open `http://127.0.0.1:7821/` while the tunnel stays open.

⚠ With `--red` there's no password: anyone who reaches that IP gets a root shell in the containers. Only use it on networks you control.

## Scenarios

### Certification packs

| Pack | Scenarios | Image | Examples |
|---|---|---|---|
| Linux Essentials (010-160) | 14 | Debian | files and permissions, users, searches, packaging, scripts |
| LPIC-1 · 101-500 | 22 | Debian and Fedora (+5 full virtual machines with QEMU/KVM) | filters and regular expressions, permissions and links, ext4 and MBR on a disk image, deb/rpm packages, processes, vi, modules, tmux; on the VMs: systemd targets, GRUB and rescue, kernel and initramfs, clones (machine-id and SSH keys) and fstab, with serial console |
| LPIC-1 · 102-500 | 33 | Debian (+2 3-node labs) | environment and scripts, printing with CUPS, remote desktop (ssh -X and VNC), accessibility with dconf, cron and at, sudo and SSH, X with xauth, network and IPv6, chrony, rsyslog and logrotate, journalctl, mail aliases, GnuPG, routes between two LANs, IPv6 with radvd and SLAAC |
| LPIC-2 · 201-450 (1 node) | 3 (1 task and 2 incidents) | Debian | per-process performance (pidstat, ps --forest) and a process that respawns itself; ext4 with corrupted metadata and exhausted inodes, repaired with e2fsck, debugfs and resize2fs on the image; building and installing from source (206.1) with `patch`, `./configure`, `make`, `make uninstall` and `ldconfig` |
| LPIC-2 · 201-450 (VM) | 11 (3 tasks and 8 incidents) | 1 full virtual machine with QEMU/KVM | kernel modules (`loop`), persistent `sysctl`, systemd targets and drop-ins, GRUB rescue (`init=/bin/bash`), notices and `shutdown -r`, `.mount` unit and swap, ext4 superblock and `tune2fs`, XFS mount options, RAID1 with `mdadm` and initramfs, LVM filter and snapshot, `tar`/`sfdisk`/`dd` backups and `udev` readahead |
| LPIC-2 · 201-450 | 3 | 3-5 nodes in manual networks without IPAM | routes and return routes hop by hop, service on another interface, VLAN 802.1Q with trunk and router-on-a-stick |
| LPIC-2 · 202-450 (services) | 13 | 2-4 nodes in manual networks (+1 virtual machine with NFS) | NAT with nftables, dnsmasq, ISC dhcpd with relay and reservations, BIND primary/secondary, TSIG and DNSSEC, Apache with virtual hosts and nginx as a reverse proxy, HTTPS with your own CA, Squid with ACLs, Samba and vsftpd, Postfix and Dovecot with Sieve, SSH with ProxyJump, -L/-R tunnels, fail2ban and OpenVPN |
| LPIC-2 · DNS: dns-lab (202-450, +1 from 102-500) | 21 (9 tasks and 12 incidents) | 5 nodes in 2 networks: Debian primary, Rocky Linux secondary with firewalld and chroot, delegated subdomain, and two clients | forward and reverse zones for IPv4/IPv6, serial and NOTIFY, secondary with TSIG, delegation and glue, views (split-horizon), DNSSEC (sign, re-sign, broken signature), forwarders, querylog, /etc/hosts vs DNS |
| LPIC-2 · Boot (201-450, 202.3) | 6 | 1 node with QEMU: really boots a virtual PC (BIOS and UEFI) | USB stick with SYSLINUX and a menu, CD with ISOLINUX, hybrid BIOS/UEFI ISO, PXELINUX with per-MAC config, your own PXE server with dnsmasq (BIOS and UEFI with shim and GRUB) |
| LPIC-2 · LDAP (202-450) | 10 | 2 nodes: server and client | ldapsearch/ldapadd/ldapmodify, indexes in cn=config, slapcat, ACLs, StartTLS and ldaps, PAM on the client with SSSD |
| Networking and routing | 1 | 5 nodes: 3 routers in a triangle | OSPF with FRR (not in LPIC syllabus) |
| IPv6 (operation) | 8 incidents | 3-5 nodes on manual IPv6 networks (`chaos-redes`) | firewall, DHCPv6, routing and DNS over IPv6: (IPv4-only dual-stack firewall, stateful DHCPv6 and RA flags, two routers with RFC 4191 preference, a delegated DHCPv6-PD prefix without a return route, an IPv6-only OSPFv3 router without a router-id, an IPv6 BGP session with no prefix exchange, dual-ISP multihoming with BCP38, and RDNSS with BIND not listening on IPv6) |
| Web services & TLS (208.2, 208.4) | 8 (1 task and 7 incidents) | 2 nodes: nginx and client (`chaos-redes`) | chain with intermediate CA, SNI and `default_server`, certificate dates, each client's trust store, mTLS with EKU, versions and AEAD suites, hardening with HSTS and 301, post-quantum hybrid group `X25519MLKEM768` |

Tasks mark their LPI syllabus objectives and the checker shows each step as ✔/✘ when you click **Verify**.

### Incidents

| Scenario | Level | Nodes |
|---|---|---|
| Ghost Permissions in the Month-End Close | Beginner | 1 |
| Billing Daemon Broken After Migration | Beginner | 1 |
| 502 Bad Gateway on the Payments Gateway | Intermediate | 2 |
| Silent Telemetry Block | Intermediate | 2 |
| Runaway Leak in /var/log with Persistence | Intermediate | 1 |
| Resolution Hijack and Out-of-Sync Cache | Intermediate | 2 |
| Total Sudoers Lockout and Operator Account | Intermediate | 1 |
| Ghost VirtualHost and Chained 403/503 | Intermediate | 1 |
| X.509 SAN Failure on the Corporate HTTPS Gateway | Intermediate | 2 |
| Authoritative DNS Zone: SOA Serial and Broken CNAME | Intermediate | 2 |
| SSH Brute Force: Detect and Block with nftables | Intermediate | 3 |
| Port Scan: Detection and Mitigation with nftables | Intermediate | 3 |
| Routing Black Hole to a Remote Subnet | Advanced | 2 |
| S2S WireGuard Tunnel Down and MTU Blackhole | Advanced | 2 |
| DNS Exfiltration: Hunt the Process and Cut the Outbound Path | Advanced | 3 |
| 3:00 AM On-Call: Triple Cascade in Microservices | Expert | 3 |
| Cloud Networking: UDR, NVA Forwarding and NSG | Expert | 3 |

## Configuration

Optional, in a `.env` file at the repo root (not committed to git):

| Variable | Default | Purpose |
|---|---|---|
| `CHAOS_PORT` | `7820` | Web UI port |
| `CHAOS_HOST` | `127.0.0.1` | Listen address (keep it local, see *Security*) |
| `CHAOS_ALLOWED_HOSTS` | (empty) | Extra names or IPs allowed to open the page, comma-separated |
| `CHAOS_RUNTIME` | autodetection | `podman` or `docker` |
| `CHAOS_PANEL_URL` | (empty) | If set, a “← Panel” button appears that returns to that URL (e.g. your dashboard) |
| `CHAOS_EXPORT_DIR` | `./exports` | Where post-mortems are saved (e.g. a folder in your Obsidian vault) |

The `chaos-debian`, `chaos-rocky`, `chaos-nginx`, `chaos-redis`, `chaos-lpic-debian`, `chaos-lpic-fedora`, `chaos-ldap-srv`, `chaos-ldap-cli`, `chaos-redes`, `chaos-dnslab-deb`, `chaos-dnslab-rocky`, `chaos-arranque`, and `chaos-vm` images are published to GHCR (`ghcr.io/vladimircarpiomorales/chaos-<name>:<VERSION>`) with each release, and `arrancar.sh` downloads them only if missing. If it can't download them, or with `CHAOS_CONSTRUIR=1 ./arrancar.sh`, it builds them locally with `images/construir.sh` (about 15 minutes). If that fails too, the official images are used, which work but without the bundled tools. These are lab images: user `alumno` has password `alumno`, the LDAP admin `admin`, and the TSIG/DNSSEC keys and LDAP CA in the published images are the same for everyone (they only work inside the containers; build locally if you want your own keys).

## Security

- The server listens **only on `127.0.0.1`**. Do not expose it to the network: it gives a root shell inside the containers to anyone who opens the page.
- It rejects (403, or close code 1008 on the WebSocket) requests coming from **another website** open in your browser (different `Origin` header) and those with an unknown `Host` (DNS rebinding). If you really need to access it through another name or IP (e.g. Tailscale), add it to `CHAOS_ALLOWED_HOSTS`.
- To reach it from another machine on a network you control (e.g. your laptop to a lab VM with no browser): `./arrancar.sh --red`, which detects the IP, saves it in `.env` as `CHAOS_HOST`, and restarts (`--local` undoes it). Alternative without opening anything to the network: an SSH tunnel, `ssh -N -L 7821:127.0.0.1:7820 user@machine`, then open `http://127.0.0.1:7821/`. That IP is accepted as `Host` automatically; if you come in through NAT or port forwarding, add the IP or name you type in the browser to `CHAOS_ALLOWED_HOSTS`. Never on a shared or public network.
- Containers run as **root inside the container** (rootless from the outside with Podman; with Docker, depending on your setup) and some scenarios request `NET_ADMIN`/`NET_RAW` to change routes and firewalls **inside** their own network. The routers in the OSPF challenge also request `SYS_ADMIN` (FRR needs it to start); with rootless Podman this capability only applies inside the container namespace.
- Nodes with `sysctl_rw` (routers in the networking labs) carry `--security-opt systempaths=unconfined` so they can run `sysctl -w net.ipv4.ip_forward=1`: they leave `/proc/sys` writable inside that container (without `--privileged`; `kernel.*` remains denied).
- Nodes with `tun` (VPN in the SSH/OpenVPN lab) receive only the `/dev/net/tun` device.
- Everything happens in isolated `chaoslab-*` networks; `--parar` removes containers and networks.
- The practice user `alumno` has the password `alumno`: it only exists inside the containers.
- **No accounts or telemetry**: progress is saved in `data/state.json` on your machine and is not sent anywhere (the AI mentor is optional and uses your local Ollama).
- Every change passes the tests, **CodeQL** (static analysis of Python and JavaScript), and **Dependabot** (dependencies with known vulnerabilities).

## Development

```bash
.venv/bin/pip install pytest
.venv/bin/python -m pytest -q tests                       # consistency, diagrams and no-spoiler rules (no containers)
tests/e2e/probar.sh <scenario> tests/e2e/soluciones/<scenario>.sh   # real test: deploy, solve and verify
```

Want to add a scenario? Read [CONTRIBUTING.md](CONTRIBUTING.md). Each incident is a `_build_*` function in `chaos_lab/scenarios.py` (or `scenarios_secops.py`) that returns nodes, setup with the incident, probes, hints, diagram, and solution. Pack tasks are JSON in `chaos_lab/packs/` (setup, checker, and solution).

## License

[MIT](LICENSE). Includes [xterm.js](https://xtermjs.org/) and [Cytoscape.js](https://js.cytoscape.org/) (MIT, see `static/vendor/LICENSE-xterm` and `LICENSE-cytoscape`).
