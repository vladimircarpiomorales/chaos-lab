# Cómo contribuir a Chaos Lab

¡Gracias! Lo más valioso que puedes aportar es **un escenario nuevo** (una avería realista). Esta guía explica cómo se escribe, las reglas que lo mantienen jugable y cómo probarlo antes de abrir el pull request.

## Anatomía de un escenario

Cada escenario son dos piezas en `chaos_lab/scenarios.py` (o `scenarios_secops.py` para Blue Team):

1. Una función `_build_<nombre>(rng)` que devuelve un `dict` con:

   | Clave | Qué es |
   |---|---|
   | `vars` | Valores aleatorios de esta partida (puertos, contraseñas, nombres…). Sácalos de `rng` para que cada despliegue sea distinto. |
   | `nodes` | N nodos (sin límite fijo; el esquema de la UI pasa a rejilla con más de 4): `role`, `distro` (`debian`, `rocky`, `nginx`, `redis`), `shell`, `default_user`, `setup_sh` (monta el servicio **e inyecta la avería**) y, si hace falta, `caps` (`NET_ADMIN`, `NET_RAW`), `sysctls`, `networks` (redes del nodo, ver abajo) o `workdir` (directorio donde se abre su terminal). |
   | `networks` | Opcional. Lista de nombres cortos, p. ej. `["lan", "dmz"]`; se crean como `chaoslab-<nombre>`. Cada nodo declara `networks: ["lan"]` o `["lan", "dmz"]` (por defecto, solo la primera del escenario). Sin `networks` todo funciona como siempre: una red `chaoslab-net` si hay más de 1 nodo, ninguna con 1. El nodo arranca en su primera red y se conecta a las demás con `network connect`. En `/etc/chaos_nodes.env` tienes `IP_<ROL>` (IP en su primera red) e `IP_<ROL>_<RED>` por cada red (mayúsculas, guiones → `_`). |
   | `checks` | Sondas: `id`, `label` (lo que ve el jugador), `node` y `cmd` (código de salida 0 = verde). |
   | `check_script` | Alternativa a `checks`: `{"node": "<rol>", "script": "<bash>", "cwd": "<dir, opcional>"}`. El script usa `comprueba "etiqueta" comando args…` (o `ok "etiqueta"` / `mal "etiqueta"`); el motor lo ejecuta una vez con `bash` como root en ese nodo (60 s) y cada línea `✔`/`✘` es una sonda (`c1`, `c2`…). Se lanza al desplegar (para conocer las etiquetas, todas en rojo al empezar) y en cada «Verificar» (manda lo último). Sin ninguna línea ✔/✘ cuenta como 1 sonda fallida. Si `cwd` no existe, sonda fallida «Falta el directorio de trabajo». |
   | `hints` | Exactamente 3 pistas, de menos a más: orientar → señalar el sitio → casi la solución. |
   | `topology` | El esquema: `entry`, `nodes` (`runs` y `look` por rol), `links` y en qué sitio del dibujo va cada sonda. |
   | `solution_summary` | La explicación que se muestra al resolver. |

2. Una entrada en `SCENARIO_CATALOG`: `id`, `tipo` (opcional: `"averia"` —por defecto—, `"tarea"` —configurar algo desde cero— o `"guiado"` —tutorial por pasos, ver su sección más abajo—; la UI muestra la etiqueta y filtra por él), `title`, `category`, `difficulty`, `points`, `estimated_min`, `tags`, `certs`, `blind_alert` (alerta del Modo Guardia), `briefing` y `builder`.

Copia uno existente parecido al tuyo y adáptalo: es la forma más rápida.

## Reglas «sin spoilers» (las comprueban las pruebas)

El jugador ve, **antes de resolver**, el briefing, las etiquetas de las sondas y el esquema. Nada de eso puede regalar la solución:

- **Etiquetas de sondas = objetivo observable**, nunca el fallo ni el valor correcto.
  ✅ «payments-api acepta conexiones que llegan desde otros nodos» · ❌ «payments-api escucha en 0.0.0.0:9025».
- **`look` («dónde mirar») = dónde miraría un sysadmin**, nunca un comando o fichero que aparece entre `backticks` en las pistas (salvo que ya lo diga el briefing o la alerta).
- **`runs` y `via` describen cómo *debería* funcionar**, no qué está roto.
- **Los datos secretos** (el puerto real cuando el reto es encontrarlo, el nombre del proceso culpable, contraseñas, dominios del atacante, tokens) solo pueden salir en la pista 3 y en la solución. Nómbralos `real_port`, `wrong_port`, `rogue_name`, `rpass`, `c2_domain`, `hidden_dir`, `decoys`, `token`… o añade el nombre a `SECRET_VARS` en `tests/test_sin_spoilers.py`.
- Las **`tags`** (tecnologías) delatan la causa: la interfaz las oculta hasta resolver. Las **`certs`** (Linux Essentials, LPIC-1, LPIC-2, CCNA, CCNP, AZ-104) sí se ven.

## Sondas que no mienten

- Prueba **lo que importa al usuario**, no un detalle de implementación: si hay varias formas correctas de arreglarlo, la sonda debe aceptarlas todas (p. ej. cualquier shell de `/etc/shells`, no solo `/bin/bash`).
- Cuidado con `pgrep -f`/`pkill -f`: la propia línea de la sonda contiene el patrón y se encuentra a sí misma. Usa el truco del corchete: `pgrep -f '/ruta/[n]ombre'`.
- Cuidado con los falsos verdes: si el arreglo bueno y el truco malo dan la misma salida, la sonda no sirve (p. ej. `getent hosts` devuelve **todas** las líneas de `/etc/hosts`; compara la primera).
- En contenedores `/etc/hosts` está montado: `sed -i` falla. Si tu escenario pide editarlo, dilo en las pistas (nano/vim).

## Dificultad

| Nivel | Criterio |
|---|---|
| Básico | 1 nodo, 1–2 fallos que se ven con un comando estándar. |
| Intermedio | 1–3 nodos, hasta 3 fallos; hay que leer logs o configuración para encontrar la causa. |
| Avanzado | Varias capas (red + servicio) o un dato oculto que hay que deducir (ruta, IP atacante, MTU). |
| Experto | 3 nodos y 3+ fallos encadenados en capas distintas: arreglar uno descubre el siguiente. |

`category` es una de: Redes y routing · DNS · Servicios web y TLS · Sistema y permisos · Seguridad (Blue Team) · Incidente mayor · LPIC-1 · 102-500 · LPIC-1 · 101-500 · Linux Essentials · 010-160 (packs de retos, ver abajo).

## Probar antes del pull request

```bash
.venv/bin/pip install pytest
.venv/bin/python -m pytest -q tests     # coherencia, esquema y reglas sin spoilers (sin contenedores)
```

Y **en real**: escribe la solución en `tests/e2e/soluciones/<id>.sh` (usa `"$RT" exec "$C_<ROL>" …`; tienes `C_<ROL>` e `IP_<ROL>` de cada nodo) y ejecuta con Chaos Lab arrancado:

```bash
tests/e2e/probar.sh <id> tests/e2e/soluciones/<id>.sh
```

Debe salir **todo ✗ antes** (salvo sondas de «no romper lo que funciona») y **todo ✓ después**. Las pruebas no suman XP ni historial. Si puedes, pruébalo con Podman y con Docker (`CHAOS_RUNTIME=docker`).

## Packs de escenarios como datos

Los escenarios repetitivos (retos de práctica con el mismo molde) no se escriben como funciones: viven en `chaos_lab/packs/<pack>.json` y `chaos_lab/packs/__init__.py` los convierte en entradas de `SCENARIO_CATALOG` (se registran en `scenarios.py` con `load_pack`). El pack `lpic1_102.json` trae los 27 retos de «LPIC-1 · 102-500»: un nodo `lpic` (imagen `lpic-debian`, usuario `alumno`, terminal en `/home/alumno/retos/<reto>`), `preparar` (script de montaje, sin `apt`: la imagen trae todo) y `comprobar` (líneas `comprueba "etiqueta" comando…`). Las mismas reglas de pistas, briefing sin spoilers y dificultad se aplican; la imagen se construye con `images/construir.sh lpic-debian`. Soluciones: `tests/e2e/soluciones/lpic1-<x>.sh`; prueba sin servidor: `tests/e2e/lpic_seco.sh <id>` (contenedor propio `lpicseco-*`). El pack `essentials_010.json` añade los 14 retos de «Linux Essentials · 010-160» (ids `lpie-*`, `certs: ["Linux Essentials"]`, soluciones `lpie-<x>.sh`). El pack `lpic1_101.json` añade 18 retos de «LPIC-1 · 101-500» (ids `lpic1-<x>`, directorio `r101-<x>`); cada reto admite un campo opcional `distro` (por defecto `lpic-debian`; `r101-rpm` usa `lpic-fedora`, imagen `images/lpic-fedora`, también con `construir.sh lpic-fedora`). Los 5 retos de VM de la 101-500 están en el pack `lpic1_vm.json` (ver la sección «Nodos VM» más abajo).

## Redes «manuales» (pack de redes, estilo containerlab)

El pack `chaos_lab/packs/redes.json` (imagen `images/redes` → `localhost/chaos-redes:2`, `images/construir.sh redes`; trae iproute2, nftables, tcpdump, nmap, nginx y FRR parado) monta la red **a mano**: el motor no reparte IPs ni rutas, las pone el `preparar` de cada nodo con `ip addr add` / `ip route add`, como en containerlab. Formato del escenario (pack multinodo, ver `chaos_lab/packs/__init__.py`):

```json
{
  "id": "red-averias-4saltos", "tipo": "averia", "certs": ["LPIC-2"], "objetivos_lpi": ["205.3", "109.3"],
  "redes": ["lan", "transito", "dmz"], "red_modo": "manual",
  "nodos": [
    {"role": "r1", "distro": "redes", "caps": ["NET_ADMIN", "NET_RAW"], "sysctl_rw": true,
     "redes": ["lan", "transito"], "ips": {"lan": "10.5.1.1", "transito": "10.5.12.1"},
     "preparar": "ip addr add 10.5.1.1/24 dev eth0\nip addr add 10.5.12.1/24 dev eth1\n…",
     "runs": "Router · une lan y tránsito", "look": ["…"]}
  ],
  "enlaces": [{"from": "pc1", "to": "r1", "via": "ethernet lan"}],
  "comprobar": [{"node": "pc1", "script": "comprueba \"etiqueta\" comando…"}]
}
```

- `red_modo: "manual"` (en el escenario) crea las redes sin IPAM: Podman `network create --internal --ipam-driver none` (sin IP, sin ruta por defecto, solo link-local); Docker no tiene `ipam none`, así que se crean `--internal` con una subred de relleno (`10.213.<i>.0/24`) y el motor vacía direcciones y rutas de `eth0..ethN-1` al arrancar el nodo (**camino Docker sin probar en Docker real**, cubierto por pruebas unitarias del comando). Sin `red_modo` todo sigue como antes (IPAM normal). En el escenario clásico en código, el equivalente es `network_mode: "manual"` junto a `networks`.
- **Interfaces deterministas**: la red i-ésima de la lista `redes` de un nodo es siempre `eth{i}` (arranca en la 1ª y se conecta a las demás en orden). Un nodo sin `redes` va a la 1ª red del escenario.
- `ips` (`design_ips` en el motor) son las IPs «de diseño» por red, solo para el esquema, `/etc/chaos_nodes.env` (`IP_<ROL>`, `IP_<ROL>_<RED>`) y el panel: con redes manuales `inspect` no da IPs. Muestra siempre el diseño correcto, nunca la avería (la IP equivocada va en el `preparar`). En una tarea, las IPs del enunciado se pueden enseñar; en una avería, nunca la que arregla el fallo (ni en briefing ni en etiquetas).
- `sysctl_rw: true` añade `--security-opt systempaths=unconfined` (necesario para `sysctl -w net.ipv4.ip_forward=1` en un router; deja `/proc/sys` escribible en ese contenedor). Los nodos con `ip addr` necesitan `caps` `NET_ADMIN` y `NET_RAW`.
- `tun: true` en un nodo añade `--device /dev/net/tun` (OpenVPN). Solo ese dispositivo; con `caps` `NET_ADMIN`.
- Sin ruta por defecto: lo que no tiene ruta falla con «Network is unreachable», no se escapa por ninguna puerta trasera.
- Prueba sin servidor: `tests/e2e/redes_seco.sh [id]` (redes y contenedores `redseco-*`; despliega, comprueba ✘ antes y ✔ después de `tests/e2e/soluciones/<id>.sh`). Ids con prefijo `red-`.

## Pack «arranque» (QEMU dentro del contenedor, LPIC-2 202.3)

`chaos_lab/packs/arranque.json` (imagen `images/arranque` → `localhost/chaos-arranque:1`, `images/construir.sh arranque`; trae QEMU, OVMF, syslinux, xorriso, mtools, dnsmasq, shim y GRUB firmados y el material `/lab/material`; **sin soluciones**, el alumno es root). Un nodo `arranque` con `caps` `NET_ADMIN`/`NET_RAW`, `devices` y `memory`, terminal en `/lab`. Campos de nodo nuevos:

- `devices: ["/dev/kvm", "/dev/net/tun"]` → un `--device` por cada dispositivo que exista en el anfitrión; el que falte se omite con un aviso en el log (QEMU usa TCG, más lento). En Podman, con `/dev/kvm` se añade `--group-add keep-groups` (rootless); en Docker no.
- `memory: "768m"` → límite de memoria del nodo (por defecto 384m).
- En un bloque de `comprobar`, `timeout` (segundos, 60 por defecto, máximo 900) para correctores que arrancan QEMU varias veces.

Plantilla: el reto `arranque-usb-syslinux` (el corrector define `probar imagen modo [s]`, que lanza `arrancar … </dev/null` con `timeout` y limpia `\r` y códigos ANSI, y emite siempre todas las etiquetas aunque falte la imagen). Prueba sin servidor: `tests/e2e/arranque_seco.sh [id]` (contenedores `arranqueseco-*`).

## Escenarios guiados (`"tipo": "guiado"`): tutoriales paso a paso

Un guiado no es una avería ni un encargo único: es un **tutorial** («mira tu dirección, mira tus vecinos, mira tu ruta»). Lo que se hace dentro de un shell interactivo (`python3`, `nft` a mano…) no deja rastro, así que **cada paso tiene que terminar dejando algo comprobable**: un fichero, una captura, un paquete que otro nodo recibe, una regla cargada… Es un pack multinodo (mismos `nodos`, `redes`, `red_modo`, `enlaces`, `i18n` que las redes manuales) con tres diferencias: no lleva `hints` ni `comprobar` a nivel de escenario (puede dejar `blind_alert` vacío: no sale en la Guardia ni se juega a ciegas) y lleva una lista `pasos`.

Un paso (todos los campos de texto son obligatorios salvo `nodo_comprobar` y `timeout`):

```json
{
  "id": "vecino",
  "titulo": "El host en la tabla de vecinos del router",
  "nodo": "router",
  "enunciado": "En `router` haz que `host` aparezca en la tabla de vecinos y guarda esa tabla en `/root/vecinos.txt`.",
  "explicacion": "NDP resuelve la MAC del vecino la primera vez que hay tráfico hacia él: la tabla es `ip -6 neigh`.",
  "comprobar": "comprueba \"/root/vecinos.txt existe y no está vacío\" test -s /root/vecinos.txt\ncomprueba \"host está en la tabla\" grep -q '3fff:0:0:1::10 ' /root/vecinos.txt",
  "solucion": "`ping -6 -c1 3fff:0:0:1::10; ip -6 neigh > /root/vecinos.txt`"
}
```

| Campo | Qué es |
|---|---|
| `id` | Minúsculas, números, `-` y `_`; único dentro del escenario (la API lo usa para comprobar/rendirse). |
| `titulo` | Lo único que se ve de un paso bloqueado. |
| `nodo` | `role` donde se trabaja: la UI lleva la terminal a ese nodo al llegar al paso y el paso trae un botón para abrirla. |
| `enunciado` | Qué hacer, directo y corto, markdown con `código` y **negrita**. A diferencia de una avería, **aquí SÍ se dice qué hacer** (fichero de salida, valores a usar). |
| `explicacion` | La teoría del paso (qué significa cada campo, por qué…). La UI la enseña **plegada** tras «📖 Ver explicación»; el alumno la abre solo si la necesita. |
| `comprobar` | **El mismo mecanismo que el corrector de las tareas**: script de bash con líneas `comprueba "etiqueta" comando…` (o `ok`/`mal`), que el motor ejecuta como root con `bash -s` en `nodo` (60 s por defecto). Cada línea ✔/✘ es una sonda del paso. Se ejecuta una vez al desplegar (para conocer las etiquetas: todas en rojo) y en cada «Comprobar paso». También vale una **lista de bloques** `{"node": "<rol>", "script": "…", "timeout": 90}` si el paso se comprueba en varios nodos. |
| `nodo_comprobar` | (opcional) nodo donde se ejecuta el corrector si no es `nodo` (p. ej. «envía desde un nodo», se comprueba en otro). |
| `timeout` | (opcional) segundos del corrector (máximo 900). |
| `solucion` | Los comandos exactos del paso (texto plano; en shells interactivos, con su prompt). Solo se enseña tras «🏳 Me rindo» **en ese paso**. |

Cómo se comporta (motor `ChaosEngine.verify_step` / `give_up_step`, API `POST /api/lab/step/verify` y `/step/giveup` con `{"step": "<id>"}` opcional):

- Los pasos van **en orden**: el actual está desplegado, los superados llevan ✔, los siguientes están bloqueados (solo título). «Comprobar paso» ejecuta el corrector de ese paso; si todas sus sondas pasan, el paso queda superado **para siempre** (aunque luego cambie el nodo) y se desbloquea el siguiente.
- «🏳 Me rindo» es **por paso** y sin espera: enseña su `solucion`, el paso cuenta como rendido y se desbloquea el siguiente. El «Me rindo» global no existe en un guiado.
- El laboratorio se completa cuando no queda ningún paso pendiente. Todos superados = resuelto (XP = `points`, rango por tiempo S/A/B, entra en el progreso). Con algún paso rendido = completado **sin XP** (una entrada `gave_up` en el historial, igual que rendirse en una avería).
- El progreso de los pasos vive en el estado del laboratorio en curso: recargar la página no lo pierde (se destruye con el laboratorio).
- Un guiado nunca sale en la Guardia y, si se pide a ciegas, se lanza normal.

Reglas del formato y de las pruebas:

- **Antispoilers adaptado SOLO a guiados** (`tests/test_packs_sin_spoilers.py`): el enunciado dice qué hacer, así que una etiqueta puede nombrar lo que pide el enunciado de **su** paso, pero no un dato que solo aparece en la `solucion` (la regla de averías y tareas no cambia). Escribe las etiquetas como objetivo observable («host está en la tabla de vecinos»), no como comando.
- Las sondas son **propiedades**, no valores exactos, y rechazan las chapuzas típicas (un fichero escrito a mano con lo esperado sin hacer el paso: comprueba el contenido real contra el estado del nodo). Cada paso se prueba con ✘ antes → ✔ después y **una chapuza** que no apruebe.
- Inglés: `packs/en/<pack>.json` añade `pasos` (lista alineada con la del pack: `{titulo, enunciado, explicacion}` de cada paso) y `checks` con las etiquetas de TODOS los pasos (`{etiqueta en español: inglés}`); lo que va entre backticks no se traduce (`tests/test_traducciones.py`; sin `blind_alert` ni `hints`). Para que un `checks` no falle, no pongas marcadores traducibles entre backticks (`guardar(fichero)`): `guardar()`.
- `validar_guiado` (`chaos_lab/packs/__init__.py`) rechaza al cargar: sin `pasos`, campos vacíos, ids repetidos o con formato malo, `nodo`/`nodo_comprobar` inexistentes y pasos sin ninguna sonda.
- Pruebas del motor en `tests/test_guiado.py`, con un guiado de ejemplo propio de los tests: `tests/fixtures/guiado_ejemplo.json` (y `en/`), 3 pasos con `ip` sobre la imagen `redes`. Úsalo de plantilla.
- Prueba en real: `tests/e2e/redes_seco.sh` se salta los guiados; despliégalo desde la interfaz y recorre cada paso (✘ antes, chapuza rechazada, ✔ tras la solución).

## Packs personales (`*_local.json`)

`chaos_lab/scenarios.py` carga además cualquier `chaos_lab/packs/*_local.json` que exista (con su `packs/en/*_local.json`). Están en `.gitignore`: es para material de repaso propio que no se publica. Si un pack local usa una imagen que no está en `IMAGE_CANDIDATES`, basta con `images/<nombre>/Containerfile` (y `VERSION`): el motor la resuelve como `localhost/chaos-<nombre>:<VERSION>`.

## Traducción al inglés (opcional)

La interfaz está en español e inglés (`static/i18n.js`: diccionarios `es` y `en`; toda clave usada en `app.js` o `index.html` debe estar en los dos, lo comprueba `tests/test_i18n.py`). El español es la fuente; un escenario (pack JSON o código) puede añadir su traducción:

```json
"i18n": {"en": {"title": "…", "briefing": "…", "hints": ["…", "…", "…"], "solution_summary": "…", "blind_alert": "…"}}
```

Todos los campos son opcionales; el que falte se muestra en español. Las mismas reglas «sin spoilers» valen para el inglés: la API solo entrega las pistas ya desbloqueadas y la solución tras resolver. No traduzcas comandos, rutas ni salida de contenedores. Ejemplo: `red-averias-4saltos` en `chaos_lab/packs/redes.json`.

## Estilo

- Textos en español, frases cortas; comandos, ficheros y términos TI sin traducir (namespace, host, proxy_pass…).
- Datos (puertos, rutas) entre `backticks` o en campos aparte, no mezclados en el texto: facilita la futura traducción al inglés.

## Nodos VM (QEMU/KVM, imagen `vm`): escenarios que exigen reiniciar una máquina

`images/vm` → `localhost/chaos-vm:3` (`images/construir.sh vm`, ~630 MB): un contenedor que ejecuta una **VM Debian 13 completa**. El disco base (`/opt/vm/base.qcow2`, solo lectura) sale de la imagen oficial *genericcloud* (SHA512 comprobado) y se prepara **al construir** con un primer arranque cloud-init NoCloud (`images/vm/user-data.in`; después cloud-init queda desactivado): usuarios `root`/`root` y `alumno`/`alumno` (sudo), root por clave SSH para el corrector (clave generada al construir, solo dentro de la imagen), GRUB visible 5 s por consola serie, kernel con `console=ttyS0`. Cada lanzamiento es una capa qcow2 nueva sobre el base (reset instantáneo).

Campos del nodo (pack JSON, ver `chaos_lab/packs/lpic1_vm.json`, plantilla `lpic1-vm-objetivo-roto`): `distro: "vm"`, `devices: ["/dev/kvm"]`, `memory: "1280m"`, `setup_timeout: 420`, `terminal: "consola"` (el terminal del alumno es la **consola serie** de la VM, no una shell del contenedor) y, en el objeto del escenario, `requiere_kvm: true` (la UI pone la insignia «VM · KVM» y avisa si falta `/dev/kvm`; sin él QEMU usa TCG, minutos en vez de segundos).

Ayudantes de la imagen: `vm-iniciar [--limpio]` (enciende QEMU en un bucle: `reboot` es reinicio interno y `poweroff` la vuelve a encender), `vm-esperar [s]` (espera a SSH con tope), `vm-ssh cmd…` (root por clave, con `timeout`), `vm-reiniciar [--duro]`, `vm-teclear [-d s] línea…` (teclea por la consola serie, para soluciones e2e cuando no hay SSH) y `consola`.

Cómo escribir uno: (1) `preparar` = `vm-iniciar --limpio`, `vm-esperar 300`, aplicar la avería con `vm-ssh 'bash -s' <<'X' … X`, `vm-reiniciar`, esperar a que SSH caiga y a que `/run/vm/serial.log` muestre el estado esperado (así el alumno lo encuentra listo). (2) El corrector: `vm-esperar 25 && vm_ok=1`, función `v() { [ "$vm_ok" = 1 ] && vm-ssh "$@"; }` y `comprueba "etiqueta" v '<comando en la VM>'`; si la VM no responde todo sale ✘ (la primera sonda es «la VM responde») y nunca se cuelga; `timeout` del bloque ≥ 120. No reinicies la VM desde el corrector (cerraría la consola del alumno); comprueba la propiedad persistente (`systemctl is-enabled`, `get-default`, ficheros). (3) Si la avería deja la VM sin SSH (rescue, emergency, GRUB), la solución e2e usa `vm-teclear` y termina con `vm-esperar`. (4) Prueba: `tests/e2e/vm_seco.sh [id]` (contenedores `vmseco-*`; `--medir` mide el arranque en frío) y prueba también la variante válida y las chapuzas (arreglo solo en vivo, sin persistir). (5) Briefing sin spoilers, EN en `packs/en/`, `certs`/`objetivos_lpi` coherentes, cifras del README. Ojo: mensajes reales de la VM (p. ej. el de `rescue.target` es «Enter root password for system maintenance», el de emergency «Give root password for maintenance»): cópialos de `/run/vm/serial.log`, no de memoria.

**Segundo disco y NFS en el nodo VM.** Cada lanzamiento crea también `/var/lib/vm/datos.qcow2` (1 GiB, vacío), conectado como segundo disco virtio con serial `datos`: en la VM es `/dev/vdb` y `/dev/disk/by-id/virtio-datos`. Lo formatea o particiona `preparar` por SSH (`vm-iniciar --limpio` lo recrea vacío). El disco base trae `nfs-kernel-server` y `nfs-common` instalados, con el servidor NFS **parado y deshabilitado** (`nfs-server.service`): el escenario lo configura (`/etc/exports`) y lo habilita, y el corrector lo comprueba (p. ej. `exportfs -v`, `showmount -e 127.0.0.1`, `mount -t nfs 127.0.0.1:/x /mnt`).

**Escenarios VM ya hechos** (`lpic1_vm.json`; cada `tests/e2e/soluciones/<id>.sh` admite `SOL=chapuza|envivo` para probar el atajo tentador): `lpic1-vm-objetivo-roto` (targets y servicio enmascarado), `lpic1-vm-arranque-kernel` (`root=` roto → shell `(initramfs)`; `reboot -f`, editar GRUB, `update-grub`), `lpic1-vm-grub` (`core.img` con `prefix` equivocado → `grub rescue>`, `grub-install`), `lpic1-vm-clon` (machine-id, claves de host SSH, hostname), `lpic1-vm-fstab` (UUID inexistente + `noexec` → emergencia) y `lpic2-vm-nfs` (categoría LPIC-2 · 202-450, mismo pack). Lecciones de la VM real, para no suponer:

- El disco es **GPT con arranque BIOS** (`(hd0,gpt1)`, `vda14` BIOS boot, `vda15` ESP). No hay `/vmlinuz`: el núcleo está en `/boot/vmlinuz-<versión>`.
- Un `init=` inexistente **no** rompe el arranque (el núcleo prueba `/sbin/init`); un `root=` inexistente sí (shell `(initramfs)`; `reboot -f` vuelve a GRUB).
- En `grub rescue>` sin `normal.mod` ni siquiera sirve `insmod linux` (depende de `normal`), así que el rescate se hace apuntando `prefix`. El rescate solo sale por la serie si `core.img` lleva una configuración incrustada con `terminal_output serial` (`grub-mkimage -c`, ver `lpic1-vm-grub`).
- El `default.target` de la imagen es `graphical.target`. `getent hosts` devuelve primero las direcciones de `myhostname`: comprueba `/etc/hosts` directamente.
- Una opción `x-systemd.device-timeout=10s` en el fstab roto evita esperar 90 s al arrancar.
