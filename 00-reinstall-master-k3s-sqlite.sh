#!/usr/bin/env bash
IFS=$'\n\t'

# Pide credenciales sudo y las refresca; se revocan al salir.
sudo -v
trap 'sudo -k || true' EXIT

# 1) Desinstalación oficial (best-effort)
for s in /usr/local/bin/k3s-killall.sh \
  /usr/local/bin/k3s-uninstall.sh \
  /usr/local/bin/k3s-agent-uninstall.sh; do
  sudo test -x "$s" && sudo "$s" || true
done

# 2) Limpiar token y carpeta añadidos por tu instalador
sudo rm -f /etc/k3s/token || true
sudo rmdir /etc/k3s 2>/dev/null || true

# 3) Limpieza de red/CNI (los scripts oficiales suelen hacerlo; aquí reforzamos)
for link in cni0 flannel.1; do
  sudo ip link show "$link" &>/dev/null && sudo ip link delete "$link" || true
done
sudo rm -rf /etc/cni/net.d /var/lib/cni /run/flannel 2>/dev/null || true

# 4) Limpieza en la cuenta del usuario que ejecuta (sin dejar root “activo”)
TARGET_USER="${SUDO_USER:-$USER}"
sudo -u "$TARGET_USER" bash -eu -o pipefail -c '
  # Quitar el export añadido por el instalador (si existe)
  if [ -f "$HOME/.bashrc" ]; then
    sed -i "/^export KUBECONFIG=\$HOME\/\.kube\/config$/d" "$HOME/.bashrc" || true
  fi
  # Eliminar kubeconfig solo si apunta al K3s local
  if [ -f "$HOME/.kube/config" ] && grep -qE "server:\s*https?://127\.0\.0\.1:6443" "$HOME/.kube/config"; then
    rm -f "$HOME/.kube/config" || true
  fi
  rmdir "$HOME/.kube" 2>/dev/null || true
  rm -f ./token.txt ./hostname-nodo1.txt 2>/dev/null || true
'

echo "✅ K3s desinstalado, red/CNI y rastros limpiados. Credenciales sudo revocadas."



# Master
MASTER_TS_IP=$(tailscale ip -4)
LOCAL_IP=$(hostname -I | awk '{print $1}')
PUBLIC_IP=$(curl -4 -s ifconfig.me)
PUBLIC_IPV6=$(curl -s ifconfig.me)

curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server \
    --node-ip=${MASTER_TS_IP} \
    --node-external-ip=${LOCAL_IP} \
    --bind-address=0.0.0.0 \
    --tls-san=${MASTER_TS_IP} \
    --tls-san=${LOCAL_IP} \
    --tls-san=${PUBLIC_IP} \
    --tls-san=${PUBLIC_IPV6} \
    --flannel-iface=tailscale0 \
    --advertise-address=${MASTER_TS_IP} " sh -
echo "Iniciando ..."
echo "Esperando a que el cluster esté listo..."
sleep 15
sudo systemctl status k3s -l --no-pager

kubectl wait --for=condition=Ready nodes --all --timeout=120s
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.19.1/cert-manager.yaml

mkdir -p $HOME/.kube
sudo cp /etc/rancher/k3s/k3s.yaml $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
chmod 600 $HOME/.kube/config
kubectl label node lenovo-ideapad node-role.kubernetes.io/worker=worker
kubectl get nodes

echo "Node token:"
sudo cat /var/lib/rancher/k3s/server/node-token
echo "Master IP:"
echo $(tailscale ip -4)
echo "Current user:"
whoami

