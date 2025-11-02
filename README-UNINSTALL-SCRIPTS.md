# Script Unificado de Desinstalación de Longhorn

## Script Disponible

### uninstall-longhorn.sh (Script Unificado)
Script completo con múltiples modos de operación para manejar todos los escenarios de desinstalación.

---

## Modos de Uso

### 1. Modo Normal (Recomendado)
Desinstalación estándar que maneja correctamente webhooks y finalizers.

**Uso:**
```bash
./uninstall-longhorn.sh
# o explícitamente
./uninstall-longhorn.sh normal
```

**Características:**
- Elimina webhooks primero (crítico)
- Intenta desinstalación normal del manifiesto
- Maneja automáticamente CRDs restantes
- Limpia el namespace
- Incluye verificación final

**Cuándo usar:** Primera opción para cualquier desinstalación de Longhorn.

---

### 2. Modo Force (Solución de problemas)
Desinstalación agresiva para casos donde el modo normal falló.

**Uso:**
```bash
./uninstall-longhorn.sh force
```

**Características:**
- Elimina webhooks primero
- Elimina todas las instancias de recursos personalizados
- Elimina finalizers de todos los CRDs manualmente
- Fuerza la eliminación de todos los componentes
- Incluye verificación detallada

**Cuándo usar:**
- Cuando el modo normal falla
- Cuando el namespace queda en estado "Terminating"
- Cuando hay CRDs que no se eliminan
- Como último recurso para limpiar completamente

---

### 3. Modo Clean (Verificación)
Solo verifica el estado actual sin realizar cambios.

**Uso:**
```bash
./uninstall-longhorn.sh clean
```

**Características:**
- No modifica nada
- Muestra el estado actual de:
  - Namespaces
  - CRDs
  - Webhooks (validación y mutación)
  - Pods

**Cuándo usar:**
- Para verificar si Longhorn está instalado
- Después de una desinstalación para confirmar que fue exitosa
- Para diagnosticar qué componentes quedan

---

## Flujo Recomendado

```bash
# 1. Verificar estado actual
./uninstall-longhorn.sh clean

# 2. Intentar desinstalación normal
./uninstall-longhorn.sh normal

# 3. Si falla, verificar qué quedó
./uninstall-longhorn.sh clean

# 4. Si es necesario, usar modo forzado
./uninstall-longhorn.sh force

# 5. Verificación final
./uninstall-longhorn.sh clean
```

---

## Características del Script

### Colores en la Salida
El script usa colores para facilitar la lectura:
- 🔵 **Azul**: Información general y encabezados
- 🟢 **Verde**: Operaciones exitosas
- 🟡 **Amarillo**: Advertencias
- 🔴 **Rojo**: Errores

### Validaciones
- Verifica que `kubectl` esté instalado
- Maneja errores silenciosamente para evitar fallos en cascada
- Proporciona retroalimentación clara del progreso

### Seguridad
- Siempre elimina webhooks PRIMERO (crítico)
- No requiere confirmación (útil para automatización)
- Usa `--ignore-not-found` para evitar errores innecesarios

---

## Problema Resuelto

### Síntomas del Problema Original
- Namespace `longhorn-system` en estado "Terminating" permanente
- CRDs que no se eliminaban: `backuptargets.longhorn.io`, `engineimages.longhorn.io`, `nodes.longhorn.io`
- Errores sobre webhooks no encontrados:
  ```
  Internal error occurred: failed calling webhook "validator.longhorn.io":
  service "longhorn-admission-webhook" not found
  ```
- Comando `kubectl delete -f ...` fallaba repetidamente

### Causa Raíz
1. **Webhooks de validación activos** bloqueando las operaciones de eliminación
2. **Finalizers en los CRDs** (`customresourcecleanup.apiextensions.k8s.io`)
3. **Namespace con finalizers** que no podía completar la terminación

### Solución Implementada
El script sigue este orden específico:
1. ✅ Eliminar webhooks PRIMERO (crítico)
2. ✅ Eliminar recursos desde el manifiesto
3. ✅ Eliminar instancias de recursos personalizados (modo force)
4. ✅ Eliminar finalizers de los CRDs
5. ✅ Forzar eliminación de CRDs
6. ✅ Limpiar namespace con manejo de finalizers

---

## Verificación Post-Desinstalación

El script incluye verificación automática, pero también puedes ejecutar manualmente:

```bash
# Usar el modo clean
./uninstall-longhorn.sh clean

# O verificar manualmente
kubectl get namespaces | grep longhorn
kubectl get crd | grep longhorn
kubectl get validatingwebhookconfigurations | grep longhorn
kubectl get mutatingwebhookconfigurations | grep longhorn
kubectl get all -A | grep longhorn
```

**Resultado esperado:** Todos los comandos deben retornar vacío o mostrar mensajes de éxito.

---

## Componentes Eliminados

### CustomResourceDefinitions (22 total)
- backuptargets.longhorn.io
- engineimages.longhorn.io
- nodes.longhorn.io
- backingimagedatasources.longhorn.io
- backingimagemanagers.longhorn.io
- backingimages.longhorn.io
- backupbackingimages.longhorn.io
- backups.longhorn.io
- backupvolumes.longhorn.io
- engines.longhorn.io
- instancemanagers.longhorn.io
- orphans.longhorn.io
- recurringjobs.longhorn.io
- replicas.longhorn.io
- settings.longhorn.io
- sharemanagers.longhorn.io
- snapshots.longhorn.io
- supportbundles.longhorn.io
- systembackups.longhorn.io
- systemrestores.longhorn.io
- volumeattachments.longhorn.io
- volumes.longhorn.io

### Webhooks
- longhorn-webhook-validator (ValidatingWebhookConfiguration)
- longhorn-webhook-mutator (MutatingWebhookConfiguration)

### Namespace
- longhorn-system (y todos sus recursos)

---

## Ejemplos de Salida

### Modo Clean (Verificación exitosa)
```
========================================
Modo: Verificación
========================================

[i] Mostrando estado actual de Longhorn...

========================================
Verificación Final
========================================

Namespaces:
[✓] No hay namespaces de Longhorn

CRDs:
[✓] No hay CRDs de Longhorn

Webhooks de validación:
[✓] No hay webhooks de validación de Longhorn

Webhooks de mutación:
[✓] No hay webhooks de mutación de Longhorn

Pods:
[✓] No hay pods de Longhorn

[✓] Longhorn ha sido completamente eliminado
```

### Modo Normal (Desinstalación exitosa)
```
========================================
Modo: Desinstalación Normal
========================================

[!] IMPORTANTE: Este script eliminará webhooks primero para evitar bloqueos

[i] Eliminando webhooks de validación y mutación...
[✓] Webhooks eliminados

[i] Eliminando recursos de Longhorn desde el manifiesto...
[✓] Recursos del manifiesto procesados

[i] Verificando CRDs restantes...
[✓] No hay CRDs restantes

[i] Verificando namespace longhorn-system...
[✓] Namespace no existe

Esperando a que se completen las eliminaciones...

========================================
Verificación Final
========================================
...
[✓] Longhorn ha sido completamente eliminado
```

---

## Documentación Adicional

Para un análisis técnico detallado del problema, ver:
- [LONGHORN-UNINSTALL-ANALYSIS.md](LONGHORN-UNINSTALL-ANALYSIS.md)

---

## Notas Importantes

### Orden Crítico
El orden de eliminación es fundamental para el éxito:
1. **SIEMPRE** eliminar webhooks primero
2. Luego eliminar recursos del manifiesto
3. Después eliminar instancias y finalizers
4. Finalmente eliminar CRDs y namespace

### Comandos que NO Funcionan Solos
Estos comandos fallan cuando hay webhooks activos:
```bash
# ❌ Falla - webhooks bloquean la eliminación
kubectl delete -f https://raw.githubusercontent.com/.../longhorn.yaml

# ❌ Falla - finalizers no se eliminan automáticamente
kubectl delete crd <name> --force --grace-period=0

# ❌ Falla - namespace queda en "Terminating"
kubectl delete namespace longhorn-system
```

### Por Qué el Script Funciona
✅ Elimina webhooks primero
✅ Maneja finalizers explícitamente
✅ Fuerza eliminación cuando es necesario
✅ Sigue el orden correcto de operaciones

---

## Automatización

El script puede usarse en pipelines CI/CD:

```bash
# En scripts automatizados
./uninstall-longhorn.sh force

# Verificar código de salida
if ./uninstall-longhorn.sh clean; then
    echo "Longhorn eliminado exitosamente"
else
    echo "Algunos componentes aún están presentes"
    exit 1
fi
```

---

## Solución de Problemas

### Si el script falla en modo normal:
1. Ejecutar en modo force: `./uninstall-longhorn.sh force`
2. Verificar permisos de kubectl
3. Revisar logs del cluster: `kubectl get events -A | grep longhorn`

### Si componentes persisten después del modo force:
1. Verificar cuáles quedan: `./uninstall-longhorn.sh clean`
2. Eliminar webhooks manualmente:
   ```bash
   kubectl delete validatingwebhookconfigurations longhorn-webhook-validator
   kubectl delete mutatingwebhookconfigurations longhorn-webhook-mutator
   ```
3. Ejecutar el script nuevamente

### Si el namespace queda en "Terminating":
```bash
kubectl get namespace longhorn-system -o json | \
    sed 's/"finalizers": \[[^]]*\]/"finalizers": []/' | \
    kubectl replace --raw "/api/v1/namespaces/longhorn-system/finalize" -f -
```
