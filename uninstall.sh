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
