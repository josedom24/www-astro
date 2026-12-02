---
title: "Actividad: Introducción a Kubernetes"
---

Esta actividad está pensada para que vayas estudiando Kubernetes por tu cuenta. Está dividida en cuatro bloques. En cada uno tienes que:

1. **Leer** las presentaciones indicadas.
2. **Responder** a las preguntas de comprensión de cada presentación. Son preguntas abiertas: responde con tus propias palabras, no copies frases de las diapositivas.
3. **Realizar** el ejercicio del bloque.
4. **Entregar** las comprobaciones que se piden al final del ejercicio.

Las respuestas y las comprobaciones se entregan en los comentarios de la tarea de Redmine, igual que en las demás prácticas. Numera cada respuesta con el número de la pregunta y adjunta las capturas como imágenes. Las salidas de la terminal pégalas como texto, en bloques de código.

Para que cada entrega sea distinta, los recursos que crees en los ejercicios deben llevar **tu nombre** (por ejemplo `pod-<nombre>`), y las capturas deben mostrar tu terminal y, en el navegador, la dirección de acceso.

## Bloque 1: Introducción, minikube y Pods

### Presentación: Introducción a Kubernetes

* [Presentación: Introducción a Kubernetes](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/kubernetes.pdf)

1. Con Docker Engine, ¿qué problemas aparecen al poner una aplicación en producción en varios servidores? Explica dos y qué aporta un orquestador para resolverlos.
2. ¿Qué diferencia hay entre un nodo *master* y un nodo *worker*? ¿En cuál se ejecutan los contenedores de tu aplicación y quién decide dónde?
3. Cuando creas un Pod, ¿qué componentes intervienen y qué hace cada uno? Cita al menos `kube-apiserver`, `etcd`, `kube-scheduler` y `kubelet`.
4. ¿Qué son los *addons*? Explica dos y para qué sirven.
5. Tienes que montar Kubernetes en estos tres casos: aprender en tu portátil, un clúster en una Raspberry Pi y las pruebas de un pipeline de CI. ¿Qué herramienta eliges en cada uno y por qué?
6. Explica con una frase qué aporta cada recurso: Pod, ReplicaSet, Deployment y Service. ¿Por qué un Ingress es mejor que un Service `LoadBalancer` por cada aplicación?

### Presentación: minikube y kubectl

* [Presentación: Kubernetes - minikube y kubectl](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/minikube-kubectl.pdf)

1. ¿Qué es minikube y qué doble papel hace su único nodo? Con el driver Docker, ¿qué es ese nodo en tu máquina y cómo lo comprobarías?
2. ¿Qué diferencia hay entre `minikube stop` y `minikube delete`? ¿Qué pasa con lo que habías desplegado?
3. ¿Qué es `kubectl` y cómo sabe a qué clúster conectarse?
4. ¿Por qué no se recomienda instalar `kubectl` con `apt`? ¿Qué regla de compatibilidad de versiones hay y cómo la compruebas?
5. ¿Qué es un namespace? ¿En cuál se ejecutan los componentes de Kubernetes y en cuál tus aplicaciones? ¿Qué hacen las opciones `-n` y `-A`?
6. ¿Cuándo hay que decidir cuántos nodos tendrá el clúster de minikube y cuántos usamos en el curso?

### Presentación: Pods

* [Presentación: Kubernetes - Pods](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/pods.pdf)

1. ¿Qué es un Pod y qué comparten sus contenedores? Si borras un Pod, ¿qué pasa y por qué?
2. ¿Por qué existe la capa Pod en lugar de gestionar los contenedores directamente? ¿Qué diferencia hay entre *readiness probe* y *liveness probe*?
3. Explica qué indican los campos `apiVersion`, `kind`, `metadata.name`, `labels` y `spec.containers[].image` y `name` del YAML de un Pod. ¿Por qué hay dos nombres distintos?
4. Compara crear un Pod con `kubectl create -f` y con `kubectl run`. ¿Cuándo usarías cada uno y para qué sirve `--dry-run=client -o yaml`?
5. Un Pod no consigue arrancar. ¿Qué comandos usarías y qué mirarías primero? ¿Qué diferencia hay entre `logs` y `exec`?
6. ¿Para qué sirven las etiquetas? Pon un ejemplo de cómo filtrar Pods por etiqueta y explica por qué serán importantes para ReplicaSet y Service.

### Ejercicio 1

Realiza el [Ejercicio 1: Trabajando con Pods](ejercicio1/). Usa `pod-<nombre>` como nombre del Pod y una etiqueta que incluya tu nombre. No hace falta que hagas la parte optativa.

**Entrega:**

1. Una prueba de que `kubectl` y el clúster tienen versiones compatibles.
2. El fichero YAML de tu Pod.
3. El Pod en ejecución, con su IP y el nodo donde corre, y el historial de eventos de su creación.
4. Una captura del navegador accediendo a la aplicación en el puerto 8888 de tu equipo, junto con la terminal donde se ve la redirección activa. Explica qué hace esa redirección y por qué no sirve para producción.
5. Los registros del Pod donde aparezcan tus accesos.
6. Una prueba de que el Pod ya no existe tras eliminarlo.

## Bloque 2: ReplicaSet

### Presentación: ReplicaSet

* [Presentación: Kubernetes - ReplicaSet](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/replicaset.pdf)

1. ¿Qué garantiza un ReplicaSet que no garantice un Pod suelto? Explica con un ejemplo qué pasa en cada caso si el Pod falla o se borra.
2. En el YAML de un ReplicaSet hay etiquetas en dos sitios: `selector.matchLabels` y `template.metadata.labels`. ¿Para qué sirve cada una? ¿Qué ocurre si no coinciden?
3. El ReplicaSet identifica sus Pods por las etiquetas, no por el nombre. ¿Qué consecuencia tiene? Piensa en lo que pasaría con un Pod suelto que tuviera esa misma etiqueta.
4. ¿Cómo se llaman los Pods que crea un ReplicaSet y por qué no puedes ponerles tú el nombre uno a uno?
5. Compara `kubectl create` y `kubectl apply`. ¿Cuál usarías para cambiar `replicas` en un fichero ya desplegado y por qué?
6. Explica dos formas de escalar un ReplicaSet. ¿Qué pasa con los Pods si borras el ReplicaSet?

### Ejercicio 2

Realiza el [Ejercicio 2: Trabajando con ReplicaSet](ejercicio2/). Usa `rs-<nombre>` como nombre del ReplicaSet y etiquetas que incluyan tu nombre.

**Entrega:**

1. El fichero YAML de tu ReplicaSet.
2. El ReplicaSet y sus 3 Pods funcionando.
3. El detalle del ReplicaSet: réplicas, selector y eventos de creación de los Pods.
4. La lista de Pods antes y justo después de eliminar uno. Indica cuál es el Pod nuevo y cómo lo has reconocido.
5. El ReplicaSet con 6 réplicas tras escalarlo desde la terminal, y con 3 de nuevo tras modificar el fichero y reaplicarlo.
6. Una prueba de que, al eliminar el ReplicaSet, también han desaparecido sus Pods.

## Bloque 3: Deployments

### Presentación: Deployments

* [Presentación: Kubernetes - Deployments](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/deployment.pdf)

1. ¿Qué relación hay entre Deployment, ReplicaSet y Pods? Si cambias la imagen, ¿qué se crea y qué pasa con lo que había?
2. ¿Por qué trabajamos con Deployments y no directamente con ReplicaSets o Pods? Cita dos cosas que aporta el Deployment.
3. Compara las estrategias `RollingUpdate` y `Recreate`. ¿Cuál interrumpe el servicio y por qué?
4. Escalas un Deployment con `kubectl scale` y más tarde reaplicas el fichero YAML. ¿Cuántas réplicas habrá y por qué? ¿Qué es entonces la «fuente de verdad»?
5. ¿Para qué sirve `--dry-run=client -o yaml` al crear un Deployment? ¿Crea algo en el clúster?
6. Describe cómo organizarías en Deployments una aplicación PHP con base de datos y qué ventaja tiene frente a un único Pod con dos contenedores.

### Presentación: Actualización y rollback de Deployments

* [Presentación: Kubernetes - Actualización y rollback de Deployments](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/deployment-rollout.pdf)

1. Explica los pasos que sigue Kubernetes al actualizar la imagen de un Deployment. ¿Qué es una revisión?
2. Actualizar con el fichero YAML o con `kubectl set image`: ¿qué diferencia hay y por qué la segunda deja el fichero «desactualizado»?
3. ¿Para qué sirve la anotación `change-cause` y cuándo se anota? ¿Qué es `revisionHistoryLimit`?
4. Un `rollout undo` renumera las revisiones. Explica qué le pasa a la revisión a la que vuelves y por qué el fichero YAML sigue con la versión mala después del `undo`.
5. Actualizas a una imagen que no existe. ¿Qué ocurre con los Pods antiguos y con los nuevos? ¿Cómo lo detectarías en un script y qué harías?
6. Explica `maxSurge` y `maxUnavailable`. ¿Qué valores usarías para no perder nunca capacidad y por qué?

### Ejercicio 3

Realiza el [Ejercicio 3: Trabajando con Deployments](ejercicio3/). Usa `web-<nombre>` como nombre de tu Deployment.

**Entrega:**

*Tanda 1*

1. El fichero YAML de tu Deployment.
2. Los tres recursos creados (Deployment, ReplicaSet y Pods) y una explicación de cómo se forma el nombre de cada uno.
3. La estrategia de actualización y el ReplicaSet creado, tal como los muestra el detalle del Deployment.
4. Una captura del navegador accediendo a la aplicación y los registros donde aparece ese acceso.
5. El número de réplicas tras escalar a 4 y el que hay tras reaplicar el fichero, con una explicación de por qué.
6. Una prueba de que no queda ningún recurso tras eliminar el Deployment.

*Tanda 2: versiones*

7. El historial de revisiones con sus causas anotadas, tras pasar por las versiones 1, 2 y 3.
8. Los ReplicaSets existentes tras la versión 2, indicando cuántos Pods tiene cada uno.
9. Una captura de cada versión en el navegador, incluida la 3 con su fallo.

*Tanda 2: rollback*

10. La imagen desplegada tras el rollback y el historial resultante. Indica qué número de revisión tiene ahora la versión 2.
11. Qué imagen indica tu fichero YAML, si coincide con la desplegada y qué pasaría si lo reaplicaras.
12. El historial tras volver a la versión 1 de forma declarativa y una captura de que se ve esa versión.

*Tanda 2: despliegue que falla*

13. El estado de los Pods con la imagen inexistente, el error del Pod nuevo y cómo siguen los antiguos.
14. La prueba de que la actualización no se completa y de que la aplicación sigue respondiendo.
15. Los Pods correctos tras volver a la versión anterior.

*GuestBook*

16. Los dos Deployments y sus Pods en ejecución.
17. Una captura del mensaje «Waiting for database connection...» y tu explicación de por qué sale.

## Bloque 4: Services e Ingress

### Presentación: Services

* [Presentación: Kubernetes - Services](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/services.pdf)

1. ¿Por qué no podemos depender de la IP de un Pod? ¿Qué da un Service que resuelva ese problema?
2. Compara ClusterIP, NodePort y LoadBalancer. Para cada uno, un caso en el que lo usarías.
3. En el YAML de un Service, ¿qué diferencia hay entre `port` y `targetPort`? ¿Qué significa `80:30780` en la salida de los Services?
4. ¿Qué son los *Endpoints* de un Service y de dónde salen? ¿Qué ocurre con ellos si escalas el Deployment?
5. ¿Cómo encuentra un Pod a otro por nombre? Explica el nombre DNS completo de un Service y por qué dentro del mismo namespace basta el nombre corto.
6. En minikube, ¿por qué un Service `LoadBalancer` queda con la IP externa pendiente? ¿Qué hace `minikube tunnel`?

### Presentación: Ingress

* [Presentación: Kubernetes - Ingress](https://git.josedomingo.org/josedom24/marp-presentaciones/raw/branch/main/iv/k8s/ingress.pdf)

1. ¿Qué problemas de NodePort y LoadBalancer resuelve Ingress? Cita dos ventajas.
2. Un Ingress necesita dos piezas: el recurso y el controlador. ¿Qué hace cada una y qué pasa si falta el controlador?
3. ¿Por qué usamos Traefik y no `ingress-nginx`? ¿Cómo se activa en minikube?
4. Explica los campos `host`, `path`, `pathType` y `backend.service.port.number`. ¿El puerto es el del Service o el del contenedor?
5. Haces una petición a la IP del nodo sin indicar nombre de host y recibes un 404. ¿Por qué? ¿Cómo probarías el Ingress sin modificar `/etc/hosts`?
6. Con un Ingress, ¿puede el Service ser `ClusterIP`? ¿Por qué? ¿Qué sustituirá a Ingress y por qué se dice que está «congelado»?

### Ejercicio 4

Realiza el [Ejercicio 4: Acceso a las aplicaciones](ejercicio4/). No hace falta que hagas la parte optativa del Service de tipo LoadBalancer.

**Entrega:**

*GuestBook: Service*

1. El fichero YAML del Service que da acceso desde fuera y el puerto que se le ha asignado. Explica qué indica el valor `80:3xxxx`.
2. Una captura de la aplicación y tu explicación de por qué sigue apareciendo el mensaje «Waiting for database connection...».

*GuestBook: base de datos*

3. El fichero YAML del Service de la base de datos, con una explicación de por qué es de ese tipo.
4. Los Services creados y los *Endpoints* del Service de GuestBook comparados con las IP de los Pods.
5. Una captura de la aplicación ya funcionando.

*Resolución de nombres*

6. La prueba de que el nombre completo del Service de la base de datos resuelve a su IP dentro del clúster.
7. El servidor DNS y los dominios de búsqueda que usa un Pod, y tu explicación de por qué basta el nombre `redis`.
8. La prueba de que el Pod de pruebas llega a la aplicación por el nombre del Service.

*Ingress*

9. Una prueba de que Traefik está en ejecución y la `IngressClass` creada.
10. El fichero YAML de tu Ingress con un host `www.<nombre>.org` y el detalle donde se vean los Pods de destino.
11. La línea que has añadido a `/etc/hosts` y una captura del navegador con ese nombre en la barra de direcciones.
12. El Service ya como `ClusterIP`, sin puerto en el nodo, y la aplicación todavía accesible. Explica por qué no hace falta el NodePort.

*Temperaturas*

13. El fichero YAML del Ingress con el host `www.temperaturas-<nombre>.org`.
14. Una captura del error de conexión al desplegar solo el frontend y tu explicación del motivo.
15. Una captura con las temperaturas de tu municipio y otra del pie de página mostrando dos Pods distintos tras refrescar.
16. Las réplicas de cada Deployment tras escalar y tu respuesta sobre la ventaja de separar los microservicios.
17. Una prueba de que no queda ningún recurso del ejercicio.
