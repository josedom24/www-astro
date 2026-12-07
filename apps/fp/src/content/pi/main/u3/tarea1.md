---
title: "Tarea 1: Escenario en OpenStack con Heat y OpenTofu"
---

En esta tarea vas a crear **el mismo escenario en OpenStack con dos herramientas**: primero con Heat y después con OpenTofu. Así podrás compararlas con lo que veas, no con lo que te cuenten. En la tarea siguiente usarás ese escenario para configurarlo con Ansible.

Trabajamos con el repositorio [openstack_ic](https://github.com/josedom24/openstack_ic), en el **ejemplo 3** (`heat/ejemplo3` y `opentofu/ejemplo3`). Si quieres, haz un *fork*.

## El escenario

El ejemplo 3 crea:

* Una red `asir-net` con la subred `192.168.10.0/24`, con DHCP y el DNS `8.8.8.8`.
* Un router `asir-router`, conectado a la red externa y a la subred.
* Un grupo de seguridad `ssh-sg` que permite SSH e ICMP.
* Dos instancias, `maquina-1` y `maquina-2`, cada una con su puerto en la red. Solo `maquina-1` tiene **IP flotante**.

Antes de empezar:

* Necesitas un **par de claves** ya subido a OpenStack, y conocer el nombre de la imagen, el sabor y la red externa de tu proyecto.
* Carga las credenciales, con el `openrc` o con `clouds.yaml` (en OpenTofu, añade `cloud = "nombre"` en `provider.tf` si usas `clouds.yaml`).
* Los dos escenarios usan los mismos nombres: **elimina el de Heat antes de crear el de OpenTofu**.

## Parte 1: con Heat

Lee antes la página [Orquestación con Heat en OpenStack](heat/). Nos situamos en `heat/ejemplo3`:

* `template.yaml`: la plantilla, con los parámetros `image`, `flavor`, `key_name` y `public_network`. Fíjate en cómo se relacionan los recursos con `get_resource` y en el `depends_on` de la asociación de la IP flotante.
* `env`: los valores de los parámetros. **Modifícalo con los de tu proyecto**.

Crea la pila con `openstack stack create -t template.yaml -e env nombre_pila`.

## Parte 2: con OpenTofu

Nos situamos en `opentofu/ejemplo3`. Se organiza como los ejemplos de libvirt: `provider.tf`, `variables.tf`, `main.tf` y `outputs.tf`. Crea un fichero `terraform.tfvars` con los valores de tu proyecto (no se sube al repositorio, porque es local):

```hcl
image          = "<nombre de la imagen>"
flavor         = "<sabor>"
key_name       = "<tu par de claves>"
public_network = "<red externa>"
```

Recuerda que el provider `openstack` usa **`data`** para leer la red externa (que ya existe) y **`resource`** para crear todo lo demás. Estudia cómo se corresponde cada recurso de `main.tf` con un recurso de la plantilla de Heat.

## Modificación

Haz que se pueda **elegir la imagen de la segunda instancia**: añade un parámetro (Heat) y una variable (OpenTofu) para que `maquina-2` use una imagen distinta de `maquina-1`.

:::tip[¿Qué tienes que entregar?]
1. **Heat.** Crea la pila y entrega la salida de `openstack stack resource list` y de las salidas de la pila, y una captura de la **Topología** de la pila en Horizon.
2. **Acceso.** Accede por SSH a `maquina-1` con su IP flotante y desde ella a `maquina-2` con su IP interna. Entrega la salida de los dos accesos y de un `ping` entre las dos máquinas. Elimina la pila y comprueba que no queda ningún recurso.
3. **OpenTofu.** Crea el escenario con `tofu apply` y entrega la salida del `output` y la salida de `tofu state list`. **No lo elimines: lo usarás en la tarea 2.**
4. **Modificación.** Los ficheros modificados en Heat y en OpenTofu, y la comprobación de que `maquina-2` se ha creado con la imagen elegida. En OpenTofu, entrega el `tofu plan` que ves **antes** de aplicar el cambio sobre un escenario ya creado: ¿qué símbolo aparece junto a `maquina-2` y qué significa?
5. **¿Tiene `maquina-2` salida a Internet?** No tiene IP flotante. Comprueba si puede alcanzar Internet y **explica el resultado con los recursos del escenario**: qué recurso lo permite o lo impide.
6. **Un cambio a mano.** Con el escenario de OpenTofu creado, elimina `maquina-2` desde Horizon y ejecuta `tofu plan`. **Explica qué propone OpenTofu y cómo sabe lo que ha pasado.** Haz lo mismo con una pila de Heat (créala de nuevo, ya que la habías eliminado) usando `openstack stack check`, y explica en qué se parece y en qué se diferencia. Al terminar, **vuelve a crear `maquina-2` con `tofu apply`** y elimina la pila de Heat: el escenario de OpenTofu tiene que quedar completo para la tarea 2.
7. **Dos herramientas, una comparación.** Con lo que has hecho en la tarea, **explica tres diferencias** entre Heat y OpenTofu y en qué situación elegirías cada una.
:::
