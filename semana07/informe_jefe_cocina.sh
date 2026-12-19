#!/usr/bin/env bash
# ==============================================================================
# Deber 7 · Informe de planificación de CPU (Linux)
# Asignatura: Sistemas Operativos | Paralelo: GR-1 | Fecha: 18/12/2026
# Autores: Bryan Caiza y Sebastián Paguay
# Uso de IA: Se utilizó IA como apoyo para estructurar las funciones y revisar
#            la sintaxis de procesamiento de texto (awk/grep) y el control de errores.
# ==============================================================================

set -u

UMBRAL="1.0"
MODO_MUESTRA=""
ALERTAS=0
declare -a RESUMEN=()

# Procesar parámetros (-u umbral, -m archivo_muestra)
while getopts "u:m:" opt; do
    case "$opt" in
        u) UMBRAL="$OPTARG" ;;
        m) MODO_MUESTRA="$OPTARG" ;;
        *) echo "Uso: $0 [-u umbral] [-m archivo_muestra]"; exit 1 ;;
    esac
done

# Sección 1: Cores y SMT
sec1_cores_smt() {
    echo "=== 1. CORES Y SMT ==="
    if [[ -n "$MODO_MUESTRA" && -f "$MODO_MUESTRA" ]]; then
        grep -A 5 -i "CORES\|CPU" "$MODO_MUESTRA" | head -n 6
    else
        local logicas cores hilos_por_core smt="No"
        logicas=$(nproc)
        cores=$(lscpu | awk -F: '/^Core\(s\) per socket:/ {gsub(/ /,"",$2); print $2}')
        [[ -z "$cores" || "$cores" -eq 0 ]] && cores="$logicas"
        hilos_por_core=$(lscpu | awk -F: '/^Thread\(s\) per core:/ {gsub(/ /,"",$2); print $2}')
        [[ -z "$hilos_por_core" ]] && hilos_por_core=1
        [[ "$hilos_por_core" -gt 1 ]] && smt="Sí"
        echo "CPU lógicas: $logicas"
        echo "Cores físicos por socket: $cores"
        echo "Hilos de hardware por core: $hilos_por_core (SMT: $smt)"
    fi
    RESUMEN+=("Sección 1 (Cores y SMT): OK")
    echo ""
}

# Sección 2: Carga del sistema (Alerta si supera CPU_lógicas * umbral)
sec2_carga() {
    echo "=== 2. CARGA DEL SISTEMA ==="
    local logicas l1 l5 l15 limite supera=0
    if [[ -n "$MODO_MUESTRA" && -f "$MODO_MUESTRA" ]]; then
        read -r l1 l5 l15 logicas < <(awk '/load average/ {print $1,$2,$3} /nproc/ {print $2}' "$MODO_MUESTRA" | tr '\n' ' ')
        l1=${l1:-1.0}; l5=${l5:-0.8}; l15=${l15:-0.7}; logicas=${logicas:-4}
    else
        logicas=$(nproc)
        read -r l1 l5 l15 _ < /proc/loadavg
    fi
    limite=$(awk -v c="$logicas" -v u="$UMBRAL" 'BEGIN {printf "%.2f", c * u}')
    supera=$(awk -v a="$l1" -v b="$limite" 'BEGIN {print (a > b) ? 1 : 0}')
    echo "Carga (1, 5, 15 min): $l1, $l5, $l15 | CPU lógicas: $logicas | Límite (CPU x $UMBRAL): $limite"
    if [[ "$supera" -eq 1 ]]; then
        echo "Estado: ALERTA (la carga de 1 min supera el límite)"
        RESUMEN+=("Sección 2 (Carga): ALERTA")
        ALERTAS=$((ALERTAS + 1))
    else
        echo "Estado: OK"
        RESUMEN+=("Sección 2 (Carga): OK")
    fi
    echo ""
}

# Sección 3: Procesos con más hilos de pasos
sec3_top_hilos() {
    echo "=== 3. PROCESOS CON MÁS HILOS ==="
    if [[ -n "$MODO_MUESTRA" && -f "$MODO_MUESTRA" ]]; then
        grep -A 6 -i "HILOS" "$MODO_MUESTRA" | head -n 7
    else
        ps -eo nlwp,pid,comm --sort=-nlwp --no-headers | head -n 5 | awk '{printf "PID: %-7s | Hilos: %-5s | Proceso: %s\n", $2, $1, $3}'
        local total_proc total_hilos
        total_proc=$(ps -e --no-headers | wc -l)
        total_hilos=$(ps -eL --no-headers | wc -l)
        echo "Total: $total_proc procesos y $total_hilos hilos"
    fi
    RESUMEN+=("Sección 3 (Procesos con más hilos): OK")
    echo ""
}

# Sección 4: Cambios de contexto involuntarios
sec4_cambios_involuntarios() {
    echo "=== 4. CAMBIOS DE CONTEXTO INVOLUNTARIOS ==="
    if [[ -n "$MODO_MUESTRA" && -f "$MODO_MUESTRA" ]]; then
        echo "Datos leídos desde muestra: $MODO_MUESTRA"
    else
        for f in /proc/[0-9]*/status; do
            if [[ -r "$f" ]]; then
                awk '
                    /^Name:/ {name=$2}
                    /^Pid:/ {pid=$2}
                    /^nonvoluntary_ctxt_switches:/ {nvc=$2}
                    END {if (nvc+0 > 0) print nvc, pid, name}
                ' "$f" 2>/dev/null
            fi
        done | sort -rn | head -n 5 | awk '{printf "PID: %-7s | Cambios invol.: %-10s | Proceso: %s\n", $2, $1, $3}'
    fi
    RESUMEN+=("Sección 4 (Cambios involuntarios): OK")
    echo ""
}

# Sección 5: Prioridades (nice != 0 o clase tiempo real FF/RR)
sec5_prioridades() {
    echo "=== 5. PRIORIDADES Y PLANIFICACIÓN ==="
    if [[ -n "$MODO_MUESTRA" && -f "$MODO_MUESTRA" ]]; then
        echo "Datos leídos desde muestra: $MODO_MUESTRA"
    else
        local res
        res=$(ps -eo pid,cls,ni,comm --no-headers | awk '$2=="FF" || $2=="RR" || ($3!="-" && $3!=0) {printf "PID: %-7s | Clase: %-4s | Nice: %-4s | Proceso: %s\n", $1, $2, $3, $4}' | head -n 10)
        if [[ -n "$res" ]]; then
            echo "$res"
        else
            echo "No se encontraron procesos con nice distinto de 0 o en tiempo real (FF/RR)."
        fi
    fi
    RESUMEN+=("Sección 5 (Prioridades): OK")
    echo ""
}

# Sección 6: Veredicto final
sec6_veredicto() {
    echo "=== 6. VEREDICTO FINAL ==="
    for linea in "${RESUMEN[@]}"; do
        echo "- $linea"
    done
    if [[ "$ALERTAS" -gt 0 ]]; then
        echo "RESULTADO GLOBAL: ALERTA ($ALERTAS sección/es con alerta) -> Código de salida 1"
        exit 1
    else
        echo "RESULTADO GLOBAL: OK -> Código de salida 0"
        exit 0
    fi
}

# Ejecución principal
echo "INFORME DEL PLANIFICADOR DE CPU (LINUX) - $(date '+%Y-%m-%d %H:%M:%S')"
echo "Equipo: $(hostname) | Umbral de carga: $UMBRAL"
echo "----------------------------------------------------------------"
sec1_cores_smt
sec2_carga
sec3_top_hilos
sec4_cambios_involuntarios
sec5_prioridades
sec6_veredicto
