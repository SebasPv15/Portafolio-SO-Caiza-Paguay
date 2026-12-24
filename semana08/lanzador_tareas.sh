#!/usr/bin/env bash
# ==============================================================================
# Archivo: lanzador_tareas.sh
# Autores: Bryan Caiza y Sebastián Paguay (Grupo GR1)
# Fecha:   24/12/2026
# Uso IA:  Asistencia puntual para revisión de sintaxis Bash y manejo de wait -n -p.
# Propósito: Deber 8 - Lanzador de tareas concurrentes en Linux (4 secciones).
# Código de salida: 0 = todas OK | 1 = alguna falló | 2 = error de uso.
# ==============================================================================

set -u

# Verificar argumentos (error de uso -> exit 2)
if [[ $# -ne 1 || ! -f "$1" ]]; then
    echo "Uso: $0 <archivo_de_tareas.txt>" >&2
    exit 2
fi

ARCHIVO_TAREAS="$1"
declare -a TAREAS=()
declare -A PID_TAREA=()
declare -A PID_INDEX=()
declare -A PID_INICIO=()
declare -A RES_CODIGO=()
declare -A RES_DURACION=()

# ------------------------------------------------------------------------------
# Sección 1: Lista de tareas
# Lee el archivo línea por línea y descarta líneas vacías y comentarios (#).
# ------------------------------------------------------------------------------
leer_tareas() {
    local linea
    while IFS= read -r linea || [[ -n "$linea" ]]; do
        # Eliminar espacios al inicio y final
        linea="${linea#"${linea%%[![:space:]]*}"}"
        linea="${linea%"${linea##*[![:space:]]}"}"
        # Ignorar vacías o comentarios
        if [[ -z "$linea" || "$linea" == \#* ]]; then
            continue
        fi
        TAREAS+=("$linea")
    done < "$ARCHIVO_TAREAS"

    echo "Tareas leídas: ${#TAREAS[@]}"
    if [[ ${#TAREAS[@]} -eq 0 ]]; then
        echo "No hay tareas válidas para ejecutar." >&2
        exit 2
    fi
}

# ------------------------------------------------------------------------------
# Sección 2: Lanzamiento
# Lanza cada orden en segundo plano (&) sin esperar y registra PID y PPID.
# ------------------------------------------------------------------------------
lanzar_tareas() {
    echo ""
    echo "--- Lanzamiento de tareas (PPID script: $$) ---"
    local i=0 orden pid
    for orden in "${TAREAS[@]}"; do
        ((i++))
        PID_INICIO[$i]=$(date +%s.%N)
        bash -c "$orden" > /dev/null 2>&1 &
        pid=$!
        PID_TAREA[$pid]="$orden"
        PID_INDEX[$pid]=$i
        echo "[$i] PID $pid PPID $$ $orden"
    done
}

# ------------------------------------------------------------------------------
# Sección 3: Espera
# Espera a cada hijo cuando termina (wait -n -p) y registra código y duración.
# ------------------------------------------------------------------------------
esperar_tareas() {
    echo ""
    echo "--- Esperando finalización de tareas ---"
    local restantes=${#TAREAS[@]} pid_fin rc fin duracion idx
    while (( restantes > 0 )); do
        wait -n -p pid_fin
        rc=$?
        fin=$(date +%s.%N)
        idx=${PID_INDEX[$pid_fin]}
        duracion=$(awk -v f="$fin" -v i="${PID_INICIO[$idx]}" 'BEGIN { printf "%.2fs", f - i }')
        RES_CODIGO[$idx]=$rc
        RES_DURACION[$idx]="$duracion"
        echo "Finalizó tarea [$idx] (PID $pid_fin) -> código: $rc | duración: $duracion"
        ((restantes--))
    done
}

# ------------------------------------------------------------------------------
# Sección 4: Resumen y veredicto
# Imprime tabla N · PID · CÓDIGO · DURACIÓN · TAREA y retorna 0 o 1.
# ------------------------------------------------------------------------------
mostrar_resumen() {
    echo ""
    echo "================================================================================"
    printf "%-3s | %-8s | %-6s | %-8s | %s\n" "N" "PID" "CÓDIGO" "DURACIÓN" "TAREA"
    echo "--------------------------------------------------------------------------------"

    local fallos=0 i pid rc
    for i in "${!TAREAS[@]}"; do
        local num=$((i + 1))
        # Buscar el PID correspondiente a este índice
        pid=""
        for p in "${!PID_INDEX[@]}"; do
            if [[ "${PID_INDEX[$p]}" -eq "$num" ]]; then
                pid="$p"
                break
            fi
        done
        rc=${RES_CODIGO[$num]}
        if [[ "$rc" -ne 0 ]]; then
            ((fallos++))
        fi
        printf "%-3d | %-8s | %-6d | %-8s | %s\n" "$num" "$pid" "$rc" "${RES_DURACION[$num]}" "${TAREAS[$i]}"
    done

    echo "================================================================================"
    if [[ "$fallos" -eq 0 ]]; then
        echo "VEREDICTO: OK (todas las tareas terminaron con código 0)"
        return 0
    else
        echo "VEREDICTO: ERROR ($fallos tarea(s) terminaron con código distinto de 0)"
        return 1
    fi
}

# Ejecución principal
leer_tareas
lanzar_tareas
esperar_tareas
mostrar_resumen
exit $?
