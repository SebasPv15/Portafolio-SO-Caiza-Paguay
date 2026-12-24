# Semana 8 · Taller 1 y Deber 8: `fork`, `exec`, `wait` e hilos

## Datos de la pareja
- **Asignatura:** Sistemas Operativos
- **Docente:** Rubén Rumipamba
- **Paralelo:** GR1
- **Integrantes:** Bryan Caiza y Sebastián Paguay
- **Repositorio:** `Portafolio-SO-Caiza-Paguay`
- **Carpeta:** `semana08/`
- **Fecha:** 24/12/2026

## Estructura de `semana08/`
- `lanzador_tareas.sh`: Script en Bash (Linux) con las 4 secciones del lanzador de tareas concurrentes.
- `lanzador_tareas.ps1`: Script en PowerShell 7 (Windows) con las 4 secciones del lanzador de tareas concurrentes.
- `tareas_linux.txt` y `tareas_windows.txt`: Listas de tareas de prueba (5 órdenes cada una).
- `informe_linux.txt` y `informe_windows.txt`: Capturas de salida de ejecución de cada script.
- `README.md`: Ayuda memoria con los comandos utilizados en Linux y Windows y su significado.

---

## Ayuda memoria de comandos · Linux (AlmaLinux / Bash)

| Comando | Significado / Para qué sirve |
| :--- | :--- |
| `gcc -Wall -o platos_fork platos_fork.c` | Compila un programa en C activando advertencias (`-Wall`) y generando el ejecutable con `-o`. |
| `gcc -Wall -pthread -o proceso_o_hilo proceso_o_hilo.c` | Compila enlazando la biblioteca de hilos POSIX (`pthread`). |
| `./platos_fork 3 0 \| wc -l` | Ejecuta el programa y cuenta cuántas líneas (`wc -l`) imprime por salida estándar (con `n = 3` imprime `2³ = 8`). |
| `./platos_fork 3 30 &` | Ejecuta el proceso en segundo plano (`&`) para poder inspeccionarlo mientras vive. |
| `pstree -p $!` | Muestra el árbol de procesos con sus PID; `$!` es el PID del último proceso lanzado en segundo plano. |
| `kill $!` | Envía `SIGTERM` (señal 15) para terminar el proceso indicado. |
| `ps -o pid,ppid,stat,comm -C platos_fork` | Lista PID, PPID (padre), estado y nombre del comando para los procesos `platos_fork`. |
| `ps -L -o pid,tid,stat,comm -p $!` | Muestra los hilos (`-L`) de un proceso incluyendo su `TID` (Thread ID). |
| `ls /proc/$!/task \| wc -l` | Cuenta cuántos hilos tiene un proceso revisando las carpetas de `/proc/<PID>/task`. |
| `strace -f -e trace=clone,execve,wait4 ./paso3_wait` | Traza las llamadas al sistema de creación (`clone`), reemplazo de programa (`execve`) y espera (`wait4`), siguiendo también a los hijos (`-f`). |
| `echo $?` | Muestra el código de salida del último comando (`0` = éxito, `128 + N` si murió por señal `N`, p. ej. `143` = `SIGTERM`). |
| `chmod +x lanzador_tareas.sh` | Otorga permisos de ejecución al script Bash. |
| `./lanzador_tareas.sh tareas_linux.txt \| tee informe_linux.txt` | Ejecuta el lanzador, muestra la salida en pantalla y al mismo tiempo la guarda en `informe_linux.txt`. |
| `echo ${PIPESTATUS[0]}` | Obtiene el código de salida real del primer comando de una tubería (`lanzador_tareas.sh`) sin que lo oculte `tee`. |
| `wait -n -p pid_fin` | Espera a que termine el siguiente proceso hijo en segundo plano y guarda su PID en `pid_fin`. |

---

## Ayuda memoria de comandos · Windows (PowerShell 7 / `pwsh`)

| Comando | Significado / Para qué sirve |
| :--- | :--- |
| `Start-Process ping -ArgumentList '-n','60','127.0.0.1' -PassThru -WindowStyle Minimized` | Crea un proceso hijo (mediante `CreateProcess`) sin esperar y devuelve el objeto del proceso (`-PassThru`). |
| `$n.Id` / `$PID` | `$n.Id` es el PID del proceso hijo lanzado; `$PID` es el PID de la sesión actual de PowerShell. |
| `(Get-CimInstance Win32_Process -Filter "ProcessId=$($n.Id)").ParentProcessId` | Consulta el `ParentProcessId` (PPID) de un proceso en Windows. |
| `Stop-Process -Id $n.Id` | Termina el proceso indicado por su PID (equivalente a `kill`). |
| `$p.ExitCode` | Lee el código de salida numérico de un proceso lanzado con `Start-Process -PassThru`. |
| `$LASTEXITCODE` | Guarda el código de salida del último programa externo ejecutado en PowerShell. |
| `$?` | Indica en booleano (`True` / `False`) si la última orden o cmdlet tuvo éxito. |
| `Receive-Job (Start-Job { $PID }) -Wait -AutoRemoveJob` | Ejecuta un bloque en un **proceso nuevo** (distinto `$PID`), espera su resultado y limpia el trabajo. |
| `Receive-Job (Start-ThreadJob { $PID }) -Wait -AutoRemoveJob` | Ejecuta un bloque en un **hilo** dentro del mismo proceso (mismo `$PID`). |
| `Get-Content -LiteralPath $Ruta` | Lee el contenido del archivo de tareas línea por línea. |
| `$proc.HasExited` / `$proc.WaitForExit()` | Verifica si el proceso hijo ya terminó y espera a que libere su salida y `ExitCode`. |
| `pwsh -File .\semana08\lanzador_tareas.ps1 .\semana08\tareas_windows.txt` | Ejecuta el script del lanzador pasándole la lista de tareas en PowerShell 7. |
| `Tee-Object -FilePath .\semana08\informe_windows.txt` | Muestra la salida en consola y la guarda simultáneamente en `informe_windows.txt` (con `6>&1` se captura también `Write-Host`). |

---

## Cómo ejecutar el Deber 8
- **Linux:**
  ```bash
  ./semana08/lanzador_tareas.sh semana08/tareas_linux.txt | tee semana08/informe_linux.txt
  echo "Código de salida: \${PIPESTATUS[0]}"