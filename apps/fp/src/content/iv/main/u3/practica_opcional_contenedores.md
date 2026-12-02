---
title: "Optativa 3.1: Creación de contenedores en una instancia de OpenStack"
---

En la unidad anterior trabajaste con contenedores **LXC** y **Docker** en un VPS. Ahora vas a hacer lo mismo **dentro de una instancia de OpenStack**, y vas a descubrir que hay un problema que no aparecía antes: la **MTU**. En esta práctica vas a entender por qué ocurre, cómo solucionarlo en LXC y en Docker, y vas a montar un pequeño escenario: un contenedor LXC que actúa como **proxy inverso** de una aplicación que corre en un contenedor Docker.

Esta práctica es **optativa**: solo puede mejorar tu nota, nunca perjudicarla.

## Lectura previa

Antes de empezar, lee con atención el artículo [Contenedores en instancias de OpenStack](https://www.josedomingo.org/pledin/2022/12/contenedores-instancias-openstack/). Tienes que ser capaz de explicar, con tus palabras, qué es la MTU, por qué las redes de OpenStack usan una MTU menor de 1500 y por qué los contenedores no la heredan. Ojo: los valores del artículo no coinciden con los de nuestro OpenStack, donde **la MTU de las instancias es 1442**. No copies lo que dice el artículo: usa **1442** en toda la práctica y averigua a qué se debe ese valor.

## La instancia

Crea con **OSC** una instancia nueva, **independiente del escenario de la práctica**:

* Debian 13, con un sabor `m1`, conectada a la **red por defecto de tu proyecto**, con una **IP flotante** y con tu clave SSH.
* Con un grupo de seguridad que permita SSH, ICMP y HTTP (puerto 80) desde cualquier origen.
* Instala en ella **LXC** y **Docker**, como hiciste en la práctica de LXC - Docker.

Elimina esta instancia (y su IP flotante) cuando termines la práctica.

## El problema de la MTU

* Comprueba la MTU de la interfaz de la instancia y la de la red de OpenStack (`openstack network show`).
* Comprueba la MTU de `docker0`, de `lxcbr0` y de las interfaces de un contenedor LXC y de un contenedor Docker de prueba.
* Demuestra el problema: con **`ping -M do -s <tamaño>`** averigua el tamaño máximo de paquete que cruza la red de OpenStack sin fragmentarse, y prueba, desde dentro de un contenedor LXC y de un contenedor Docker, el trabajo con **`apt`** (`apt update`, `apt install`): es una de las pruebas que suelen fallar cuando la MTU no está bien configurada (la conexión se queda colgada o la descarga no termina), aunque `ping` funcione.

:::note[Si el problema no se manifiesta]
Según la versión y la configuración, el fallo puede no aparecer en todos los casos. Si no consigues reproducirlo con `apt`, **explica por qué** y demuestra con `ping -M do` que los paquetes de 1500 bytes no pasan.
:::

## Solucionar la MTU

Configura la MTU correcta (**1442**) en todos los sitios donde haga falta, de forma **permanente** (que sobreviva a un reinicio de la instancia):

* En **LXC**: el puente `lxcbr0` y las interfaces de los contenedores, tanto los que ya existen como los que crees después.
* En **Docker**: la red por defecto (`docker0`) y las redes que crees tú.

Investigar cómo se hace cada cosa forma parte de la práctica. Comprueba el resultado con la MTU de las interfaces y repitiendo el trabajo con `apt` en los contenedores.

## El escenario: proxy inverso en LXC + aplicación en Docker

* **Aplicación en Docker**: despliega en un contenedor Docker una aplicación web a tu elección (puede ser una muy sencilla). El contenedor **no puede ser accesible directamente desde Internet**: publica su puerto solo en la dirección de `lxcbr0` del host, para que únicamente lo alcancen los contenedores LXC.
* **Proxy inverso en LXC**: crea un contenedor LXC con Debian, con **dirección IP fija** en `lxcbr0` y arranque automático, e instala en él un servidor web (nginx o Apache) configurado como **proxy inverso** hacia la aplicación de Docker.
* **Acceso desde el exterior**: configura en la instancia una regla de **DNAT** para que las peticiones al puerto 80 de la IP flotante lleguen al contenedor LXC. La aplicación solo debe ser accesible a través del proxy.

Comprueba que desde tu equipo accedes a la aplicación usando la IP flotante, y que **no** puedes acceder directamente al contenedor Docker.

## Preguntas

Responde con tus palabras y apoyándote en tus salidas:

1. ¿Qué es la MTU? ¿Por qué la MTU de nuestra red de OpenStack es 1442 y no 1500?
2. ¿Por qué un contenedor LXC o Docker no hereda la MTU de la instancia? ¿Qué interfaces intervienen en el camino de un paquete desde el contenedor hasta Internet?
3. ¿Qué síntomas produce una MTU mal configurada? ¿Por qué `ping` con paquetes pequeños funciona y `apt` (una transferencia grande) se queda colgado?
4. ¿Qué diferencias hay entre configurar la MTU en LXC y en Docker? ¿Qué es permanente y qué no?
5. ¿Por qué se publica el puerto de la aplicación solo en la dirección de `lxcbr0` y no en todas las interfaces? ¿Qué ventaja tiene poner un proxy inverso delante?
6. Describe el camino completo de una petición desde tu equipo hasta la aplicación, indicando por cada salto qué dirección y qué puerto tiene.

:::tip[Entrega]
1. La instancia creada: instrucciones con OSC, IP flotante y grupo de seguridad.
2. Las MTU de la instancia, la red de OpenStack, `docker0`, `lxcbr0` y los contenedores antes de arreglar nada, y la prueba con `ping -M do`.
3. La prueba del problema con `apt` en un contenedor LXC y en uno Docker (o la explicación de por qué no se manifiesta).
4. La configuración permanente de la MTU en LXC y en Docker, y la comprobación posterior.
5. El comando de Docker (o fichero) que despliega la aplicación, y la configuración del contenedor LXC (IP fija, arranque automático).
6. La configuración del proxy inverso y la regla de DNAT permanente.
7. Pruebas desde el exterior: acceso por la IP flotante y fallo al acceder directamente al contenedor Docker.
8. Las respuestas a las preguntas.
:::

## Vídeo de demostración

Además, graba un **vídeo de 2 a 4 minutos** con **narración en voz** donde demuestres el escenario funcionando.

:::tip[Qué debe mostrar el vídeo]
1. El problema de la MTU y cómo lo has resuelto: las MTU de las interfaces implicadas y el trabajo con `apt` en los contenedores antes y después.
2. El escenario en marcha: la aplicación en Docker, el contenedor LXC con el proxy inverso y el acceso desde el exterior por la IP flotante.
3. La explicación del camino de una petición, de tu equipo a la aplicación.
:::

Se valorará que la explicación hablada demuestre que entiendes el problema de la MTU, no solo que el escenario funcione. Sube el vídeo a YouTube (puede ser como **oculto** / **no listado**) y añade la URL en la incidencia de Redmine junto con el resto de la entrega.
