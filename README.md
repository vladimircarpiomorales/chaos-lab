<p align="center"><img src="docs/img/logo.svg" width="140" alt="Logo de Chaos Lab: una terminal partida por una grieta roja"></p>

<p align="center"><b>🇪🇸 Español</b> · <a href="README.en.md">🇬🇧 English</a></p>

# Chaos Lab — Arena de incidentes Linux, redes y SRE

Laboratorio local de averías reales (*Break & Fix*): despliega uno o varios contenedores con un fallo inyectado (o una tarea por hacer), te da una terminal en cada uno desde el navegador y comprueba en vivo, capa por capa, si lo has arreglado.

Pensado para practicar troubleshooting de verdad (LPIC-1/2, CCNA, AZ-104, guardias SRE) sin romper tu sistema: todo ocurre en contenedores aislados que se destruyen al terminar.

![Chaos Lab a medio resolver la «Cascada Triple»: el esquema marca en verde lo que ya funciona y en rojo lo que falla](docs/img/captura-cascada.png)

## Qué tiene

- **180 escenarios** de dos tipos:
  - **Averías** (79): llega roto y lo arreglas. Proxies y 502, cortafuegos, DNS (12 del pack dns-lab), routing, VPN y MTU, TLS, permisos y ACL, sudo, cron, Blue Team (fuerza bruta SSH, escaneo de puertos, exfiltración por DNS), 10 de LPIC-2 que pasan en producción (Samba, FTP pasivo, Squid, Apache TLS, cola de correo, fail2ban, OpenVPN, relay DHCP, routing asimétrico con rp_filter, SSSD contra LDAP), 4 más de un solo equipo (diagnóstico de un proceso que satura el disco con `pidstat`, ext4 corrupto y sin inodos en imágenes sin montar, un script Bash de producción, un acceso SSH por clave roto, una impresora CUPS que no imprime y un escritorio remoto `ssh -X`/VNC roto), 8 averías en VM completa de LPIC-2 201-450 (módulos, sysctl, targets/drop-in, rescate por GRUB, unidad `.mount` y swap, superbloque ext4, RAID1 y LVM) y 8 averías de operación IPv6 (firewall dual-stack solo IPv4, DHCPv6 con estado y banderas RA, dos routers por defecto sin preferencia RFC 4191, prefijo delegado DHCPv6-PD sin ruta de vuelta, router solo-IPv6 en OSPFv3 sin router-id, sesión BGP IPv6 establecida sin intercambio de prefijos, multihoming con dos proveedores y filtrado BCP38, y DNS anunciado por RDNSS con BIND sin IPv6) y 7 averías de TLS (cadena incompleta, SNI, certificado aún no válido, almacenes de confianza, mTLS, versión y suites, post-quantum híbrido).
  - **Tareas** (101): configúralo desde cero y un corrector comprueba cada paso. Vienen en *packs* por certificación: Linux Essentials, LPIC-1 (101 y 102) y LPIC-2 (201 y 202: compilación desde fuentes 206.1, redes, VLAN, DNS con TSIG y DNSSEC, DHCP, web con HTTPS, Squid, Samba, correo, SSH/VPN y túneles, LDAP, arranque por USB, CD y PXE, y VM de 201-450).
- **Terminal real en cada nodo** (xterm.js por WebSocket): `vim`, `nano`, `Tab`, `Ctrl+C`… Cada nodo trae de serie nano, vim, less, curl, ss, dig y ps, y la interfaz te dice qué herramientas tiene.
- **Esquema de la topología** (Cytoscape.js) con cada red como una caja, sus máquinas dentro y el recorrido de la petición; tras «Verificar» se pone verde donde ya funciona y rojo donde no. Clic en un nodo abre su terminal.
- **Esquema de red** («🖼 Ver esquema», en los labs de 2 nodos o más): cada equipo con sus puertos `ethN` y sus IPs, dibujado con un motor propio (`chaos_lab/diagramas_red`, MIT); se colorea igual que el de arriba tras «Verificar», se puede ver desde la ficha del catálogo sin desplegar el lab y descargar como `.svg`.
- **Interfaz en español e inglés** (selector ES | EN en la cabecera; sin recargar, se recuerda la elección). Los escenarios pueden traer su traducción inglesa (`i18n.en`).
- **Catálogo con filtros** (avería o tarea, certificación, categoría, nivel) y **ficha de vista previa** de cada escenario antes de desplegarlo.
- **Semilla aleatoria**: cada despliegue cambia puertos, contraseñas, nombres de procesos o subredes, para que diagnostiques en vez de memorizar.
- **Sondas sin spoilers**: dicen *qué* tiene que funcionar, nunca qué está roto ni la respuesta. Las pistas son graduales.
- **Modo Guardia 3:00 AM**: avería al azar con solo una alerta tipo PagerDuty; sin título, sin esquema detallado y sin etiquetas de sondas.
- **Mentor socrático** (opcional, con [Ollama](https://ollama.com) local) que lee los comandos que ya probaste, y **post-mortem en Markdown** con la cronología.

## Instalación

Un solo comando instala lo que falte (Git, Python, Podman o Docker), descarga Chaos Lab y lo arranca. Copia la línea **entera**.

### Linux

Debian, Ubuntu y derivadas, o Fedora, RHEL, Rocky y Alma. Abre una terminal con tu usuario normal (no root) y pega:

```bash
curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar.sh | bash
```

- Te pedirá la contraseña de `sudo`.
- La primera vez descarga las imágenes ya hechas (de GHCR): tarda un rato y ocupa unos 3,5 GB.
- Al terminar, abre `http://127.0.0.1:7820/`.
- Si te añade a los grupos `docker` o `kvm`, **cierra la sesión y vuelve a entrar** para que `arrancar.sh` y `docker` funcionen sin `sudo` (si no, Docker dará «permission denied»). El laboratorio que acaba de arrancar ya funciona.

### Windows 10 y 11

Chaos Lab funciona dentro de **WSL2** (Linux integrado en Windows). El instalador lo prepara todo. Abre **PowerShell como administrador** (clic derecho en Inicio → «Terminal (Administrador)») y pega:

```powershell
irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar-windows.ps1 | iex
```

1. Si WSL no estaba instalado, te pedirá **reiniciar Windows**. Después vuelve a pegar **la misma línea**: sigue donde lo dejó.
2. Te pedirá un **usuario y una contraseña de Linux** (pueden ser distintos de los de Windows).
3. Instala Ubuntu 24.04, Docker y Chaos Lab, y deja en el escritorio un acceso directo **«Chaos Lab»**.
4. El acceso directo abre una ventana de Ubuntu y el navegador. **Deja esa ventana abierta mientras practiques**: si la cierras, Windows apaga Linux y el laboratorio se para.

Hazlo con **tu propia cuenta** de Windows, que tiene que ser administradora: si eleva otra cuenta, Chaos Lab se instala en la de esa otra. El ordenador tiene que tener la virtualización activada en la BIOS/UEFI (Intel VT-x o AMD-V). Si Windows es una máquina virtual, necesita virtualización anidada.

### Desinstalar

Quita **solo lo que puso el instalador**: si Docker, Podman o Ubuntu ya los tenías, se quedan. Antes de borrar te enseña la lista y pide confirmación.

- **Linux**: contenedores, redes e imágenes `chaos-*`, la carpeta `~/chaos-lab` y, si los instaló Chaos Lab, Docker o Podman, los grupos y el módulo `8021q`.
  ```bash
  curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/desinstalar.sh | bash
  ```
- **Windows** (PowerShell como administrador): borra el Ubuntu que creó el instalador (o, si ya era tuyo, solo quita Chaos Lab de dentro) y el acceso directo. Si WSL lo instaló Chaos Lab, pregunta aparte si quitarlo también.
  ```powershell
  irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/desinstalar-windows.ps1 | iex
  ```

### Requisitos (si lo instalas a mano)

- Linux con **Podman 4+** (rootless) **o Docker** 24+. Probado en Debian 13 con Podman 5.4 y en Ubuntu 24.04 con Docker 29 (también dentro de WSL2).
  Si tienes los dos, usa Podman; para forzar uno: `CHAOS_RUNTIME=docker` en `.env`.
- El lab de VLAN necesita el módulo `8021q` cargado en el anfitrión (un contenedor sin privilegios no puede cargarlo): `sudo modprobe 8021q` y, para que sea permanente, `echo 8021q | sudo tee /etc/modules-load.d/8021q.conf`.
- El pack de arranque usa QEMU: con `/dev/kvm` va rápido; sin él funciona, pero más lento.
- **Python 3.11+** con el módulo `venv` (`apt install python3-venv` en Debian/Ubuntu).
- ~3,5 GB libres para las imágenes y **conexión a internet la primera vez**.

## Uso

```bash
git clone https://github.com/vladimircarpiomorales/chaos-lab.git
cd chaos-lab
./arrancar.sh              # la 1ª vez prepara .venv e imágenes; luego abre http://127.0.0.1:7820/
./arrancar.sh --seguir     # igual, pero se queda en primer plano (Ctrl+C para parar); es lo que usa el acceso directo de Windows
./arrancar.sh --estado     # salud del servidor y del motor de contenedores
./arrancar.sh --red        # escucha en la IP de esta máquina (la detecta sola) para entrar desde otro equipo
./arrancar.sh --local      # deshace --red: vuelve a escuchar solo en 127.0.0.1
./arrancar.sh --reiniciar  # reinicia el servidor (¡destruye el laboratorio en curso!)
./arrancar.sh --parar      # para el servidor y borra los contenedores chaoslab-*
```

Elige un escenario, pulsa **▶ Desplegar**, investiga en las terminales y pulsa **Verificar** cuando creas que está arreglado.

### Entrar desde otro equipo (máquina sin navegador)

Por defecto Chaos Lab solo escucha **dentro de la máquina** (`127.0.0.1`). Para usarlo desde otro equipo, por ejemplo una VM de laboratorio sin escritorio y tu portátil:

```bash
./arrancar.sh --red        # detecta la IP, la deja en automático y reinicia
```

Te dice la dirección que debes abrir en el otro equipo, por ejemplo `http://192.168.122.29:7820/`. Para volver a solo local: `./arrancar.sh --local`.

**Dónde está el ajuste.** En el fichero `~/chaos-lab/.env`, en la línea `CHAOS_HOST`:

| Valor | Qué hace |
|---|---|
| (sin la línea) o `CHAOS_HOST=127.0.0.1` | Solo desde la propia máquina (lo normal) |
| `CHAOS_HOST=auto` | Detecta la IP de red **en cada arranque** (lo que pone `--red`). Si el DHCP te cambia la IP, basta con `./arrancar.sh --reiniciar` |
| `CHAOS_HOST=192.168.1.50` | Una IP fija que eliges tú. Si la máquina deja de tener esa IP, Chaos Lab no arrancará: cámbiala aquí |

**Cambiarlo a mano**:

```bash
ip -4 addr                       # mira tu IP (o: hostname -I)
nano ~/chaos-lab/.env            # deja una sola línea CHAOS_HOST=… con el valor que quieras
./arrancar.sh --reiniciar        # aplica el cambio
./arrancar.sh --estado           # comprueba que está activo y en qué dirección
```

**Si no conecta**:
- *No carga / conexión rechazada*: ¿escucha en la IP buena? `ss -ltn | grep 7820` debe mostrar tu IP, no `127.0.0.1`. ¿Hay cortafuegos? Con `ufw`: `sudo ufw allow 7820/tcp`.
- *«403 Origen no permitido»*: entras con un nombre o una IP distinta de la de `CHAOS_HOST` (NAT, reenvío de puertos, un nombre DNS). Añádela en `.env`: `CHAOS_ALLOWED_HOSTS=nombre-o-ip` (varias separadas por comas) y reinicia.
- *La IP cambió*: con `auto`, `./arrancar.sh --reiniciar`; con una IP fija, edítala en `.env`.

**Sin abrir nada a la red** (más seguro): un túnel SSH desde tu equipo, `ssh -N -L 7821:127.0.0.1:7820 usuario@máquina`, y abre `http://127.0.0.1:7821/` mientras el túnel siga abierto.

⚠ Con `--red` no hay contraseña: quien llegue a esa IP tiene una shell de root en los contenedores. Úsalo solo en redes que controles.

## Escenarios

### Packs por certificación

| Pack | Escenarios | Imagen | Ejemplos |
|---|---|---|---|
| Linux Essentials (010-160) | 14 | Debian | ficheros y permisos, usuarios, búsquedas, empaquetado, scripts |
| LPIC-1 · 101-500 | 22 | Debian y Fedora (+5 máquinas virtuales completas con QEMU/KVM) | filtros y expresiones regulares, permisos y enlaces, ext4 y MBR en una imagen, paquetes deb/rpm, procesos, vi, módulos, tmux; en las VM: targets de systemd, GRUB y rescate, núcleo e initramfs, clones (machine-id y claves SSH) y fstab, con consola serie |
| LPIC-1 · 102-500 | 33 | Debian (+2 labs de 3 nodos) | entorno y scripts, impresión con CUPS, escritorio remoto (ssh -X y VNC), accesibilidad con dconf, cron y at, sudo y SSH, X con xauth, red e IPv6, chrony, rsyslog y logrotate, journalctl, alias de correo, GnuPG, rutas entre dos LAN, IPv6 con radvd y SLAAC |
| LPIC-2 · 201-450 (1 nodo) | 3 (1 tarea y 2 averías) | Debian | rendimiento por proceso (pidstat, ps --forest) y un proceso que se relanza solo; ext4 con metadatos corruptos e inodos agotados, reparado con e2fsck, debugfs y resize2fs sobre la imagen; compilación e instalación desde fuentes (206.1) con `patch`, `./configure`, `make`, `make uninstall` y `ldconfig` |
| LPIC-2 · 201-450 (VM) | 11 (3 tareas y 8 averías) | 1 máquina virtual completa con QEMU/KVM | módulos del kernel (`loop`), `sysctl` persistente, targets y drop-in de systemd, rescate por GRUB (`init=/bin/bash`), avisos y `shutdown -r`, unidad `.mount` y swap, superbloque ext4 y `tune2fs`, XFS con opciones de montaje, RAID1 con `mdadm` e initramfs, LVM con filtro y snapshot, copias con `tar`/`sfdisk`/`dd` y readahead con `udev` |
| LPIC-2 · 201-450 | 3 | 3-5 nodos en redes manuales sin IPAM | rutas y rutas de vuelta salto a salto, servicio por otra interfaz, VLAN 802.1Q con trunk y router-on-a-stick |
| LPIC-2 · 202-450 (servicios) | 13 | 2-4 nodos en redes manuales (+1 máquina virtual con NFS) | NAT con nftables, dnsmasq, ISC dhcpd con relay y reservas, BIND primario/secundario, TSIG y DNSSEC, Apache con virtual hosts y nginx como proxy inverso, HTTPS con CA propia, Squid con ACL, Samba y vsftpd, Postfix y Dovecot con Sieve, SSH con ProxyJump, túneles -L/-R, fail2ban y OpenVPN |
| LPIC-2 · DNS: dns-lab (202-450, +1 de 102-500) | 21 (9 tareas y 12 averías) | 5 nodos en 2 redes: primario Debian, secundario Rocky Linux con firewalld y chroot, subdominio delegado y dos clientes | zonas directas e inversas IPv4/IPv6, serial y NOTIFY, secundario con TSIG, delegación y glue, vistas (split-horizon), DNSSEC (firmar, refirmar, firma rota), forwarders, querylog, /etc/hosts frente a DNS |
| LPIC-2 · Arranque (201-450, 202.3) | 6 | 1 nodo con QEMU: arranca de verdad un PC virtual (BIOS y UEFI) | pendrive con SYSLINUX y menú, CD con ISOLINUX, ISO híbrida BIOS/UEFI, PXELINUX con configuración por MAC, servidor PXE propio con dnsmasq (BIOS y UEFI con shim y GRUB) |
| LPIC-2 · LDAP (202-450) | 10 | 2 nodos: servidor y cliente | ldapsearch/ldapadd/ldapmodify, índices en cn=config, slapcat, ACL, StartTLS y ldaps, PAM en el cliente con SSSD |
| Redes y routing | 1 | 5 nodos: 3 routers en triángulo | OSPF con FRR (no es temario LPIC) |
| IPv6 (operación) | 8 averías | 3-5 nodos en redes IPv6 manuales (`chaos-redes`) | firewall, DHCPv6, routing y DNS en IPv6: (firewall dual-stack solo IPv4, DHCPv6 con estado y banderas RA, dos routers con preferencia RFC 4191, prefijo delegado DHCPv6-PD sin ruta de vuelta, router solo-IPv6 en OSPFv3 sin router-id, sesión BGP IPv6 sin prefijos, multihoming con dos proveedores y BCP38, y RDNSS con BIND sin escucha IPv6) |
| Servicios web y TLS (208.2, 208.4) | 8 (1 tarea y 7 averías) | 2 nodos: nginx y cliente (`chaos-redes`) | cadena con CA intermedia, SNI y `default_server`, fechas del certificado, almacenes de confianza de cada cliente, mTLS con EKU, versiones y suites AEAD, endurecer con HSTS y 301, grupo híbrido post-quantum `X25519MLKEM768` |

Las tareas marcan sus objetivos del temario LPI y el corrector enseña cada paso como ✔/✘ al pulsar **Verificar**.

### Averías (incidentes)

| Escenario | Nivel | Nodos |
|---|---|---|
| Permisos Fantasma en Cierre Contable | Básico | 1 |
| Demonio de Facturación Roto tras Migración | Básico | 1 |
| 502 Bad Gateway en Pasarela de Pagos | Intermedio | 2 |
| Bloqueo Silencioso de Telemetría | Intermedio | 2 |
| Fuga Desbocada en /var/log con Persistencia | Intermedio | 1 |
| Secuestro de Resolución y Caché Desincronizada | Intermedio | 2 |
| Bloqueo Total de Sudoers y Cuenta Operativa | Intermedio | 1 |
| VirtualHost Fantasma y 403/503 Encadenados | Intermedio | 1 |
| Fallo X.509 de SAN en Pasarela Corporativa HTTPS | Intermedio | 2 |
| Zona DNS Autoritativa: Serial SOA y CNAME Roto | Intermedio | 2 |
| Fuerza Bruta SSH: Detectar y Bloquear con nftables | Intermedio | 3 |
| Escaneo de Puertos: Detección y Mitigación con nftables | Intermedio | 3 |
| Agujero Negro de Enrutamiento hacia Subred Remota | Avanzado | 2 |
| Túnel WireGuard S2S Caído y Bloqueo por MTU | Avanzado | 2 |
| Exfiltración por DNS: Cazar el Proceso y Cortar la Salida | Avanzado | 3 |
| Guardia 3:00 AM: Cascada Triple en Microservicios | Experto | 3 |
| Cloud Networking: UDR, NVA Forwarding y NSG | Experto | 3 |

## Configuración

Opcional, en un fichero `.env` en la raíz del repo (no se sube a git):

| Variable | Por defecto | Para qué |
|---|---|---|
| `CHAOS_PORT` | `7820` | Puerto de la interfaz web |
| `CHAOS_HOST` | `127.0.0.1` | Dirección de escucha (déjala en local, ver *Seguridad*) |
| `CHAOS_ALLOWED_HOSTS` | (vacío) | Nombres o IPs extra con los que se puede abrir la página, separados por comas |
| `CHAOS_RUNTIME` | autodetección | `podman` o `docker` |
| `CHAOS_PANEL_URL` | (vacío) | Si lo pones, sale un botón «← Panel» que vuelve a esa dirección (p. ej. tu dashboard) |
| `CHAOS_EXPORT_DIR` | `./exports` | Dónde se guardan los post-mortem (p. ej. una carpeta de tu bóveda de Obsidian) |

Las imágenes `chaos-debian`, `chaos-rocky`, `chaos-nginx`, `chaos-redis`, `chaos-lpic-debian`, `chaos-lpic-fedora`, `chaos-ldap-srv`, `chaos-ldap-cli`, `chaos-redes`, `chaos-dnslab-deb`, `chaos-dnslab-rocky`, `chaos-arranque` y `chaos-vm` se publican en GHCR (`ghcr.io/vladimircarpiomorales/chaos-<nombre>:<VERSION>`) con cada release, y `arrancar.sh` las descarga solo si faltan. Si no puede descargarlas, o con `CHAOS_CONSTRUIR=1 ./arrancar.sh`, las construye en local con `images/construir.sh` (unos 15 minutos). Si tampoco puede, usa las imágenes oficiales, que funcionan pero sin las herramientas de serie. Son imágenes de laboratorio: el usuario `alumno` tiene la contraseña `alumno`, el admin de LDAP `admin`, y las claves TSIG/DNSSEC y la CA del LDAP de las imágenes publicadas son las mismas para todos (solo valen dentro de los contenedores; constrúyelas en local si quieres claves propias).

## Seguridad

- El servidor escucha **solo en `127.0.0.1`**. No lo expongas a la red: da una shell root dentro de los contenedores a quien abra la página.
- Rechaza (403, o cierre 1008 en el WebSocket) las peticiones que llegan desde **otra web** abierta en tu navegador (cabecera `Origin` distinta) y las que traen un `Host` desconocido (DNS rebinding). Si de verdad necesitas entrar por otro nombre o IP (p. ej. Tailscale), añádelo en `CHAOS_ALLOWED_HOSTS`.
- Para entrar desde otra máquina de una red que controles (p. ej. el portátil hacia una VM de laboratorio sin navegador): `./arrancar.sh --red`, que detecta la IP, la guarda en `.env` como `CHAOS_HOST` y reinicia (`--local` lo deshace). Alternativa sin abrir nada a la red: un túnel SSH, `ssh -N -L 7821:127.0.0.1:7820 usuario@máquina`, y abrir `http://127.0.0.1:7821/`. Esa IP se acepta sola como `Host`; si entras por NAT o reenvío de puertos, añade en `CHAOS_ALLOWED_HOSTS` la IP o el nombre que escribes en el navegador. Nunca en una red compartida o pública.
- Los contenedores corren como **root dentro del contenedor** (rootless desde fuera con Podman; con Docker, según tu instalación) y algunos escenarios piden `NET_ADMIN`/`NET_RAW` para tocar rutas y cortafuegos **dentro** de su propia red. Los routers del reto de OSPF piden además `SYS_ADMIN` (FRR lo exige para arrancar); con Podman rootless esa capacidad solo vale dentro del espacio de nombres del contenedor.
- Los nodos con `sysctl_rw` (routers de los labs de redes) llevan `--security-opt systempaths=unconfined` para poder hacer `sysctl -w net.ipv4.ip_forward=1`: dejan `/proc/sys` escribible en ese contenedor (sin `--privileged`; `kernel.*` sigue denegado).
- Los nodos con `tun` (VPN del lab de SSH/OpenVPN) reciben solo el dispositivo `/dev/net/tun`.
- Todo ocurre en redes aisladas `chaoslab-*`; `--parar` borra contenedores y redes.
- El usuario de prácticas `alumno` tiene la contraseña `alumno`: solo existe dentro de los contenedores.
- **Sin cuentas ni telemetría**: el progreso se guarda en `data/state.json` en tu equipo y no se envía a ningún sitio (el mentor IA es opcional y usa tu Ollama local).
- Cada cambio pasa por las pruebas, **CodeQL** (análisis estático de Python y JavaScript) y **Dependabot** (dependencias con vulnerabilidades conocidas).

## Desarrollo

```bash
.venv/bin/pip install pytest
.venv/bin/python -m pytest -q tests                       # coherencia, esquemas y reglas sin spoilers (sin contenedores)
tests/e2e/probar.sh <escenario> tests/e2e/soluciones/<escenario>.sh   # prueba real: despliega, resuelve y verifica
```

¿Quieres añadir un escenario? Lee [CONTRIBUTING.md](CONTRIBUTING.md). Cada avería es una función `_build_*` en `chaos_lab/scenarios.py` (o `scenarios_secops.py`) que devuelve nodos, setup con la avería, sondas, pistas, esquema y solución. Las tareas de los packs son JSON en `chaos_lab/packs/` (preparación, corrector y solución).

## Licencia

[MIT](LICENSE). Incluye [xterm.js](https://xtermjs.org/) y [Cytoscape.js](https://js.cytoscape.org/) (MIT, ver `static/vendor/LICENSE-xterm` y `LICENSE-cytoscape`).
