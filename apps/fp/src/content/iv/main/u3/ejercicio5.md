---
title: "Ejercicio 5: Red aislada y router Linux en OpenStack"
---

En el ejercicio anterior todas las redes estaban conectadas a un router de OpenStack. En este vas a crear una **red privada aislada** y vas a darle salida a Internet con una **instancia Linux que hace de router**, igual que hiciste con máquinas virtuales y con contenedores en las unidades anteriores.

En OpenStack no es la forma habitual de dar salida a una red (para eso está el router), pero sí es la forma de montar una máquina que procese el tráfico de otras: un cortafuegos, un servidor VPN o un balanceador.

Partimos del final del ejercicio 4: el router `mi_router`, la red `red1` (`192.168.0.0/24`) y la instancia `maquina1`. Este es el escenario que vamos a construir:

![escenario](img/escenario2.png)

## La red privada aislada

Una red privada aislada es una red que no está conectada a ningún router con salida al exterior. Sus instancias:

* **No tienen acceso a Internet**: no hay nadie que haga SNAT.
* **No pueden tener IP flotante**: no hay un router que haga DNAT. Si lo intentamos, OpenStack da un error:

```
$ openstack server add floating ip maquina2 172.22.200.210
... External network ... is not reachable from subnet ... Therefore, cannot associate Port ... with a Floating IP.
```

Se usan para el tráfico que no tiene que salir de la nube: réplica de bases de datos, almacenamiento compartido, comunicación entre los nodos de un clúster…

## Sin DHCP y sin puerta de enlace

La instancia router va a estar conectada a dos redes: `red1` y la red aislada. Si las dos redes le dan una puerta de enlace, la instancia tendrá **dos rutas por defecto** y perderá la conectividad. Por eso creamos la red aislada **sin puerta de enlace** (`--gateway none`) y sin DHCP:

```
openstack network create red2
openstack subnet create --network red2 --no-dhcp --gateway none \
    --subnet-range 192.168.10.0/24 --dns-nameserver 172.22.0.1 subred2
```

En una red sin DHCP:

* **cloud-init configura la interfaz de forma estática**, con la dirección que OpenStack ha asignado al puerto. Lo puedes ver en la configuración de netplan de la instancia.
* El DNS se indica igualmente al crear la subred, para que cloud-init lo configure.

## El config drive

Hay un problema: cloud-init obtiene su configuración del servidor de metadatos **a través de la red**. Una instancia que solo está conectada a una red sin DHCP no tiene red al arrancar, y por tanto no puede leer los metadatos: no sabría su dirección, ni su nombre, ni tendría nuestra clave SSH.

La solución es el **config drive**: OpenStack guarda los metadatos en un CD-ROM virtual conectado a la instancia, y cloud-init los lee de ahí. Se activa con `--config-drive True`:

```
openstack port create --network red2 --fixed-ip ip-address=192.168.10.100 port_maquina2

openstack server create --flavor m1.mini \
    --image "Debian 13 Trixie" \
    --key-name jdmr \
    --port port_maquina2 \
    --config-drive True \
    maquina2
```

:::caution[Ejercicio]
1. Crea la red `red2` con la subred `subred2`: direccionamiento `192.168.10.0/24`, sin DHCP, sin puerta de enlace y con DNS `172.22.0.1`.
2. Crea la instancia `maquina2` en `red2` con la dirección `192.168.10.100`.
3. Intenta asociarle una IP flotante. ¿Qué ocurre? ¿Por qué?
:::

## La instancia router

La instancia que hará de router se conecta a las dos redes. Creamos un puerto en cada una: en `red2` usamos la primera dirección, que será la puerta de enlace de las instancias de esa red.

```
openstack port create --network red1 --fixed-ip ip-address=192.168.0.254 port_red1
openstack port create --network red2 --fixed-ip ip-address=192.168.10.1 port_red2

openstack server create --flavor m1.mini \
    --image "Debian 13 Trixie" \
    --key-name jdmr \
    --port port_red1 \
    --port port_red2 \
    maquina_router
```

Como está conectada a `red1`, que es una red con salida, a esta instancia sí se le puede asociar una IP flotante. Tendrá dos interfaces y una sola ruta por defecto, la de `red1`.

Para entrar en `maquina2` usamos la instancia router como salto:

```
ssh -J debian@<IP flotante de maquina_router> debian@192.168.10.100
```

:::caution[Ejercicio]
1. Crea la instancia `maquina_router` conectada a `red1` (`192.168.0.254`) y a `red2` (`192.168.10.1`), y asóciale una IP flotante. `maquina1` ya no hace falta: puedes eliminarla y reutilizar su IP flotante.
2. Accede a `maquina_router` y comprueba sus interfaces y su tabla de rutas. ¿Cuántas rutas por defecto tiene?
3. Accede a `maquina2` a través de `maquina_router`. Mira su configuración de netplan: ¿cómo se ha configurado la interfaz? ¿Tiene puerta de enlace?
4. Configura `maquina_router` como router de forma **persistente**: activa el reenvío de paquetes y añade la regla de SNAT para la red `192.168.10.0/24`, como hiciste en las unidades anteriores.
5. Como la red no tiene puerta de enlace, configúrala a mano en `maquina2`: añade en su fichero de netplan la ruta por defecto por `192.168.10.1` y aplica la configuración.
6. Comprueba si `maquina2` tiene acceso a Internet. Todavía no debe funcionar.
:::

## La seguridad de los puertos

Aunque el router está bien configurado, `maquina2` sigue sin salida. El motivo está en el **cortafuegos que OpenStack pone en cada puerto** de una instancia.

El cortafuegos del puerto de `maquina_router` conectado a `red2` (`port_red2`, la interfaz `192.168.10.1`) hay que configurarlo de forma adecuada, porque por ese puerto pasa tráfico que no es del propio router: los paquetes de `maquina2` que van a Internet y sus respuestas. Por defecto, ese cortafuegos tiene dos restricciones que bloquean ese tráfico:

* **Tráfico que entra en la instancia**: solo se permite el que autorizan las reglas de los **grupos de seguridad** del puerto. Un paquete de `maquina2` con destino final una IP de Internet no está autorizado.
* **Tráfico que sale de la instancia**: solo se permite si su dirección de origen es la IP y la MAC del puerto. Es la protección contra la suplantación de direcciones (*anti-spoofing*). Una respuesta de Internet reenviada a `maquina2` tiene como origen una IP de Internet, no la del puerto.

Veámoslo con un paquete de `maquina2` hacia Internet:

1. `maquina2` lo envía a la puerta de enlace, `192.168.10.1`. Entra en `maquina_router` por `port_red2`: **lo bloquean los grupos de seguridad** y el paquete no llega al router.
2. Si permitimos ese tráfico, el router hace SNAT y lo envía por `port_red1`. Sale con la IP de ese puerto (`192.168.0.254`), así que no hay problema.
3. La respuesta vuelve por `port_red1`, el router deshace el SNAT y la reenvía a `maquina2` por `port_red2`: **lo bloquea el anti-spoofing**, porque el origen es una IP de Internet (por ejemplo, `8.8.8.8`).

Por eso hay que permitir las dos cosas, y solo en `port_red2`:

* `port_red1` no necesita cambios: tras el SNAT los paquetes salen con la IP del propio puerto y las respuestas entran como parte de una conexión establecida.
* `maquina2` tampoco: solo envía y recibe el tráfico de sus propias conexiones.

### Solución: direcciones permitidas y un grupo de seguridad

Con `--allowed-address` se indica que `port_red2` puede sacar paquetes con cualquier origen. Después se crea un grupo de seguridad que deja entrar el tráfico de `red2` y se asigna al puerto:

```
openstack port set --allowed-address ip-address=0.0.0.0/0 port_red2

openstack security group create sg_router
openstack security group rule create --protocol any --remote-ip 192.168.10.0/24 sg_router
openstack port set --no-security-group --security-group sg_router port_red2
```

La regla de `sg_router` permite el tráfico que entra en `port_red2` desde las instancias de `red2` (`--remote-ip 192.168.10.0/24`). Como no indica el protocolo (`--protocol any`) ni el puerto de destino (`--dst-port`), **permite todos los protocolos y todos los puertos**: las instancias de `red2` pueden acceder a cualquier servicio de Internet.

Una regla de un grupo de seguridad no tiene en cuenta la IP de destino del paquete, solo el protocolo, el puerto de destino y el origen. Por eso deja pasar el tráfico de `maquina2` hacia Internet, aunque no vaya dirigido al router.

Si queremos limitar a qué servicios pueden acceder, ponemos una regla por cada protocolo y puerto. Por ejemplo, para permitir solo DNS, HTTP y HTTPS:

```
openstack security group rule create --protocol udp --dst-port 53 --remote-ip 192.168.10.0/24 sg_router
openstack security group rule create --protocol tcp --dst-port 80 --remote-ip 192.168.10.0/24 sg_router
openstack security group rule create --protocol tcp --dst-port 443 --remote-ip 192.168.10.0/24 sg_router
```

:::note[Nota]
En el ejercicio 4, `--dst-port` era el puerto del servicio que ofrecía la propia instancia (el 22 para SSH). En el puerto de un router es distinto: el puerto de destino es el del **servidor de Internet** al que se conecta la instancia de `red2`. Las reglas no abren servicios en el router, sino que deciden **a qué puertos de destino pueden acceder las instancias de `red2`**. Con las reglas del ejemplo, `maquina2` podría resolver nombres y navegar, pero no hacer `ping`.
:::

:::caution[Atención]
`openstack port set --security-group` **añade** el grupo a los que ya tiene el puerto, no los sustituye. Para dejar solo `sg_router` hay que quitar antes los grupos con `--no-security-group`, como en la última orden.
:::

Así el puerto conserva su cortafuegos y la protección contra la suplantación de MAC.

### Alternativa: desactivar la seguridad del puerto

También se puede quitar todo el cortafuegos de `port_red2`. Como un puerto sin seguridad no puede tener grupos de seguridad, se quitan en la misma orden:

```
openstack port set --no-security-group --disable-port-security port_red2
```

:::note[Nota]
Es más rápido, pero el puerto queda sin cortafuegos ni protección contra la suplantación: la instancia queda expuesta y es ella la que tiene que protegerse. Es lo que se hace cuando la instancia es un cortafuegos, pero no es la solución mínima.
:::

Si el puerto no tiene nombre, se indica su identificador (lo puedes ver con `openstack port list --server maquina_router`).

:::caution[Ejercicio]
1. Configura `port_red2` para que `maquina_router` pueda enrutar, con `--allowed-address` y el grupo de seguridad `sg_router`.
2. Comprueba que `maquina2` tiene acceso a Internet (`ping 8.8.8.8`) y que resuelve nombres (`ping debian.org`).
3. Reinicia `maquina_router` y `maquina2` y comprueba que todo sigue funcionando.
4. Mira la Topología de red en Horizon.
5. Elimina toda la infraestructura que has creado en los ejercicios 4 y 5, en el orden correcto: instancias, puertos creados a mano, grupos de seguridad, redes y router.
:::

:::tip[En la práctica]
Con lo que acabas de aprender ya puedes hacer las **Fases 4 y 5** de la [práctica](../practica/): las redes `Red_DMZ` y `Red_Intra`, el router Linux con sus tres interfaces y el resto de las instancias.

Recuerda que los recursos de prueba de los ejercicios 4 y 5 deben estar eliminados antes de crear las redes de la práctica, porque reutilizan algunos de sus direccionamientos.
:::
