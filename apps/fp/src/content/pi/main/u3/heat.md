---
title: "Orquestación con Heat en OpenStack"
---

**Heat** es el servicio de orquestación de OpenStack: nos permite crear de forma automática un escenario (instancias, volúmenes, redes, routers…) a partir de un fichero de texto. Es el equivalente, dentro de OpenStack, a lo que ya hacemos con OpenTofu.

## Conceptos

* **Plantilla (*template*)**: fichero YAML donde se describe el escenario. El formato se llama **HOT** (*Heat Orchestration Template*).
* **Pila (*stack*)**: el conjunto de recursos que Heat crea a partir de una plantilla. Se crea, se actualiza y se elimina **como un todo**.
* **Parámetros**: los datos que se piden al crear la pila (imagen, sabor, par de claves…). Se pueden dar en la línea de comandos o en un fichero de entorno.
* **Salidas (*outputs*)**: la información que la pila nos devuelve cuando termina (por ejemplo, la IP flotante).

A diferencia de OpenTofu, **el estado de la pila lo guarda OpenStack**: no hay ningún fichero de estado en tu equipo.

## Estructura de una plantilla

Una plantilla tiene cuatro secciones:

```yaml
heat_template_version: 2018-08-31

parameters:          # lo que se pide al crear la pila
  image:
    type: string

resources:           # los recursos que se crean
  vm1:
    type: OS::Nova::Server
    properties:
      image: { get_param: image }
      networks:
        - port: { get_resource: port_vm1 }

outputs:             # lo que se muestra al terminar
  vm1_fixed_ip:
    value: { get_attr: [port_vm1, fixed_ips, 0, ip_address] }
```

Las referencias se hacen con tres funciones:

* **`get_param`**: el valor de un parámetro.
* **`get_resource`**: el identificador de otro recurso de la plantilla. Con ella Heat deduce las **dependencias** y decide el orden de creación, igual que OpenTofu con las referencias entre recursos.
* **`get_attr`**: un atributo de un recurso ya creado (una IP, un nombre…).

Cuando una dependencia no se puede deducir de las referencias, se indica con **`depends_on`**.

Cada tipo de recurso tiene su documentación en la [guía de recursos de Heat](https://docs.openstack.org/heat/latest/template_guide/openstack.html).

## Lanzar una pila con OSC

Además del cliente de OpenStack necesitamos el cliente de Heat:

```
sudo apt install python3-heatclient
```

Carga las credenciales (con el fichero `openrc` o con `clouds.yaml`) y ya puedes trabajar con las pilas:

* Crear una pila, con un fichero de parámetros: `openstack stack create -t template.yaml -e env nombre_pila`
* Crearla pasando los parámetros uno a uno: `openstack stack create -t template.yaml -P image="Debian 13" -P flavor="m1.small" nombre_pila`
* Listar las pilas: `openstack stack list`
* Ver el estado de una pila: `openstack stack show nombre_pila`
* Ver los recursos que ha creado: `openstack stack resource list nombre_pila`
* Ver lo que ha ido haciendo (y por qué ha fallado, si falla): `openstack stack event list nombre_pila`
* Ver las salidas: `openstack stack output show nombre_pila --all`
* Actualizar la pila después de cambiar la plantilla: `openstack stack update -t template.yaml -e env nombre_pila`
* Eliminar la pila y **todos sus recursos**: `openstack stack delete nombre_pila`

Una pila que está en estado `CREATE_COMPLETE` se ha creado correctamente. Si termina en `CREATE_FAILED`, el motivo está en `openstack stack event list`.

## Heat desde Horizon

También puedes trabajar con las pilas desde Horizon, en **Orquestación → Pilas**. Aunque en esta unidad crearemos las pilas con la línea de comandos, es muy útil para **comprobar** el resultado:

* La pestaña **Topología** muestra los recursos de la pila y cómo están conectados.
* La pestaña **Visión general** muestra las salidas.
* La pestaña **Recursos** muestra el estado de cada recurso.
