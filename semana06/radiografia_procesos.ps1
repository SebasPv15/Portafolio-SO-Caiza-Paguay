<#
==============================================================================
Autores: Bryan Caiza, Fernando Paguay (Grupo GR1)
Fecha: 2026-12-11
Descripción: Radiografía de procesos en Windows y veredicto de estado.
Uso de IA: Se utilizó IA para estructurar las funciones y el parseo de muestras.
==============================================================================
#>

param (
    [string]$Muestra = "",
    [int]$Umbral = 1
)

$Global:Alertas = 0
$Global:EstadoS4 = "OK"
$Global:EstadoS5 = "OK"

function Obtener-DatosProcesos {
    if ($Muestra -ne "" -and (Test-Path $Muestra)) {
        return Import-Csv -Path $Muestra | ForEach-Object {
            [PSCustomObject]@{
                Id         = [int]$_.Id
                ParentId   = [int]$_.ParentId
                Name       = $_.Name
                Owner      = if ([string]::IsNullOrWhiteSpace($_.Owner)) { "(sin permiso)" } else { $_.Owner }
                CPU        = [double]$_.CPU
                MemMB      = [double]$_.MemMB
                Threads    = [int]$_.Threads
                Responding = ($_.Responding -eq "True" -or $_.Responding -eq $true)
            }
        }
    } else {
        $cimProcs = @{}
        Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | ForEach-Object {
            $cimProcs[[int]$_.ProcessId] = [int]$_.ParentProcessId
        }

        $lista = foreach ($p in (Get-Process -ErrorAction SilentlyContinue)) {
            $dueno = "(sin permiso)"
            try {
                $procCim = Get-CimInstance Win32_Process -Filter "ProcessId=$($p.Id)" -ErrorAction Stop
                $ownerInfo = Invoke-CimMethod -InputObject $procCim -MethodName GetOwner -ErrorAction Stop
                if ($ownerInfo.User) {
                    $dueno = if ($ownerInfo.Domain) { "$($ownerInfo.Domain)\$($ownerInfo.User)" } else { $ownerInfo.User }
                }
            } catch {
                $dueno = "(sin permiso)"
            }

            [PSCustomObject]@{
                Id         = [int]$p.Id
                ParentId   = if ($cimProcs.ContainsKey([int]$p.Id)) { $cimProcs[[int]$p.Id] } else { 0 }
                Name       = $p.ProcessName
                Owner      = $dueno
                CPU        = [math]::Round(($p.CPU -as [double]), 2)
                MemMB      = [math]::Round(($p.WorkingSet64 / 1MB), 2)
                Threads    = [int]$p.Threads.Count
                Responding = [bool]$p.Responding
            }
        }
        return $lista
    }
}

$DatosProcesos = Obtener-DatosProcesos

# Sección 1: Tablero por estado (Informativa - OK)
function Seccion1-Tablero {
    Write-Output "=== 1. TABLERO POR ESTADO ==="
    $total = $DatosProcesos.Count
    $responden = ($DatosProcesos | Where-Object { $_.Responding -eq $true }).Count
    $noResponden = ($DatosProcesos | Where-Object { $_.Responding -eq $false }).Count
    $totalHilos = ($DatosProcesos | Measure-Object -Property Threads -Sum).Sum

    Write-Output "  Total de procesos      : $total"
    Write-Output "  Respondiendo (True)    : $responden"
    Write-Output "  No responden (False)   : $noResponden"
    Write-Output "  Total de hilos activos : $totalHilos"
    Write-Output "Estado sección 1: OK`n"
}

# Sección 2: Procesos por dueño (Informativa - OK)
function Seccion2-Dueno {
    Write-Output "=== 2. PROCESOS POR DUEÑO ==="
    $DatosProcesos | Group-Object -Property Owner | Sort-Object Count -Descending | ForEach-Object {
        Write-Output ("  Usuario {0,-28} : {1} procesos" -f $_.Name, $_.Count)
    }
    Write-Output "Estado sección 2: OK`n"
}

# Sección 3: Los que más consumen (Informativa - OK)
function Seccion3-Consumo {
    Write-Output "=== 3. LOS QUE MÁS CONSUMEN (TOP 5) ==="

    Write-Output "--- Top 5 por Tiempo de CPU (s) ---"
    $DatosProcesos | Sort-Object CPU -Descending | Select-Object -First 5 | ForEach-Object {
        Write-Output ("  PID {0,-6} | {1,-20} | CPU: {2} s" -f $_.Id, $_.Name, $_.CPU)
    }

    Write-Output "--- Top 5 por Memoria Física (MB) ---"
    $DatosProcesos | Sort-Object MemMB -Descending | Select-Object -First 5 | ForEach-Object {
        Write-Output ("  PID {0,-6} | {1,-20} | RAM: {2} MB" -f $_.Id, $_.Name, $_.MemMB)
    }

    Write-Output "--- Top 5 por Hilos (Threads) ---"
    $DatosProcesos | Sort-Object Threads -Descending | Select-Object -First 5 | ForEach-Object {
        Write-Output ("  PID {0,-6} | {1,-20} | Hilos: {2}" -f $_.Id, $_.Name, $_.Threads)
    }
    Write-Output "Estado sección 3: OK`n"
}

# Sección 4: Zombis, huérfanos y sin respuesta (ALERTA si llega al umbral)
function Seccion4-Zombis {
    Write-Output "=== 4. ZOMBIS, HUÉRFANOS Y SIN RESPUESTA ==="
    $pidsActivos = $DatosProcesos.Id
    $noResponden = @($DatosProcesos | Where-Object { $_.Responding -eq $false })
    $huerfanos = @($DatosProcesos | Where-Object { $_.ParentId -ne 0 -and ($pidsActivos -notcontains $_.ParentId) })

    $cantidadCritica = $noResponden.Count
    Write-Output "  Procesos que no responden (Responding=False): $cantidadCritica (Umbral: $Umbral)"
    foreach ($nr in $noResponden) {
        Write-Output ("    [NO RESPONDE] PID: {0,-6} | PPID: {1,-6} | Usuario: {2} | Nombre: {3}" -f $nr.Id, $nr.ParentId, $nr.Owner, $nr.Name)
    }

    Write-Output "  Procesos huérfanos (ParentId inexistente): $($huerfanos.Count)"
    $huerfanos | Select-Object -First 5 | ForEach-Object {
        Write-Output ("    [HUÉRFANO] PID: {0,-6} | PPID: {1,-6} | Nombre: {2}" -f $_.Id, $_.ParentId, $_.Name)
    }

    if ($cantidadCritica -ge $Umbral) {
        Write-Output "Estado sección 4: ALERTA (Sin respuesta >= $Umbral)`n"
        $Global:EstadoS4 = "ALERTA"
        $Global:Alertas++
    } else {
        Write-Output "Estado sección 4: OK`n"
        $Global:EstadoS4 = "OK"
    }
}

# Sección 5: Platos de la casa / Servicios (ALERTA si hay fallidos)
function Seccion5-Servicios {
    Write-Output "=== 5. PLATOS DE LA CASA (SERVICIOS) ==="
    $servicios = Get-Service -ErrorAction SilentlyContinue
    $enMarcha = ($servicios | Where-Object { $_.Status -eq 'Running' }).Count
    $fallidos = @($servicios | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' })

    Write-Output "  Servicios en marcha (Running) : $enMarcha"
    Write-Output "  Servicios automáticos caídos  : $($fallidos.Count)"

    if ($fallidos.Count -gt 0) {
        $fallidos | Select-Object -First 5 | ForEach-Object {
            Write-Output ("    [DETENIDO] {0} ({1})" -f $_.Name, $_.DisplayName)
        }
        Write-Output "Estado sección 5: ALERTA`n"
        $Global:EstadoS5 = "ALERTA"
        $Global:Alertas++
    } else {
        Write-Output "Estado sección 5: OK`n"
        $Global:EstadoS5 = "OK"
    }
}

# Sección 6: Agenda / Tareas programadas (Informativa - OK)
function Seccion6-Agenda {
    Write-Output "=== 6. AGENDA (TAREAS PROGRAMADAS) ==="
    $tareas = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.State -eq 'Ready' } | Select-Object -First 5
    foreach ($t in $tareas) {
        Write-Output ("  [LISTA] {0} (Ruta: {1})" -f $t.TaskName, $t.TaskPath)
    }
    Write-Output "Estado sección 6: OK`n"
}

# Sección 7: Veredicto final y código de salida
function Seccion7-Veredicto {
    Write-Output "=========================================="
    Write-Output "=== 7. VEREDICTO FINAL ==="
    Write-Output "  1. Tablero por estado : OK"
    Write-Output "  2. Por dueño          : OK"
    Write-Output "  3. Mayor consumo      : OK"
    Write-Output "  4. Zombis y padre     : $Global:EstadoS4"
    Write-Output "  5. Platos de la casa  : $Global:EstadoS5"
    Write-Output "  6. Agenda             : OK"
    Write-Output "=========================================="

    if ($Global:Alertas -gt 0) {
        Write-Output "RESULTADO GLOBAL: ALERTA ($Global:Alertas secciones en alerta) -> Código salida: 1"
        exit 1
    } else {
        Write-Output "RESULTADO GLOBAL: OK (Todo saludable) -> Código salida: 0"
        exit 0
    }
}

Seccion1-Tablero
Seccion2-Dueno
Seccion3-Consumo
Seccion4-Zombis
Seccion5-Servicios
Seccion6-Agenda
Seccion7-Veredicto