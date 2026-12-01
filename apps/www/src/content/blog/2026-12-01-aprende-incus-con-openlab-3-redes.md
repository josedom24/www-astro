---
title: "Aprende Incus con openLAB: redes"
date: 2026-12-01
slug: "blog/2026/12/aprende-incus-con-openlab-3-redes"
tags:
  - "Incus"
  - "Virtualización"
  - "openLAB"
---

![Aprende Incus con openLAB: redes](/pledin/assets/2026/12/aprende-incus-3.svg)

En las dos entradas anteriores de esta serie ([instancias e imágenes](https://www.josedomingo.org/pledin/2026/11/aprende-incus-con-openlab-1-instancias-e-imagenes/) y [contenedores y máquinas virtuales](https://www.josedomingo.org/pledin/2026/11/aprende-incus-con-openlab-2-contenedores-y-maquinas-virtuales/)) las instancias han tenido red sin que nos preguntáramos cómo. En esta entrada miramos las redes: qué es `incusbr0`, qué son las redes `esc-1`, `esc-2`… que crea [openLAB](https://git.josedomingo.org/josedom24/openlab) para cada escenario, cómo se conecta una instancia a ellas y quién da las direcciones, el DNS y la salida a internet.

Esta es la tercera entrada de una serie de cuatro sobre Incus y openLAB.

## Una red de Incus es un puente

Las redes que gestiona Incus son, casi siempre, de tipo **`bridge`**: un **puente** de Linux en el anfitrión, que funciona como un conmutador (*switch*) virtual. Cada instancia conectada a la red tiene una tarjeta enchufada a ese puente. A partir de ahí, Incus puede añadirle a la red tres servicios, y cada uno se activa o se quita con una opción:

- una **dirección IP del anfitrión** en el puente (`ipv4.address`), con la que el anfitrión está también en la red;
- **DHCP y DNS** para las instancias (`ipv4.dhcp`): estos dos servicios los ofrece la aplicación dnsmasq;
- **salida a internet** con NAT (`ipv4.nat`).

Con esas tres opciones se construyen las tres clases de red que tiene openLAB. Vamos a verlas de la más sencilla a la más completa, pero antes repasamos la red que ya conocemos.

<!--more-->

## La red exterior: `incusbr0`

En la primera entrada vimos que `incus admin init --minimal` crea una red, `incusbr0`, y que el perfil `default` conecta a ella la `eth0` de las instancias. Es la que openLAB llama **red exterior**. Esta es su configuración:

```
$ incus network show incusbr0
config:
  ipv4.address: 10.125.174.1/24
  ipv4.nat: "true"
  ipv6.address: fd42:21de:d612:ecd2::1/64
  ipv6.nat: "true"
description: ""
name: incusbr0
type: bridge
used_by:
- /1.0/profiles/default
managed: true
status: Created
locations:
- none
project: default
```

Es una red de tipo `bridge`, y tiene los tres servicios: el anfitrión está en ella con la dirección `10.125.174.1` (`ipv4.address`), hace NAT (`ipv4.nat`) y da DHCP (no aparece `ipv4.dhcp` porque, si la red tiene dirección, está activado por defecto). Tiene también IPv6, con su propio rango y su NAT. En `used_by` está quién la usa: de momento, solo el perfil `default`.

En el anfitrión, la red es una interfaz más, con esa dirección:

```
$ ip -br a show incusbr0
incusbr0         DOWN           10.125.174.1/24 fd42:21de:d612:ecd2::1/64 fe80::1266:6aff:feb2:c04f/64
```

Está `DOWN` porque ahora mismo no hay ninguna instancia conectada: un puente sin nada enchufado no tiene enlace. Y el DHCP y el DNS los da un proceso `dnsmasq` que Incus pone en marcha para la red (hemos recortado sus opciones):

```
$ ps -eo pid,user,args | grep 'dnsmasq.*incusbr0'
  47317 nobody   dnsmasq --keep-in-foreground --strict-order --bind-interfaces ... --interface=incusbr0 ... --listen-address=10.125.174.1 --dhcp-no-override --dhcp-authoritative --dhcp-leasefile=/var/lib/incus/networks/incusbr0/dnsmasq.leases --dhcp-hostsfile=/var/lib/incus/networks/incusbr0/dnsmasq.hosts --dhcp-range 10.125.174.2,10.125.174.254,1h ... -s incus ... -S /incus/ ...
```

Se leen varias cosas en esa línea: escucha solo en `incusbr0`, reparte las direcciones de la `.2` a la `.254` durante una hora (`--dhcp-range`), guarda las concesiones en un fichero de `/var/lib/incus/networks/incusbr0/` y es el servidor DNS del dominio **`incus`** (`-s incus`). Volveremos sobre el DNS más abajo.

> [dnsmasq](https://thekelleys.org.uk/dnsmasq/doc.html) no es parte de Incus: es un servidor de DHCP y DNS pequeño, muy usado en routers domésticos, que también usa libvirt para sus redes. Incus escribe su configuración y lo arranca, uno por cada red que tenga DHCP o DNS.

## Solo un cable: el ejemplo `red-interna`

El primer ejemplo de esta entrada es `ejemplos/red-interna`: un servidor y un cliente, de distribuciones distintas, unidos por una red propia del escenario.

```yaml
descripcion: Un servidor y un cliente unidos por una red interna.
etiquetas: [Redes]

redes:
  interna: {}                     # muy aislada: sin DHCP ni salida a internet

instancias:
  servidor:
    imagen: debian/13
    rol: servidor
    tipo: c.small
    gestor_red: ifupdown          # la red se configura en /etc/network/interfaces
    interfaces:
      - red: exterior             # eth0: la red exterior, por DHCP y con salida a internet
      - red: interna              # eth1: dirección fija
        ip: 192.168.200.1/24

  cliente:
    imagen: ubuntu/24.04          # la red se configura con Netplan
    tipo: c.small                 # 1 CPU y 512MiB (openlab types)
    interfaces:
      - red: interna              # eth0: solo en la red interna
        ip: 192.168.200.10/24
```

En `redes` se declaran las redes propias del escenario, y en las `interfaces` de cada instancia, a cuáles se conecta, en orden: la primera es `eth0`, la segunda `eth1`… La red `exterior` no se declara: es `incusbr0`, que ya existe. La red `interna` no tiene nada entre las llaves, y eso en openLAB es una red **muy aislada**: solo un cable entre las instancias.

Lo creamos:

```
$ cd openlab/ejemplos/red-interna
$ openlab up
Escenario red-interna
    Un servidor y un cliente unidos por una red interna.
    Etiquetas: Redes

Comprobaciones
  ✔ Los nombres de las instancias están libres.
  ✔ Las redes no se solapan con las que ya hay.
  ✔ Las imágenes existen.

Redes
  ✔ interna: creada (esc-1, muy aislada)

Instancias
  ✔ servidor lista (129 s).
  ✔ cliente lista (132 s).

Listo
  ✔ servidor     eth0 10.125.174.225, eth1 192.168.200.1  openlab shell servidor
  ✔ cliente      eth0 192.168.200.10                      openlab shell cliente
    Usuario: usuario, contraseña usuario.
```

(Ha tardado más que otras veces porque la imagen de Ubuntu no estaba en la caché.) Antes de las instancias, openLAB ha creado la red: `interna: creada (esc-1, muy aislada)`.

### La red en Incus

```
$ incus network list
+----------+----------+---------+-----------------+---------------------------+----------------------+---------+---------+
|   NAME   |   TYPE   | MANAGED |      IPV4       |           IPV6            |     DESCRIPTION      | USED BY |  STATE  |
+----------+----------+---------+-----------------+---------------------------+----------------------+---------+---------+
| enp5s0   | physical | NO      |                 |                           |                      | 0       |         |
+----------+----------+---------+-----------------+---------------------------+----------------------+---------+---------+
| esc-1    | bridge   | YES     | none            | none                      | red-interna: interna | 2       | CREATED |
+----------+----------+---------+-----------------+---------------------------+----------------------+---------+---------+
| incusbr0 | bridge   | YES     | 10.125.174.1/24 | fd42:21de:d612:ecd2::1/64 |                      | 2       | CREATED |
+----------+----------+---------+-----------------+---------------------------+----------------------+---------+---------+
| lo       | loopback | NO      |                 |                           |                      | 0       |         |
+----------+----------+---------+-----------------+---------------------------+----------------------+---------+---------+
```

Hay una red nueva, **`esc-1`**. openLAB no llama a sus redes `<escenario>-<red>`, como a las instancias, sino `esc-1`, `esc-2`…, con el primer número libre: el nombre de una red de Incus es también el de su interfaz en el anfitrión, y en Linux una interfaz no puede tener más de 15 caracteres, así que un nombre largo no cabría. El nombre del escenario y el de la red van en la descripción y, como en las instancias, en las claves `user.*`:

```
$ incus network show esc-1
config:
  ipv4.address: none
  ipv6.address: none
  user.escenario: red-interna
  user.escenario.directorio: /home/usuario/openlab/ejemplos/red-interna
  user.escenario.red: interna
description: 'red-interna: interna'
name: esc-1
type: bridge
used_by:
- /1.0/instances/red-interna-cliente
- /1.0/instances/red-interna-servidor
managed: true
status: Created
locations:
- none
project: default
```

Esta es una red muy aislada para Incus: **`ipv4.address: none`** e **`ipv6.address: none`**. Sin dirección, el anfitrión no está en la red, y sin el anfitrión no hay nada más: ni DHCP, ni DNS, ni NAT. Incus no arranca ningún dnsmasq para ella. En el anfitrión es un puente sin direcciones:

```
$ ip -br a show esc-1
esc-1            UP
```

Por eso desde el anfitrión no se llega al cliente (`openlab shell cliente` sí funciona, porque `incus exec` no usa la red):

```
$ ping -c 1 -W 1 192.168.200.10
PING 192.168.200.10 (192.168.200.10) 56(84) bytes of data.

--- 192.168.200.10 ping statistics ---
1 packets transmitted, 0 received, 100% packet loss, time 0ms
```

> Si no decimos nada al crear una red (`incus network create mired`), Incus hace lo contrario: elige un rango privado al azar, le pone dirección y activa el DHCP y el NAT, como en `incusbr0`. Por eso openLAB escribe siempre las dos direcciones, aunque sea para decir `none`.

### Las tarjetas: dispositivos `nic`

La conexión de una instancia a una red es un **dispositivo** de tipo `nic` (*network interface card*). Estos son los del servidor:

```
$ incus config device show red-interna-servidor
eth0:
  name: eth0
  network: incusbr0
  type: nic
eth1:
  name: eth1
  network: esc-1
  type: nic
root:
  path: /
  pool: default
  type: disk
```

Cada `nic` tiene dos propiedades: `network`, la red de Incus a la que se conecta, y `name`, cómo se llama la interfaz dentro de la instancia. Es la traducción directa de las `interfaces` del `escenario.yaml`, y es el motivo por el que openLAB crea las instancias sin perfil, como vimos en la primera entrada: el cliente no debe tener ninguna tarjeta en `incusbr0`, y su `eth0` es la de la red interna.

```
$ incus config device show red-interna-cliente
eth0:
  name: eth0
  network: esc-1
  type: nic
root:
  path: /
  pool: default
  type: disk
```

### El cable: un par `veth`

¿Cómo se «enchufa» un contenedor a un puente? Con un par de interfaces **`veth`** (*virtual ethernet*): dos interfaces virtuales unidas entre sí, de modo que lo que entra por una sale por la otra. Es, literalmente, un cable. Incus crea el par, deja un extremo en el anfitrión, enchufado al puente, y mete el otro en el espacio de nombres de red del contenedor, con el nombre que dice el dispositivo.

Los extremos del anfitrión se ven preguntando qué interfaces tiene cada puente:

```
$ ip -br link show master esc-1
vethf30414ae@if76 UP             6a:a2:54:df:73:95 <BROADCAST,MULTICAST,UP,LOWER_UP>
veth66a9a978@if78 UP             d6:66:89:13:a2:e4 <BROADCAST,MULTICAST,UP,LOWER_UP>

$ ip -br link show master incusbr0
vethbb2498bf@if74 UP             66:4f:f1:5c:56:dd <BROADCAST,MULTICAST,UP,LOWER_UP>
```

En `esc-1` hay dos, uno por cada instancia conectada, y en `incusbr0`, uno: la `eth0` del servidor. Los otros extremos están dentro de los contenedores:

```
$ incus exec red-interna-cliente -- ip -br link
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
eth0@if79        UP             10:66:6a:30:a6:8d <BROADCAST,MULTICAST,UP,LOWER_UP>
```

El `@if79` de la `eth0` del cliente es el número de la interfaz que tiene al otro lado, en el anfitrión; y el `@if78` de `veth66a9a978`, el de la que tiene dentro del contenedor. Para no tener que seguir los números, Incus apunta en la instancia qué interfaz del anfitrión le corresponde a cada tarjeta, en las claves `volatile.*` que vimos en la primera entrada:

```
$ incus config get red-interna-cliente volatile.eth0.host_name
veth66a9a978

$ incus config get red-interna-servidor volatile.eth1.host_name
vethf30414ae
```

Las MAC de dentro empiezan todas por `10:66:6a`: es el prefijo que usa Incus para las tarjetas que crea. En una máquina virtual, como vimos en la entrada anterior, el extremo del anfitrión no es un `veth`, sino un `tap`, que QEMU presenta dentro como una tarjeta de red; lo demás es igual.

### Dentro de las instancias

Incus pone el cable, pero no configura nada dentro: en una red sin DHCP, las direcciones las tiene que poner cada instancia. Lo ha hecho cloud-init, con la configuración que generó openLAB a partir del fichero, y cada una con el gestor de red de su distribución:

```
$ incus exec red-interna-cliente -- cat /etc/netplan/60-escenario.yaml
network:
  version: 2
  ethernets:
    eth0:
      addresses:
      - 192.168.200.10/24

$ incus exec red-interna-cliente -- ip -br a
lo               UNKNOWN        127.0.0.1/8 ::1/128
eth0@if79        UP             192.168.200.10/24 fe80::1266:6aff:fe30:a68d/64

$ incus exec red-interna-cliente -- ip route
192.168.200.0/24 dev eth0 proto kernel scope link src 192.168.200.10
```

El cliente llega al servidor, que está en su misma red, pero no tiene puerta de enlace: no sale de ella.

```
$ incus exec red-interna-cliente -- ping -c 2 192.168.200.1
PING 192.168.200.1 (192.168.200.1) 56(84) bytes of data.
64 bytes from 192.168.200.1: icmp_seq=1 ttl=64 time=0.059 ms
64 bytes from 192.168.200.1: icmp_seq=2 ttl=64 time=0.101 ms

--- 192.168.200.1 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1001ms
rtt min/avg/max/mdev = 0.059/0.080/0.101/0.021 ms

$ incus exec red-interna-cliente -- ping -c 2 -W 1 1.1.1.1
ping: connect: Network is unreachable
```

### La interfaz temporal: añadir y quitar tarjetas en caliente

Aquí hay una pregunta: si el cliente no ha tenido nunca salida a internet, ¿cómo ha instalado cloud-init el servidor SSH en el primer arranque? Si miramos sus dispositivos **mientras se está creando**, tiene uno más:

```
$ incus config device show red-interna-cliente
eth0:
  name: eth0
  network: esc-1
  type: nic
prov0:
  name: prov0
  network: incusbr0
  type: nic
root:
  path: /
  pool: default
  type: disk

$ incus exec red-interna-cliente -- ip -br a
lo               UNKNOWN        127.0.0.1/8 ::1/128
eth0@if71        UP             fe80::1266:6aff:fe30:a68d/64
prov0@if73       UP             10.125.174.133/24 metric 100 fd42:21de:d612:ecd2:1266:6aff:fe59:3497/64 fe80::1266:6aff:fe59:3497/64
```

A las instancias que no están en la red exterior, openLAB les pone una tarjeta **temporal**, `prov0`, conectada a `incusbr0`, solo para que cloud-init pueda descargar los paquetes. Cuando cloud-init termina, se la quita y reinicia la instancia, que arranca ya con su red definitiva (es el paso 4 de la creación que vimos en la primera entrada). Para Incus no es más que añadir y quitar un dispositivo, algo que se puede hacer con la instancia en marcha:

```bash
incus config device add red-interna-cliente prov0 nic network=incusbr0 name=prov0
incus config device remove red-interna-cliente prov0
```

Cuando terminemos, borramos el escenario con `openlab destroy`, que borra también la red `esc-1`.

## Un router del escenario: el ejemplo `router`

El ejemplo `ejemplos/router` es el mismo escenario con un paso más: el cliente sale a internet, pero no a través del anfitrión, sino de **otra instancia** que hace de router. Es el escenario de la entrada anterior, con el cortafuegos en un contenedor. Estas son sus redes y sus interfaces (el fichero completo configura además el reenvío y nftables en el router, con cloud-init):

```yaml
redes:
  lan: {}                         # muy aislada: la salida la da el router

instancias:
  router:
    ...
    interfaces:
      - red: exterior             # eth0: hacia internet
      - red: lan                  # eth1: la puerta de enlace de la red interna
        ip: 10.0.0.1/24

  cliente:
    ...
    interfaces:
      - red: lan
        ip: 10.0.0.10/24
        puerta_enlace: 10.0.0.1   # sale a internet a través del router
        dns: [1.1.1.1]
```

Después de `openlab up`, en Incus hay lo mismo que antes: una red `esc-1` sin dirección y dos instancias con sus `nic`.

```
$ incus list -c ns4t
+----------------+---------+---------------------+-----------+
|      NAME      |  STATE  |        IPV4         |   TYPE    |
+----------------+---------+---------------------+-----------+
| router-cliente | RUNNING | 10.0.0.10 (eth0)    | CONTAINER |
+----------------+---------+---------------------+-----------+
| router-router  | RUNNING | 10.125.174.3 (eth0) | CONTAINER |
|                |         | 10.0.0.1 (eth1)     |           |
+----------------+---------+---------------------+-----------+
```

La diferencia está **dentro** de las instancias. El cliente tiene una ruta por defecto hacia el router, y el router reenvía los paquetes y hace NAT con nftables:

```
$ incus exec router-cliente -- ip route
default via 10.0.0.1 dev eth0 proto static
10.0.0.0/24 dev eth0 proto kernel scope link src 10.0.0.10

$ incus exec router-router -- sysctl net.ipv4.ip_forward
net.ipv4.ip_forward = 1

$ incus exec router-router -- nft list ruleset
table inet nat {
	chain postrouting {
		type nat hook postrouting priority srcnat; policy accept;
		oifname "eth0" masquerade
	}
}

$ incus exec router-cliente -- ping -c 2 1.1.1.1
PING 1.1.1.1 (1.1.1.1) 56(84) bytes of data.
64 bytes from 1.1.1.1: icmp_seq=1 ttl=57 time=10.4 ms
64 bytes from 1.1.1.1: icmp_seq=2 ttl=57 time=10.3 ms

--- 1.1.1.1 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1002ms
rtt min/avg/max/mdev = 10.301/10.356/10.412/0.055 ms
```

Un paquete del cliente hace este camino: sale por su `eth0`, cruza el puente `esc-1`, entra en el router por `eth1`, el router le cambia la dirección de origen por la suya y lo saca por `eth0` al puente `incusbr0`, y allí el anfitrión vuelve a hacer NAT para sacarlo a internet. Hay **dos NAT**: el primero lo hemos configurado nosotros en una instancia; el segundo es el de Incus (`ipv4.nat` en `incusbr0`).

Esto tiene interés por dos motivos. El primero es que un contenedor puede hacer de router y de cortafuegos sin ningún permiso especial: nftables y la tabla de rutas trabajan sobre **su** espacio de nombres de red, no sobre la red del anfitrión. El segundo, que en una red muy aislada Incus no interviene para nada: todo lo que pasa en ella lo decide quien configura las instancias, y por eso es la red adecuada para practicar enrutamiento, cortafuegos, DHCP o DNS.

`openlab status` muestra las redes del escenario con su puente en el anfitrión:

```
$ openlab status

Escenario router
    /home/usuario/openlab/ejemplos/router
  ✔ cliente      en marcha  c.small     eth0 10.0.0.10                           openlab shell cliente
  ✔ router       en marcha  c.small     eth0 10.125.174.3, eth1 10.0.0.1         openlab shell router

    Redes (y su puente en el anfitrión):
    lan          esc-1      muy aislada
```

Borramos el escenario (`openlab destroy`) y pasamos al último ejemplo.

## Una red con servicios: el ejemplo `enrutamiento`

El ejemplo `ejemplos/enrutamiento` es un escenario para practicar rutas estáticas: tres routers, tres PC y cinco redes.

```
internet - [red-externa 172.25.0.0/16] - router1 - [red2 172.26.0.0/16] - router2
pc1 también está en red-externa;  router2 - [red3 172.27.0.0/16] - pc2
router2 - [red4 172.28.0.0/16] - router3 - [red5 172.29.0.0/16] - pc3
```

Estas son sus redes, y las dos instancias que están en la primera:

```yaml
redes:
  red-externa: {cidr: 172.25.0.0/16}   # el anfitrión está en la .1: salida a internet
  red2: {}
  red3: {}
  red4: {}
  red5: {}

instancias:
  pc1:
    imagen: debian/13
    tipo: c.small                 # 1 CPU y 512MiB (openlab types)
    gestor_red: ifupdown
    paquetes: [iproute2, nano, git, iputils-ping, iptables]
    interfaces:
      - red: red-externa
        ip: 172.25.0.3/16
        puerta_enlace: 172.25.0.1
        dns: [172.25.0.1]
  router1:
    ...
    interfaces:
      - red: red-externa
        ip: 172.25.0.2/16
        puerta_enlace: 172.25.0.1
        dns: [172.25.0.1]
      - red: red2
        ip: 172.26.0.1/16
  ...
```

Cuatro redes son muy aisladas, como las que ya conocemos, pero `red-externa` tiene un rango: `cidr: 172.25.0.0/16`. En openLAB, una red con `cidr` es una red **NAT**: una red como `incusbr0`, pero propia del escenario y con el rango que queramos. Ninguna instancia está en la red exterior: la salida a internet del escenario es esa red.

```
$ cd openlab/ejemplos/enrutamiento
$ openlab up
Escenario enrutamiento
    Tres routers, tres PC y cinco redes para practicar enrutamiento y NAT.
    Etiquetas: Redes

Comprobaciones
  ✔ Los nombres de las instancias están libres.
  ✔ Las redes no se solapan con las que ya hay.
  ✔ Las imágenes existen.

Redes
  ✔ red-externa: creada (esc-1, NAT · DHCP, 172.25.0.0/16)
  ✔ red2: creada (esc-2, muy aislada)
  ✔ red3: creada (esc-3, muy aislada)
  ✔ red4: creada (esc-4, muy aislada)
  ✔ red5: creada (esc-5, muy aislada)

Instancias
  ✔ pc3 lista (112 s).
  ✔ pc1 lista (112 s).
  ✔ pc2 lista (112 s).
  ✔ router1 lista (112 s).
  ✔ router3 lista (113 s).
  ✔ router2 lista (114 s).

Listo
  ✔ pc1          eth0 172.25.0.3                          openlab shell pc1
  ✔ router1      eth0 172.25.0.2, eth1 172.26.0.1         openlab shell router1
  ✔ router2      eth0 172.26.0.2, eth1 172.27.0.1, eth2 172.28.0.1 openlab shell router2
  ✔ router3      eth0 172.28.0.2, eth1 172.29.0.1         openlab shell router3
  ✔ pc2          eth0 172.27.0.2                          openlab shell pc2
  ✔ pc3          eth0 172.29.0.2                          openlab shell pc3
    Usuario: usuario, contraseña usuario.
```

Fíjate en la comprobación **«Las redes no se solapan con las que ya hay»**: como una red con `cidr` pone una dirección en el anfitrión, su rango no puede coincidir con el de otra red del equipo (`incusbr0`, la de otro escenario, la de casa…). Con las muy aisladas no hay ese problema: el anfitrión no está en ellas, y dos escenarios pueden usar el mismo rango sin molestarse.

### Cinco puentes

```
$ incus network list -f compact -c nt4du
    NAME      TYPE         IPV4               DESCRIPTION         USED BY
  enp5s0    physical                                              0
  esc-1     bridge    172.25.0.1/16    enrutamiento: red-externa  2
  esc-2     bridge    none             enrutamiento: red2         2
  esc-3     bridge    none             enrutamiento: red3         2
  esc-4     bridge    none             enrutamiento: red4         2
  esc-5     bridge    none             enrutamiento: red5         2
  incusbr0  bridge    10.125.174.1/24                             1
  lo        loopback                                              0
```

(Con `-f compact` la tabla sale sin líneas, y con `-c` elegimos las columnas, como en `incus list`.) Cada red del escenario es un puente, y cada una tiene dos instancias conectadas. `router2`, que une tres redes, tiene tres tarjetas, cada una en un puente:

```
$ incus config device show enrutamiento-router2
eth0:
  name: eth0
  network: esc-2
  type: nic
eth1:
  name: eth1
  network: esc-3
  type: nic
eth2:
  name: eth2
  network: esc-4
  type: nic
root:
  path: /
  pool: default
  type: disk
```

En el anfitrión, solo `esc-1` tiene dirección:

```
$ ip -br a show type bridge
incusbr0         DOWN           10.125.174.1/24 fd42:21de:d612:ecd2::1/64 fe80::1266:6aff:feb2:c04f/64
esc-1            UP             172.25.0.1/16
esc-2            UP
esc-3            UP
esc-4            UP
esc-5            UP
```

### La red NAT

```
$ incus network show esc-1
config:
  ipv4.address: 172.25.0.1/16
  ipv4.dhcp: "true"
  ipv4.nat: "true"
  ipv6.address: none
  user.escenario: enrutamiento
  user.escenario.directorio: /home/usuario/openlab/ejemplos/enrutamiento
  user.escenario.red: red-externa
description: 'enrutamiento: red-externa'
name: esc-1
type: bridge
used_by:
- /1.0/instances/enrutamiento-pc1
- /1.0/instances/enrutamiento-router1
managed: true
status: Created
locations:
- none
project: default
```

Ahora sí hay dirección: openLAB le da al anfitrión la primera del rango (`ipv4.address: 172.25.0.1/16`) y activa el DHCP y el NAT. Las redes de openLAB no tienen IPv6 (`ipv6.address: none`), a diferencia de `incusbr0`.

Con la dirección, el anfitrión **está en la red**: llega a las instancias que están en ella, y ellas a él. A las de las otras redes, no.

```
$ ping -c 2 172.25.0.3
PING 172.25.0.3 (172.25.0.3) 56(84) bytes of data.
64 bytes from 172.25.0.3: icmp_seq=1 ttl=64 time=0.091 ms
64 bytes from 172.25.0.3: icmp_seq=2 ttl=64 time=0.086 ms

--- 172.25.0.3 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1023ms
rtt min/avg/max/mdev = 0.086/0.088/0.091/0.002 ms

$ ping -c 1 -W 1 172.27.0.2
PING 172.27.0.2 (172.27.0.2) 56(84) bytes of data.

--- 172.27.0.2 ping statistics ---
1 packets transmitted, 0 received, 100% packet loss, time 0ms
```

Con el NAT, las instancias de la red salen a internet a través del anfitrión, que es su puerta de enlace:

```
$ incus exec enrutamiento-pc1 -- ip route
default via 172.25.0.1 dev eth0 onlink
172.25.0.0/16 dev eth0 proto kernel scope link src 172.25.0.3

$ incus exec enrutamiento-pc1 -- ping -c 2 www.debian.org
PING www.debian.org (140.211.166.200) 56(84) bytes of data.
64 bytes from mirror-osuosl.debian.org (140.211.166.200): icmp_seq=1 ttl=45 time=169 ms
64 bytes from mirror-osuosl.debian.org (140.211.166.200): icmp_seq=2 ttl=45 time=169 ms

--- www.debian.org ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1125ms
rtt min/avg/max/mdev = 168.847/168.970/169.094/0.123 ms
```

Para hacer el NAT, Incus activa el reenvío de paquetes en el anfitrión (`net.ipv4.ip_forward`) y escribe sus reglas en el cortafuegos del núcleo, con nftables, en una tabla propia que se llama `incus`:

```
$ incus info | grep firewall
  firewall: nftables
```

Las reglas se ven con `sudo nft list table inet incus`. Hay cadenas para cada red: las que dejan entrar el DHCP y el DNS, las que permiten el reenvío y, en las redes con `ipv4.nat`, la que hace `masquerade` con lo que sale de su rango hacia fuera.

<!-- PENDIENTE: pegar aquí la salida de `sudo nft list table inet incus` con el escenario creado (no se pudo capturar sin sudo) y revisar la frase anterior con ella -->


> Si en el anfitrión hay Docker, hay un problema conocido: Docker pone a `DROP` la política de reenvío del cortafuegos, y las instancias de Incus se quedan sin salida a internet. `openlab install` lo resuelve con un pequeño servicio que añade a las reglas de Docker una excepción para las interfaces `incusbr0` y `esc-*`.

Y el resto del escenario, ¿sale a internet? No: `pc2` solo conoce su red, y los routers no tienen rutas hacia las demás. Poner esas rutas, y el NAT en `router1`, es la práctica.

```
$ incus exec enrutamiento-pc2 -- ip route
172.27.0.0/16 dev eth0 proto kernel scope link src 172.27.0.2

$ incus exec enrutamiento-pc2 -- ping -c 1 -W 1 172.25.0.3
ping: connect: Network is unreachable
```

### El DHCP: concesiones y reservas

Con el DHCP activado, Incus ha arrancado un dnsmasq para la red, igual que el de `incusbr0`:

```
$ ps -eo pid,user,args | grep 'dnsmasq.*esc-'
  85729 nobody   dnsmasq --keep-in-foreground --strict-order --bind-interfaces ... --interface=esc-1 ... --listen-address=172.25.0.1 --dhcp-no-override --dhcp-authoritative --dhcp-leasefile=/var/lib/incus/networks/esc-1/dnsmasq.leases --dhcp-hostsfile=/var/lib/incus/networks/esc-1/dnsmasq.hosts --dhcp-range 172.25.0.2,172.25.255.254,1h -s incus ... -S /incus/ ...
```

Solo hay uno: las cuatro redes muy aisladas no tienen. Las direcciones que ha dado el DHCP se ven con `incus network list-leases`:

```
$ incus network list-leases esc-1
+----------------------+-------------------+------------+---------+
|       HOSTNAME       |    MAC ADDRESS    | IP ADDRESS |  TYPE   |
+----------------------+-------------------+------------+---------+
| enrutamiento-pc1     | 10:66:6a:b9:49:ab | 172.25.0.3 | STATIC  |
+----------------------+-------------------+------------+---------+
| enrutamiento-router1 | 10:66:6a:c3:df:94 | 172.25.0.2 | STATIC  |
+----------------------+-------------------+------------+---------+
| esc-1.gw             |                   | 172.25.0.1 | GATEWAY |
+----------------------+-------------------+------------+---------+
```

`pc1` y `router1` aparecen como `STATIC`. En el fichero tienen IP fija, y la configuran ellas mismas, pero openLAB además se la **reserva** en el DHCP de la red, para que no se la dé a otra instancia. La reserva es una propiedad más del dispositivo `nic`:

```
$ incus config device show enrutamiento-pc1
eth0:
  ipv4.address: 172.25.0.3
  name: eth0
  network: esc-1
  type: nic
root:
  path: /
  pool: default
  type: disk
```

Incus la convierte en una línea para dnsmasq, con la MAC de la tarjeta, la dirección y el nombre:

```
$ cat /var/lib/incus/networks/esc-1/dnsmasq.hosts/enrutamiento-pc1.eth0
10:66:6a:b9:49:ab,172.25.0.3,enrutamiento-pc1
```

Esta propiedad sirve también sin openLAB, y es la forma de que una instancia que pide su dirección por DHCP reciba **siempre la misma**. En una red sin DHCP, como las muy aisladas, no tiene sentido, e Incus no la admite.

## Para jugar: cambiar la red

Como en las entradas anteriores, cambiamos el `escenario.yaml` de un escenario creado y miramos qué hace `openlab up`. En las redes también hay cambios que se aplican sin rehacer nada, y otros que no.

### Primer cambio: lo que da el DHCP

El DHCP de `red-externa` reparte todo el rango. Vamos a decirle que reparta solo unas pocas direcciones, con `rango_dhcp`:

```yaml
redes:
  red-externa: {cidr: 172.25.0.0/16, rango_dhcp: 172.25.1.1-172.25.1.254}
```

```
$ openlab up
Escenario enrutamiento
    Tres routers, tres PC y cinco redes para practicar enrutamiento y NAT.
    Etiquetas: Redes

Qué va a pasar
  ✔ Se cambia su DHCP, sin rehacer nada: red red-externa (las instancias lo cogen al renovar su IP o al reiniciarse)
    No se toca: pc1, router1, router2, router3, pc2, pc3

Redes
  ✔ red-externa: cambiado su DHCP (esc-1).
  ✔ red2: ya existe (esc-2).
  ✔ red3: ya existe (esc-3).
  ✔ red4: ya existe (esc-4).
  ✔ red5: ya existe (esc-5).

Listo
  ✔ pc1          eth0 172.25.0.3                          openlab shell pc1
  ...
```

No ha preguntado, porque no se pierde nada. Lo que ha hecho openLAB es cambiar una opción de la red, y lo podríamos haber hecho a mano:

```bash
incus network set esc-1 ipv4.dhcp.ranges=172.25.1.1-172.25.1.254
```

El dnsmasq de la red trabaja ya con el rango nuevo:

```
$ incus network get esc-1 ipv4.dhcp.ranges
172.25.1.1-172.25.1.254

$ ps -eo args | grep 'dnsmasq.*esc-1' | grep -o -- '--dhcp-range [^ ]*'
--dhcp-range 172.25.1.1,172.25.1.254,1h
```

Las demás opciones del DHCP que se pueden poner en la red de openLAB son también opciones de la red de Incus: `dns` es `dns.nameservers`, y `puerta_enlace`, `ipv4.dhcp.gateway`.

Para ver el DHCP funcionando necesitamos una instancia que pida su dirección, y las del escenario la tienen fija. Así que vamos a crear una a mano y a **conectarla a la red del escenario**: `esc-1` es una red de Incus como cualquier otra.

```
$ incus launch images:debian/13 invitado --network esc-1
Launching invitado

$ incus list invitado -c ns4t
+----------+---------+---------------------+-----------+
|   NAME   |  STATE  |        IPV4         |   TYPE    |
+----------+---------+---------------------+-----------+
| invitado | RUNNING | 172.25.1.103 (eth0) | CONTAINER |
+----------+---------+---------------------+-----------+
```

Con `--network`, la `eth0` de la instancia se conecta a esa red en lugar de a la del perfil `default`. Ha recibido una dirección del rango nuevo, y ahora aparece en las concesiones como `DYNAMIC`:

```
$ incus network list-leases esc-1
+----------------------+-------------------+--------------+---------+
|       HOSTNAME       |    MAC ADDRESS    |  IP ADDRESS  |  TYPE   |
+----------------------+-------------------+--------------+---------+
| enrutamiento-pc1     | 10:66:6a:b9:49:ab | 172.25.0.3   | STATIC  |
+----------------------+-------------------+--------------+---------+
| enrutamiento-router1 | 10:66:6a:c3:df:94 | 172.25.0.2   | STATIC  |
+----------------------+-------------------+--------------+---------+
| esc-1.gw             |                   | 172.25.0.1   | GATEWAY |
+----------------------+-------------------+--------------+---------+
| invitado             | 10:66:6a:72:95:85 | 172.25.1.103 | DYNAMIC |
+----------------------+-------------------+--------------+---------+
```

El DHCP le ha dado también la puerta de enlace y el servidor DNS, que son el anfitrión, y el dominio `incus`:

```
$ incus exec invitado -- ip route
default via 172.25.0.1 dev eth0 proto dhcp src 172.25.1.103 metric 1024
172.25.0.0/16 dev eth0 proto kernel scope link src 172.25.1.103 metric 1024
172.25.0.1 dev eth0 proto dhcp scope link src 172.25.1.103 metric 1024

$ incus exec invitado -- resolvectl status eth0
Link 137 (eth0)
    Current Scopes: DNS LLMNR/IPv4 LLMNR/IPv6
         Protocols: +DefaultRoute +LLMNR -mDNS -DNSOverTLS DNSSEC=no/unsupported
Current DNS Server: 172.25.0.1
       DNS Servers: 172.25.0.1
        DNS Domain: incus
     Default Route: yes
```

Y aquí está el **DNS** de la red. El dnsmasq de cada red resuelve los nombres de internet (pregunta a los DNS del anfitrión) y, además, conoce a las instancias a las que ha dado dirección: las resuelve con su nombre en Incus y el dominio `.incus`. Desde `pc1`, que tiene como DNS el anfitrión (`dns: [172.25.0.1]` en el fichero):

```
$ incus exec enrutamiento-pc1 -- ping -c 1 invitado.incus
PING invitado.incus (172.25.1.103) 56(84) bytes of data.
64 bytes from invitado.incus (172.25.1.103): icmp_seq=1 ttl=64 time=0.044 ms

--- invitado.incus ping statistics ---
1 packets transmitted, 1 received, 0% packet loss, time 0ms
rtt min/avg/max/mdev = 0.044/0.044/0.044/0.000 ms
```

El invitado es una instancia de Incus normal, que no es del escenario: no lleva las claves `user.escenario`, así que openLAB no la ve ni la toca. De la misma forma se puede enchufar a un escenario cualquier cosa que sepa conectarse a un puente; por ejemplo, una máquina virtual de virt-manager, con una interfaz de tipo puente en `esc-1`. Antes de seguir, lo borramos:

```
$ incus delete --force invitado
```

### Segundo cambio: la clase de la red

Entre la red muy aislada y la red NAT, openLAB tiene una tercera clase: la red **aislada**, que tiene `cidr` pero no NAT. El anfitrión está en ella para dar DHCP y DNS, pero no la saca a internet. Cambiamos `red-externa`:

```yaml
redes:
  red-externa: {cidr: 172.25.0.0/16, nat: false}
```

```
$ openlab up
  ✘ /home/usuario/openlab/ejemplos/enrutamiento/escenario.yaml tiene 2 error(es):
    - instancias.pc1.interfaces[0].puerta_enlace: 172.25.0.1 es el anfitrión, que en la red aislada red-externa no da salida
    - instancias.router1.interfaces[0].puerta_enlace: 172.25.0.1 es el anfitrión, que en la red aislada red-externa no da salida
```

openLAB no nos deja: `pc1` y `router1` tienen al anfitrión como puerta de enlace, y en una red aislada eso no lleva a ningún sitio. Quitamos la línea `puerta_enlace: 172.25.0.1` de las dos instancias (el `dns` lo dejamos, porque el DNS sí lo sigue dando el anfitrión), anotamos el identificador de `pc1` y probamos otra vez:

```
$ incus config get enrutamiento-pc1 volatile.uuid
295468b0-0940-4a40-9b4a-b627598a34c6

$ openlab up
Escenario enrutamiento
    Tres routers, tres PC y cinco redes para practicar enrutamiento y NAT.
    Etiquetas: Redes

Qué va a pasar
  ⚠ Se rehace la red (con su nueva configuración): red-externa
  ⚠ Se borra y se crea de nuevo (se pierde lo que se haya hecho dentro):
    pc1: la red red-externa ha cambiado; interfaces
    router1: la red red-externa ha cambiado; interfaces
    No se toca: router2, router3, pc2, pc3
  ? ¿Sigo? [s/N] s

Comprobaciones
  ✔ Los nombres de las instancias están libres.
  ✔ Las redes no se solapan con las que ya hay.
  ✔ Las imágenes existen.

Borrar
  ✔ pc1: borrada.
  ✔ router1: borrada.

Redes
  ✔ red-externa: borrada, para crearla de nuevo.
  ✔ red-externa: creada (esc-1, aislada · DHCP, 172.25.0.0/16)
  ✔ red2: ya existe (esc-2).
  ✔ red3: ya existe (esc-3).
  ✔ red4: ya existe (esc-4).
  ✔ red5: ya existe (esc-5).

Instancias
  ✔ pc1 lista (88 s).
  ✔ router1 lista (88 s).

Listo
  ✔ pc1          eth0 172.25.0.3                          openlab shell pc1
  ...
```

Esta vez openLAB **rehace la red y las instancias conectadas a ella**, y pregunta. Las demás redes y las demás instancias no se tocan. El identificador de `pc1` es otro:

```
$ incus config get enrutamiento-pc1 volatile.uuid
85912a56-9ce4-48c4-bda0-36b5dcfe1bd0
```

¿Por qué las rehace? Incus no borra una red que está en uso (`Error: The network is currently in use`), así que para rehacerla hay que quitar antes las instancias. Y la red de cada instancia, como vimos en la primera entrada, la configura cloud-init en el primer arranque, según la clase de la red a la que se conecta: openLAB guarda esa clase en la `user.escenario.definicion` de la instancia y, si cambia, la instancia se rehace.

> Para Incus, pasar de NAT a aislada es cambiar una opción de la red (`incus network set esc-1 ipv4.nat=false`), y se puede hacer en caliente: lo probaremos más abajo, a mano. openLAB prefiere rehacer para que el escenario quede siempre igual que uno recién creado a partir del fichero.

Esta es la red aislada en Incus:

```
$ incus network show esc-1
config:
  ipv4.address: 172.25.0.1/16
  ipv4.dhcp: "true"
  ipv4.nat: "false"
  ipv6.address: none
  raw.dnsmasq: dhcp-option=3
  user.escenario: enrutamiento
  ...
```

Dos diferencias con la red NAT: **`ipv4.nat: "false"`** y una opción nueva, `raw.dnsmasq`. Todo lo que se escriba en `raw.dnsmasq` Incus lo añade tal cual a la configuración de dnsmasq, y sirve para lo que las opciones de Incus no cubren. Aquí, `dhcp-option=3` es la opción «router» del DHCP, vacía: le dice al DHCP que **no dé puerta de enlace**, porque en esta red el anfitrión no lo es.

`pc1` ya no tiene ruta por defecto, y no sale de su red. Pero el anfitrión sigue ahí: responde y resuelve nombres.

```
$ incus exec enrutamiento-pc1 -- ip route
172.25.0.0/16 dev eth0 proto kernel scope link src 172.25.0.3

$ incus exec enrutamiento-pc1 -- ping -c 2 -W 1 1.1.1.1
ping: connect: Network is unreachable

$ incus exec enrutamiento-pc1 -- ping -c 1 172.25.0.1
PING 172.25.0.1 (172.25.0.1) 56(84) bytes of data.
64 bytes from 172.25.0.1: icmp_seq=1 ttl=64 time=0.047 ms

--- 172.25.0.1 ping statistics ---
1 packets transmitted, 1 received, 0% packet loss, time 0ms
rtt min/avg/max/mdev = 0.047/0.047/0.047/0.000 ms

$ incus exec enrutamiento-pc1 -- getent ahostsv4 www.debian.org
128.31.0.62     STREAM www.debian.org
128.31.0.62     DGRAM
128.31.0.62     RAW
140.211.166.200 STREAM
140.211.166.200 DGRAM
140.211.166.200 RAW
```

«Resuelve, pero no conecta»: en una práctica conviene saberlo, porque despista. ¿Y si alguien se pone a mano la ruta por defecto que le hemos quitado?

```
$ incus exec enrutamiento-pc1 -- ip route add default via 172.25.0.1

$ incus exec enrutamiento-pc1 -- ping -c 2 -W 1 1.1.1.1
PING 1.1.1.1 (1.1.1.1) 56(84) bytes of data.

--- 1.1.1.1 ping statistics ---
2 packets transmitted, 0 received, 100% packet loss, time 1022ms

$ incus exec enrutamiento-pc1 -- ping -c 1 -W 1 10.125.174.1
PING 10.125.174.1 (10.125.174.1) 56(84) bytes of data.
64 bytes from 10.125.174.1: icmp_seq=1 ttl=64 time=0.059 ms

--- 10.125.174.1 ping statistics ---
1 packets transmitted, 1 received, 0% packet loss, time 0ms
rtt min/avg/max/mdev = 0.059/0.059/0.059/0.000 ms
```

A internet no sale: sin NAT, los paquetes saldrían del anfitrión con la dirección privada `172.25.0.3`, y la respuesta no sabría volver. Pero el anfitrión sí atiende lo que le llega por esa red, y no solo en la `.1`: responde también, por ejemplo, con su dirección en `incusbr0`, y puede reenviar paquetes hacia sus otras redes. Una red aislada no sale a internet, pero **no está aislada del anfitrión ni de sus otras redes**. La única red aislada de verdad es la muy aislada, la que no tiene dirección.

`incus network list-allocations` resume todas las direcciones que Incus tiene repartidas, y si salen con NAT:

```
$ incus network list-allocations
+-------------------------------------+---------------------------+----------+-----+-------------------+
|               USED BY               |          ADDRESS          |   TYPE   | NAT |    MAC ADDRESS    |
+-------------------------------------+---------------------------+----------+-----+-------------------+
| /1.0/instances/enrutamiento-pc1     | 172.25.0.3/32             | instance | NO  | 10:66:6a:62:47:ee |
+-------------------------------------+---------------------------+----------+-----+-------------------+
| /1.0/instances/enrutamiento-router1 | 172.25.0.2/32             | instance | NO  | 10:66:6a:8c:07:bd |
+-------------------------------------+---------------------------+----------+-----+-------------------+
| /1.0/networks/esc-1                 | 172.25.0.1/16             | network  | NO  |                   |
+-------------------------------------+---------------------------+----------+-----+-------------------+
| /1.0/networks/incusbr0              | 10.125.174.1/24           | network  | YES |                   |
+-------------------------------------+---------------------------+----------+-----+-------------------+
| /1.0/networks/incusbr0              | fd42:21de:d612:ecd2::1/64 | network  | YES |                   |
+-------------------------------------+---------------------------+----------+-----+-------------------+
```

En resumen, esto es lo que hace `openlab up` cuando cambia una red:

| Cambio en la red | ¿Qué hace `openlab up`? |
|---|---|
| Lo que da el DHCP (`rango_dhcp`, `dns`, `puerta_enlace`) | Cambia las opciones de la red, sin rehacer nada |
| La clase, el rango (`cidr`) o si tiene DHCP | Rehace la red y las instancias conectadas a ella |
| Una red que ya no está en el fichero | La borra |

Cuando terminemos, borramos el escenario con `openlab destroy`: borra las instancias y, después, sus cinco redes.

## Las tres clases de red

Las tres clases de red de openLAB son, por tanto, tres combinaciones de las opciones de una red de Incus:

| | Muy aislada | Aislada | NAT |
|---|---|---|---|
| En el `escenario.yaml` | `lan: {}` | `lan: {cidr: 10.0.0.0/24, nat: false}` | `lan: {cidr: 10.0.0.0/24}` |
| `ipv4.address` | `none` | `10.0.0.1/24` | `10.0.0.1/24` |
| `ipv4.nat` | — | `false` | `true` |
| `ipv4.dhcp` | — | `true` (con `dhcp: false`, `false`) | `true` (con `dhcp: false`, `false`) |
| `ipv6.address` | `none` | `none` | `none` |
| El anfitrión está en la red | No | Sí, en la `.1` | Sí, en la `.1` |
| dnsmasq (DHCP y DNS) | No | Sí | Sí |
| Puerta de enlace que da el DHCP | — | Ninguna (`raw.dnsmasq`), o la de un router del escenario (`ipv4.dhcp.gateway`) | El anfitrión |
| Salida a internet | Solo por un router del escenario | Solo por un router del escenario | Por el anfitrión |
| Para qué | Practicar redes: todo lo configura quien usa el escenario | Tener DHCP y DNS, pero que la salida la dé un router del escenario | Una red como la exterior, con rango propio |

Y la red `exterior` no es ninguna de las tres: es `incusbr0`, una red NAT que no es de ningún escenario.

## Hazlo tú a mano

Vamos a crear una red y dos instancias sin openLAB. Primero la red, con su dirección, con NAT y sin IPv6:

```
$ incus network create mired ipv4.address=10.99.0.1/24 ipv4.nat=true ipv6.address=none
Network mired created

$ incus network show mired
config:
  ipv4.address: 10.99.0.1/24
  ipv4.nat: "true"
  ipv6.address: none
description: ""
name: mired
type: bridge
used_by: []
managed: true
status: Created
locations:
- none
project: default
```

Creamos dos instancias conectadas a ella:

```
$ incus launch images:debian/13 uno --network mired
Launching uno

$ incus launch images:debian/13 dos --network mired
Launching dos

$ incus list -c ns4t
+------+---------+--------------------+-----------+
| NAME |  STATE  |        IPV4        |   TYPE    |
+------+---------+--------------------+-----------+
| dos  | RUNNING | 10.99.0.130 (eth0) | CONTAINER |
+------+---------+--------------------+-----------+
| uno  | RUNNING | 10.99.0.170 (eth0) | CONTAINER |
+------+---------+--------------------+-----------+
```

No hemos configurado nada dentro, y ya tienen todo: dirección del DHCP, nombres y salida a internet.

```
$ incus network list-leases mired
+----------+-------------------+-------------+---------+
| HOSTNAME |    MAC ADDRESS    | IP ADDRESS  |  TYPE   |
+----------+-------------------+-------------+---------+
| dos      | 10:66:6a:00:5c:53 | 10.99.0.130 | DYNAMIC |
+----------+-------------------+-------------+---------+
| mired.gw |                   | 10.99.0.1   | GATEWAY |
+----------+-------------------+-------------+---------+
| uno      | 10:66:6a:34:3c:bf | 10.99.0.170 | DYNAMIC |
+----------+-------------------+-------------+---------+

$ incus exec uno -- ping -c 2 dos.incus
PING dos.incus (10.99.0.130) 56(84) bytes of data.
64 bytes from dos.incus (10.99.0.130): icmp_seq=1 ttl=64 time=0.051 ms
64 bytes from dos.incus (10.99.0.130): icmp_seq=2 ttl=64 time=0.116 ms

--- dos.incus ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1022ms
rtt min/avg/max/mdev = 0.051/0.083/0.116/0.032 ms

$ incus exec uno -- ping -c 2 www.debian.org
PING www.debian.org (140.211.166.200) 56(84) bytes of data.
64 bytes from mirror-osuosl.debian.org (140.211.166.200): icmp_seq=1 ttl=45 time=171 ms
64 bytes from mirror-osuosl.debian.org (140.211.166.200): icmp_seq=2 ttl=45 time=170 ms

--- www.debian.org ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1000ms
rtt min/avg/max/mdev = 169.537/170.316/171.096/0.779 ms
```

Ahora, el NAT. Lo quitamos y lo volvemos a poner, con las instancias en marcha:

```
$ incus network set mired ipv4.nat=false

$ incus exec uno -- ping -c 2 -W 1 1.1.1.1
PING 1.1.1.1 (1.1.1.1) 56(84) bytes of data.

--- 1.1.1.1 ping statistics ---
2 packets transmitted, 0 received, 100% packet loss, time 1017ms

$ incus network set mired ipv4.nat=true

$ incus exec uno -- ping -c 2 -W 1 1.1.1.1
PING 1.1.1.1 (1.1.1.1) 56(84) bytes of data.
64 bytes from 1.1.1.1: icmp_seq=1 ttl=58 time=15.2 ms
64 bytes from 1.1.1.1: icmp_seq=2 ttl=58 time=10.1 ms

--- 1.1.1.1 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1001ms
rtt min/avg/max/mdev = 10.080/12.629/15.178/2.549 ms
```

Incus ha quitado y ha vuelto a poner la regla de NAT del cortafuegos del anfitrión, sin tocar las instancias.

Por último, creamos una segunda red, esta vez solo un cable, y conectamos a ella las dos instancias, en caliente, con `incus network attach`:

```
$ incus network create cable ipv4.address=none ipv6.address=none
Network cable created

$ incus network attach cable uno eth1

$ incus network attach cable dos eth1

$ incus config device show uno
eth0:
  name: eth0
  network: mired
  type: nic
eth1:
  network: cable
  type: nic
```

`incus network attach <red> <instancia> <dispositivo>` es una forma abreviada de añadir un dispositivo `nic` (`incus config device add uno eth1 nic network=cable`). La tarjeta aparece dentro de la instancia en ese momento, sin dirección y sin activar. Como en esta red no hay DHCP, la configuramos nosotros:

```
$ incus exec uno -- ip -br link
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
eth0@if158       UP             10:66:6a:34:3c:bf <BROADCAST,MULTICAST,UP,LOWER_UP>
eth1@if163       DOWN           10:66:6a:ca:55:fe <BROADCAST,MULTICAST>

$ incus exec uno -- ip addr add 192.168.50.1/24 dev eth1

$ incus exec uno -- ip link set eth1 up

$ incus exec dos -- ip addr add 192.168.50.2/24 dev eth1

$ incus exec dos -- ip link set eth1 up

$ incus exec uno -- ping -c 2 192.168.50.2
PING 192.168.50.2 (192.168.50.2) 56(84) bytes of data.
64 bytes from 192.168.50.2: icmp_seq=1 ttl=64 time=0.056 ms
64 bytes from 192.168.50.2: icmp_seq=2 ttl=64 time=0.118 ms

--- 192.168.50.2 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1026ms
rtt min/avg/max/mdev = 0.056/0.087/0.118/0.031 ms
```

Esta configuración se pierde al reiniciar la instancia: para que se quedara, habría que escribirla en el gestor de red de dentro. Es justo el trabajo que hace openLAB con cloud-init.

Para terminar, lo borramos todo. Las redes, después de las instancias: Incus no borra una red que está en uso.

```
$ incus network delete mired
Error: The network is currently in use

$ incus delete --force uno dos

$ incus network delete mired
Network mired deleted

$ incus network delete cable
Network cable deleted
```

## Las órdenes de las redes

| Orden | Qué hace |
|---|---|
| `incus network list` | Las redes: las de Incus (`MANAGED` a `YES`) y las interfaces del anfitrión |
| `incus network show <red>` | Su configuración, y quién la usa |
| `incus network info <red>` | Su estado en el anfitrión: direcciones, tráfico y las interfaces enchufadas al puente |
| `incus network create <red> clave=valor…` | Crea una red |
| `incus network set <red> clave=valor` | Cambia una opción (también `get`, `unset` y `edit`) |
| `incus network delete <red>` | La borra, si no la usa nadie |
| `incus network attach <red> <instancia> <dispositivo>` | Conecta una instancia a la red (y `detach`) |
| `incus network list-leases <red>` | Las direcciones que ha dado su DHCP, y las reservadas |
| `incus network list-allocations` | Todas las direcciones repartidas, de todas las redes |
| `incus launch <imagen> <nombre> --network <red>` | Crea una instancia con su `eth0` en esa red |

## Más allá de openLAB

Algunas funciones de Incus relacionadas con las redes que openLAB no usa:

- **Publicar un puerto**: un dispositivo de tipo `proxy` lleva un puerto del anfitrión a un puerto de una instancia (`incus config device add web puerto80 proxy listen=tcp:0.0.0.0:80 connect=tcp:127.0.0.1:80`). Es lo más parecido al `-p` de Docker.
- **Redirigir una dirección**: `incus network forward` lleva una dirección IP del anfitrión, o algunos de sus puertos, a una instancia de la red, e `incus network load-balancer` la reparte entre varias.
- **Cortafuegos de la red**: las ACL (`incus network acl`) son reglas de filtrado que se aplican a una red o a una tarjeta.
- **Conectar las instancias a la red física**: además de las redes `bridge`, una tarjeta puede ser de tipo `macvlan` (la instancia aparece en la red del anfitrión, como un equipo más) o `physical` (se le entrega una tarjeta del anfitrión). También se puede usar como red un puente que ya exista en el equipo.
- **IPv6**: las redes de Incus pueden tener IPv6, con su NAT o enrutado. `incusbr0` lo tiene; las redes de los escenarios, no.
- **Límites y seguridad de una tarjeta**: `limits.ingress` y `limits.egress` limitan su ancho de banda, y `security.mac_filtering` o `security.ipv4_filtering` impiden que una instancia use una MAC o una IP que no sean las suyas.
- **Zonas DNS**: `incus network zone` publica los nombres de las instancias en un servidor DNS propio, para consultarlos desde fuera.
- **Otros tipos de red**: `ovn`, para redes virtuales entre varios servidores, que queda fuera de esta serie.

Toda la información está en la [documentación de Incus](https://linuxcontainers.org/incus/docs/main/networks/).

En la siguiente y última entrada veremos el almacenamiento: qué son los pools y los volúmenes, cómo comparten un directorio dos instancias y cómo se le añaden discos a una máquina virtual.
