#!/bin/bash

################################################################################
# Script Unificado de Desinstalación de Longhorn
################################################################################
#
# Este script maneja la desinstalación completa de Longhorn en k3s/k8s
# Incluye múltiples modos de operación para diferentes escenarios
#
# Uso:
#   ./uninstall-longhorn.sh [MODO]
#
# Modos disponibles:
#   normal  - Intenta desinstalación estándar (por defecto)
#   force   - Fuerza la eliminación completa (para casos problemáticos)
#   clean   - Solo verifica y muestra el estado actual
#
# Ejemplos:
#   ./uninstall-longhorn.sh
#   ./uninstall-longhorn.sh force
#   ./uninstall-longhorn.sh clean
#
################################################################################

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Modo de operación (normal, force, clean)
MODE="${1:-normal}"

# Lista completa de CRDs de Longhorn
LONGHORN_CRDS=(
    "backuptargets.longhorn.io"
    "engineimages.longhorn.io"
    "nodes.longhorn.io"
    "backingimagedatasources.longhorn.io"
    "backingimagemanagers.longhorn.io"
    "backingimages.longhorn.io"
    "backupbackingimages.longhorn.io"
    "backups.longhorn.io"
    "backupvolumes.longhorn.io"
    "engines.longhorn.io"
    "instancemanagers.longhorn.io"
    "orphans.longhorn.io"
    "recurringjobs.longhorn.io"
    "replicas.longhorn.io"
    "settings.longhorn.io"
    "sharemanagers.longhorn.io"
    "snapshots.longhorn.io"
    "supportbundles.longhorn.io"
    "systembackups.longhorn.io"
    "systemrestores.longhorn.io"
    "volumeattachments.longhorn.io"
    "volumes.longhorn.io"
)

################################################################################
# Funciones auxiliares
################################################################################

print_header() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
}

print_step() {
    echo -e "${GREEN}[✓] $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}[!] $1${NC}"
}

print_error() {
    echo -e "${RED}[✗] $1${NC}"
}

print_info() {
    echo -e "${BLUE}[i] $1${NC}"
}

check_kubectl() {
    if ! command -v kubectl &> /dev/null; then
        print_error "kubectl no está instalado o no está en el PATH"
        exit 1
    fi
}

verify_cleanup() {
    local all_clean=true

    echo ""
    print_header "Verificación Final"

    # Verificar namespaces
    echo "Namespaces:"
    if kubectl get namespaces 2>/dev/null | grep -q longhorn; then
        kubectl get namespaces | grep longhorn
        all_clean=false
    else
        print_step "No hay namespaces de Longhorn"
    fi
    echo ""

    # Verificar CRDs
    echo "CRDs:"
    if kubectl get crd 2>/dev/null | grep -q longhorn; then
        kubectl get crd | grep longhorn
        all_clean=false
    else
        print_step "No hay CRDs de Longhorn"
    fi
    echo ""

    # Verificar webhooks de validación
    echo "Webhooks de validación:"
    if kubectl get validatingwebhookconfigurations 2>/dev/null | grep -q longhorn; then
        kubectl get validatingwebhookconfigurations | grep longhorn
        all_clean=false
    else
        print_step "No hay webhooks de validación de Longhorn"
    fi
    echo ""

    # Verificar webhooks de mutación
    echo "Webhooks de mutación:"
    if kubectl get mutatingwebhookconfigurations 2>/dev/null | grep -q longhorn; then
        kubectl get mutatingwebhookconfigurations | grep longhorn
        all_clean=false
    else
        print_step "No hay webhooks de mutación de Longhorn"
    fi
    echo ""

    # Verificar pods
    echo "Pods:"
    if kubectl get pods --all-namespaces 2>/dev/null | grep -q longhorn; then
        kubectl get pods --all-namespaces | grep longhorn
        all_clean=false
    else
        print_step "No hay pods de Longhorn"
    fi
    echo ""

    if [ "$all_clean" = true ]; then
        print_step "Longhorn ha sido completamente eliminado"
        return 0
    else
        print_warning "Algunos componentes de Longhorn aún están presentes"
        return 1
    fi
}

delete_webhooks() {
    print_info "Eliminando webhooks de validación y mutación..."
    kubectl delete validatingwebhookconfigurations longhorn-webhook-validator --ignore-not-found=true 2>/dev/null || true
    kubectl delete mutatingwebhookconfigurations longhorn-webhook-mutator --ignore-not-found=true 2>/dev/null || true
    print_step "Webhooks eliminados"
}

delete_manifest() {
    print_info "Eliminando recursos de Longhorn desde el manifiesto..."
    kubectl delete -f https://raw.githubusercontent.com/longhorn/longhorn/v1.10.0/deploy/longhorn.yaml --ignore-not-found=true 2>/dev/null || true
    print_step "Recursos del manifiesto procesados"
}

delete_crd_instances() {
    print_info "Eliminando instancias de recursos personalizados..."
    local instances_found=false

    for CRD_NAME in "${LONGHORN_CRDS[@]}"; do
        if kubectl get crd "$CRD_NAME" &>/dev/null; then
            local RESOURCE_NAME=$(echo "$CRD_NAME" | cut -d'.' -f1)
            local INSTANCES=$(kubectl get "$RESOURCE_NAME" -A -o name 2>/dev/null || true)

            if [ -n "$INSTANCES" ]; then
                instances_found=true
                echo "  Procesando $CRD_NAME..."

                while IFS= read -r INSTANCE; do
                    if [ -n "$INSTANCE" ]; then
                        # Extraer namespace y nombre del formato namespace/resource/name
                        local NS=$(kubectl get "$RESOURCE_NAME" -A -o jsonpath="{.items[?(@.metadata.name=='$(basename $INSTANCE)')].metadata.namespace}" 2>/dev/null | awk '{print $1}')
                        local NAME=$(basename "$INSTANCE")

                        if [ -n "$NS" ] && [ -n "$NAME" ]; then
                            kubectl patch "$RESOURCE_NAME" "$NAME" -n "$NS" -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null || true
                            kubectl delete "$RESOURCE_NAME" "$NAME" -n "$NS" --force --grace-period=0 2>/dev/null || true
                        fi
                    fi
                done <<< "$INSTANCES"
            fi
        fi
    done

    if [ "$instances_found" = true ]; then
        print_step "Instancias de recursos eliminadas"
    else
        print_step "No se encontraron instancias de recursos"
    fi
}

delete_crds() {
    print_info "Eliminando finalizers y CRDs..."
    local crds_found=false

    for CRD_NAME in "${LONGHORN_CRDS[@]}"; do
        if kubectl get crd "$CRD_NAME" &>/dev/null; then
            crds_found=true
            kubectl patch crd "$CRD_NAME" -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null || true
            kubectl delete crd "$CRD_NAME" --force --grace-period=0 2>/dev/null || true
        fi
    done

    # También eliminar cualquier CRD de Longhorn que no esté en la lista
    local OTHER_CRDS=$(kubectl get crd -o name 2>/dev/null | grep longhorn || true)
    if [ -n "$OTHER_CRDS" ]; then
        crds_found=true
        for CRD in $OTHER_CRDS; do
            kubectl patch "$CRD" -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null || true
            kubectl delete "$CRD" --force --grace-period=0 2>/dev/null || true
        done
    fi

    if [ "$crds_found" = true ]; then
        print_step "CRDs eliminados"
    else
        print_step "No se encontraron CRDs"
    fi
}

delete_namespace() {
    print_info "Verificando namespace longhorn-system..."

    if kubectl get namespace longhorn-system &>/dev/null; then
        echo "  Namespace existe, procediendo a eliminar..."

        # Eliminar todos los recursos del namespace
        kubectl delete all --all -n longhorn-system --force --grace-period=0 2>/dev/null || true

        # Intentar eliminación normal primero
        kubectl delete namespace longhorn-system --timeout=30s 2>/dev/null || {
            print_warning "Timeout alcanzado, forzando eliminación..."

            # Eliminar finalizers del namespace
            kubectl get namespace longhorn-system -o json 2>/dev/null | \
                sed 's/"finalizers": \[[^]]*\]/"finalizers": []/' | \
                kubectl replace --raw "/api/v1/namespaces/longhorn-system/finalize" -f - 2>/dev/null || true

            # Forzar eliminación
            kubectl delete namespace longhorn-system --force --grace-period=0 --ignore-not-found=true 2>/dev/null || true
        }

        print_step "Namespace eliminado"
    else
        print_step "Namespace no existe"
    fi
}

################################################################################
# Modos de operación
################################################################################

mode_clean() {
    print_header "Modo: Verificación"
    print_info "Mostrando estado actual de Longhorn..."
    verify_cleanup
}

mode_normal() {
    print_header "Modo: Desinstalación Normal"
    print_warning "IMPORTANTE: Este script eliminará webhooks primero para evitar bloqueos"
    echo ""

    # Paso 1: Eliminar webhooks (CRÍTICO)
    delete_webhooks
    echo ""

    # Paso 2: Eliminar recursos desde el manifiesto
    delete_manifest
    echo ""

    # Paso 3: Verificar y limpiar CRDs restantes
    print_info "Verificando CRDs restantes..."
    local REMAINING_CRDS=$(kubectl get crd -o name 2>/dev/null | grep longhorn || true)

    if [ -n "$REMAINING_CRDS" ]; then
        print_warning "Se encontraron CRDs restantes, procediendo a eliminarlos..."
        delete_crds
    else
        print_step "No hay CRDs restantes"
    fi
    echo ""

    # Paso 4: Limpiar namespace
    delete_namespace
    echo ""

    # Paso 5: Verificación final
    echo "Esperando a que se completen las eliminaciones..."
    sleep 3
    verify_cleanup
}

mode_force() {
    print_header "Modo: Desinstalación Forzada"
    print_warning "Este modo eliminará todos los componentes de Longhorn de forma agresiva"
    echo ""

    # Paso 1: Eliminar webhooks
    delete_webhooks
    echo ""

    # Paso 2: Eliminar recursos desde el manifiesto
    delete_manifest
    echo ""

    # Paso 3: Eliminar instancias de recursos personalizados
    delete_crd_instances
    echo ""

    # Paso 4: Eliminar CRDs
    delete_crds
    echo ""

    # Paso 5: Eliminar namespace
    delete_namespace
    echo ""

    # Paso 6: Verificación final
    echo "Esperando a que se completen las eliminaciones..."
    sleep 3
    verify_cleanup
}

################################################################################
# Main
################################################################################

main() {
    check_kubectl

    case "$MODE" in
        normal)
            mode_normal
            ;;
        force)
            mode_force
            ;;
        clean)
            mode_clean
            ;;
        *)
            print_error "Modo desconocido: $MODE"
            echo ""
            echo "Uso: $0 [normal|force|clean]"
            echo ""
            echo "Modos disponibles:"
            echo "  normal  - Desinstalación estándar (por defecto)"
            echo "  force   - Desinstalación forzada (para casos problemáticos)"
            echo "  clean   - Solo verificar estado actual"
            exit 1
            ;;
    esac
}

# Ejecutar
main
