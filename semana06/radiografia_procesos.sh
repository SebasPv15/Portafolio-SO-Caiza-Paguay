#!/usr/bin/env bash
# ==============================================================================
# Autores: Bryan Caiza, Fernando Paguay (Grupo GR1)
# Fecha: 2026-12-11
# Descripción: Radiografía de procesos del sistema y verificación de salud.
# Uso de IA: Se utilizó IA para estructurar las funciones y el parseo de muestras.
# ==============================================================================

ARCHIVO_MUESTRA=""
UMBRAL=1
ALERTAS=0
ESTADO_S4="OK"
ESTADO_S5="OK"

while getopts "m:u:" opt; do
    case $opt in
        m) ARCHIVO_MUESTRA="$OPTARG" ;;
        u) UMBRAL="$OPTARG" ;;
        *) echo "Uso: $0 [-m muestras_ps_linux.txt] [-u umbral_zombis]"; exit 1 ;;
    esac
done

obtener_datos_ps() {
    if [[ -n "$ARCHIVO_MUESTRA" && -f "$ARCHIVO_MUESTRA" ]]; then
        grep -v '^[[:space:]]*#' "$ARCHIVO_MUESTRA" | awk '$1 != "PID" && NF >= 7 {
            print $1, $2, $3, $4, $5, $6, $7, "N/A", "N/A"
        }'
    else
        ps -eo pid,ppid,user,stat,pcpu,pmem,comm,nlwp,cputimes --no-headers
    fi
}

# Sección 1: Tablero por estado (Informativa - OK)
seccion_1_tablero() {
    echo "=== 1. TABLERO POR ESTADO ==="
    local datos
    datos=$(obtener_datos_ps)

    echo "Conteo de procesos por letra de estado:"
    echo "$datos" | awk '{print substr($4,1,1)}' | sort | uniq -c | \
        awk '{printf "  Estado %-3s : %d procesos\n", $2, $1}'

    if [[ -n "$ARCHIVO_MUESTRA" ]]; then
        echo "Total de hilos activos: N/A (dato no incluido en archivo de muestra)"
    else
        local total_hilos
        total_hilos=$(echo "$datos" | awk '{sum += $8} END {print sum+0}')
        echo "Total de hilos activos: $total_hilos"
    fi

    local sin_respuesta
    sin_respuesta=$(echo "$datos" | awk '$4 ~ /^[TD]/ {printf "  PID %-6s | Estado: %-4s | Cmd: %s\n", $1, $4, $7}')
    if [[ -z "$sin_respuesta" ]]; then
        echo "Procesos detenidos/sin respuesta (T/D): Ninguno"
    else
        echo "Procesos detenidos/sin respuesta (T/D):"
        echo "$sin_respuesta"
    fi
    echo "Estado sección 1: OK"
    echo ""
}

# Sección 2: Procesos por dueño (Informativa - OK)
seccion_2_dueno() {
    echo "=== 2. PROCESOS POR DUEÑO ==="
    obtener_datos_ps | awk '{print $3}' | sort | uniq -c | sort -nr | \
        awk '{printf "  Usuario %-15s : %d procesos\n", $2, $1}'
    echo "Estado sección 2: OK"
    echo ""
}

# Sección 3: Los que más consumen (Informativa - OK)
seccion_3_consumo() {
    echo "=== 3. LOS QUE MÁS CONSUMEN (TOP 5) ==="
    local datos
    datos=$(obtener_datos_ps)

    echo "--- Top 5 por %CPU ---"
    echo "$datos" | sort -k5 -nr | head -n 5 | \
        awk '{printf "  PID %-6s | %-18s | CPU: %s%%\n", $1, $7, $5}'

    echo "--- Top 5 por %MEM ---"
    echo "$datos" | sort -k6 -nr | head -n 5 | \
        awk '{printf "  PID %-6s | %-18s | MEM: %s%%\n", $1, $7, $6}'

    if [[ -n "$ARCHIVO_MUESTRA" ]]; then
        echo "--- Top 5 por Tiempo de CPU (s) y Memoria Física (MB) ---"
        echo "  (Nota: No disponibles en muestras_ps_linux.txt; solo en ejecución real)"
    else
        echo "--- Top 5 por Tiempo de CPU (s) ---"
        echo "$datos" | sort -k9 -nr | head -n 5 | \
            awk '{printf "  PID %-6s | %-18s | Tiempo: %ss\n", $1, $7, $9}'

        echo "--- Top 5 por Memoria Física (MB) ---"
        ps -eo pid,comm,rss --no-headers | sort -k3 -nr | head -n 5 | \
            awk '{printf "  PID %-6s | %-18s | RAM: %.2f MB\n", $1, $2, $3/1024}'
    fi

    echo "Estado sección 3: OK"
    echo ""
}

# Sección 4: Zombis y su padre (ALERTA si llega al umbral)
seccion_4_zombis() {
    echo "=== 4. ZOMBIS, HUÉRFANOS Y SIN RESPUESTA ==="
    local datos
    datos=$(obtener_datos_ps)

    local zombis huerfanos no_resp conteo_zombis
    zombis=$(echo "$datos" | awk '$4 ~ /^Z/ {printf "  [ZOMBI] PID: %-6s | PPID: %-6s | Usuario: %-8s | Cmd: %s\n", $1, $2, $3, $7}')
    huerfanos=$(echo "$datos" | awk '$2 == 1 && $1 != 1 {printf "  [HUÉRFANO] PID: %-6s | PPID: %-6s | Cmd: %s\n", $1, $2, $7}' | head -n 5)
    no_resp=$(echo "$datos" | awk '$4 ~ /^[TD]/ {printf "  [NO RESPONDE] PID: %-6s | Estado: %-4s | Cmd: %s\n", $1, $4, $7}')

    conteo_zombis=$(echo "$datos" | awk '$4 ~ /^Z/' | wc -l)

    echo "Zombis detectados: $conteo_zombis (Umbral permitido: $UMBRAL)"
    [[ -n "$zombis" ]] && echo "$zombis"
    [[ -n "$huerfanos" ]] && echo "Muestra de huérfanos (PPID=1):" && echo "$huerfanos"
    [[ -n "$no_resp" ]] && echo "$no_resp"

    if (( conteo_zombis >= UMBRAL )); then
        echo "Estado sección 4: ALERTA (Zombis >= $UMBRAL)"
        ESTADO_S4="ALERTA"
        ((ALERTAS++))
    else
        echo "Estado sección 4: OK"
        ESTADO_S4="OK"
    fi
    echo ""
}

# Sección 5: Platos de la casa / Servicios (ALERTA si hay fallidos)
seccion_5_servicios() {
    echo "=== 5. PLATOS DE LA CASA (SERVICIOS) ==="
    if command -v systemctl >/dev/null 2>&1; then
        local activos fallidos
        activos=$(systemctl list-units --type=service --state=running --no-pager --no-legend 2>/dev/null | wc -l)
        fallidos=$(systemctl list-units --type=service --state=failed --no-pager --no-legend 2>/dev/null)

        echo "Servicios en marcha (running): $activos"
        if [[ -n "$fallidos" ]]; then
            echo "Servicios fallidos:"
            echo "$fallidos"
            echo "Estado sección 5: ALERTA"
            ESTADO_S5="ALERTA"
            ((ALERTAS++))
        else
            echo "Servicios fallidos: 0"
            echo "Estado sección 5: OK"
            ESTADO_S5="OK"
        fi
    else
        echo "systemctl no disponible en este entorno."
        ESTADO_S5="OK"
    fi
    echo ""
}

# Sección 6: Agenda / Tareas programadas (Informativa - OK)
seccion_6_agenda() {
    echo "=== 6. AGENDA (TIMERS Y CRONTAB) ==="
    if command -v systemctl >/dev/null 2>&1; then
        echo "--- Timers de systemd activos ---"
        systemctl list-timers --no-pager --no-legend 2>/dev/null | head -n 5
    fi
    echo "--- Crontab del usuario actual ---"
    crontab -l 2>/dev/null || echo "  Sin tareas en crontab para el usuario actual."
    echo "Estado sección 6: OK"
    echo ""
}

# Sección 7: Veredicto final y código de salida
seccion_7_veredicto() {
    echo "=========================================="
    echo "=== 7. VEREDICTO FINAL ==="
    echo "  1. Tablero por estado : OK"
    echo "  2. Por dueño          : OK"
    echo "  3. Mayor consumo      : OK"
    echo "  4. Zombis y padre     : $ESTADO_S4"
    echo "  5. Platos de la casa  : $ESTADO_S5"
    echo "  6. Agenda             : OK"
    echo "=========================================="

    if (( ALERTAS > 0 )); then
        echo "RESULTADO GLOBAL: ALERTA ($ALERTAS secciones en alerta) -> Código salida: 1"
        exit 1
    else
        echo "RESULTADO GLOBAL: OK (Todo saludable) -> Código salida: 0"
        exit 0
    fi
}

seccion_1_tablero
seccion_2_dueno
seccion_3_consumo
seccion_4_zombis
seccion_5_servicios
seccion_6_agenda
seccion_7_veredicto
