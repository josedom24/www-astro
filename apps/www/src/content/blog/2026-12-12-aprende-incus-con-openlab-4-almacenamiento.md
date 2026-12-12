---
title: "Aprende Incus con openLAB: almacenamiento"
date: 2026-12-12
slug: "blog/2026/12/aprende-incus-con-openlab-4-almacenamiento"
tags:
  - "Incus"
  - "Virtualización"
  - "openLAB"
---

![Aprende Incus con openLAB: almacenamiento](/pledin/assets/2026/12/aprende-incus-4.svg)

En las entradas anteriores de esta serie ([instancias e imágenes](https://www.josedomingo.org/pledin/2026/11/aprende-incus-con-openlab-1-instancias-e-imagenes/), [contenedores y máquinas virtuales](https://www.josedomingo.org/pledin/2026/11/aprende-incus-con-openlab-2-contenedores-y-maquinas-virtuales/) y [redes](https://www.josedomingo.org/pledin/2026/12/aprende-incus-con-openlab-3-redes/)) todas las instancias tenían un dispositivo de almacenamiento, el disco raíz, «en el pool `default`», pero no nos hemos parado a estudiarlo con profundidad. En esta entrada estudiaremos el almacenamiento: dónde guarda Incus las instancias, qué es un volumen, cómo comparten un directorio dos instancias y cómo se le añaden discos a una máquina virtual. Es lo que [openLAB](https://git.josedomingo.org/josedom24/openlab) llama el **almacenamiento del escenario**.

Esta es la cuarta y última entrada de la serie sobre Incus y openLAB.

## Pools y volúmenes

El almacenamiento de Incus se organiza en dos niveles:

- Un **pool de almacenamiento** es un sitio donde Incus guarda datos: un directorio, un sistema de ficheros Btrfs, un pool de ZFS, un grupo de volúmenes de LVM… Cada clase de pool la gestiona un **driver**.
- Dentro de un pool hay **volúmenes**. El disco raíz de cada instancia es un volumen, y además podemos crear volúmenes propios, que no son de ninguna instancia, y conectarlos a las que queramos.

Para una instancia, un volumen es un **dispositivo de tipo `disk`**, igual que una red es un dispositivo de tipo `nic`. Con esa idea se entiende todo lo demás.

<!--more-->

## El pool `default`

En la primera entrada vimos que `incus admin init --minimal` crea un pool, `default`, con el driver `dir`. Esta es su configuración, sin ninguna instancia creada:

```
$ incus storage show default
config:
  source: /var/lib/incus/storage-pools/default
description: ""
name: default
driver: dir
used_by:
- /1.0/profiles/default
status: Created
locations:
- none
```

Con el driver `dir`, el pool es un directorio del anfitrión (`source`), y cada volumen, un subdirectorio. En `used_by` está quién lo usa: de momento, solo el perfil `default`, en su dispositivo `root`. Y este es su estado:

```
$ incus storage info default
info:
  description: ""
  driver: dir
  name: default
  space used: 36.48GiB
  total space: 53.27GiB
used by:
  profiles:
  - default
```

El espacio total y el usado no son los de Incus: son los del sistema de ficheros del anfitrión donde está `/var/lib/incus`. Con `dir`, el pool no tiene un tamaño propio, y todo lo que guarda ocupa sitio del disco del equipo.

> `dir` es el driver más sencillo: no necesita preparar nada y funciona en cualquier equipo, y por eso es el que usa openLAB. A cambio, es el más limitado: no puede limitar el tamaño de un directorio, y las copias y las instantáneas son copias completas.

## Un directorio compartido: el ejemplo `web-compartida`

El primer ejemplo es `ejemplos/web-compartida`: dos servidores web que sirven el mismo sitio, que es lo que hace falta detrás de un balanceador de carga.

```yaml
descripcion: Dos servidores Apache con el sitio web en un directorio compartido.
etiquetas: [Servicios, Almacenamiento]

almacenamiento:
  web: {tipo: directorio}                           # vacío al crearlo; se borra con el escenario
  material: {tipo: anfitrion, origen: ./material}   # una carpeta de tu equipo; nunca se borra

instancias:
  web1:
    imagen: debian/13
    rol: web
    tipo: c.small
    paquetes: [apache2]
    almacenamiento:
      - {nombre: web, ruta: /var/www/html}
      - {nombre: material, ruta: /opt/material}     # solo lectura (escritura: true para escribir)
  web2:
    imagen: debian/13
    rol: web
    tipo: c.small
    paquetes: [apache2]
    almacenamiento:
      - {nombre: web, ruta: /var/www/html}
      - {nombre: material, ruta: /opt/material}
```

El almacenamiento funciona en openLAB como las redes: **se declara aparte**, en la clave `almacenamiento` del escenario, y **cada instancia lo monta** en su propia lista `almacenamiento`, igual que se conecta a las redes en `interfaces`. Aquí hay dos:

- `web` es un **directorio**: nace vacío, es del escenario y lo montan las dos instancias en `/var/www/html`.
- `material` es una **carpeta del anfitrión**: el directorio `material` que está junto al `escenario.yaml`, con los ficheros de la práctica. Las dos instancias lo ven en `/opt/material`, de solo lectura.

Lo creamos:

```
$ cd openlab/ejemplos/web-compartida
$ openlab up
Escenario web-compartida
    Dos servidores Apache con el sitio web en un directorio compartido.
    Etiquetas: Servicios, Almacenamiento

Comprobaciones
  ✔ Los nombres de las instancias y del almacenamiento están libres.
  ✔ Las redes no se solapan con las que ya hay.
  ✔ Las imágenes existen.

Redes
  ✔ No tiene redes propias: usa la red exterior.

Almacenamiento
  ✔ web: creado (directorio).

Instancias
  ✔ web2 lista (43 s).
  ✔ web1 lista (43 s).

Listo
  ✔ web1         eth0 10.125.174.58                       openlab shell web1
  ✔ web2         eth0 10.125.174.144                      openlab shell web2
    Usuario: usuario, contraseña usuario.
```

Antes de las instancias hay un paso nuevo: `Almacenamiento`, con `web: creado (directorio)`. De `material` no dice nada, porque no hay nada que crear: la carpeta ya existe.

### Los volúmenes

```
$ incus storage volume list default
+-----------+---------------------+-------------+--------------+---------+
|   TYPE    |        NAME         | DESCRIPTION | CONTENT-TYPE | USED BY |
+-----------+---------------------+-------------+--------------+---------+
| container | web-compartida-web1 |             | filesystem   | 1       |
+-----------+---------------------+-------------+--------------+---------+
| container | web-compartida-web2 |             | filesystem   | 1       |
+-----------+---------------------+-------------+--------------+---------+
| custom    | web-compartida-web  |             | filesystem   | 2       |
+-----------+---------------------+-------------+--------------+---------+
```

En el pool hay tres volúmenes, de dos **tipos**:

- Los de tipo `container` son los **discos raíz** de los dos contenedores. Los crea y los borra Incus con la instancia, y se llaman como ella. Siempre han estado ahí: son el dispositivo `root` que hemos visto en todas las entradas.
- El de tipo **`custom`** es un **volumen personalizado**: no es de ninguna instancia. Es el directorio `web` del escenario, y lo usan dos instancias (`USED BY`).

Los tres tienen un **tipo de contenido** `filesystem`: son un sistema de ficheros, un árbol de directorios. Más abajo veremos el otro, `block`.

Este es el volumen del escenario:

```
$ incus storage volume show default web-compartida-web
config:
  initial.mode: "0777"
  security.shifted: "true"
  user.escenario: web-compartida
  user.escenario.almacen: web
  user.escenario.directorio: /home/usuario/openlab/ejemplos/web-compartida
  user.escenario.tipo_almacen: directorio
  volatile.idmap.last: '[]'
  volatile.idmap.next: '[]'
description: ""
name: web-compartida-web
type: custom
used_by:
- /1.0/instances/web-compartida-web1
- /1.0/instances/web-compartida-web2
location: none
content_type: filesystem
project: default
created_at: 2026-11-15T21:40:52.724590631Z
```

Se llama `<escenario>-<almacenamiento>`, como las instancias, y lleva las claves `user.escenario` con las que openLAB reconoce lo que es suyo. Tiene además dos opciones de Incus, que explicaremos cuando hagamos lo mismo a mano:

- **`initial.mode: "0777"`**: los permisos con los que se crea el directorio, para que cualquier usuario de las instancias pueda escribir en él.
- **`security.shifted: "true"`**: permite que lo monten a la vez varias instancias y que en todas los ficheros tengan los mismos dueños.

### Los montajes: dispositivos `disk`

¿Cómo llega el volumen a las instancias? Estos son los dispositivos de `web1`:

```
$ incus config device show web-compartida-web1
alm-material:
  path: /opt/material
  readonly: "true"
  shift: "true"
  source: /home/usuario/openlab/ejemplos/web-compartida/material
  type: disk
alm-web:
  path: /var/www/html
  pool: default
  source: web-compartida-web
  type: disk
eth0:
  name: eth0
  network: incusbr0
  type: nic
root:
  path: /
  pool: default
  type: disk
```

Hay **tres dispositivos de tipo `disk`**, y son las tres formas de usarlos:

- **`root`** tiene `pool` y `path: /`, pero no `source`: es el disco raíz, y su volumen es el de la instancia.
- **`alm-web`** tiene `pool` y `source`: monta un **volumen personalizado** de ese pool en la ruta `path`. Es el directorio `web`.
- **`alm-material`** tiene `source`, pero no `pool`: su origen es una **ruta del anfitrión**. Es la carpeta `material`, con `readonly` para que la instancia no pueda escribir en ella.

openLAB llama a los dispositivos `alm-<nombre>`. Dentro de la instancia son tres montajes:

```
$ incus exec web-compartida-web1 -- findmnt /
TARGET SOURCE                                                                                                  FSTYPE OPTIONS
/      /dev/mapper/debian--vg-root[/var/lib/incus/storage-pools/default/containers/web-compartida-web1/rootfs] xfs    rw,relatime,idmapped,attr2,inode64,logbufs=8,logbsize=32k,noquota

$ incus exec web-compartida-web1 -- findmnt /var/www/html
TARGET        SOURCE                                                                                              FSTYPE OPTIONS
/var/www/html /dev/mapper/debian--vg-root[/var/lib/incus/storage-pools/default/custom/default_web-compartida-web] xfs    rw,relatime,idmapped,attr2,inode64,logbufs=8,logbsize=32k,noquota

$ incus exec web-compartida-web1 -- findmnt /opt/material
TARGET        SOURCE                                                                             FSTYPE OPTIONS
/opt/material /dev/mapper/debian--vg-home[/usuario/openlab/ejemplos/web-compartida/material] xfs    ro,relatime,idmapped,attr2,inode64,logbufs=8,logbsize=32k,noquota
```

Entre corchetes está el directorio del anfitrión que hay detrás de cada montaje, y ahí se ve cómo trabaja el driver `dir`: el disco raíz del contenedor es el directorio `containers/web-compartida-web1/rootfs` del pool, y el volumen personalizado, el directorio `custom/default_web-compartida-web` (`default` es el proyecto de Incus). No hay ninguna imagen de disco: son directorios del sistema de ficheros del anfitrión (aquí, un XFS), montados dentro del contenedor (*bind mount*). La carpeta `material` se monta igual, desde donde está, y con `ro`: de solo lectura.

> Para verlos desde el anfitrión hace falta ser `root`, porque `/var/lib/incus` no deja entrar a nadie más: `sudo ls /var/lib/incus/storage-pools/default/`.

Como son directorios del anfitrión, no tienen tamaño propio: `df` enseña, dentro del contenedor, el disco del equipo.

```
$ incus exec web-compartida-web1 -- df -h / /var/www/html /opt/material
Filesystem                   Size  Used Avail Use% Mounted on
/dev/mapper/debian--vg-root   54G   38G   16G  72% /
/dev/mapper/debian--vg-root   54G   38G   16G  72% /var/www/html
/dev/mapper/debian--vg-home  187G  112G   75G  60% /opt/material
```

Y esto es lo que hay dentro de cada uno:

```
$ incus exec web-compartida-web1 -- ls -la /var/www/html /opt/material
/opt/material:
total 4
drwxrwxr-x 2 usuario usuario  23 Oct 27 15:39 .
drwxr-xr-x 3 root    root     22 Nov 15 21:40 ..
-rw-rw-r-- 1 usuario usuario 179 Oct 27 15:39 leeme.txt

/var/www/html:
total 12
drwxrwxrwx 2 root root    24 Nov 15 21:41 .
drwxr-xr-x 3 root root    18 Nov 15 21:40 ..
-rw-r--r-- 1 root root 10703 Nov 15 21:41 index.html
```

El directorio `web` tiene los permisos `0777` de `initial.mode`, y ya no está vacío: al instalarse, Apache ha dejado en él su página de inicio.

### El mismo directorio, no una copia

Cambiamos la página desde `web1` y la pedimos a los dos servidores:

```
$ incus exec web-compartida-web1 -- sh -c 'echo "<h1>Hola desde web1</h1>" > /var/www/html/index.html'

$ curl -s http://10.125.174.58
<h1>Hola desde web1</h1>

$ curl -s http://10.125.174.144
<h1>Hola desde web1</h1>
```

`web2` sirve lo que ha escrito `web1`, al instante. No hay ninguna sincronización: los dos contenedores tienen montado **el mismo directorio** del anfitrión. Ahora escribimos desde `web2`, pero como el usuario `usuario`, y lo miramos desde `web1`:

```
$ incus exec web-compartida-web2 -- su - usuario -c 'echo "Escrito por usuario en web2" > /var/www/html/nota.txt'

$ incus exec web-compartida-web1 -- ls -ln /var/www/html
total 8
-rw-r--r-- 1    0    0 25 Nov 15 21:42 index.html
-rw-rw-r-- 1 1000 1000 28 Nov 15 21:42 nota.txt
```

El fichero es del usuario 1000 en los dos. Parece lo normal, pero no lo es tanto. En la segunda entrada vimos que los usuarios de un contenedor están **traducidos**: el `root` de dentro es el usuario 1000000 del anfitrión, y `usuario`, el 1001000. La palabra `idmapped` de los montajes de antes quiere decir que el núcleo hace esa traducción en el propio montaje, sin cambiar los dueños de los ficheros en el disco. De eso se ocupa `security.shifted`, y lo veremos mejor a mano.

### La carpeta del anfitrión

La carpeta `material` es de solo lectura dentro de las instancias, pero en el anfitrión es una carpeta nuestra, y lo que cambiemos en ella se ve dentro al momento:

```
$ incus exec web-compartida-web1 -- touch /opt/material/prueba
touch: cannot touch '/opt/material/prueba': Read-only file system

$ echo "Añadido en el anfitrión" > material/nuevo.txt

$ incus exec web-compartida-web2 -- cat /opt/material/nuevo.txt
Añadido en el anfitrión
```

En el `ls` de antes, sus ficheros salían como de `usuario`. En el anfitrión son de nuestro usuario, el 1000, y dentro los vemos como del usuario 1000 del contenedor, que es `usuario`. Es la opción **`shift: "true"`** del dispositivo: sin ella, un fichero del usuario 1000 del anfitrión no tiene traducción dentro del contenedor, y aparecería como de `nobody`.

Por seguridad, openLAB solo admite como origen una carpeta que esté **dentro del directorio del escenario**: un escenario descargado de internet no puede enseñarles a sus instancias `/home` o `/etc`. Para Incus no hay ese límite: `source` puede ser cualquier ruta del anfitrión.

## Para jugar: montar y desmontar

Como en las entradas anteriores, cambiamos el `escenario.yaml` del escenario creado y miramos qué hace `openlab up`. Anotamos antes el identificador de `web1`:

```
$ incus config get web-compartida-web1 volatile.uuid
b8b9dd92-c190-4f88-a8da-f49f57e8e215
```

### Primer cambio: un directorio nuevo y un montaje menos

Declaramos otro directorio, `registros`, lo montamos en `web1` y, de paso, le quitamos a `web2` la carpeta `material`:

```yaml
almacenamiento:
  web: {tipo: directorio}
  material: {tipo: anfitrion, origen: ./material}
  registros: {tipo: directorio}

instancias:
  web1:
    ...
    almacenamiento:
      - {nombre: web, ruta: /var/www/html}
      - {nombre: material, ruta: /opt/material}
      - {nombre: registros, ruta: /srv/registros}
  web2:
    ...
    almacenamiento:
      - {nombre: web, ruta: /var/www/html}
```

```
$ openlab up
Escenario web-compartida
    Dos servidores Apache con el sitio web en un directorio compartido.
    Etiquetas: Servicios, Almacenamiento

Qué va a pasar
  ✔ Se crea el almacenamiento: registros
  ✔ Se desmonta, sin reiniciar: web2 (material)
  ✔ Se monta, sin reiniciar: web1 (registros)

Comprobaciones
  ✔ Los nombres de las instancias y del almacenamiento están libres.

Almacenamiento
  ✔ web2: desmontado material.
  ✔ registros: creado (directorio).
  ✔ web1: montado registros en /srv/registros.

Listo
  ✔ web1         eth0 10.125.174.58                       openlab shell web1
  ✔ web2         eth0 10.125.174.144                      openlab shell web2
    Usuario: usuario, contraseña usuario.
```

No ha preguntado, porque no se pierde nada, y no ha reiniciado ninguna instancia. El identificador de `web1` es el mismo:

```
$ incus config get web-compartida-web1 volatile.uuid
b8b9dd92-c190-4f88-a8da-f49f57e8e215
```

Para Incus, montar y desmontar es añadir y quitar un dispositivo `disk`, y en un contenedor se hace con la instancia en marcha, como vimos con las tarjetas de red en la entrada anterior. Esto es lo que ha hecho openLAB (al crear el volumen le pone, además, sus claves `user.escenario`):

```bash
incus config device remove web-compartida-web2 alm-material
incus storage volume create default web-compartida-registros security.shifted=true initial.mode=0777
incus config device add web-compartida-web1 alm-registros disk pool=default source=web-compartida-registros path=/srv/registros
```

Hay un volumen más, y `web2` tiene un dispositivo menos:

```
$ incus storage volume list default -c tncu
+-----------+--------------------------+--------------+---------+
|   TYPE    |           NAME           | CONTENT-TYPE | USED BY |
+-----------+--------------------------+--------------+---------+
| container | web-compartida-web1      | filesystem   | 1       |
+-----------+--------------------------+--------------+---------+
| container | web-compartida-web2      | filesystem   | 1       |
+-----------+--------------------------+--------------+---------+
| custom    | web-compartida-registros | filesystem   | 1       |
+-----------+--------------------------+--------------+---------+
| custom    | web-compartida-web       | filesystem   | 2       |
+-----------+--------------------------+--------------+---------+

$ incus config device show web-compartida-web2
alm-web:
  path: /var/www/html
  pool: default
  source: web-compartida-web
  type: disk
eth0:
  name: eth0
  network: incusbr0
  type: nic
root:
  path: /
  pool: default
  type: disk

$ incus exec web-compartida-web2 -- ls /opt/material
ls: cannot access '/opt/material': No such file or directory
```

Esta es la diferencia con las redes. Cambiar una interfaz rehace la instancia, porque su configuración la aplica cloud-init en el primer arranque. El almacenamiento no pasa por cloud-init: es solo un dispositivo, y por eso **no cuenta para saber si una instancia ha cambiado**.

### Segundo cambio: un directorio que ya no está

Escribimos algo en `registros` y después lo quitamos del fichero, de la clave `almacenamiento` y de `web1`:

```
$ incus exec web-compartida-web1 -- sh -c 'date > /srv/registros/hoy.log'

$ openlab up
Escenario web-compartida
    Dos servidores Apache con el sitio web en un directorio compartido.
    Etiquetas: Servicios, Almacenamiento

Qué va a pasar
  ✔ Se desmonta, sin reiniciar: web1 (registros)
  ⚠ Se borra el almacenamiento (ya no está en el fichero; se pierden sus datos): registros
    No se toca: web2
  ? ¿Sigo? [s/N] s

Almacenamiento
  ✔ web1: desmontado registros.
  ✔ registros: borrado.

Listo
  ✔ web1         eth0 10.125.174.58                       openlab shell web1
  ✔ web2         eth0 10.125.174.144                      openlab shell web2
    Usuario: usuario, contraseña usuario.
```

Ahora sí pregunta: el volumen se borra **con sus datos**. Y el orden importa, primero desmontar y después borrar, porque Incus no borra un volumen que está en uso:

```
$ incus storage volume delete default web-compartida-web
Error: The storage volume is still in use
```

### Tercer cambio: rehacer una instancia

El almacenamiento es del escenario, no de la instancia que lo monta. Para comprobarlo hacemos un cambio que rehace `web1`: le añadimos un paquete.

```yaml
  web1:
    ...
    paquetes: [apache2, php]
```

```
$ openlab up
Escenario web-compartida
    Dos servidores Apache con el sitio web en un directorio compartido.
    Etiquetas: Servicios, Almacenamiento

Qué va a pasar
  ⚠ Se borra y se crea de nuevo (se pierde lo que se haya hecho dentro):
    web1: paquetes + php
    No se toca: web2
  ? ¿Sigo? [s/N] s

Comprobaciones
  ✔ Los nombres de las instancias están libres.
  ✔ Las redes no se solapan con las que ya hay.
  ✔ Las imágenes existen.

Borrar
  ✔ web1: borrada.

Redes
  ✔ No tiene redes propias: usa la red exterior.

Instancias
  ✔ web1 lista (21 s).

Listo
  ✔ web1         eth0 10.125.174.91                       openlab shell web1
  ✔ web2         eth0 10.125.174.144                      openlab shell web2
    Usuario: usuario, contraseña usuario.
```

`web1` es una instancia nueva, con otro identificador y otra IP, pero el sitio web sigue ahí:

```
$ incus config get web-compartida-web1 volatile.uuid
22d57ee7-d05e-4e3a-940a-6ade102bed03

$ incus exec web-compartida-web1 -- ls -l /var/www/html
total 8
-rw-r--r-- 1 root    root    25 Nov 15 21:42 index.html
-rw-rw-r-- 1 usuario usuario 28 Nov 15 21:42 nota.txt

$ curl -s http://10.125.174.91
<h1>Hola desde web1</h1>
```

Al borrar la instancia, Incus ha borrado su volumen de tipo `container`, el disco raíz, con todo lo que tenía. El volumen `custom` no es suyo: se ha quedado en el pool, y la instancia nueva lo ha vuelto a montar. Es la misma idea que los volúmenes de Docker, o que los de OpenStack: **los datos que tienen que durar más que la instancia se guardan fuera de ella**.

### Borrar el escenario

```
$ openlab destroy
  ⚠ Se borrarán las instancias del escenario web-compartida (web1, web2), con todo lo que hayas hecho dentro y su almacenamiento (web), con sus datos.
  ? ¿Lo borro? [s/N] s
  ✔ Borrado el escenario web-compartida.

$ incus storage volume list default
+------+------+-------------+--------------+---------+
| TYPE | NAME | DESCRIPTION | CONTENT-TYPE | USED BY |
+------+------+-------------+--------------+---------+

$ ls -l material
total 4
-rw-rw-r-- 1 usuario usuario 179 oct 27 16:39 leeme.txt
```

Como vimos en la primera entrada, `openlab destroy` borra primero las instancias y después los volúmenes del escenario. La carpeta `material` no es de Incus ni del escenario, y nunca se toca.

## Discos para una máquina virtual: el ejemplo `discos-lvm-raid`

El segundo ejemplo es `ejemplos/discos-lvm-raid`: una máquina virtual con tres discos vacíos para practicar LVM y RAID.

```yaml
descripcion: Una máquina virtual con tres discos para practicar LVM y RAID.
etiquetas: [Sistemas, Almacenamiento]

almacenamiento:
  disco1: {tipo: disco, tamaño: 2}     # en GiB
  disco2: {tipo: disco, tamaño: 2}
  disco3: {tipo: disco, tamaño: 2}

instancias:
  almacen:
    imagen: debian/13
    rol: almacenamiento
    tipo: vm
    paquetes: [lvm2, mdadm, xfsprogs, parted]
    almacenamiento:
      - nombre: disco1
      - nombre: disco2
      - nombre: disco3
```

Un **disco** tiene tamaño y, al montarlo, no tiene ruta: no es un directorio, sino un dispositivo de bloques sin formato. Lo que se haga con él es cosa de quien hace la práctica.

```
$ cd openlab/ejemplos/discos-lvm-raid
$ openlab up
Escenario discos-lvm-raid
    Una máquina virtual con tres discos para practicar LVM y RAID.
    Etiquetas: Sistemas, Almacenamiento

Comprobaciones
  ✔ Se pueden crear máquinas virtuales.
  ✔ Los nombres de las instancias y del almacenamiento están libres.
  ✔ Las redes no se solapan con las que ya hay.
  ✔ Las imágenes existen.

Redes
  ✔ No tiene redes propias: usa la red exterior.

Almacenamiento
  ✔ disco1: creado (disco de 2GiB).
  ✔ disco2: creado (disco de 2GiB).
  ✔ disco3: creado (disco de 2GiB).

Instancias
  ✔ almacen lista (99 s).

Listo
  ✔ almacen      eth0 10.125.174.154                      openlab shell almacen
    Usuario: usuario, contraseña usuario.
```

### Volúmenes de bloque

```
$ incus storage volume list default
+-----------------+-------------------------+-------------+--------------+---------+
|      TYPE       |          NAME           | DESCRIPTION | CONTENT-TYPE | USED BY |
+-----------------+-------------------------+-------------+--------------+---------+
| custom          | discos-lvm-raid-disco1  |             | block        | 1       |
+-----------------+-------------------------+-------------+--------------+---------+
| custom          | discos-lvm-raid-disco2  |             | block        | 1       |
+-----------------+-------------------------+-------------+--------------+---------+
| custom          | discos-lvm-raid-disco3  |             | block        | 1       |
+-----------------+-------------------------+-------------+--------------+---------+
| virtual-machine | discos-lvm-raid-almacen |             | block        | 1       |
+-----------------+-------------------------+-------------+--------------+---------+
```

Aquí están el otro tipo de volumen de una instancia, `virtual-machine`, y el otro tipo de contenido: **`block`**. Un volumen `filesystem` es un árbol de directorios; un volumen `block` es un disco, una ristra de bloques sin formato. El disco raíz de una máquina virtual es de bloque, como vimos en la segunda entrada, y los tres discos del escenario son volúmenes personalizados de bloque:

```
$ incus storage volume show default discos-lvm-raid-disco1
config:
  size: 2GiB
  user.escenario: discos-lvm-raid
  user.escenario.almacen: disco1
  user.escenario.directorio: /home/usuario/openlab/ejemplos/discos-lvm-raid
  user.escenario.tipo_almacen: disco
description: ""
name: discos-lvm-raid-disco1
type: custom
used_by:
- /1.0/instances/discos-lvm-raid-almacen
location: none
content_type: block
project: default
created_at: 2026-11-15T21:43:34.133944151Z
```

Este sí tiene tamaño (`size: 2GiB`), también con el driver `dir`: un volumen de bloque es, en este driver, un fichero de imagen de ese tamaño dentro del pool. Es un fichero disperso: solo ocupa lo que se haya escrito en él. Con la máquina (10 GiB) y los tres discos (6 GiB) recién creados, el pool ocupa poco más que al principio, y no 16 GiB más:

```
$ incus storage info default
info:
  description: ""
  driver: dir
  name: default
  space used: 37.90GiB
  total space: 53.27GiB
used by:
  instances:
  - discos-lvm-raid-almacen
  profiles:
  - default
  volumes:
  - discos-lvm-raid-disco1
  - discos-lvm-raid-disco2
  - discos-lvm-raid-disco3
```

### Los discos en la máquina

```
$ incus config device show discos-lvm-raid-almacen
alm-disco1:
  pool: default
  source: discos-lvm-raid-disco1
  type: disk
alm-disco2:
  pool: default
  source: discos-lvm-raid-disco2
  type: disk
alm-disco3:
  pool: default
  source: discos-lvm-raid-disco3
  type: disk
eth0:
  hwaddr: 10:66:6a:62:4c:51
  name: eth0
  network: incusbr0
  type: nic
root:
  path: /
  pool: default
  size: 10GiB
  type: disk
```

Son dispositivos `disk` como el del directorio de antes, con `pool` y `source`, pero **sin `path`**: Incus no los monta en ningún sitio, sino que se los presenta a la máquina como discos. Dentro:

```
$ incus exec discos-lvm-raid-almacen -- lsblk -o NAME,SIZE,TYPE,SERIAL,MOUNTPOINTS
NAME    SIZE TYPE SERIAL            MOUNTPOINTS
sda      10G disk incus_root
├─sda1  100M part                   /boot/efi
└─sda2  9.9G part                   /
sdb       2G disk incus_alm--disco1
sdc       2G disk incus_alm--disco2
sdd       2G disk incus_alm--disco3
```

`/dev/sda` es el disco del sistema, y los tres del escenario son `/dev/sdb`, `/dev/sdc` y `/dev/sdd`. El **número de serie** de cada disco es `incus_` y el nombre de su dispositivo (con el guion repetido), y por eso el disco raíz es `incus_root`. Dos detalles que conviene saber:

- Los discos se reparten **por orden alfabético del nombre del dispositivo**, no por el orden en que se escriben: `alm-disco1` antes que `alm-disco2`.
- Con el número de serie, cada disco tiene un nombre que no cambia en `/dev/disk/by-id/`, que es el que hay que usar si no queremos depender del orden:

```
$ incus exec discos-lvm-raid-almacen -- ls -l /dev/disk/by-id/
total 0
lrwxrwxrwx 1 root root  9 Nov 15 21:45 scsi-0QEMU_QEMU_HARDDISK_incus_alm--disco1 -> ../../sdb
lrwxrwxrwx 1 root root  9 Nov 15 21:45 scsi-0QEMU_QEMU_HARDDISK_incus_alm--disco2 -> ../../sdc
lrwxrwxrwx 1 root root  9 Nov 15 21:45 scsi-0QEMU_QEMU_HARDDISK_incus_alm--disco3 -> ../../sdd
lrwxrwxrwx 1 root root  9 Nov 15 21:45 scsi-0QEMU_QEMU_HARDDISK_incus_root -> ../../sda
lrwxrwxrwx 1 root root 10 Nov 15 21:45 scsi-0QEMU_QEMU_HARDDISK_incus_root-part1 -> ../../sda1
lrwxrwxrwx 1 root root 10 Nov 15 21:45 scsi-0QEMU_QEMU_HARDDISK_incus_root-part2 -> ../../sda2
```

Son discos SCSI de QEMU (`QEMU_HARDDISK`): los emula el mismo proceso `qemu-system-x86_64` que vimos en la segunda entrada.

Un volumen de bloque **solo se puede conectar a una máquina virtual**: un contenedor no tiene discos, sino directorios del anfitrión. Y openLAB solo deja conectarlo a una instancia, porque dos máquinas escribiendo en el mismo disco lo estropearían.

### Un volumen lógico

Los discos están vacíos. Como ejemplo, hacemos con los dos primeros un grupo de volúmenes de LVM, y en él, un volumen lógico de 3 GiB, más grande que cualquiera de los dos discos:

```
$ incus exec discos-lvm-raid-almacen -- pvcreate /dev/sdb /dev/sdc
  Physical volume "/dev/sdb" successfully created.
  Physical volume "/dev/sdc" successfully created.

$ incus exec discos-lvm-raid-almacen -- vgcreate datos /dev/sdb /dev/sdc
  Volume group "datos" successfully created

$ incus exec discos-lvm-raid-almacen -- lvcreate -L 3G -n web datos
  Logical volume "web" created.

$ incus exec discos-lvm-raid-almacen -- mkfs.ext4 -q /dev/datos/web

$ incus exec discos-lvm-raid-almacen -- mount /dev/datos/web /srv

$ incus exec discos-lvm-raid-almacen -- sh -c 'echo "Datos en el volumen lógico" > /srv/prueba.txt'

$ incus exec discos-lvm-raid-almacen -- lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS
NAME         SIZE TYPE MOUNTPOINTS
sda           10G disk
├─sda1       100M part /boot/efi
└─sda2       9.9G part /
sdb            2G disk
└─datos-web    3G lvm  /srv
sdc            2G disk
└─datos-web    3G lvm  /srv
sdd            2G disk
```

### Para jugar: un disco más grande

Vamos a ampliar `disco3`, de 2 a 4 GiB. Para Incus, es cambiar la opción `size` del volumen. Lo probamos primero a mano:

```
$ incus storage volume set default discos-lvm-raid-disco3 size=4GiB
Error: In use
```

Incus no cambia el tamaño de un disco conectado a una máquina virtual en marcha. Lo cambiamos en el fichero y dejamos que lo haga openLAB:

```yaml
almacenamiento:
  ...
  disco3: {tipo: disco, tamaño: 4}
```

```
$ openlab up
Escenario discos-lvm-raid
    Una máquina virtual con tres discos para practicar LVM y RAID.
    Etiquetas: Sistemas, Almacenamiento

Qué va a pasar
  ✔ El disco disco3 crece de 2GiB a 4GiB: el sistema de ficheros de dentro no crece solo (resize2fs, lvextend…)
  ⚠ Se reinicia, para quitarle un directorio o crecer un disco (en marcha no se puede): almacen
  ? ¿Sigo? [s/N] s

Almacenamiento
  ✔ disco3: el disco crece de 2GiB a 4GiB (su sistema de ficheros, no: amplíalo dentro).
  ✔ almacen: reiniciada.

Listo
  ✔ almacen      eth0 10.125.174.154                      openlab shell almacen
    Usuario: usuario, contraseña usuario.
```

openLAB para la máquina, cambia el tamaño del volumen y la arranca. Es la misma instancia, con el disco mayor:

```
$ incus storage volume get default discos-lvm-raid-disco3 size
4GiB

$ incus exec discos-lvm-raid-almacen -- lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS
NAME         SIZE TYPE MOUNTPOINTS
sda           10G disk
├─sda1       100M part /boot/efi
└─sda2       9.9G part /
sdb            2G disk
└─datos-web    3G lvm
sdc            2G disk
└─datos-web    3G lvm
sdd            4G disk
```

El volumen lógico sigue en sus discos, aunque sin montar: no lo habíamos puesto en `/etc/fstab`, y la máquina se ha reiniciado. Lo montamos, añadimos el disco ampliado al grupo de volúmenes y hacemos crecer el volumen lógico, con su sistema de ficheros, hasta los 7 GiB:

```
$ incus exec discos-lvm-raid-almacen -- mount /dev/datos/web /srv

$ incus exec discos-lvm-raid-almacen -- cat /srv/prueba.txt
Datos en el volumen lógico

$ incus exec discos-lvm-raid-almacen -- vgextend datos /dev/sdd
  Physical volume "/dev/sdd" successfully created.
  Volume group "datos" successfully extended

$ incus exec discos-lvm-raid-almacen -- lvextend -r -L 7G datos/web
  File system ext4 found on datos/web mounted at /srv.
  Size of logical volume datos/web changed from 3.00 GiB (768 extents) to 7.00 GiB (1792 extents).
  Extending file system ext4 to 7.00 GiB (7516192768 bytes) on datos/web...
resize2fs /dev/datos/web
resize2fs 1.47.2 (1-Jan-2025)
Filesystem at /dev/datos/web is mounted on /srv; on-line resizing required
old_desc_blocks = 1, new_desc_blocks = 1
The filesystem on /dev/datos/web is now 1835008 (4k) blocks long.

resize2fs done
  Extended file system ext4 on datos/web.
  Logical volume datos/web successfully resized.

$ incus exec discos-lvm-raid-almacen -- df -h /srv
Filesystem             Size  Used Avail Use% Mounted on
/dev/mapper/datos-web  6.9G  796K  6.5G   1% /srv
```

Fíjate en la diferencia con el disco del sistema, que vimos crecer en la segunda entrada: allí cloud-init ampliaba la partición y el sistema de ficheros en cada arranque. En un disco de datos, Incus solo agranda el disco; lo que hay dentro (particiones, volúmenes lógicos, sistemas de ficheros) lo amplía quien lo administra. Es lo que pasa en cualquier nube.

Al revés no se puede: un disco no se reduce. Si en el fichero bajamos su tamaño, openLAB lo borra y lo crea de nuevo, vacío, y antes pregunta.

En resumen, esto es lo que hace `openlab up` cuando cambia el almacenamiento:

| Cambio en el `escenario.yaml` | ¿Qué hace `openlab up`? |
|---|---|
| Un directorio o un disco nuevo | Lo crea |
| Una instancia monta o deja de montar algo | Añade o quita el dispositivo, sin rehacerla y, casi siempre, en marcha |
| Quitarle un directorio o una carpeta a una máquina virtual | La reinicia: Incus no los quita con la máquina en marcha |
| Un disco con más tamaño | Lo agranda, parando y arrancando su máquina |
| Un disco con menos tamaño, o un almacenamiento que cambia de tipo | Lo borra y lo crea de nuevo, vacío (pregunta) |
| Un directorio o un disco que ya no está en el fichero | Lo borra, con sus datos (pregunta) |

Cuando terminemos, borramos el escenario:

```
$ openlab destroy
  ⚠ Se borrarán las instancias del escenario discos-lvm-raid (almacen), con todo lo que hayas hecho dentro y su almacenamiento (disco1, disco2, disco3), con sus datos.
  ? ¿Lo borro? [s/N] s
  ✔ Borrado el escenario discos-lvm-raid.
```

## Los tres tipos de almacenamiento

Los tres tipos de almacenamiento de openLAB son, por tanto, tres formas de usar un dispositivo `disk` de Incus:

| | `directorio` | `disco` | `anfitrion` |
|---|---|---|---|
| En el `escenario.yaml` | `web: {tipo: directorio}` | `disco1: {tipo: disco, tamaño: 2}` | `material: {tipo: anfitrion, origen: ./material}` |
| En Incus | Volumen `custom`, de contenido `filesystem` | Volumen `custom`, de contenido `block` | No es un volumen: una ruta del anfitrión |
| Opciones del volumen | `initial.mode=0777`, `security.shifted=true` | `size` | — |
| El dispositivo `disk` | `pool`, `source` (el volumen) y `path` | `pool` y `source` (el volumen), sin `path` | `source` (la ruta), `path`, `readonly` y `shift` |
| Dónde | Contenedores y máquinas virtuales | Solo máquinas virtuales | Contenedores y máquinas virtuales |
| Se comparte entre instancias | Sí | No | Sí |
| Tiene tamaño | No (con el driver `dir`) | Sí | No |
| Al borrar el escenario | Se borra | Se borra | No se toca |
| Para qué | Que varias instancias vean los mismos ficheros | Practicar con discos: particiones, LVM, RAID | Llevar a las instancias el material de la práctica |

## Hazlo tú a mano

Vamos a hacer lo mismo sin openLAB. Primero, un volumen personalizado y dos contenedores:

```
$ incus storage volume create default datos
Storage volume datos created

$ incus launch images:debian/13 uno
Launching uno

$ incus launch images:debian/13 dos
Launching dos
```

Si no decimos nada, el volumen es de contenido `filesystem`. Lo montamos en los dos con `incus storage volume attach`:

```
$ incus storage volume attach default datos uno /srv/datos

$ incus storage volume attach default datos dos /srv/datos

$ incus config device show uno
datos:
  path: /srv/datos
  pool: default
  source: datos
  type: disk
```

`incus storage volume attach <pool> <volumen> <instancia> <ruta>` es una forma abreviada de añadir un dispositivo `disk`, que se llama como el volumen (`incus config device add uno datos disk pool=default source=datos path=/srv/datos`). Como las instancias las hemos creado con el perfil `default`, este es su único dispositivo propio: la red y el disco raíz les llegan del perfil.

```
$ incus exec uno -- sh -c 'echo "Hola desde uno" > /srv/datos/hola.txt'

$ incus exec dos -- cat /srv/datos/hola.txt
Hola desde uno

$ incus exec dos -- ls -la /srv/datos
total 4
drwx--x--x 2 root root 22 Nov 15 21:46 .
drwxr-xr-x 3 root root 19 Nov 15 21:46 ..
-rw-r--r-- 1 root root 15 Nov 15 21:46 hola.txt
```

Funciona, pero hay dos diferencias con el directorio de openLAB. La primera se ve en el `ls`: el directorio tiene los permisos `drwx--x--x`. Es de `root` y nadie más puede escribir en él, ni siquiera listarlo. Por eso openLAB crea los suyos con `initial.mode=0777`.

La segunda está en el volumen:

```
$ incus storage volume show default datos
config:
  volatile.idmap.last: '[{"Isuid":true,"Isgid":false,"Hostid":1000000,"Nsid":0,"Maprange":1000000000},{"Isuid":false,"Isgid":true,"Hostid":1000000,"Nsid":0,"Maprange":1000000000}]'
  volatile.idmap.next: '[{"Isuid":true,"Isgid":false,"Hostid":1000000,"Nsid":0,"Maprange":1000000000},{"Isuid":false,"Isgid":true,"Hostid":1000000,"Nsid":0,"Maprange":1000000000}]'
description: ""
name: datos
type: custom
used_by:
- /1.0/instances/dos
- /1.0/instances/uno
location: none
content_type: filesystem
project: default
created_at: 2026-11-15T21:46:08.675008614Z
```

Incus ha apuntado en el volumen la traducción de usuarios del contenedor que lo ha montado (`Hostid` 1000000: el `root` de dentro es el usuario 1000000 del anfitrión), y ha guardado los ficheros en el disco **con los dueños ya traducidos**. Entre estos dos contenedores no se nota, porque los dos usan la misma traducción. Pero una máquina virtual no traduce nada. Creamos una y le montamos el mismo volumen:

```
$ incus launch images:debian/13 mv --vm
Launching mv

$ incus storage volume attach default datos mv /srv/datos

$ incus exec mv -- findmnt /srv/datos
TARGET     SOURCE      FSTYPE   OPTIONS
/srv/datos incus_datos virtiofs rw,relatime

$ incus exec mv -- ls -ln /srv/datos
total 4
-rw-r--r-- 1 1000000 1000000 15 Nov 15 21:46 hola.txt
```

Dos cosas. La primera es cómo llega un directorio del anfitrión a una máquina que tiene su propio núcleo y sus propios discos: con **virtiofs**, un sistema de ficheros pensado para compartir directorios entre el anfitrión y una máquina virtual. Lo monta el agente de Incus, y por eso openLAB no deja montar directorios en Windows, donde no lo hay.

La segunda es el dueño del fichero: el usuario **1000000**. La máquina virtual ve los ficheros tal como están en el disco del anfitrión, con la traducción del contenedor aplicada. Con **`security.shifted=true`**, que es lo que pone openLAB, los ficheros se guardan sin traducir y es cada montaje el que traduce (el `idmapped` que vimos antes): así el `root` de un contenedor, el de otro y el de una máquina virtual ven el mismo dueño.

Ahora, un disco. Para crear un volumen de bloque hay que decir el tipo de contenido y el tamaño:

```
$ incus storage volume create default disco --type=block size=1GiB
Storage volume disco created

$ incus storage volume attach default disco uno
Error: Failed add validation for device "disco": Custom block volumes cannot be used on containers
```

A un contenedor no se le puede conectar. A la máquina virtual, sí, y **en marcha**: el disco aparece en ese momento, como al enchufar un disco USB.

```
$ incus storage volume attach default disco mv

$ incus exec mv -- lsblk -o NAME,SIZE,TYPE,SERIAL
NAME    SIZE TYPE SERIAL
sda      10G disk incus_root
├─sda1  100M part
└─sda2  9.9G part
sdb       1G disk incus_disco

$ incus storage volume detach default disco mv

$ incus exec mv -- lsblk -o NAME,SIZE,TYPE,SERIAL
NAME    SIZE TYPE SERIAL
sda      10G disk incus_root
├─sda1  100M part
└─sda2  9.9G part
```

El número de serie es `incus_disco`: `incus_` y el nombre del dispositivo, que aquí es el del volumen. Con `incus storage volume detach` lo hemos desenchufado, también en marcha. Con un directorio no es igual: quitárselo a una máquina virtual en marcha falla (Incus espera diez segundos y abandona), y hay que pararla antes. Como ya no la necesitamos, la borramos:

```
$ incus delete --force mv
```

Para terminar, lo borramos todo. El orden es el de siempre: Incus no borra un volumen que está en uso.

```
$ incus storage volume delete default datos
Error: The storage volume is still in use

$ incus delete --force uno dos

$ incus storage volume delete default datos
Storage volume datos deleted

$ incus storage volume delete default disco
Storage volume disco deleted
```

## Las órdenes del almacenamiento

| Orden | Qué hace |
|---|---|
| `incus storage list` | Los pools, con su driver |
| `incus storage show <pool>` | Su configuración, y quién lo usa |
| `incus storage info <pool>` | Su espacio, total y usado |
| `incus storage create <pool> <driver> clave=valor…` | Crea un pool |
| `incus storage delete <pool>` | Lo borra, si está vacío |
| `incus storage volume list <pool>` | Los volúmenes: los de las instancias y los personalizados |
| `incus storage volume create <pool> <volumen> clave=valor…` | Crea un volumen personalizado (`--type=block` para un disco) |
| `incus storage volume show <pool> <volumen>` | Su configuración, y quién lo usa |
| `incus storage volume set <pool> <volumen> clave=valor` | Cambia una opción (también `get`, `unset` y `edit`) |
| `incus storage volume attach <pool> <volumen> <instancia> [<ruta>]` | Lo monta en una instancia (y `detach`) |
| `incus storage volume snapshot create <pool> <volumen> <nombre>` | Hace una instantánea (también `list`, `restore` y `delete`) |
| `incus storage volume delete <pool> <volumen>` | Lo borra, si no lo usa nadie |
| `incus config device add <instancia> <nombre> disk source=<ruta> path=<ruta>` | Monta una carpeta del anfitrión |

Para referirse al volumen de una instancia se pone delante su tipo: `incus storage volume show default container/uno` o `virtual-machine/mv`.

## Más allá de openLAB

Algunas funciones de Incus relacionadas con el almacenamiento que openLAB no usa:

- **Otros drivers**: además de `dir`, hay `btrfs`, `zfs`, `lvm` y, para varios servidores, `ceph`. Con ellos, crear una instancia a partir de una imagen o copiar una instancia es casi instantáneo (*copy-on-write*), y las instantáneas no ocupan más que los cambios. Un pool nuevo se crea con `incus storage create <pool> <driver>` (`btrfs` necesita el paquete `btrfs-progs`; sin darle un disco, Incus usa un fichero como disco) y se elige para una instancia o un volumen con `--storage <pool>` o con el `pool` del dispositivo.
- **Cuotas en los volúmenes**: con esos drivers, un volumen de ficheros admite `size`, algo que `dir` no puede hacer.
- **Tamaño del disco raíz de un contenedor**: con esos drivers, la propiedad `size` del dispositivo `root` limita también el disco de un contenedor, no solo el de una máquina virtual.
- **Límites de entrada y salida**: `limits.read` y `limits.write`, en un dispositivo `disk`, limitan la velocidad de lectura y de escritura (`30MB` o `1000iops`).
- **Instantáneas de volúmenes**: `incus storage volume snapshot create`, `restore`, `list` y `delete`; con `snapshots.schedule` y `snapshots.expiry` se hacen solas, como en las instancias. Para recuperar una, el volumen no puede estar montado en una instancia en marcha.
- **Copiar y mover volúmenes**: `incus storage volume copy` y `move`, también entre pools y entre servidores, e `incus storage volume export` e `import` para hacer copias de seguridad.
- **Volúmenes ISO**: `incus storage volume import <pool> <fichero.iso> <volumen> --type=iso` guarda una imagen ISO como volumen, para conectársela a una máquina virtual como un CD. Es la forma de instalar un sistema desde su ISO.
- **Mover una instancia a otro pool**: `incus move <instancia> --storage <pool>`.
- **Buckets**: `incus storage bucket` ofrece almacenamiento de objetos, con la API de S3.

Toda la información está en la [documentación de Incus](https://linuxcontainers.org/incus/docs/main/storage/).

## Fin de la serie

Con esta entrada terminamos la serie. Hemos partido siempre de un `escenario.yaml` y hemos mirado qué había detrás, y detrás había pocas piezas: **instancias**, contenedores o máquinas virtuales, que nacen de una **imagen** y se configuran en el primer arranque con cloud-init; **redes**, que son puentes con o sin DHCP y NAT; **volúmenes** en un pool; y **dispositivos**, `nic` y `disk`, que unen las instancias con las redes y con los volúmenes. openLAB solo escribe por nosotros las órdenes de `incus`, y marca lo que crea con las claves `user.*` para saber después qué es suyo.

Si has seguido las cuatro entradas, ya puedes leer un escenario de openLAB y saber qué va a aparecer en Incus, y también hacer con Incus lo que openLAB no hace. La documentación de openLAB, con todos los ejemplos, está en [su repositorio](https://git.josedomingo.org/josedom24/openlab).
