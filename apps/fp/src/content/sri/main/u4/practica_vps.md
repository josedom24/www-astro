---
title: "Práctica 4b: Servidor de correos en el VPS"
---

En esta práctica instalas un servidor de correos completo en tu VPS, con tu dominio propio, para que pueda enviar y recibir correo de internet y para que los usuarios lo usen desde un cliente de correo. El nombre del servidor será `nombre_vps.tudominio.algo`; es el nombre que aparecerá en el registro MX.

Cada caso incluye lo que tienes que hacer y, en un recuadro, lo que tienes que entregar. La teoría de cada técnica está en la [presentación de la unidad](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/sri/correo.pdf).

## Caso 1: Instalación y requisitos

Instala Postfix en el VPS como **Internet Site**. El nombre del sistema de correo (`/etc/mailname`) será tu dominio. Comprueba el envío y la lectura local con `mail`, como en la práctica del aula.

Para que otros servidores acepten nuestro correo, el VPS debe cumplir estos requisitos:

* Tener una **IP pública** y un **nombre de host completo (FQDN)**, por ejemplo `mail.midominio.com`, con un **registro A** que apunte a esa IP.
* Tener configurado el **registro PTR (DNS inverso)** de la IP, que debe apuntar al FQDN del servidor. **No se configura en el DNS de tu dominio, sino en el panel del proveedor del VPS**, porque el DNS inverso depende del propietario de la IP. Sin PTR, servidores como Gmail rechazan el correo (error `5.7.25`).
* Que el **puerto 25/tcp** no esté bloqueado por el proveedor del VPS.
* Que la **IP tenga buena reputación**: no debe estar en listas negras. Puedes comprobarlo en [dnsbl.info](https://www.dnsbl.info/dnsbl-database-check.php), [MXToolbox](http://mxtoolbox.com/blacklists.aspx) o [Spamhaus](http://www.spamhaus.org/sbl/index.lasso).

:::tip[¿Qué tienes que entregar?]
1. Consultas con `dig` que muestren el registro A de tu servidor y su PTR (`dig -x IP`), de modo que se vea que coinciden.
2. Una comprobación de que el puerto 25 del VPS está accesible desde fuera (por ejemplo, `nc -vz IP 25` desde otra máquina).
3. Captura de la comprobación de tu IP en una lista de listas negras.
:::

## Caso 2: Envío de correo a correos de internet

Con la configuración básica, técnicamente ya podríamos enviar al exterior sin relay, pero eso **no garantiza que nos acepten el correo**. Desde 2024 proveedores como Google y Yahoo exigen **SPF, DKIM y DMARC**.

Es recomendable además que el dominio tenga un **registro MX** que apunte al servidor de correo.

### SPF

**SPF** indica, con un registro TXT en el DNS, qué servidores pueden enviar correo en nombre del dominio. Un ejemplo para un dominio cuyo servidor tiene la IP `X.X.X.X`:

```
midominio.algo. 600 IN TXT "v=spf1 a mx ip4:X.X.X.X/32 -all"
```

El final indica qué hacer con los correos que no cumplen: `-all` los rechaza, `~all` los acepta marcándolos como sospechosos.

### DKIM

**DKIM** firma los mensajes salientes con una clave privada; la clave pública se publica en el DNS para que el receptor compruebe la firma. Usamos **OpenDKIM**:

```
apt install opendkim opendkim-tools
sudo -u opendkim opendkim-genkey -D /etc/dkimkeys -d midominio.algo -s miclave
```

Se crean `miclave.private` (clave privada) y `miclave.txt` (clave pública para el DNS). En `/etc/opendkim.conf` **sustituye** la línea `Socket` que trae el fichero y añade el resto:

```
Mode                    sv
Domain                  midominio.algo
KeyFile                 /etc/dkimkeys/miclave.private
Selector                miclave
Socket                  inet:8892@localhost
```

`Mode sv` firma el correo saliente y verifica el entrante. Para integrarlo con Postfix, añade a `/etc/postfix/main.cf`:

```
milter_protocol = 2
milter_default_action = accept
smtpd_milters = inet:localhost:8892
non_smtpd_milters = $smtpd_milters
```

Reinicia `opendkim` y `postfix`. Publica la clave pública con un registro TXT de nombre `miclave._domainkey.midominio.algo` cuyo valor es el contenido de `miclave.txt` desde `v=DKIM1` hasta el final, **en una sola línea y sin comillas**. Compruébalo en [DKIM Record Lookup](https://mxtoolbox.com/dkim.aspx).

### DMARC

**DMARC** indica qué debe hacer el receptor si fallan SPF y DKIM. Se publica con un registro TXT en `_dmarc`:

```
_dmarc.midominio.algo. 3600 IN TXT "v=DMARC1; p=quarantine; adkim=r; aspf=r; rua=mailto:correo@midominio.algo"
```

`p` (obligatorio) es la política (`none`, `quarantine` o `reject`); `adkim` y `aspf` indican la alineación (relajada `r` o estricta `s`); `rua` es la dirección a la que se envían informes. Verifícalo en [DMARC Check Tool](https://mxtoolbox.com/dmarc.aspx).

### La cola de correo

Si Postfix no puede entregar un mensaje, lo guarda en la **cola** y lo reintenta durante un tiempo. Es lo primero que hay que mirar cuando un correo no llega:

| Orden | Para qué sirve |
|-------|----------------|
| `mailq` (o `postqueue -p`) | Ver los mensajes en cola y el motivo |
| `postqueue -f` | Forzar el reintento de todos |
| `postsuper -d ID` | Eliminar un mensaje (pérdida definitiva) |
| `postsuper -d ALL deferred` | Eliminar los mensajes diferidos |

:::tip[¿Qué tienes que entregar?]
1. Consulta con `dig` que muestre tu registro SPF.
2. Envía un correo a la dirección que te indica [Learn and Test DMARC](https://www.learndmarc.com/) y entrega la captura donde SPF, DKIM y DMARC aparecen en **PASS**.
3. Envía un correo a tu cuenta personal: muestra el log del envío, una captura de que ha llegado y las cabeceras donde se ve que el receptor ha comprobado SPF, DKIM y DMARC.
:::

## Caso 3: Recepción de correo y lucha contra el spam

Para recibir correo desde internet, tu dominio debe tener un **registro MX** que apunte a `nombre_vps.tudominio.algo`, con su registro A, y el puerto 25 debe estar abierto (también en el cortafuegos del VPS).

Además, nuestro servidor debe defenderse de los correos no deseados. La **verificación DKIM** ya la hace OpenDKIM (`Mode sv`). Falta comprobar el **SPF** de los correos que recibimos:

```
apt install postfix-policyd-spf-python
```

Añade al final de `/etc/postfix/master.cf`:

```
policyd-spf  unix  -       n       n       -       0       spawn user=policyd-spf argv=/usr/bin/policyd-spf
```

Y en `/etc/postfix/main.cf` indica que se use en las restricciones del destinatario (el orden importa: primero lo que se permite y se rechaza, y al final la consulta SPF):

```
policyd-spf_time_limit = 3600
smtpd_recipient_restrictions =
    permit_mynetworks,
    permit_sasl_authenticated,
    reject_unauth_destination,
    check_policy_service unix:private/policyd-spf
```

Recarga Postfix. Al recibir un correo verás en el log una línea de `policyd-spf` con el resultado (`Pass`, `Softfail`, `Fail`…) y la cabecera `Received-SPF` en el mensaje:

```
policyd-spf[...]: prepend Received-SPF: Pass (mailfrom) identity=mailfrom; client-ip=X.X.X.X; ...
```

Existen otras técnicas complementarias que no configuraremos: las **restricciones SMTP** de Postfix (`smtpd_helo_restrictions`, `smtpd_client_restrictions`…) y las **listas grises** (*greylisting*), que rechazan temporalmente el primer intento de un servidor desconocido. La verificación DMARC en recepción (OpenDMARC) tampoco es necesaria en esta práctica.

:::tip[¿Qué tienes que entregar?]
1. Muestra con `dig` el registro MX de tu dominio.
2. Envía un correo desde el exterior (gmail, hotmail…) a un usuario de tu servidor. Muestra el log de la recepción y cómo lo has leído.
3. Muestra el log donde se vea que se comprueba el SPF del correo recibido y la cabecera `Received-SPF` del mensaje.
:::

## Caso 4: Lectura del correo desde un cliente (IMAP)

Hasta ahora leíamos el correo en el servidor con `mail`. Para usar un cliente (Thunderbird, Evolution…) instalamos un servidor **IMAP**, que permite acceder al correo desde varios dispositivos manteniendo las carpetas y el estado de los mensajes. Usamos **Dovecot**, mientras que Postfix sigue recibiendo y entregando.

### Buzones Maildir

Con IMAP es recomendable guardar el correo en formato **Maildir** (un fichero por mensaje, sin problemas de bloqueo). En Postfix:

```
home_mailbox = Maildir/
mailbox_command =
```

Los correos se guardan en `~/Maildir`. Desde este momento **no podrás leerlos con `mail`**, que solo entiende buzones *mbox*.

### Dovecot

```
apt install dovecot-imapd
```

En Debian 13 viene Dovecot 2.4, cuya configuración por defecto sigue buscando el buzón en `/var/mail` y **falla con Maildir** si no lo indicas. Crea el fichero `/etc/dovecot/local.conf` (lo carga al final de la configuración):

```
mail_driver = maildir
mail_path = ~/Maildir
mail_inbox_path = ~/Maildir
```

Reinicia con `systemctl restart dovecot`. Con la configuración por defecto se ofrecen los puertos 143 (IMAP) y 993 (IMAPS).

### Cifrado

El acceso IMAP requiere autenticación (usuarios del sistema) y debe ir **cifrado**. Crea con Let's Encrypt un certificado para el nombre de tu servidor (por ejemplo `mail.tudominio.es`) e indícalo en `local.conf`:

```
ssl_server_cert_file = /etc/letsencrypt/live/mail.tudominio.es/fullchain.pem
ssl_server_key_file = /etc/letsencrypt/live/mail.tudominio.es/privkey.pem
```

Hay dos formas de cifrar, y puedes ofrecer una o las dos:

* **IMAPS** (**recomendado**, RFC 8314): TLS desde el inicio, puerto **993/tcp**.
* **IMAP + STARTTLS**: puerto **143/tcp**, que se convierte en una conexión cifrada.

Elige una y deja la otra cerrada en el cortafuegos si no la usas. En el cliente configura el servidor con el nombre del certificado (`mail.tudominio.es`), para que no dé errores de verificación.

### Cliente web

Instala un cliente **webmail** que use IMAP (puedes usar docker). Algunas opciones: Roundcube, SnappyMail o SOGo.

:::tip[¿Qué tienes que entregar?]
1. Indica qué método usas para recibir el correo de forma autenticada y cifrada (IMAPS o STARTTLS) y muestra la configuración de Dovecot.
2. Muestra la configuración de un cliente de correo (Evolution, Thunderbird…) y cómo lees un correo enviado a tu usuario.
3. Muestra cómo has instalado el webmail y haz una prueba de recepción con él.
:::

## Caso 5: Envío de correo desde un cliente

El puerto **25/tcp** es solo para la comunicación entre servidores. Los clientes envían por el servicio de **submission**, donde Postfix actúa como *Mail Submission Agent* (MSA): autentica al usuario y entrega el correo.

**No uses `mynetworks` para permitir enviar a los clientes** de internet: convertirías el servidor en un *open relay* y acabaría en las listas negras. El control se hace con **autenticación SMTP (SMTP AUTH)**, no con la IP.

Hay dos formas de ofrecerlo, las dos con autenticación y cifrado:

* **SMTPS** (*submissions*, **recomendado**): TLS desde el inicio, puerto **465/tcp**.
* **ESMTP + STARTTLS** (*submission*): puerto **587/tcp**, plenamente válido y soportado por todos los clientes.

### Autenticación con Dovecot (SASL)

Postfix no comprueba las contraseñas: se lo pregunta a Dovecot mediante **SASL**, así que la misma cuenta sirve para leer y para enviar. En `/etc/dovecot/local.conf` añade un socket para Postfix:

```
service auth {
  unix_listener /var/spool/postfix/private/auth {
    mode = 0660
    user = postfix
    group = postfix
  }
}
```

En `/etc/postfix/main.cf`:

```
smtpd_sasl_type = dovecot
smtpd_sasl_path = private/auth
smtpd_tls_cert_file = /etc/letsencrypt/live/mail.tudominio.es/fullchain.pem
smtpd_tls_key_file = /etc/letsencrypt/live/mail.tudominio.es/privkey.pem
```

### Activar el servicio en `master.cf`

Descomenta o añade en `/etc/postfix/master.cf` el servicio que elijas:

```
# SMTPS (465): TLS desde el inicio
submissions inet n       -       y       -       -       smtpd
  -o syslog_name=postfix/submissions
  -o smtpd_tls_wrappermode=yes
  -o smtpd_sasl_auth_enable=yes
  -o smtpd_relay_restrictions=permit_sasl_authenticated,reject

# Submission (587): STARTTLS obligatorio
submission inet n       -       y       -       -       smtpd
  -o syslog_name=postfix/submission
  -o smtpd_tls_security_level=encrypt
  -o smtpd_sasl_auth_enable=yes
  -o smtpd_relay_restrictions=permit_sasl_authenticated,reject
```

Reinicia Postfix, abre el puerto en el cortafuegos y configura el cliente de correo con ese puerto, tu usuario y su contraseña. Comprueba también que desde fuera **no** puedes enviar sin autenticarte a un destinatario que no sea de tu dominio (debe responder `Relay access denied`).

### Prueba de calidad

La web [mail-tester](https://www.mail-tester.com/) puntúa el correo que le envías (SPF, DKIM, DMARC, reputación…). Mándale un correo desde tu cliente y revisa los fallos.

:::tip[¿Qué tienes que entregar?]
1. Indica qué método usas para enviar de forma autenticada y cifrada (SMTPS o STARTTLS) y detalla la configuración de Dovecot y de Postfix.
2. Muestra la configuración del cliente de correo y cómo envías un correo con él. Muestra el log donde aparece `sasl_username=` con tu usuario.
3. Prueba de envío con el webmail.
4. Captura de la puntuación de mail-tester.
:::

## Caso 6: Servicios que envían correo desde el VPS

Con el servidor ya en marcha, los servicios y scripts de tu VPS pueden usarlo para enviarte avisos (con Postfix en `localhost`, como en la práctica del aula).

### Aplicación check_ssl_expiry

El script lo encontramos en el repositorio [check_ssl_expiry](https://github.com/josedom24/check_ssl_expiry), es un Script Bash que comprueba los días restantes de los certificados de las páginas web listadas en un archivo y envía un correo si faltan 60, 30, 15 o menos de 7 días para su expiración. **Este script lo ejecutas en un solo servidor**.

:::tip[¿Qué tienes que entregar?]
1. Muestra la tarea cron que has realizado.
2. Captura de pantalla el correo que has recibido indicando las urls de tus páginas web en la vps. Si es necesario modifica la variable `THRESHOLDS` para ajustar los periodos.
:::	

## Caso 7: Sistema antispam

En la presentación vimos que, además de comprobar SPF y DKIM, un servidor de correo puede **puntuar cada mensaje** con un sistema antispam que se integra con Postfix como *milter*, en nuestro caso **Rspamd**, un sistema moderno y ligero que se integra con Postfix como *milter*. Instálalo y configúralo en tu VPS. **En esta práctica no tienes una guía paso a paso: tienes que buscar la información** en la documentación de Rspamd.

Rspamd también comprueba por su cuenta SPF, DKIM y DMARC, así que parte de lo que configuraste en el Caso 3 se solapa con él. Fíjate en cómo aparecen esos resultados en sus cabeceras.

Debes conseguir lo siguiente:

* Que Postfix pase los correos recibidos por Rspamd, y que este los analice y añada sus cabeceras (por ejemplo, `X-Spamd-Result`).
* Que los correos considerados **spam** no se rechacen ni se mezclen con el resto, sino que se entreguen en la carpeta **Spam** (`Junk`) del buzón del usuario, de forma que se vean desde el cliente de correo y desde el webmail. Pista: Dovecot puede mover los mensajes según una cabecera con **Sieve**.

Para probarlo no hace falta buscar spam real: existe un estándar, el test **GTUBE** (*Generic Test for Unsolicited Bulk Email*), una cadena que los antispam reconocen siempre como spam. Envía a un usuario de tu servidor un correo cuyo cuerpo sea exactamente esta línea:

```
XJS*C4JDBQADN1.NSBN3*2IDNEN*GTUBE-STANDARD-ANTI-UBE-TEST-EMAIL*C.34X
```

Por ejemplo, desde el servidor:

```
echo 'XJS*C4JDBQADN1.NSBN3*2IDNEN*GTUBE-STANDARD-ANTI-UBE-TEST-EMAIL*C.34X' | mail -s "Prueba GTUBE" usuario@midominio.algo
```

Comprueba también que un correo normal sigue llegando a la bandeja de entrada.

:::note[¿Y el antivirus?]
No instalaremos un antivirus (por ejemplo ClamAV): consume mucha memoria y nuestros VPS tienen pocos recursos.
:::

:::tip[¿Qué tienes que entregar?]
1. Explica cómo has integrado Rspamd con Postfix. Muestra los cambios en la configuración de Postfix, de Rspamd y de Dovecot.
2. Envía el correo de prueba GTUBE y muestra el log donde se ve que se ha detectado como spam, sus cabeceras con la puntuación y una captura de que está en la carpeta de spam, desde el cliente de correo o el webmail.
3. Muestra que un correo normal llega a la bandeja de entrada.
:::
