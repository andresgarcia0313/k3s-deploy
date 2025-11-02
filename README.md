# K3s Cluster con Tailscale - Guía Rápida

Instalación automatizada de cluster K3s con Tailscale, Longhorn y Cert-Manager.

## Inicio Rápido (TL;DR)

```bash
# 1. En el MASTER
./00-reinstall-master-k3s-sqlite.sh
# Guardar: token y MASTER_TS_IP que aparecen al final

# 2. En el WORKER (editar primero el script con token y IP del master)
./01-resinstall-worker-sqlite.sh

# 3. En el MASTER (instalar storage)
./03-install-longhorn.sh

# 4. Verificar
kubectl get nodes
kubectl get pods -A
```

## Tabla de Contenidos

- [Arquitectura](#arquitectura)
- [Prerrequisitos](#prerrequisitos)
- [Instalación](#instalación)
- [Configuración](#configuración)
- [Comandos Útiles](#comandos-útiles)
- [Troubleshooting](#troubleshooting)
- [Desinstalación](#desinstalación)

## Arquitectura

```
Master (K3s Server) ←─── Tailscale VPN ───→ Worker (K3s Agent)
   ├─ API Server (6443)                         ├─ kubelet
   ├─ Scheduler                                 ├─ Flannel CNI
   ├─ Controller Manager                        └─ Workload Pods
   ├─ Cert-Manager
   ├─ Longhorn
   └─ NodePort (30080)
```

**Red**: Todos los nodos se comunican por Tailscale (interfaz `tailscale0`)

## Prerrequisitos

### Ambos Nodos (Master y Worker)

```bash
# 1. Instalar Tailscale
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up

# 2. Verificar conectividad Tailscale
tailscale ip -4
tailscale status

# 3. Instalar dependencias
sudo apt update
sudo apt install -y curl nfs-common watchdog

# 4. Cargar módulos del kernel (CRÍTICO para Longhorn)
sudo modprobe nfs
sudo modprobe dm_crypt
echo "nfs" | sudo tee -a /etc/modules
echo "dm_crypt" | sudo tee -a /etc/modules

# Verificar que estén cargados
lsmod | grep nfs
lsmod | grep dm_crypt
```

## Instalación

### Paso 1: Instalar Master

**Script**: `00-reinstall-master-k3s-sqlite.sh`

```bash
chmod +x 00-reinstall-master-k3s-sqlite.sh
./00-reinstall-master-k3s-sqlite.sh
```

**Qué hace**:
1. Desinstala K3s anterior (si existe)
2. Limpia red y CNI
3. Instala K3s Server con:
   - IP de Tailscale como node-ip
   - TLS SANs múltiples (Tailscale, local, pública)
   - Flannel sobre Tailscale
4. Instala Cert-Manager automáticamente
5. Configura kubeconfig en `~/.kube/config`

**IMPORTANTE**: Al final muestra:
```
Node token: K10xxxxxxxxx::server:xxxxxxxx
Master IP: 100.106.200.19
```

**GUARDA ESTOS VALORES** - los necesitas para el worker.

**Verificar**:
```bash
kubectl get nodes
kubectl get pods -A
sudo systemctl status k3s
```

### Paso 2: Instalar Worker(s)

**Script**: `01-resinstall-worker-sqlite.sh`

**ANTES DE EJECUTAR**, edita el script y actualiza estas 3 variables:

```bash
USER="andres"                                    # Tu usuario SSH
MASTER_TS_IP="100.106.200.19"                    # IP Tailscale del master
K3S_TOKEN="K10xxx...::server:xxx"                # Token del master
```

Luego ejecuta:
```bash
chmod +x 01-resinstall-worker-sqlite.sh
./01-resinstall-worker-sqlite.sh
```

**Qué hace**:
1. Desinstala K3s anterior (si existe)
2. Verifica conectividad con el master (ping + curl)
3. Instala K3s Agent conectado al master
4. Copia kubeconfig desde el master vía SCP
5. Actualiza el kubeconfig para usar la IP del master

**Verificar**:
```bash
kubectl get nodes
# Deberías ver master + worker
```

### Paso 3: Instalar Longhorn (Storage Distribuido)

**Script**: `03-install-longhorn.sh`

**EJECUTAR SOLO EN EL MASTER**:

```bash
chmod +x 03-install-longhorn.sh
./03-install-longhorn.sh
```

**Qué hace**:
1. Instala CLI `longhornctl`
2. Escala CoreDNS a 2 réplicas
3. Verifica prerrequisitos (`longhornctl check preflight`)
4. Instala Longhorn v1.10.0
5. Espera a que todos los pods estén ready
6. Crea servicio NodePort en puerto 30080
7. Abre el dashboard en el navegador

**Acceder al Dashboard**:
```bash
# El NodePort solo funciona en el MASTER (no en workers)
http://<master-hostname>:30080
# Ejemplo: http://lenovo-g400:30080
```

**Verificar**:
```bash
kubectl get pods -n longhorn-system
kubectl get pv
kubectl get nodes.longhorn.io -n longhorn-system
```

### Paso 4: Cert-Manager (Opcional - ya incluido en master)

**Script**: `02-install-cert-manager.sh`

Ya se instala automáticamente con el master, pero si necesitas reinstalarlo:

```bash
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.19.1/cert-manager.yaml
kubectl wait --for=condition=ready pod -l app.kubernetes.io/instance=cert-manager -n cert-manager --timeout=300s
```

## Configuración

### Archivos de Configuración

#### 04-longhorn-ingress-nodeport.yml

Servicio NodePort para acceder al dashboard de Longhorn.

```yaml
# Expone Longhorn UI en puerto 30080
# SOLO funciona en nodos MASTER (limitación de K3s)
```

Aplicar:
```bash
kubectl apply -f 04-longhorn-ingress-nodeport.yml
```

### Variables Importantes en los Scripts

**Master** (`00-reinstall-master-k3s-sqlite.sh`):
- `MASTER_TS_IP`: IP de Tailscale del master (auto-detectada)
- `LOCAL_IP`: IP local de la máquina (auto-detectada)
- `PUBLIC_IP`: IP pública IPv4 (auto-detectada)

**Worker** (`01-resinstall-worker-sqlite.sh`):
- `USER`: Usuario SSH para copiar kubeconfig
- `MASTER_TS_IP`: **DEBES EDITARLO** con la IP del master
- `K3S_TOKEN`: **DEBES EDITARLO** con el token del master

## Comandos Útiles

### Información del Cluster

```bash
# Nodos
kubectl get nodes -o wide

# Todos los pods
kubectl get pods -A -o wide

# Servicios
kubectl get svc -A

# Estado de K3s
sudo systemctl status k3s         # Master
sudo systemctl status k3s-agent   # Worker

# Logs de K3s
sudo journalctl -u k3s -f         # Master
sudo journalctl -u k3s-agent -f   # Worker
```

### Tailscale

```bash
# Ver IP de Tailscale
tailscale ip -4

# Estado de la red
tailscale status

# Probar conectividad
ping $(tailscale ip -4)

# Ver rutas
ip route show dev tailscale0
```

### Longhorn

```bash
# Pods de Longhorn
kubectl get pods -n longhorn-system -o wide

# Volúmenes
kubectl get pv
kubectl get pvc -A

# Nodos de Longhorn
kubectl get nodes.longhorn.io -n longhorn-system

# Logs
kubectl logs -n longhorn-system -l app=longhorn-manager --tail=50
```

### Obtener Info del Master (para agregar más workers)

```bash
# Token
sudo cat /var/lib/rancher/k3s/server/node-token

# IP de Tailscale
tailscale ip -4

# IP del API Server
kubectl cluster-info
```

### Depuración

```bash
# Describir un recurso
kubectl describe pod <pod-name> -n <namespace>
kubectl describe node <node-name>

# Logs de un pod
kubectl logs <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous    # Pod anterior

# Shell en un pod
kubectl exec -it <pod-name> -n <namespace> -- /bin/sh

# Eventos del cluster
kubectl get events -A --sort-by='.lastTimestamp'

# Uso de recursos
kubectl top nodes
kubectl top pods -A

# Ver uso de memoria de K3s
./get-memory.sh
```

### Kubeconfig

```bash
# Ver configuración actual
cat ~/.kube/config

# Contexto actual
kubectl config current-context

# Cambiar servidor en kubeconfig (útil para workers)
sed -i "s/127.0.0.1/<MASTER_TS_IP>/g" ~/.kube/config
```

## Troubleshooting

### Worker no puede conectar al master

```
Error: Unable to connect to the server: dial tcp 100.106.200.19:6443: i/o timeout
```

**Diagnóstico**:
```bash
# 1. Verificar Tailscale
tailscale status
tailscale ping <MASTER_TS_IP>

# 2. Verificar conectividad
ping -c 4 <MASTER_TS_IP>

# 3. Verificar puerto 6443
curl -k https://<MASTER_TS_IP>:6443
# Debe responder (aunque sea error de auth)

# 4. Verificar firewall
sudo iptables -L -n | grep 6443
```

**Solución**:
- Asegurar que Tailscale esté activo en ambos nodos
- Verificar que no haya firewall bloqueando el puerto 6443
- Revisar que la IP del master sea correcta en el script del worker

### Pods de Longhorn en CrashLoopBackOff

```bash
# Ver error
kubectl describe pod <longhorn-pod> -n longhorn-system
```

**Causa común**: Faltan módulos del kernel

**Solución**:
```bash
# EN TODOS LOS NODOS
sudo modprobe nfs
sudo modprobe dm_crypt

# Verificar
lsmod | grep nfs
lsmod | grep dm_crypt

# Si faltaban, reiniciar pods
kubectl delete pods -n longhorn-system --all
```

### Namespace `longhorn-system` stuck en Terminating

**Solución 1 - Script automático**:
```bash
./uninstall-longhorn.sh force
```

**Solución 2 - Manual**:
```bash
# Eliminar finalizers
kubectl get namespace longhorn-system -o json | \
  sed 's/"finalizers": \[[^]]*\]/"finalizers": []/' | \
  kubectl replace --raw "/api/v1/namespaces/longhorn-system/finalize" -f -
```

### NodePort no funciona en el worker

**Esto es NORMAL en K3s**. Los NodePorts solo funcionan en nodos master/server.

**Solución**: Accede siempre usando la IP/hostname del master:
```bash
http://<master-hostname>:30080
```

### Flannel/CNI no funciona

```bash
# Ver interfaces
ip link show cni0
ip link show flannel.1
ip link show tailscale0

# Ver rutas
ip route show | grep flannel

# Reiniciar red
sudo ip link delete cni0
sudo ip link delete flannel.1
sudo systemctl restart k3s  # o k3s-agent
```

### Certificados TLS inválidos

```
x509: certificate is valid for X, Y, not for Z
```

**Solución**: Reinstalar el master. El script ya incluye múltiples SANs automáticamente.

### Pods no se pueden comunicar entre nodos

**Verificar Flannel**:
```bash
# En master
kubectl get pods -n kube-system | grep flannel
kubectl logs -n kube-system -l app=flannel

# Ver configuración de Flannel
kubectl get configmap -n kube-flannel kube-flannel-cfg -o yaml
```

**Verificar que Tailscale esté siendo usado**:
```bash
# Debe mostrar tailscale0
kubectl get nodes -o jsonpath='{.items[*].status.addresses[?(@.type=="InternalIP")].address}'
```

## Desinstalación

### Opción 1: Desinstalar Todo (K3s completo)

**En cada nodo** (master y workers):

```bash
chmod +x uninstall.sh
./uninstall.sh
```

**Qué hace**:
- Ejecuta scripts oficiales de K3s (`k3s-uninstall.sh`, `k3s-agent-uninstall.sh`)
- Limpia interfaces de red (cni0, flannel.1)
- Elimina configuraciones CNI
- Borra kubeconfig del usuario
- Limpia archivos temporales

### Opción 2: Desinstalar Solo Longhorn

**Tres modos disponibles**:

```bash
# Modo normal (recomendado)
./uninstall-longhorn.sh normal

# Modo forzado (si hay problemas)
./uninstall-longhorn.sh force

# Solo verificar estado (no elimina nada)
./uninstall-longhorn.sh clean
```

**Diferencias**:
- `normal`: Elimina usando el manifiesto oficial
- `force`: Elimina agresivamente (finalizers, CRDs, etc.)
- `clean`: Solo muestra qué hay instalado

### Desinstalación Manual Completa

```bash
# 1. Detener servicio
sudo systemctl stop k3s        # Master
sudo systemctl stop k3s-agent  # Worker

# 2. Scripts oficiales
sudo /usr/local/bin/k3s-killall.sh
sudo /usr/local/bin/k3s-uninstall.sh        # Master
sudo /usr/local/bin/k3s-agent-uninstall.sh  # Worker

# 3. Limpiar red
sudo ip link delete cni0 2>/dev/null || true
sudo ip link delete flannel.1 2>/dev/null || true
sudo rm -rf /etc/cni/net.d /var/lib/cni /run/flannel

# 4. Limpiar configuraciones
rm -rf ~/.kube
sudo rm -rf /etc/rancher /var/lib/rancher /etc/k3s
```

## Estructura del Proyecto

```
.
├── README.md                              # Esta guía
├── 00-reinstall-master-k3s-sqlite.sh      # Instala K3s master + cert-manager
├── 01-resinstall-worker-sqlite.sh         # Instala K3s worker
├── 02-install-cert-manager.sh             # Instala cert-manager standalone
├── 03-install-longhorn.sh                 # Instala Longhorn storage
├── 04-longhorn-ingress-nodeport.yml       # NodePort para Longhorn UI
├── uninstall.sh                           # Desinstala K3s completo
├── uninstall-longhorn.sh                  # Desinstala Longhorn (3 modos)
├── force-remove-longhorn.sh               # Eliminación agresiva de Longhorn
├── get-memory.sh                          # Muestra uso de RAM de K3s
└── README-UNINSTALL-SCRIPTS.md            # Documentación de desinstalación
```

## Scripts - Resumen Rápido

| Script | Ejecutar En | Qué Hace | Editar Antes |
|--------|-------------|----------|--------------|
| `00-reinstall-master-k3s-sqlite.sh` | Master | Instala K3s server + cert-manager | No |
| `01-resinstall-worker-sqlite.sh` | Worker | Instala K3s agent | **SÍ** (USER, MASTER_TS_IP, K3S_TOKEN) |
| `02-install-cert-manager.sh` | Master | Instala cert-manager | No |
| `03-install-longhorn.sh` | Master | Instala Longhorn + NodePort | No |
| `uninstall.sh` | Cualquiera | Desinstala K3s | No |
| `uninstall-longhorn.sh` | Master | Desinstala Longhorn | No |
| `get-memory.sh` | Cualquiera | Muestra RAM usada | No |

## Notas Importantes

### Puertos

| Puerto | Servicio | Nodo | Descripción |
|--------|----------|------|-------------|
| 6443 | API Server | Master | Kubernetes API |
| 10250 | kubelet | Todos | Comunicación de nodos |
| 8472 | Flannel VXLAN | Todos | CNI overlay network |
| 30080 | Longhorn UI | Master | Dashboard (NodePort) |

### Seguridad

- El **token de K3s es sensible** - no lo expongas públicamente
- El **kubeconfig contiene credenciales de admin** - permisos 600
- **Tailscale encripta** toda la comunicación entre nodos
- Los scripts requieren **sudo** - revisa antes de ejecutar

### Limitaciones de K3s

1. **NodePorts solo funcionan en masters** - Los nodos agent/worker no exponen NodePorts
2. **Traefik incluido por defecto** - Puedes deshabilitarlo si quieres otro ingress
3. **SQLite por defecto** - Para HA usa etcd o MySQL/Postgres externo

### Recursos Mínimos

- **Master**: 2 CPU, 4GB RAM, 20GB disco
- **Worker**: 2 CPU, 2GB RAM, 10GB disco
- **Longhorn por nodo**: +2GB RAM, espacio de disco para volúmenes

## Verificación Post-Instalación

Después de instalar todo, verifica que esté funcionando:

```bash
# 1. Nodos listos
kubectl get nodes
# Todos deben estar "Ready"

# 2. Pods del sistema funcionando
kubectl get pods -n kube-system
kubectl get pods -n cert-manager
kubectl get pods -n longhorn-system
# Todos deben estar "Running"

# 3. Crear un pod de prueba
kubectl run nginx --image=nginx --restart=Never
kubectl wait --for=condition=Ready pod/nginx --timeout=60s
kubectl get pod nginx -o wide
# Debe estar "Running"

# 4. Probar storage con Longhorn
cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: test-pvc
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn
  resources:
    requests:
      storage: 1Gi
EOF

kubectl get pvc test-pvc
# Debe estar "Bound"

# 5. Limpiar pruebas
kubectl delete pod nginx
kubectl delete pvc test-pvc
```

## Referencias

- **K3s**: https://docs.k3s.io/
- **Tailscale**: https://tailscale.com/kb/
- **Longhorn**: https://longhorn.io/docs/
- **Cert-Manager**: https://cert-manager.io/docs/
- **Kubernetes**: https://kubernetes.io/docs/

## Cheatsheet Final

```bash
# Ver todo el cluster
kubectl get all -A

# Ver nodos con detalle
kubectl get nodes -o wide

# Ver cuál pod está en qué nodo
kubectl get pods -A -o wide

# Logs de un deployment
kubectl logs -n <namespace> deployment/<name> --tail=50 -f

# Reiniciar un deployment
kubectl rollout restart deployment/<name> -n <namespace>

# Escalar un deployment
kubectl scale deployment/<name> --replicas=3 -n <namespace>

# Ver configuración de un recurso
kubectl get <resource> <name> -n <namespace> -o yaml

# Editar un recurso
kubectl edit <resource> <name> -n <namespace>

# Eliminar recursos por label
kubectl delete pods -l app=myapp -n <namespace>

# Ver todos los CRDs instalados
kubectl get crds

# Ver recursos de un CRD específico
kubectl get <crd-name> -A
```

---

**Última actualización**: 2025-11-02

**Tip**: Guarda este README en favoritos. Cuando olvides cómo funciona algo, empieza por aquí.
