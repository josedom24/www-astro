---
title: "Optativa 3.1: DNSSEC en tu dominio personal"
---

En la [presentación de DNSSEC](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/sri/dnssec.pdf) hemos visto cómo DNSSEC permite **autenticar** las respuestas DNS: el cliente puede comprobar que una respuesta viene de quien tiene autoridad sobre la zona y que nadie la ha modificado por el camino. En esta práctica vas a activar DNSSEC en tu **dominio personal** y a comprobar que funciona.

Esta práctica es **optativa**: solo puede mejorar tu nota, nunca perjudicarla.

## Investigación

El DNS de tu dominio personal lo gestiona el mismo proveedor en el que lo registraste. Antes de tocar nada, investiga en su panel de control y en su documentación:

* Si permite activar DNSSEC para tu dominio. **Si tu proveedor no lo permite, no puedes hacer esta práctica.**
* Qué hace exactamente el proveedor cuando lo activas: quién genera las claves, quién firma la zona y quién publica el registro `DS` en la zona padre (`.es`, `.org`, `.com`…).
* Qué algoritmo de firma usa y si genera una o dos claves.

## Activación y comprobación

* Activa DNSSEC desde el panel de control de tu proveedor.
* La activación no es inmediata: la zona padre tiene que publicar el registro `DS` y las cachés tienen que caducar. Espera el tiempo necesario antes de dar por buena la comprobación.
* Comprueba que tu zona está firmada y que la **cadena de confianza** está completa desde la raíz hasta tu dominio. Las consultas que hagas y cómo interpretar sus salidas forman parte de la práctica. Usa estas herramientas:
    * **`dig`**, para mostrar los registros DNSSEC de tu zona y de la zona padre: las firmas, las claves y el registro `DS`. El `DS` lo puedes pedir a tu resolvedor (`dig DS tudominio`) o directamente a un servidor de la zona padre (averigua cuál es con `dig NS <tld> +short`).
    * **`delv`**, para mostrar que las respuestas de tu dominio se validan.
    * Un **analizador web**, por ejemplo [DNSViz](https://dnsviz.net/), que dibuja la cadena de confianza completa de tu dominio.

:::note[La herramienta `delv`]
`delv` viene en el mismo paquete que `dig` (`bind9-dnsutils` en Debian) y se usa igual que él, pero hay una diferencia importante:

* Con **`dig`**, la bandera `ad` de la respuesta solo indica que el **resolvedor** dice haberla validado: te fías de él y del camino entre él y tu equipo.
* **`delv`** pide al resolvedor la respuesta con sus firmas y las claves necesarias, y **hace la validación en tu equipo**, recorriendo la cadena de confianza desde la raíz, cuya clave lleva incluida.

La primera línea de su salida indica el resultado: `; fully validated` (validada), `; unsigned answer` (la zona no está firmada), `; negative response, fully validated` (el nombre no existe y está demostrado) o `resolution failed` (la validación ha fallado). Con la opción `+vtrace` muestra paso a paso qué clave valida cada firma.
:::

## Preguntas

Responde con tus palabras y apoyándote en las salidas de **tu** dominio:

1. ¿Qué ha cambiado en tu zona al activar DNSSEC? ¿Qué registros nuevos aparecen y para qué sirve cada uno?
2. ¿Cuántas claves tiene tu zona? ¿Qué papel cumple cada una (KSK, ZSK o CSK)? ¿Cómo lo has averiguado?
3. ¿Dónde está publicado el registro `DS` de tu dominio y quién lo firma? ¿Cómo has comprobado que corresponde a la clave de tu zona?
4. Describe la cadena de confianza de tu dominio, desde la raíz hasta uno de tus registros: qué firma a qué en cada eslabón.
5. ¿Cómo sabe un cliente que la respuesta que ha recibido está validada? ¿Quién hace esa validación: tu equipo, el resolvedor o el servidor con autoridad?
6. Si preguntas por un nombre que no existe en tu dominio, ¿cómo se demuestra que de verdad no existe? ¿Qué mecanismo usa tu proveedor?
7. ¿Qué pasaría si alguien falsificara una respuesta de tu dominio y se la entregara a un resolvedor que valida? ¿Y si se la entregara a uno que no valida?
8. ¿Qué protege DNSSEC y qué **no** protege? ¿Cifra las consultas? ¿Qué pasa con un cliente cuyo resolvedor no valida, o que se fía de la bandera `ad` de un resolvedor?

:::tip[Entrega]
1. Capturas del panel de control de tu proveedor con DNSSEC activado.
2. Las salidas de `dig` con los registros DNSSEC de tu zona y el `DS` publicado en la zona padre.
3. Las salidas de `delv` que demuestran que las respuestas de tu dominio se validan, tanto para un nombre que existe como para uno que no.
4. Captura del resultado del analizador web sobre tu dominio.
5. Las respuestas a las preguntas.
:::

## Vídeo de demostración

Además, graba un **vídeo de 2 a 4 minutos** con **narración en voz** donde demuestres que DNSSEC está activo en tu dominio.

:::tip[Qué debe mostrar el vídeo]
1. Las consultas con `dig` que muestran que tu zona está firmada y con `delv` que muestran que las respuestas se validan.
2. La explicación de cada salida: qué registros aparecen, qué significan y cómo se enlazan entre sí hasta formar la cadena de confianza.
:::

Se valorará que la explicación hablada demuestre que entiendes lo que muestran las salidas, no solo que DNSSEC esté activo. Sube el vídeo a YouTube (puede ser como **oculto** / **no listado**) y añade la URL en la incidencia de Redmine junto con el resto de la entrega.
