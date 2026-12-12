# Ayuda Memoria de Comandos: Gestión y Radiografía de Procesos (Windows / Linux)

* **Estudiantes:** Bryan Caiza, Fernando Paguay
* **Curso:** Sistemas Operativos — Grupo GR1
* **Fecha:** 11 de diciembre de 2026
* **Tema Principal:** Monitorización, análisis de recursos, estados de procesos, servicios y tareas programadas sin privilegios de administrador.

---

## 1. Tablero por Estado e Hilos
Permite inspeccionar el ciclo de vida de los procesos activos, cuántos hilos (*threads*) mantienen en ejecución y detectar procesos bloqueados o detenidos.

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `ps -eo pid,ppid,user,stat,nlwp,comm` | Lista procesos mostrando su estado (`STAT`) y número de hilos (`NLWP`). Los estados principales son: `R` (*Running* / en ejecución), `S` (*Sleeping* / suspendido esperando evento), `D` (espera ininterrumpida de E/S), `T` (*Stopped* / detenido) y `Z` (*Zombie* / terminado sin recolectar). |
| **Windows (PowerShell)** | `Get-Process` | Obtiene los objetos de proceso del sistema. Mediante `.Threads.Count` cuenta los hilos activos por proceso y con `.Responding` (`True`/`False`) verifica si la interfaz del proceso responde al sistema operativo. |

---

## 2. Procesos por Dueño (Seguridad y Permisos)
Identifica qué usuario o cuenta del sistema es propietario de cada proceso sin elevar privilegios (`sudo` o Administrador).

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `ps -eo user \| sort \| uniq -c` | Extrae el usuario propietario (`user`) de cada proceso, los ordena alfabéticamente y cuenta cuántos procesos pertenecen a `root`, usuarios del sistema (`dbus`, `chrony`) o al usuario normal. |
| **Windows (PowerShell)** | `Get-Process` / `Get-CimInstance Win32_Process` | Identifica los procesos de la sesión actual del usuario (`$env:USERDOMAIN\$env:USERNAME`). Los procesos críticos del núcleo o de servicios (`NT AUTHORITY\SYSTEM`) restringen su lectura sin privilegios elevados, reportándose como `(sin permiso)`. |

---

## 3. Procesos de Mayor Consumo (CPU y Memoria)
Ordena los procesos de forma descendente para detectar cuellos de botella en procesador o memoria RAM.

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `ps -eo pid,comm,%cpu,%mem,cputimes,rss --sort=-%cpu` | Ordena procesos por porcentaje instantáneo de CPU (`%cpu`), porcentaje de RAM (`%mem`), tiempo acumulado de CPU en segundos (`cputimes`) y memoria física residente en KB (`rss`). |
| **Windows (PowerShell)** | `Get-Process \| Sort-Object CPU -Descending` | Ordena los procesos según el tiempo total de procesador consumido en segundos (`CPU`), la memoria física asignada en bytes (`WorkingSet64 / 1MB`) y la cantidad de hilos (`Threads`). |

---

## 4. Procesos Zombis, Huérfanos y Sin Respuesta
Detecta anomalías en la jerarquía padre-hijo (`PPID`) o bloqueos de ejecución que degradan el sistema.

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `ps -eo pid,ppid,stat,comm` | **Zombi (`Z`):** Proceso que ya finalizó su ejecución pero sigue en la tabla de procesos porque su proceso padre (`PPID`) aún no lee su código de salida.<br>**Huérfano (`PPID=1`):** Proceso cuyo padre terminó antes que él y fue adoptado por `systemd` (PID 1). |
| **Windows (PowerShell)** | `Get-CimInstance Win32_Process` | Windows no maneja procesos zombis estilo UNIX; en su lugar se auditan procesos **sin respuesta** (`Responding -eq $false`) y **huérfanos** comparando `ParentProcessId` contra los `ProcessId` actualmente vivos. |

---

## 5. Servicios del Sistema (Platos de la Casa)
Verifica la disponibilidad de los demonios o servicios de segundo plano esenciales para el equipo.

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `systemctl list-units --type=service --state=running,failed` | Consulta al gestor `systemd` para listar los servicios activos (`running`) y detectar si algún servicio sufrió un fallo crítico (`failed`). |
| **Windows (PowerShell)** | `Get-Service` | Consulta el Administrador de Control de Servicios (SCM) de Windows para contabilizar los servicios en marcha (`Status -eq 'Running'`) y detectar servicios configurados en inicio automático (`StartType -eq 'Automatic'`) que se encuentren detenidos. |

---

## 6. Agenda y Tareas Programadas
Audita las ejecuciones periódicas o automatizadas configuradas en el sistema operativo.

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `systemctl list-timers` y `crontab -l` | `list-timers` muestra los temporizadores modernos gestionados por `systemd` (próxima y última ejecución), mientras que `crontab -l` lista las tareas programadas clásicas del usuario actual. |
| **Windows (PowerShell)** | `Get-ScheduledTask \| Where-Object {$_.State -eq 'Ready'}` | Consulta el Programador de Tareas de Windows (*Task Scheduler*) y filtra las tareas activas listas (`Ready`) para ejecutarse según su disparador (*Trigger*). |

---

## 7. Veredicto y Códigos de Salida (*Exit Codes*)
Permite automatizar la supervisión devolviendo un estado numérico estándar al sistema operativo o a otro script.

| Sistema | Comando / Cmdlet clave | Significado y función |
| :--- | :--- | :--- |
| **Linux (Bash)** | `exit 0` / `exit 1` y `echo $?` | Devuelve `0` si todas las secciones están saludables (`OK`) o `1` si se disparó al menos una `ALERTA`. La variable `$?` lee el código del último comando ejecutado. |
| **Windows (PowerShell)** | `exit 0` / `exit 1` y `$LASTEXITCODE` | Finaliza el script devolviendo `0` (éxito) o `1` (alerta). La variable automática `$LASTEXITCODE` almacena el código de retorno del último script o programa ejecutado. |