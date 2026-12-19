# Semana 07 · Hilos, varios cores e informe de planificación de CPU

## Datos de la entrega
* **Asignatura:** Sistemas Operativos (`ISRD342`)
* **Paralelo:** GR-1 (Grupo 4)
* **Docente:** Rubén Rumipamba
* **Fecha:** 18 de diciembre de 2026
* **Integrante 1 (Windows / PowerShell):** Bryan Caiza
* **Integrante 2 (Linux / AlmaLinux):** Sebastián Paguay

---

## Estructura de la carpeta `semana07/`
* `informe_jefe_cocina.sh`: Script en Bash que inspecciona la planificación de CPU en Linux sin requerir `sudo`.
* `informe_jefe_cocina.ps1`: Script en PowerShell que inspecciona la planificación de CPU en Windows sin requerir permisos de administrador.
* `jefe_cocina_linux_2026-12-18.txt`: Captura de salida de la ejecución en Linux.
* `jefe_cocina_windows_2026-12-18.txt`: Captura de salida de la ejecución en Windows.
* `README.md`: Ayuda memoria con los comandos utilizados, su significado y la explicación de ambos scripts.

---

## Ayuda memoria de comandos: Linux vs Windows

| Objetivo | Linux (Bash) | Windows (PowerShell) | Significado y para qué sirve |
| :--- | :--- | :--- | :--- |
| Contar hilos de un proceso | `ps -o nlwp -p "$P"` | `(Get-Process -Id $PID).Threads.Count` | Muestra cuántos hilos (`NLWP` / `Threads`) tiene un proceso activo. |
| Ver ID de cada hilo | `ps -L -o pid,tid -p "$P"` | `(Get-Process -Id $PID).Threads.Id` | Lista los identificadores únicos (`TID` en Linux, `Id` en Windows) de cada hilo. |
| Procesos con más hilos | `ps -eo nlwp,pid,comm --sort=-nlwp \| head -6` | `Get-Process \| Sort-Object { $_.Threads.Count } -Descending \| Select-Object -First 5` | Ordena los procesos de mayor a menor según su número de hilos. |
| Ver máscara de afinidad | `taskset -p $$` | `[Convert]::ToString((Get-Process -Id $PID).ProcessorAffinity.ToInt64(), 2)` | Muestra en qué núcleos lógicos (bits en `1`) puede ejecutarse el proceso. |
| Fijar un proceso a un core | `taskset -c 0 ./cocina_hilos -n 4` | `$p.ProcessorAffinity = 1` | Ata la ejecución a la CPU 0 para observar concurrencia sin paralelismo. |
| Ver carga / cola de listos | `cat /proc/loadavg` | `Get-Counter '\System\Processor Queue Length'` | Mide la carga del sistema (1, 5 y 15 min en Linux) o los hilos esperando CPU (Windows). |
| Ver cores físicos y lógicos | `nproc` y `lscpu` | `Get-CimInstance Win32_Processor` | Permite saber cuántos núcleos reales y lógicos existen y si SMT/Hyper-Threading está activo. |

---

## Explicación de los scripts del Deber 7

### 1. `informe_jefe_cocina.sh` (Linux)
* **Sección 1 (`sec1_cores_smt`):** Consulta `nproc` y `lscpu` para reportar CPU lógicas, cores físicos por socket e hilos por core (SMT).
* **Sección 2 (`sec2_carga`):** Lee `/proc/loadavg` (1, 5 y 15 min) y compara la carga de 1 minuto contra `CPU_lógicas * umbral` (`-u 1.0` por defecto). Si la supera, marca `ALERTA`.
* **Sección 3 (`sec3_top_hilos`):** Usa `ps -eo nlwp,pid,comm --sort=-nlwp` para listar los 5 procesos con más hilos y cuenta el total de procesos e hilos.
* **Sección 4 (`sec4_cambios_involuntarios`):** Lee `nonvoluntary_ctxt_switches` en `/proc/[0-9]*/status` para detectar los 5 procesos con más apropiaciones involuntarias.
* **Sección 5 (`sec5_prioridades`):** Revisa con `ps -eo pid,cls,ni,comm` los procesos con `nice != 0` o en clases de tiempo real (`FF`, `RR`).
* **Sección 6 (`sec6_veredicto`):** Resume cada sección e imprime el veredicto global. Devuelve código `0` si no hay alertas y `1` si existe al menos una `ALERTA`.

### 2. `informe_jefe_cocina.ps1` (Windows)
* **Sección 1 (`Show-CoresSmt`):** Consulta `Win32_Processor` con `Get-CimInstance` para obtener cores físicos, procesadores lógicos y estado de SMT.
* **Sección 2 (`Show-CargaCola`):** Lee `\System\Processor Queue Length` mediante `Get-Counter` y lo compara contra `CPU_lógicas * -Umbral` (`2.0` por defecto). Si lo supera, marca `ALERTA`.
* **Sección 3 (`Show-TopHilos`):** Usa `Get-Process` ordenado por `Threads.Count` para mostrar los 5 procesos con más hilos y el total general.
* **Sección 4 (`Show-CambiosContexto`):** Consulta `\System\Context Switches/sec` para mostrar el ritmo de cambios de contexto del sistema.
* **Sección 5 (`Show-Prioridades`):** Filtra con `Get-Process` aquellos procesos cuya `BasePriority` es distinta de `8` (normal).
* **Sección 6 (`Show-Veredicto`):** Presenta el resumen por sección y devuelve código de salida `0` si todo está en `OK` o `1` si se disparó alguna `ALERTA`.

---

## Uso de IA
Se utilizó asistencia de IA (Gemini) como apoyo para estructurar las funciones de los scripts en Bash y PowerShell, revisar la sintaxis de procesamiento de texto y organizar la ayuda memoria en Markdown.