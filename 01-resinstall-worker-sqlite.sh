#!/usr/bin/env bash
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

# WORKER WORKER WORKER WORKER WORKER WORKER WORKER

USER="andres"
MASTER_TS_IP="100.106.200.19"
ping -c 4 $MASTER_TS_IP
curl -k https://$MASTER_TS_IP:6443

K3S_TOKEN="K100173406e645964449c9a02c5f38bf757e23a129d9c0c17d49aa34a5dfa54c833::server:82832ab6448533b014ce4f210fc038ba"
WORKER_TS_IP=$(tailscale ip -4)

curl -sfL https://get.k3s.io | K3S_URL="https://${MASTER_TS_IP}:6443" K3S_TOKEN="${K3S_TOKEN}" INSTALL_K3S_EXEC="agent  --node-external-ip=${WORKER_TS_IP} --node-ip=${WORKER_TS_IP} --flannel-iface=tailscale0" sh -

sudo systemctl status k3s-agent -l --no-pager

mkdir -p $HOME/.kube
scp $USER@$MASTER_TS_IP:/home/$USER/.kube/config $HOME/.kube/config
sed -i "s/127.0.0.1/${MASTER_TS_IP}/g" $HOME/.kube/config
sed -i "s/0.0.0.0/${MASTER_TS_IP}/g" $HOME/.kube/config
kubectl get nodes
