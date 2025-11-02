kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.19.1/cert-manager.yaml
kubectl wait --for=condition=ready pod -l app.kubernetes.io/instance=cert-manager -n cert-manager --timeout=300s
# helm repo add jetstack https://charts.jetstack.io
# helm repo update
# helm install cert-manager oci://quay.io/jetstack/charts/cert-manager \
#   --version v1.19.1 \
#   --namespace cert-manager \
#   --create-namespace \
#   --set crds.enabled=true
# kubectl get pods -n cert-manager
# kubectl get crds | grep cert-manager


# helm uninstall cert-manager -n cert-manager
# kubectl delete namespace cert-manager
# helm repo remove jetstack
# kubectl delete crd \
#   certificaterequests.cert-manager.io \
#   certificates.cert-manager.io \
#   challenges.acme.cert-manager.io \
#   clusterissuers.cert-manager.io \
#   issuers.cert-manager.io \
#   orders.acme.cert-manager.io
