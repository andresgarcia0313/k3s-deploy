# Ejecutar en el master
sudo rm -f /usr/local/bin/longhornctl
curl -L -o longhornctl   https://github.com/longhorn/cli/releases/latest/download/longhornctl-linux-amd64
chmod +x longhornctl
sudo mv longhornctl /usr/local/bin/longhornctl
kubectl scale deployment coredns -n kube-system --replicas=2
kubectl create namespace longhorn-system

# EN CADA NODO (MASTER Y WORKER)
# Instalar nfs-common
sudo apt install -y nfs-common watchdog
# Cargar en este instante los módulos del kernel
sudo modprobe nfs
sudo modprobe dm_crypt
# Carguen automáticamente al reiniciar
echo "nfs" | sudo tee -a /etc/modules
echo "dm_crypt" | sudo tee -a /etc/modules
# En ambos nodos verificar que están cargados:
lsmod | grep nfs
lsmod | grep dm_crypt


longhornctl check preflight
kubectl apply -f https://raw.githubusercontent.com/longhorn/longhorn/v1.10.0/deploy/longhorn.yaml
# Esperar a que todos los pods estén en estado Running
kubectl wait --for=condition=ready pod --all -n longhorn-system --timeout=600s
# Ver el estado de los pods en longhorn-system hasta que todos estén en Running
kubectl get pods --namespace longhorn-system --watch -o wide
sleep 120
kubectl apply -f longhorn-frontend-nodeport.yml
master_hostname=$(kubectl get nodes --no-headers | awk '$3 ~ /control-plane/ {print $1}')
xdg-open "http://$master_hostname:30080"
