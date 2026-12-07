---
title: "Tarea 2: Ansible sobre el escenario de OpenStack"
---

En la tarea anterior dejaste creado el escenario de OpenTofu: `maquina-1` con IP flotante y `maquina-2` en la red interna. En esta tarea vas a **gestionarlo con Ansible**. Ya conoces Ansible de la UD1 y lo tienes instalado; lo nuevo aquí es que el **inventario lo genera OpenTofu** y que a `maquina-2` se llega a través de `maquina-1` (*ProxyJump*).

Trabajamos en `opentofu/ejemplo3` del repositorio [openstack_ic](https://github.com/josedom24/openstack_ic). Si no tienes el escenario creado, recréalo con `tofu apply`.

## 1. El inventario lo genera OpenTofu

Añade el provider `local` a `provider.tf`:

```hcl
terraform {
  required_providers {
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = "~> 3.5.0"
    }
    local = {
      source = "hashicorp/local"
    }
  }
}
```

Crea `inventario.tf`. Toma las IP de los recursos y rellena la plantilla:

```hcl
resource "local_file" "inventario" {
  filename        = "${path.module}/hosts"
  file_permission = "0644"
  content = templatefile("${path.module}/inventario.tftpl", {
    ip_flotante = openstack_networking_floatingip_v2.fip_vm1.address
    ip_interna  = openstack_compute_instance_v2.vm2.network[0].fixed_ip_v4
  })
}
```

Y la plantilla `inventario.tftpl`:

```ini
[proxy]
maquina-1 ansible_host=${ip_flotante} ansible_user=debian

[web]
maquina-2 ansible_host=${ip_interna} ansible_user=debian ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o ProxyJump=debian@${ip_flotante}'
```

* `maquina-2` **no tiene IP flotante**: se llega a ella con *ProxyJump* a través de `maquina-1`. La clave privada sigue en tu equipo; SSH la usa para autenticarse en las dos máquinas a través del túnel.
* Ajusta `ansible_user` si la imagen de alguna máquina no es Debian (en Ubuntu el usuario es `ubuntu`).
* `StrictHostKeyChecking=accept-new` evita que la primera conexión se quede esperando a que aceptes la huella.

Ejecuta `tofu init` y `tofu apply`: se genera el fichero `hosts` con las IP reales del escenario. Comprueba el inventario y la conectividad:

```bash
cat hosts
ansible-inventory -i hosts --graph
ansible -i hosts all -m ping
```

Si creas un `ansible.cfg` con `inventory = hosts`, ya no hace falta pasar `-i hosts` en cada orden.

## 2. Abre el puerto 80 en el grupo de seguridad

El grupo `ssh-sg` solo permite SSH e ICMP. Para que `maquina-1` pueda hacer de proxy inverso y sea accesible desde fuera, añade una regla en `main.tf`:

```hcl
resource "openstack_networking_secgroup_rule_v2" "http_rule" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 80
  port_range_max    = 80
  remote_ip_prefix  = "0.0.0.0/0"
  security_group_id = openstack_networking_secgroup_v2.ssh_sg.id
}
```

Ejecuta `tofu plan`: solo debe aparecer **una creación** (`+`) para la regla, sin tocar las máquinas. Aplica el cambio con `tofu apply`.

## 3. El playbook: nginx como proxy inverso

Vas a configurar `maquina-2` como servidor web y `maquina-1` como **proxy inverso** hacia ella. Usa un rol para cada papel, como en la tarea 3 de la UD1.

`site.yaml`:

```yaml
---
- name: Configurar el servidor web
  hosts: web
  become: true
  roles:
    - web

- name: Configurar el proxy inverso
  hosts: proxy
  become: true
  roles:
    - proxy
```

`roles/web/tasks/main.yaml`:

```yaml
---
- name: Instalar nginx
  ansible.builtin.apt:
    name: nginx
    state: present
    update_cache: true

- name: Publicar la página
  ansible.builtin.template:
    src: index.html.j2
    dest: /var/www/html/index.html
    mode: "0644"

- name: Asegurar que nginx está arrancado
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
```

`roles/web/templates/index.html.j2`:

```html
<!DOCTYPE html>
<html lang="es">
<head><meta charset="utf-8"><title>Escenario OpenStack</title></head>
<body>
  <h1>Servida por {{ inventory_hostname }}</h1>
  <p>Hostname: {{ ansible_facts['hostname'] }}</p>
  <p>IP: {{ ansible_facts['default_ipv4']['address'] }}</p>
</body>
</html>
```

`roles/proxy/tasks/main.yaml`:

```yaml
---
- name: Instalar nginx
  ansible.builtin.apt:
    name: nginx
    state: present
    update_cache: true

- name: Configurar el proxy inverso
  ansible.builtin.template:
    src: default.conf.j2
    dest: /etc/nginx/sites-available/default
    mode: "0644"
  notify: Reiniciar nginx

- name: Asegurar que nginx está arrancado
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
```

`roles/proxy/handlers/main.yaml`:

```yaml
---
- name: Reiniciar nginx
  ansible.builtin.service:
    name: nginx
    state: restarted
```

`roles/proxy/templates/default.conf.j2`:

```nginx
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;

    location / {
        proxy_pass http://{{ hostvars['maquina-2']['ansible_host'] }};
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

* El nombre `maquina-2` de `hostvars` tiene que coincidir con el del inventario.
* El handler **solo reinicia nginx cuando cambia la configuración**: es la ventaja de `notify` frente a reiniciar siempre.

## 4. Comprueba el resultado

```bash
ansible-playbook site.yaml
```

Después:

* Desde tu ordenador, `curl http://<IP flotante>`: debe responder la página de **`maquina-2`**, servida a través del proxy de `maquina-1`.
* Desde `maquina-1`, `curl -s http://<IP interna de maquina-2>`: la misma página directamente.
* Vuelve a ejecutar el playbook: **no debe cambiar nada** (idempotencia) y el handler no debe reiniciar nginx.
* Cambia algo en `default.conf.j2` y vuelve a ejecutar: el handler debe reiniciar nginx solo en ese caso.

:::tip[¿Qué tienes que entregar?]
1. Los ficheros `provider.tf`, `inventario.tf` e `inventario.tftpl`, y el contenido del `hosts` generado. Explica por qué `maquina-2` necesita `ProxyJump` y de dónde sale cada IP.
2. La regla del grupo de seguridad y la salida del `tofu plan` donde se vea que solo se crea esa regla.
3. El `site.yaml`, los dos roles completos y el `ansible.cfg`.
4. La salida de `ansible-inventory --graph` y de `ansible all -m ping`.
5. La salida de la primera ejecución del playbook y de una segunda ejecución sin cambios. Explica la idempotencia y por qué el handler no se ejecuta en la segunda.
6. La salida de `curl http://<IP flotante>` desde tu ordenador y de `curl http://<IP interna>` desde `maquina-1`. **Explica el recorrido de la petición** y qué hace cada nginx.
7. Un cambio en la configuración del proxy: entrega la salida donde se vea que el handler reinicia nginx, y explica qué tarea lo ha disparado.
8. Al terminar, elimina el escenario con `tofu destroy` y comprueba que no queda ningún recurso.
:::
