---
title: "openCOMPOSE: generador didáctico de compose.yaml y Dockerfile"
date: 2026-12-05
tags:
  - "Aplicación"
  - "Docker"
  - "Educación"
  - "Software Libre"
---

![ ](/pledin/assets/2026/12/opencompose.svg)

Os presento **openCOMPOSE**, una aplicación web que genera ficheros **`compose.yaml`** y **`Dockerfile`** desde un formulario y **explica cada campo mientras lo haces**. Comprueba los ficheros con las reglas oficiales de [Docker Compose](https://docs.docker.com/compose/), avisa de los errores y de las malas prácticas típicas, y trae ejemplos y recetas listos para clase. Está pensada para aprender Docker Compose (y Podman) construyendo, no copiando: a la izquierda el formulario, a la derecha el fichero generado en vivo con sus errores y avisos. También se puede abrir un `compose.yaml` o un `Dockerfile` que ya tengas y comprobar si es correcto.

La he desarrollado con **asistencia de inteligencia artificial**, que me ha permitido convertir en una herramienta completa una idea que llevaba tiempo rondándome para mis clases.

Sus funcionalidades principales:

* **Servicios, redes, volúmenes, secretos y configs** en pestañas propias, con las referencias cruzadas comprobadas: si algo se usa y no está declarado (o al revés), avisa y ofrece un botón para arreglarlo.
* **Variables y `.env`** como punto central, para entender la diferencia entre interpolación y `environment`, con una **vista del compose con las variables ya sustituidas**.
* **Qué se creará**: la previsión de contenedores, redes, volúmenes y orden de arranque, sin ejecutar Docker.
* **Un módulo Dockerfile** con todas las instrucciones, **multi-stage**, `.dockerignore` y un catálogo de avisos con ficha explicativa (`COPY . .` antes de instalar, ejecutar como root, secretos en `ARG`/`ENV`…). Se enlaza con Compose en los dos sentidos.
* **Recetas** por imagen (MariaDB, PostgreSQL, nginx, WordPress…), ejemplos completos de Compose y ejemplos de Dockerfile para Node.js, Python, Go, Java, PHP, Ruby, .NET y nginx.
* **Para Docker o Podman**: el YAML es el mismo, pero la ayuda, los avisos y las órdenes copiables se adaptan a cada uno.
* **Un tutorial** que explica cada pestaña, cada campo y cada aviso, y **ficheros auxiliares** (un `index.html`, un `nginx.conf`…) que viajan con el proyecto en un **zip**.

La web no guarda nada en el servidor: el formulario vive en el navegador de cada uno, así que se puede publicar para toda una clase sin más. También trae la orden `opencompose check` para comprobar ficheros desde la terminal. Se instala con `pipx` o se levanta con Docker. Es software libre con licencia GPL-3.0.

* [Repositorio de openCOMPOSE](https://git.josedomingo.org/josedom24/opencompose)
* [Acceso a la aplicación](https://opencompose.josedomingo.org)
* [Documentación](https://git.josedomingo.org/josedom24/opencompose/src/branch/main/docs/README.md)
