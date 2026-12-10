#!/usr/bin/env bash
# Autocorrección de la práctica «Escenario en OpenStack» (IV, UD3).
#
# Uso: iv_u3_escenario.sh [-i CLAVE_PRIVADA] [--fase N] IP_FLOTANTE
#
# Antes de usarlo, añade tu clave pública al fichero
# ~profesor/.ssh/authorized_keys de las cuatro máquinas (además de la del
# profesor). El script entra como «profesor» en inferno por la IP flotante y,
# a través de inferno, en mirage (192.168.0.2), nuke (192.168.0.3) y dust2
# (172.16.0.200).
#
# Solo lee: lo único que hace es levantar durante unos segundos un servidor de
# prueba en el puerto 18080 de inferno para comprobar su cortafuegos.
#
# Resultado: ✅ bien, ❌ mal (con una pista), ⚠️  dudoso o no se ha podido
# comprobar, ℹ️  información. Sale con código 1 si hay algún ❌.

set -u

usage() {
    cat >&2 <<EOF
Uso: $0 [-i CLAVE_PRIVADA] [--fase N] IP_FLOTANTE

  -i CLAVE      clave privada SSH (por defecto, las tuyas o tu agente)
  --fase N      comprueba solo hasta la fase N (4, 5 o 6; por defecto, todo)
EOF
    exit 2
}

KEY= PHASE=7 IP=
while [ $# -gt 0 ]; do
    case $1 in
        -i) [ $# -ge 2 ] || usage; KEY=$2; shift 2 ;;
        --fase) [ $# -ge 2 ] || usage; PHASE=$2; shift 2 ;;
        --fase=*) PHASE=${1#--fase=}; shift ;;
        -h|--help) usage ;;
        -*) echo "Opción desconocida: $1" >&2; usage ;;
        *) [ -z "$IP" ] || usage; IP=$1; shift ;;
    esac
done
[ -n "$IP" ] || usage
[[ $IP =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || { echo "IP no válida: $IP" >&2; exit 2; }
[[ $PHASE =~ ^[1-7]$ ]] || { echo "Fase no válida: $PHASE (de 1 a 7)" >&2; exit 2; }
if [ -n "$KEY" ] && [ ! -r "$KEY" ]; then echo "No se puede leer la clave $KEY" >&2; exit 2; fi
if [ "$PHASE" -lt 4 ]; then
    echo "Hasta la fase 3 todavía no hay máquinas del escenario que comprobar:"
    echo "revisa la entrega de esas fases con el enunciado. Vuelve con --fase 4."
    exit 0
fi

if [ -t 1 ]; then B=$'\e[1m'; R=$'\e[0m'; else B=; R=; fi
NOK=0 NFAIL=0 NWARN=0
ok()      { echo "  ✅ $*"; NOK=$((NOK + 1)); }
fail()    { echo "  ❌ $*"; NFAIL=$((NFAIL + 1)); }
warn()    { echo "  ⚠️  $*"; NWARN=$((NWARN + 1)); }
info()    { echo "  ℹ️  $*"; }
hint()    { echo "       → $*"; }
title()   { echo; echo "${B}== $* ==${R}"; }
machine() { echo " ${B}$*${R}"; }

summary() {
    title "Resumen"
    echo "  ✅ $NOK   ❌ $NFAIL   ⚠️  $NWARN"
    echo
    echo "  Esto no se puede ver desde dentro de las máquinas: revísalo tú con OSC"
    echo "  o en Horizon:"
    echo "   - el router RouterProyecto y la red Red_Proyecto (fase 3);"
    echo "   - Red_DMZ y Red_Intra sin DHCP ni puerta de enlace (fase 4);"
    echo "   - los sabores, los volúmenes y el config drive de cada instancia;"
    echo "   - los grupos de seguridad de cada puerto (fases 4 y 5);"
    echo "   - las instantáneas de los volúmenes (fase 7);"
    echo "   - que todo siga funcionando después de reiniciar las máquinas."
}

# --- SSH -------------------------------------------------------------------

CTRL=$(mktemp -d)
SSH_COMMON="-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=no \
-o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ControlMaster=auto \
-o ControlPersist=60 -o ServerAliveInterval=5"
[ -n "$KEY" ] && SSH_COMMON="$SSH_COMMON -i $KEY -o IdentitiesOnly=yes"

cleanup() {
    local s
    for s in "$CTRL"/mirage "$CTRL"/nuke "$CTRL"/dust2 "$CTRL"/inferno; do
        [ -S "$s" ] && ssh -o ControlPath="$s" -O exit x >/dev/null 2>&1
    done
    rm -rf "$CTRL"
}
trap cleanup EXIT

declare -A ADDR=([inferno]=$IP [mirage]=192.168.0.2 [nuke]=192.168.0.3 [dust2]=172.16.0.200)
declare -A UP=() SUDO=()

# ssh_to <máquina> <argumentos de ssh…>
ssh_to() {
    local h=$1; shift
    if [ "$h" = inferno ]; then
        # shellcheck disable=SC2086
        ssh $SSH_COMMON -o ControlPath="$CTRL/inferno" "profesor@$IP" "$@"
    else
        # shellcheck disable=SC2086
        ssh $SSH_COMMON -o ControlPath="$CTRL/$h" \
            -o ProxyCommand="ssh $SSH_COMMON -o ControlPath=$CTRL/inferno -W %h:%p profesor@$IP" \
            "profesor@${ADDR[$h]}" "$@"
    fi
}

# Por SSH sin sesión interactiva, el PATH de un usuario normal en Debian y
# Ubuntu no incluye /usr/sbin (sysctl, getenforce…): se añade en cada orden.
REMOTE_PATH='export PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin";'

# run <máquina> <orden>: una orden corta (la shell remota puede ser dash).
run() { local h=$1; shift; ssh_to "$h" -n "$REMOTE_PATH $*"; }

# runb <máquina> <guion>: un guion de bash que se pasa por la entrada estándar.
runb() { ssh_to "$1" 'bash -s' <<<"$REMOTE_PATH
$2"; }

up()       { [ "${UP[$1]:-0}" = 1 ]; }
can_sudo() { [ "${SUDO[$1]:-0}" = 1 ]; }

# tcp <máquina> <destino> <puerto>: ¿se abre una conexión TCP desde esa máquina?
tcp() { run "$1" "timeout 4 bash -c '</dev/tcp/$2/$3'" 2>/dev/null; }

# Máquinas que se comprueban según la fase.
if [ "$PHASE" -ge 5 ]; then HOSTS=(inferno mirage nuke dust2); else HOSTS=(inferno); fi

# --- Conexión --------------------------------------------------------------

title "Conexión"
if ping -c2 -W2 "$IP" >/dev/null 2>&1; then
    ok "La IP flotante $IP responde al ping"
else
    fail "La IP flotante $IP no responde al ping"
    hint "El grupo de seguridad del puerto de inferno en Red_Proyecto y su cortafuegos deben permitir ICMP."
fi
for h in "${HOSTS[@]}"; do
    if [ "$h" != inferno ] && ! up inferno; then UP[$h]=0; continue; fi
    if run "$h" true 2>/dev/null; then
        ok "Entras por SSH como profesor en $h (${ADDR[$h]})"
        UP[$h]=1
    else
        fail "No se puede entrar por SSH como profesor en $h (${ADDR[$h]})"
        if [ "$h" = inferno ]; then
            hint "¿Has añadido tu clave pública a ~profesor/.ssh/authorized_keys? ¿Permiten SSH el grupo de seguridad y el cortafuegos de inferno?"
        else
            hint "Se entra a través de inferno. ¿Está encendida, con su IP, tu clave en profesor y el grupo de seguridad permitiendo SSH desde la interfaz de inferno en su red?"
        fi
        UP[$h]=0
    fi
done
if ! up inferno; then
    echo "  Sin acceso a inferno no se puede comprobar nada más."
    summary
    exit 1
fi
for h in "${HOSTS[@]}"; do
    up "$h" || continue
    if run "$h" 'sudo -n true' 2>/dev/null; then SUDO[$h]=1; else SUDO[$h]=0; fi
done

# --- Fases 1 y 2 -----------------------------------------------------------

declare -A OS_EXP=([inferno]="debian 13" [mirage]="debian 13" [nuke]="rocky 9" [dust2]="ubuntu 24.04")
declare -A DISK_EXP=([inferno]=15 [mirage]=10 [nuke]=15 [dust2]=10)
# Usuarios que crean las imágenes: no son «tu» usuario sin privilegios.
IMAGE_USERS='profesor|debian|rocky|ubuntu|cloud-user|centos|nobody'

title "Fases 1 y 2: cloud-init, sistema y volumen"
DOMAIN=$(run inferno 'hostname -d' 2>/dev/null)
if [[ $DOMAIN =~ ^[a-z0-9-]+\.gonzalonazareno\.org$ ]]; then
    ok "Dominio (sacado de inferno): $DOMAIN"
else
    fail "El dominio de inferno no es tunombre.gonzalonazareno.org: «$DOMAIN»"
    hint "Revisa hostname y fqdn en tu cloud-config.yaml (y /etc/hosts)."
fi

# El usuario sin privilegios: el usuario normal que no es de la imagen.
declare -A CANDS=()
for h in "${HOSTS[@]}"; do
    up "$h" || continue
    CANDS[$h]=$(run "$h" "getent passwd | awk -F: '\$3>=1000 && \$3<60000 && \$7 !~ /(nologin|false)\$/ {print \$1}'" 2>/dev/null \
        | grep -vxE "$IMAGE_USERS" | sort | tr '\n' ' ')
done
common= first=1
for h in "${!CANDS[@]}"; do
    if [ "$first" = 1 ]; then common=${CANDS[$h]}; first=0
    else common=$(comm -12 <(tr ' ' '\n' <<<"$common" | grep . | sort) <(tr ' ' '\n' <<<"${CANDS[$h]}" | grep . | sort) | tr '\n' ' ')
    fi
done
read -r -a USERS <<<"$common"
if [ "${#USERS[@]}" -eq 1 ]; then
    ok "Tu usuario sin privilegios es «${USERS[0]}» y está en todas las máquinas"
elif [ "${#USERS[@]}" -gt 1 ]; then
    warn "Hay varios usuarios normales comunes a todas las máquinas: ${USERS[*]} (se comprueban todos)"
else
    fail "No hay un mismo usuario sin privilegios en todas las máquinas"
    for h in "${!CANDS[@]}"; do hint "$h: ${CANDS[$h]:-(ninguno)}"; done
    hint "Crea en tu cloud-config.yaml el mismo usuario en todas, además de profesor."
fi

for h in "${HOSTS[@]}"; do
    up "$h" || continue
    machine "$h"

    if can_sudo "$h"; then
        ok "profesor usa sudo sin contraseña"
    else
        fail "profesor no puede usar sudo sin contraseña"
        hint "En cloud-init: sudo: ALL=(ALL) NOPASSWD:ALL para el usuario profesor."
        warn "Sin sudo no se pueden comprobar las claves de los usuarios, la contraseña de root ni otras cosas"
    fi

    for u in "${USERS[@]}"; do
        grps=$(run "$h" "id -nG $u" 2>/dev/null)
        sudol=
        can_sudo "$h" && sudol=$(run "$h" "LC_ALL=C sudo -n -l -U $u" 2>/dev/null)
        if grep -qwE 'sudo|wheel|admin' <<<"$grps" || grep -q 'may run' <<<"$sudol"; then
            fail "$u tiene privilegios de administración (grupos: $grps)"
            hint "Debe ser un usuario sin privilegios: quítalo de sudo/wheel y no le pongas la línea sudo en cloud-init."
        else
            ok "$u no tiene privilegios de administración"
        fi
        if can_sudo "$h"; then
            home=$(run "$h" "getent passwd $u | cut -d: -f6" 2>/dev/null)
            if run "$h" "sudo -n test -s '$home/.ssh/authorized_keys'" 2>/dev/null; then
                ok "$u tiene claves en authorized_keys"
            else
                fail "$u no tiene $home/.ssh/authorized_keys"
                hint "Añade tu clave pública con ssh_authorized_keys en cloud-init."
            fi
        fi
    done

    hs=$(run "$h" 'hostname -s' 2>/dev/null)
    hf=$(run "$h" 'hostname -f' 2>/dev/null)
    if [ "$hs" = "$h" ]; then ok "hostname: $hs"; else fail "El hostname es «$hs», no «$h»"; fi
    if [ "$hf" = "$h.$DOMAIN" ]; then
        ok "FQDN: $hf"
    else
        fail "El FQDN es «$hf», no «$h.$DOMAIN»"
        hint "Revisa hostname, fqdn y manage_etc_hosts en cloud-init (hostname -f lo saca de /etc/hosts)."
    fi

    if can_sudo "$h"; then
        rp=$(runb "$h" '
h=$(sudo -n getent shadow root | cut -d: -f2)
case "$h" in
    \$*) ;;
    *) echo "sin:$h"; exit ;;
esac
if command -v perl >/dev/null; then
    perl -e '\''exit(crypt("root", $ARGV[0]) eq $ARGV[0] ? 0 : 1)'\'' "$h" && echo ejemplo || echo propia
elif command -v python3 >/dev/null; then
    python3 -W ignore -c '\''import crypt, sys; print("ejemplo" if crypt.crypt("root", sys.argv[1]) == sys.argv[1] else "propia")'\'' "$h"
else
    echo propia
fi' 2>/dev/null)
        case "$rp" in
            propia) ok "root tiene contraseña y no es la del ejemplo de openINIT" ;;
            ejemplo) fail "root tiene la contraseña del ejemplo de openINIT"
                     hint "La fase 1 pide cambiarla: pon la tuya en chpasswd." ;;
            *) fail "root no tiene contraseña (campo de shadow: «${rp#sin:}»)"
               hint "La fase 1 pide cambiar la contraseña de root (chpasswd en cloud-init)." ;;
        esac
    fi

    os=$(run "$h" '. /etc/os-release; echo "$ID $VERSION_ID"' 2>/dev/null)
    case "$os" in
        "${OS_EXP[$h]}" | "${OS_EXP[$h]}".*) ok "Sistema: $os" ;;
        *) fail "El sistema es «$os» y debería ser ${OS_EXP[$h]}" ;;
    esac

    bytes=$(run "$h" 'd=$(findmnt -no SOURCE /); p=$(lsblk -no PKNAME "$d" | head -1); [ -n "$p" ] && d=/dev/$p; lsblk -bdno SIZE "$d"' 2>/dev/null)
    if [[ $bytes =~ ^[0-9]+$ ]]; then
        gib=$(( (bytes + 536870912) / 1073741824 ))
        if [ "$gib" = "${DISK_EXP[$h]}" ]; then
            ok "Disco raíz de $gib GB"
        else
            fail "El disco raíz es de $gib GB y debería ser de ${DISK_EXP[$h]} GB"
            hint "¿Arranca la instancia desde el volumen de la fase 2?"
        fi
    else
        warn "No se ha podido medir el disco raíz"
    fi

    upd=$(run "$h" 'if command -v apt >/dev/null; then LC_ALL=C apt list --upgradable 2>/dev/null | grep -c upgradable; else dnf -q -C check-update 2>/dev/null | awk "NF==3" | wc -l; fi' 2>/dev/null)
    if [ "${upd:-x}" = 0 ]; then
        ok "Sin actualizaciones pendientes (según la caché de paquetes)"
    else
        warn "Actualizaciones pendientes según la caché: ${upd:-?} (¿actualiza tu cloud-init los paquetes?)"
    fi
done

# --- Fase 4 ----------------------------------------------------------------

title "Fase 4: inferno como router"

addrs=$(run inferno 'ip -4 -o addr show' 2>/dev/null)
for a in 192.168.0.1/24 172.16.0.1/16; do
    if grep -qE "inet ${a//./\\.} " <<<"$addrs"; then ok "Tiene $a"; else fail "No tiene $a"; fi
done
if grep -qE 'inet 10\.0\.200\.[0-9]+/24 ' <<<"$addrs"; then
    ok "Tiene una IP de Red_Proyecto: $(grep -oE '10\.0\.200\.[0-9]+/24' <<<"$addrs" | head -1)"
else
    fail "No tiene IP en 10.0.200.0/24 (Red_Proyecto)"
fi

routes=$(run inferno 'ip -4 route show default' 2>/dev/null)
if [ "$(grep -c . <<<"$routes")" = 1 ] && grep -q 'via 10\.0\.200\.1 ' <<<"$routes"; then
    ok "Una sola ruta por defecto, por 10.0.200.1"
else
    fail "Rutas por defecto incorrectas: $(tr '\n' ';' <<<"$routes")"
    hint "Debe haber una sola, por Red_Proyecto. ¿Tienen puerta de enlace Red_DMZ o Red_Intra?"
fi

if [ "$(run inferno 'cat /proc/sys/net/ipv4/ip_forward' 2>/dev/null)" = 1 ]; then
    ok "Reenvío de paquetes activado"
else
    fail "El reenvío de paquetes está desactivado"
fi
if run inferno "grep -rsqE '^[[:space:]]*net\.ipv4\.ip_forward[[:space:]]*=[[:space:]]*1' /etc/sysctl.conf /etc/sysctl.d/" 2>/dev/null; then
    ok "Reenvío permanente (sysctl)"
else
    fail "El reenvío no está en /etc/sysctl.conf ni en /etc/sysctl.d/: se perderá al reiniciar"
fi

RULES=
if can_sudo inferno; then
    RULES=$(run inferno 'sudo -n nft list ruleset 2>/dev/null; sudo -n iptables-save 2>/dev/null' 2>/dev/null)
    if [ -z "$RULES" ]; then
        fail "No hay reglas de cortafuegos (ni nft ni iptables)"
    else
        snat=$(grep -iE 'masquerade|snat' <<<"$RULES" | grep -viE 'hook|^[[:space:]]*(table|chain)')
        if [ -z "$snat" ]; then
            fail "No hay ninguna regla de SNAT/masquerade"
            hint "Sin SNAT, la DMZ y la red interna no salen a Internet."
        elif grep -q '192\.168\.0\.0/24' <<<"$snat" && grep -q '172\.16\.0\.0/16' <<<"$snat"; then
            ok "SNAT para 192.168.0.0/24 y 172.16.0.0/16"
        elif ! grep -qE 'saddr|-s ' <<<"$snat"; then
            ok "SNAT sin filtrar por origen (vale para las dos redes)"
        else
            warn "El SNAT no menciona las dos redes: $(tr -s ' \n' ' ' <<<"$snat")"
        fi
        if [ -n "$snat" ] && ! grep -qE 'oifname|oif |-o ' <<<"$snat"; then
            warn "El SNAT no indica la interfaz de salida: también se aplica al tráfico entre la DMZ y la red interna"
            hint "Limítalo a la interfaz de Red_Proyecto (oifname / -o), o dust2 verá las conexiones de la DMZ como si vinieran de 172.16.0.1."
        fi

        if grep -qE 'hook input.*policy drop' <<<"$RULES" || grep -q '^:INPUT DROP' <<<"$RULES"; then
            ok "Política de INPUT restrictiva (drop)"
        else
            fail "La política de INPUT no es drop"
            hint "La fase 4 pide un cortafuegos mínimo con política por defecto restrictiva."
        fi
    fi

    pers=$(run inferno 'for s in nftables netfilter-persistent iptables; do [ "$(systemctl is-enabled $s 2>/dev/null)" = enabled ] && echo $s; done' 2>/dev/null | tr '\n' ' ')
    if [ -n "$pers" ]; then
        ok "Servicio que carga las reglas al arrancar: $pers"
        if [[ $pers == *nftables* ]] && ! run inferno "sudo -n grep -qiE 'masquerade|snat' /etc/nftables.conf" 2>/dev/null; then
            warn "nftables está habilitado pero /etc/nftables.conf no tiene el SNAT (¿se carga de otro fichero?)"
        fi
    else
        warn "No se ve cómo se cargan las reglas al arrancar (ni nftables ni netfilter-persistent habilitados)"
        hint "La configuración de la fase 4 tiene que ser permanente."
    fi
else
    warn "Sin sudo en inferno no se pueden leer las reglas del cortafuegos"
fi

if [ "$PHASE" -ge 5 ] && up mirage; then
    PORT=18080
    pid=$(run inferno "nohup timeout 15 python3 -m http.server $PORT >/dev/null 2>&1 </dev/null & echo \$!" 2>/dev/null)
    sleep 1
    if run inferno "ss -Htln 'sport = :$PORT'" 2>/dev/null | grep -q .; then
        if tcp mirage 192.168.0.1 "$PORT"; then
            fail "Desde mirage se llega a un puerto cualquiera de inferno ($PORT)"
            hint "El cortafuegos de inferno debe permitir solo SSH (y ICMP y las conexiones establecidas)."
        else
            ok "Desde mirage no se llega a un puerto cualquiera de inferno ($PORT)"
        fi
    else
        warn "No se ha podido levantar el servidor de prueba en inferno (¿falta python3?)"
    fi
    [[ $pid =~ ^[0-9]+$ ]] && run inferno "kill $pid" >/dev/null 2>&1
    if tcp mirage 192.168.0.1 22; then
        ok "Desde mirage se llega al SSH de inferno"
    else
        fail "Desde mirage no se llega al SSH de inferno"
    fi
elif [ "$PHASE" -ge 5 ]; then
    warn "Sin acceso a mirage no se prueba el cortafuegos de inferno desde la DMZ"
fi

# --- Fase 5 ----------------------------------------------------------------

internet() {
    if run "$1" 'getent hosts deb.debian.org >/dev/null' 2>/dev/null; then
        if run "$1" "timeout 5 bash -c '</dev/tcp/deb.debian.org/80'" 2>/dev/null; then
            ok "Acceso a Internet por nombre (deb.debian.org:80)"
        else
            fail "Resuelve nombres pero no conecta con Internet"
            hint "Revisa la ruta por defecto y el SNAT de inferno (y, en la fase 6, las reglas de FORWARD)."
        fi
    else
        fail "No resuelve deb.debian.org"
        hint "¿Tiene servidor DNS (172.22.0.1) y salida a Internet?"
    fi
}

if [ "$PHASE" -ge 5 ]; then
    declare -A GW=([mirage]=192.168.0.1 [nuke]=192.168.0.1 [dust2]=172.16.0.1)
    declare -A CIDR=([mirage]=192.168.0.2/24 [nuke]=192.168.0.3/24 [dust2]=172.16.0.200/16)

    title "Fase 5: los servidores"
    machine inferno
    internet inferno

    for h in mirage nuke dust2; do
        up "$h" || continue
        machine "$h"
        gw=${GW[$h]}

        if run "$h" 'ip -4 -o addr show' 2>/dev/null | grep -qE "inet ${CIDR[$h]//./\\.} "; then
            ok "Tiene ${CIDR[$h]}"
        else
            fail "No tiene ${CIDR[$h]}"
        fi

        routes=$(run "$h" 'ip -4 route show default' 2>/dev/null)
        if [ "$(grep -c . <<<"$routes")" = 1 ] && grep -q "via ${gw//./\\.} " <<<"$routes"; then
            ok "Ruta por defecto por $gw"
        else
            fail "Ruta por defecto incorrecta: «$(tr '\n' ';' <<<"$routes")» (debe ser por $gw)"
        fi

        if [ "$h" = nuke ]; then
            gws=$(run nuke 'for c in $(nmcli -g UUID connection show --active); do nmcli -g ipv4.gateway connection show "$c"; done' 2>/dev/null)
            if grep -qx "$gw" <<<"$gws"; then
                ok "Puerta de enlace permanente en NetworkManager"
            else
                fail "Ninguna conexión activa de NetworkManager tiene ipv4.gateway $gw"
                hint "Si solo la añades con ip route, se pierde al reiniciar: guárdala en la conexión de NetworkManager."
            fi
        elif can_sudo "$h"; then
            re="(^|[^0-9.])${gw//./\\.}([^0-9]|\$)"
            if run "$h" "sudo -n grep -rsqE $(printf %q "$re") /etc/netplan /etc/network/interfaces /etc/network/interfaces.d /etc/systemd/network" 2>/dev/null; then
                ok "Puerta de enlace permanente (netplan o similar)"
            else
                fail "$gw no aparece en /etc/netplan (ni en /etc/network ni en /etc/systemd/network)"
                hint "Si solo la añades con ip route, se pierde al reiniciar."
            fi
        else
            warn "Sin sudo no se puede comprobar la configuración permanente de la puerta de enlace"
        fi

        internet "$h"

        if [ "$h" = nuke ]; then
            se=$(run nuke 'getenforce' 2>/dev/null)
            if [ "$se" = Enforcing ]; then ok "SELinux: Enforcing"; else fail "SELinux: «$se» (debe estar en Enforcing)"; fi
            if [ "$(run nuke 'sudo -n firewall-cmd --state' 2>/dev/null)" = running ]; then
                ok "firewalld activo"
                fwall=$(run nuke 'sudo -n firewall-cmd --list-all' 2>/dev/null)
                if grep -qE '^[[:space:]]*services:.*\bhttp\b' <<<"$fwall" || grep -qE '^[[:space:]]*ports:.*\b80/tcp' <<<"$fwall"; then
                    ok "firewalld permite http"
                else
                    fail "firewalld no tiene abierto http ni 80/tcp en la zona activa"
                    hint "Ábrelo de forma permanente y recarga la configuración."
                fi
            else
                fail "firewalld no está activo (o no se puede consultar)"
            fi
            if [ "$(run nuke 'systemctl is-active httpd' 2>/dev/null)" = active ]; then ok "httpd activo"; else fail "httpd no está activo"; fi
            if [ "$(run nuke 'systemctl is-enabled httpd' 2>/dev/null)" = enabled ]; then ok "httpd habilitado"; else fail "httpd no está habilitado (no arrancará al reiniciar)"; fi
            code=$(run inferno "timeout 6 bash -c 'exec 3<>/dev/tcp/192.168.0.3/80 || exit 1; printf \"GET / HTTP/1.0\r\nHost: 192.168.0.3\r\n\r\n\" >&3; head -1 <&3'" 2>/dev/null | awk '{print $2}')
            case "$code" in
                200) ok "Desde inferno, la página de nuke devuelve 200" ;;
                403) fail "Desde inferno, nuke devuelve 403"
                     hint "Es la página de bienvenida de Rocky: publica tu página de prueba (index.html)." ;;
                "") fail "Desde inferno no se llega a la web de nuke" ;;
                *) fail "Desde inferno, la web de nuke devuelve $code" ;;
            esac
        fi

        if [ "$h" = dust2 ]; then
            if [ "$(run dust2 'systemctl is-active mariadb' 2>/dev/null)" = active ]; then ok "MariaDB activo"; else fail "MariaDB no está activo"; fi
            listen=$(run dust2 "ss -Htln 'sport = :3306'" 2>/dev/null | awk '{print $4}' | sort -u | tr '\n' ' ')
            listen=${listen% }
            if [ -z "$listen" ]; then
                fail "Nada escucha en el puerto 3306"
            elif [ "$listen" = "172.16.0.200:3306" ]; then
                ok "MariaDB escucha solo en 172.16.0.200:3306"
            else
                fail "MariaDB escucha en «$listen», no solo en 172.16.0.200:3306"
                hint "Revisa bind-address en la configuración de MariaDB."
            fi
            if can_sudo dust2; then
                MDB='sudo -n mariadb -NB'
                dbs=$(run dust2 "$MDB -e 'show databases'" 2>/dev/null | grep -vxE 'information_schema|mysql|performance_schema|sys' | tr '\n' ' ')
                if [ -n "$dbs" ]; then ok "Bases de datos propias: $dbs"; else fail "No hay ninguna base de datos propia"; fi
                users=$(run dust2 "$MDB -e 'select user, host from mysql.user'" 2>/dev/null)
                good=$(awk '$2 ~ /^192\.168\.0\.(%|0\/255\.255\.255\.0|0\/24)$/ {print $1 "@" $2}' <<<"$users" | tr '\n' ' ')
                loose=$(awk '$2 == "%" || $2 ~ /^192\.168\.0\.[0-9]+$/ {print $1 "@" $2}' <<<"$users" | tr '\n' ' ')
                if [ -n "$good" ]; then
                    ok "Usuario para la red 192.168.0.0/24: $good"
                elif [ -n "$loose" ]; then
                    warn "No hay usuario para toda la red 192.168.0.0/24, pero sí: $loose"
                else
                    fail "No hay ningún usuario de MariaDB que pueda conectar desde 192.168.0.0/24"
                    hint "El enunciado pide un usuario al que se le permita conectar desde toda la red de la DMZ."
                fi
            else
                warn "Sin sudo en dust2 no se pueden consultar las bases de datos ni los usuarios"
            fi
        fi
    done
fi

# --- Fase 6 ----------------------------------------------------------------

if [ "$PHASE" -ge 6 ]; then
    title "Fase 6: las capas"
    if [ -n "$RULES" ]; then
        if grep -qE 'hook forward.*policy drop' <<<"$RULES" || grep -q '^:FORWARD DROP' <<<"$RULES"; then
            ok "Política de FORWARD restrictiva (drop)"
        else
            warn "La política de FORWARD no es drop: el aislamiento depende de reglas sueltas o de los grupos de seguridad"
        fi
        if grep -q 3306 <<<"$RULES"; then ok "Hay reglas de reenvío para el puerto 3306"; else warn "Ninguna regla de inferno menciona el puerto 3306"; fi
    fi

    if up mirage && up dust2; then
        out=$(run mirage "timeout 6 bash -c 'exec 3<>/dev/tcp/172.16.0.200/3306 || exit 1; echo CONECTA; timeout 2 dd bs=512 count=1 <&3 2>/dev/null | tr -c \"[:print:]\" .'" 2>/dev/null)
        if [[ $out == CONECTA* ]]; then
            if grep -qi 'not allowed' <<<"$out"; then
                fail "mirage llega a dust2:3306 pero MariaDB la rechaza («is not allowed to connect»)"
                hint "MariaDB no ve la conexión como de 192.168.0.2: ¿se aplica el SNAT también entre la DMZ y la red interna? ¿Es correcto el host del usuario?"
            else
                ok "mirage conecta con MariaDB en dust2:3306"
            fi
        else
            fail "Desde mirage no se llega a dust2:3306"
            hint "Revisa las reglas de FORWARD de inferno, el grupo sg_bd y que el SNAT no se aplique entre la DMZ y la red interna (sg_bd solo admite el 3306 desde 192.168.0.0/24)."
        fi
        if run mirage 'command -v mariadb || command -v mysql' >/dev/null 2>&1; then
            ok "mirage tiene el cliente de MariaDB"
        else
            warn "mirage no tiene el cliente de MariaDB (la fase 6 pide conectar desde ella)"
        fi
        if tcp mirage 172.16.0.200 22; then
            fail "Desde mirage se llega al SSH de dust2: la DMZ solo debe llegar a dust2 por el 3306"
        else
            info "Desde mirage no se llega al SSH de dust2 (no es concluyente: el grupo sg_bd ya lo impide)"
        fi
        if up nuke; then
            if tcp dust2 192.168.0.3 80; then
                fail "dust2 puede iniciar conexiones hacia la DMZ (llega a nuke:80)"
                hint "Las reglas de FORWARD de inferno deben impedir las conexiones nuevas de la red interna hacia la DMZ."
            else
                ok "dust2 no puede iniciar conexiones hacia la DMZ (no llega a nuke:80)"
            fi
        fi
    else
        warn "Sin acceso a mirage o a dust2 no se prueban las capas"
    fi

    if timeout 4 bash -c "</dev/tcp/$IP/3306" 2>/dev/null; then
        fail "Desde fuera se llega al puerto 3306 de la IP flotante"
    else
        info "Desde fuera no se llega al puerto 3306 de la IP flotante (no es concluyente: el grupo de seguridad de inferno ya lo impide)"
    fi
fi

# --- Fase 7 ----------------------------------------------------------------

if [ "$PHASE" -ge 7 ]; then
    title "Fase 7: cierre"
    info "Las instantáneas de los volúmenes no se ven desde dentro: compruébalas con OSC"
fi

summary
[ "$NFAIL" -eq 0 ]
