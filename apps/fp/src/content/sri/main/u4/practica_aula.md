---
title: "Práctica 4a: Servidor de correos en el aula"
---

En esta práctica montas un servidor de correos en el escenario de OpenStack del aula. Trabajarás con las máquinas de tu escenario: `correo` (`192.168.0.4`, el servidor de correo), `inferno` (el router, con la IP flotante), `mirage` (DNS), `nuke` (Rocky Linux) y `dust2` (Ubuntu). Como `correo` no tiene IP pública y la red del aula solo deja salir correo por el servidor `macaco.gonzalonazareno.org`, usaremos a `macaco` como *relay*.

Cada caso incluye lo que tienes que hacer y, en un recuadro, lo que tienes que entregar.

## Caso 1: Envío local, entre usuarios del mismo servidor

Crea la instancia **correo** igual que `mirage` (Debian 13, volumen de 10 GB y sabor `vol.normal`), conectada a `Red_DMZ` con la dirección `192.168.0.4`, que quedó reservada para ella. Usará un nuevo grupo de seguridad `sg_correo`, con SSH e ICMP desde `192.168.0.0/24` (el puerto 25 lo abrirás más adelante). Añade su registro a tu servidor DNS.

Instala y configura Postfix en **correo** como **Internet Site**. El nombre del sistema de correo será tu nombre de dominio `tunombre.gonzalonazareno.org`.

Instala el cliente `mail` (paquete `bsd-mailx`) y envía un correo desde un usuario del servidor a otro:

```
debian@correo:~$ mail usuario@localhost
Subject: Hola
Esto es una prueba
Cc: 
```

Para terminar el cuerpo del mensaje, escribe **CTRL+D** en una línea nueva. El usuario destinatario lo lee con el mismo programa, ejecutando `mail`. El buzón está en `/var/mail/usuario` y los correos leídos pasan a `~/mbox`.

Comprueba el log de Postfix:

```
sudo journalctl -u postfix
```

:::tip[¿Qué tienes que entregar?]
1. Muestra el log para asegurarte de que se ha enviado el correo.
2. Captura de pantalla donde se vea la lectura del correo.
:::

## Caso 2: Envío de correo a correos de internet

Desde `correo` no se puede enviar directamente al exterior: no tiene IP pública y en nuestra red solo envía correo el servidor `macaco.gonzalonazareno.org`. Hay que configurar Postfix para que lo use como *relay*. Para simplificarlo existe el nombre `mail.gonzalonazareno.org`, que es **otro nombre del propio servidor `macaco`** (en la red del aula lo resuelve a su dirección interna): `mail` y `macaco` son el mismo servidor. En `/etc/postfix/main.cf` de `correo`:

```
relayhost = mail.gonzalonazareno.org
```

No tienes que configurar SPF, DKIM ni DMARC: el administrador de `macaco` ya los ha configurado y es quien firma y envía el correo.

Con la utilidad `mail`, envía un correo a tu cuenta personal (gmail, hotmail…). El correo no llega directamente al destinatario final: lo entrega `macaco`. Comprueba en el log de `correo` que se ha pasado al relay, y en las cabeceras del correo recibido, qué servidores ha atravesado.

:::tip[¿Qué tienes que entregar?]
1. Muestra el log para asegurarte de que se ha enviado el correo.
2. Captura de pantalla donde se vea la lectura del correo en tu cuenta personal.
3. Indica en qué cabeceras se ven los servidores por los que ha pasado el correo.
:::

## Caso 3: Recepción de correos desde internet

Vamos a tener direcciones de la forma `usuario@tunombre.gonzalonazareno.org`, con el servidor de correo en `correo`. Para que llegue el correo desde Internet:

1. **El DNS ya apunta a `macaco`.** Todos los nombres de `.gonzalonazareno.org` que no tienen un registro de dirección apuntan a `5.196.224.198`, la IP de `macaco`, gracias al registro genérico `* IN CNAME macaco.gonzalonazareno.org.`. No hay que tocar el DNS de cdmon. Compruébalo con `dig loquesea.gonzalonazareno.org`.
2. **`macaco` hace relay hacia tu dominio.** Indícale al profesor tu dominio para que lo añada a `relay_domains` en `macaco`. `macaco` usa como DNS a **gorila**, el DNS del instituto, que tiene delegados nuestros subdominios hacia `mirage`, así que puede consultar tu registro MX.
3. **Registro MX en `mirage`.** En la vista externa será `inferno.tunombre.gonzalonazareno.org` y en las demás vistas, `correo.tunombre.gonzalonazareno.org`.
4. **El correo llega a `inferno` y se reenvía a `correo`.** Configura en `inferno` un DNAT del puerto 25/TCP hacia `192.168.0.4`. Si el cortafuegos de `inferno` filtra el reenvío, permite ese tráfico.
5. **Abre el puerto 25/TCP en el grupo de seguridad `sg_correo`.** El DNAT no basta: el cortafuegos de OpenStack bloquea todo lo que no esté permitido.

Con eso, el servidor ya puede recibir. Responde desde tu cuenta personal al correo que recibiste en el Caso 2 (o escribe a un usuario que exista en el servidor).

Más adelante, en la práctica del VPS, estudiaremos cómo luchar contra el spam; en `macaco` ya hay medidas configuradas.

:::tip[¿Qué tienes que entregar?]
1. Muestra el registro MX de tu dominio (en las vistas interna y externa), la regla DNAT de `inferno` y la regla del grupo de seguridad `sg_correo`.
2. Muestra el log donde se comprueba que el correo se ha recibido con éxito.
3. Captura de pantalla donde se vea la lectura del correo.
:::

## Caso 4: Servidores que solo necesitan enviar correo

En la mayoría de las ocasiones los servidores necesitan mandarnos correos de notificación, y las aplicaciones web también pueden enviar correo. En una red local suele haber **un único servidor de correo saliente** (`correo`), y por seguridad el puerto 25/tcp solo está abierto en él. El resto de servidores no son servidores de correo completos: reenvían todo a un *relay*.

Un servidor que solo envía puede hacerlo de tres maneras:

* **Servidor SMTP de la red local**: la aplicación apunta directamente a él (host y puerto). Suele aceptar los envíos por la IP del cliente (`mynetworks`).
* **Servidor SMTP externo**: igual, pero con **autenticación** y cifrado (puerto 587 con STARTTLS).
* **Postfix como *Satellite***: la aplicación usa `localhost` (o `/usr/sbin/sendmail`) y Postfix envía el correo con un `relayhost`. Es la opción adecuada cuando también envían correo `cron`, las alertas y los logs, que no se configuran con host y puerto.

Aquí usaremos la tercera, con `correo` como relay.

### 4.1 Simulación de cortafuegos

En las infraestructuras locales, normalmente sólo se permite enviar correos desde el servidor de correos "oficial". Para simular este comportamiento añade al cortafuegos de `inferno` estas reglas:

```
# Permitir SMTP solo desde 192.168.0.4 (tráfico que pasa por el router)
iptables -A FORWARD -p tcp --dport 25 -s 192.168.0.4 -j ACCEPT
iptables -A FORWARD -p tcp --dport 25 -d 192.168.0.4 -j ACCEPT
# Bloquear SMTP para todas las demás máquinas
iptables -A FORWARD -p tcp --dport 25 -j DROP

# Bloquear intentos de conexión al puerto 25 desde el propio router
iptables -A OUTPUT -p tcp --dport 25 -d 192.168.0.4 -j ACCEPT
iptables -A OUTPUT -p tcp --dport 25 -j DROP
```

Esto evita que cualquier máquina a excepción de nuestro servidor de correos pueda mandar correos.

### 4.2 Postfix como *Satellite* en los demás servidores

Muchos servicios mandan correos a usuarios del servidor, normalmente a `root`. Para que esto funcione instala `postfix` en `mirage`, `nuke` y `dust2`. En un *Satellite system* Postfix **no recibe correo desde la red** (solo escucha en `localhost`) y únicamente reenvía los mensajes al servidor central; lo que no puede enviar lo guarda en su cola, y la configuración del relay queda en un solo sitio.

* En `mirage` (Debian) y en `dust2` (Ubuntu), durante la instalación escoge la opción **Satellite system**. El nombre del sistema de correo será **el nombre del equipo**: así distingues el origen de cada correo y, como no recibe correo, no hace falta configurar nada más para que lleguen.
* El asistente te preguntará por el *relay*: `relayhost = correo.tunombre.gonzalonazareno.org`.
* En `nuke` (Rocky Linux) no hay asistente: instala `postfix` y `s-nail` (comando `mail`) con `dnf` y configura a mano en `/etc/postfix/main.cf`:

  ```
  relayhost = correo.tunombre.gonzalonazareno.org
  mydestination =
  myorigin = nuke.tunombre.gonzalonazareno.org
  ```

  Por defecto Postfix ya escucha solo en `localhost` (`inet_interfaces = localhost`). Arranca el servicio con `sudo systemctl enable --now postfix`.
* **En `correo` debes dar permiso a esas redes**: añade en `mynetworks` `192.168.0.0/24` y `172.16.0.0/16`.

:::caution[Un relay sin permisos rechaza el correo]
Si la red del cliente no está en `mynetworks`, el correo queda en la cola del cliente con el error `Relay access denied` (código `4.7.1`). Un correo **para un usuario local** de `correo` sí se acepta desde cualquier red, así que esa prueba no sirve para comprobar el permiso: pruébalo con un destinatario externo.
:::

:::tip[¿Qué tienes que entregar?]
1. La configuración del cortafuegos en `inferno` donde se vea que solo puede mandar correos nuestro servidor de correos «oficial».
2. Desde `mirage`, `nuke` y `dust2`, con la utilidad `mail`, manda un correo al exterior.
3. Captura de pantalla donde se vea que has recibido los correos desde `mirage.tunombre.gonzalonazareno.org`, `nuke.tunombre.gonzalonazareno.org` y `dust2.tunombre.gonzalonazareno.org`.
:::

### 4.3 Envío de correos de notificación

En el servidor de correos con el que estamos trabajando y has instalado el nuevo servidor de correos vamos a instalar un servicio que comprueba las actualizaciones y nos manda un correo avisando de los paquetes que tenemos que actualizar. Este servicio se llama `apticron`. Veamos algunas cosas:

* Instala el servicio `apticron`.
* Este programa por defecto manda correos al usuario `root`.
* Este correo crea una tarea cron definida en `/etc/cron.d/apticron`. Todos los días a una determinada hora te manda un correo con las actualizaciones de paquetes que tienes que hacer.
* Si no quieres esperar a que se ejecuta la tarea del cron, puedes ejecutar el servicio manualmente `sudo apticron`.

#### Si apticron no envía correo

Si tienes los paquetes actualizados `apticron` no envía correos. Para simular el envío de correo a `root` vamos a usar el cron. Edita el cron con `sudo crontab -e` y pon lo siguiente:

```
MAILTO="root@localhost"
* * * * * echo "Message from cron"
```

:::tip[¿Qué tienes que entregar?]
1. Ejecuta el servicio manualmente y entrega la captura de pantalla donde se comprueba que el usuario `root` ha recibido el correo.
:::	

#### Redirecciones

Hasta ahora todo funciona muy bien, sin embargo el administrador del servidor debe entrar en el servidor y comprobar manualmente si tiene correo el usuario `root`. Estaría muy bien que ese correo lo recibieramos en una dirección de correo externa. Para ello vamos a usar las **redirecciones**.

Una **redirección** se utiliza para enviar el correo que llegue a un usuario a una cuenta de correo exterior. Para usuarios reales las redirecciones se definen en el fichero `~/.forward` y el formato de este fichero es simplemente un listado de cuentas de correo a las que se quiere redirigir el correo.

Crea un fichero `.forward` en el home del usuario `root` con tu dirección de correo electrónico y comprueba que ahora los correos que recibe el usuario `root` te llegan a tu correo.

:::tip[¿Qué tienes que entregar?]
1. Ejecuta de nuevo el servicio `apticron` y comprueba que has recibido el correo en la dirección que has indicado.
:::	

### 4.4 Envío de correos desde una aplicación

Tenemos que tener en cuenta que muchas aplicaciones que instalamos en nuestros servidores pueden enviar correos:

* CMS que mandan notificaciones, por ejemplo para recuperar las contraseñas.
* Sistemas de monitorización que mandan correos de alarmas.
* Script de administración que hacen comprobaciones y mandan correos de notificación.

En este ejercicio vamos a instalar dos aplicaciones:

#### Aplicación para analizar los logs

El siguiente script en python comprueba los logs del sistema las últimas 24 horas y mandan un resumen de los logs cuyo nivel de error es de 0 a 4, es decir los errores críticos. Si ejecutamos este script con un cron diario en todos los servidores de nuestra instalación recibiremos un correo diario con los logs de errores del último día.

El script es el siguiente:

```python
import smtplib
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from email.mime.base import MIMEBase
from email import encoders
import subprocess
import os

# Variables
TO_EMAIL = ""
FROM_EMAIL = ""
SUBJECT = "Nombre del servidor - Reporte de Logs de las últimas 24 horas"
LOG_FILE = "/tmp/log_report.log"
LOG_FILE_UTF8 = "/tmp/log_report_utf8.log"

# Filtrar los logs de las últimas 24 horas con prioridad entre 0-4
subprocess.run(["journalctl", "--since", "24 hours ago", "-p", "0..4"], stdout=open(LOG_FILE, 'w'))

# Leer el contenido del archivo de log
with open(LOG_FILE, 'r') as file:
    log_content = file.read()

# Configurar el correo
msg = MIMEMultipart()
msg['From'] = FROM_EMAIL
msg['To'] = TO_EMAIL
msg['Subject'] = SUBJECT

# Cuerpo del mensaje con el contenido del log
body = f"Adjunto se encuentra el reporte de logs de las últimas 24 horas:\n\n{log_content}"
msg.attach(MIMEText(body, 'plain'))

# Enviar el correo usando Postfix
try:
    server = smtplib.SMTP('localhost')  # Usar el servidor de correo local (Postfix)
    server.send_message(msg)
    print("Correo enviado correctamente")
except Exception as e:
    print(f"Error al enviar el correo: {e}")
finally:
    server.quit()

# Eliminar el archivo de log temporal
os.remove(LOG_FILE)
```

Tienes que configurar las variables `TO_EMAIL` y `FROM_EMAIL`. Además , pon el nombre del servidor en la variable `SUBJECT`.

A continuación, crea la siguiente tarea en el cron del `root`:

```
crontab -e
...
0 14 * * * /usr/bin/python3 /root/log_report.py > /dev/null 2>&1
```

Y todos los días a las 14:00 recibirás un correo con la monitorización de los servidores.


:::tip[¿Qué tienes que entregar?]
1. Muestra la tarea cron que has realizado.
2. Captura de pantalla de los correos que has recibido de los distintos servidores.
:::	
