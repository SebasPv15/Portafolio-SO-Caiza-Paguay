<#
.SYNOPSIS
    Deber 7 · Informe de planificación de CPU (Windows)
.DESCRIPTION
    Revisa cores/SMT, cola de listos, procesos con más hilos, cambios de contexto
    por segundo, prioridades base y emite un veredicto con código de salida 0 o 1.
    Asignatura: Sistemas Operativos | Paralelo: GR-1 | Fecha: 18/12/2026
    Autores: Bryan Caiza y Sebastián Paguay
    Uso de IA: Se utilizó IA como apoyo para estructurar las funciones en PowerShell,
               los contadores de rendimiento y el control de errores.
#>

param (
    [double]$Umbral = 2.0,
    [string]$Muestra = ""
)

$script:Alertas = 0
$script:Resumen = @()

# Sección 1: Cores y SMT
function Show-CoresSmt {
    Write-Host "=== 1. CORES Y SMT ==="
    if ($Muestra -ne "" -and (Test-Path $Muestra)) {
        $data = Get-Content $Muestra -Raw | ConvertFrom-Json
        $fisicos = $data.CoresFisicos
        $logicos = $data.ProcesadoresLogicos
    } else {
        $cpu = Get-CimInstance Win32_Processor | Measure-Object -Property NumberOfCores, NumberOfLogicalProcessors -Sum
        $fisicos = ($cpu | Where-Object Property -eq "NumberOfCores").Sum
        $logicos = ($cpu | Where-Object Property -eq "NumberOfLogicalProcessors").Sum
    }
    $smt = if ($logicos -gt $fisicos) { "Sí" } else { "No" }
    Write-Host "Cores físicos: $fisicos"
    Write-Host "Procesadores lógicos: $logicos"
    Write-Host "SMT / Hyper-Threading: $smt"
    $script:Resumen += "Sección 1 (Cores y SMT): OK"
    Write-Host ""
}

# Sección 2: Cola de listos frente a procesadores lógicos
function Show-CargaCola {
    Write-Host "=== 2. CARGA (COLA DE LISTOS) ==="
    if ($Muestra -ne "" -and (Test-Path $Muestra)) {
        $data = Get-Content $Muestra -Raw | ConvertFrom-Json
        $logicos = $data.ProcesadoresLogicos
        $cola = $data.ColaListos
    } else {
        $logicos = [int]$env:NUMBER_OF_PROCESSORS
        try {
            $cola = (Get-Counter '\System\Processor Queue Length' -ErrorAction Stop).CounterSamples[0].CookedValue
        } catch {
            $cola = 0
        }
    }
    $limite = $logicos * $Umbral
    Write-Host "Cola de listos: $cola | Procesadores lógicos: $logicos | Límite (CPU x $Umbral): $limite"
    if ($cola -gt $limite) {
        Write-Host "Estado: ALERTA (la cola de listos supera el límite)"
        $script:Resumen += "Sección 2 (Carga): ALERTA"
        $script:Alertas++
    } else {
        Write-Host "Estado: OK"
        $script:Resumen += "Sección 2 (Carga): OK"
    }
    Write-Host ""
}

# Sección 3: Procesos con más hilos
function Show-TopHilos {
    Write-Host "=== 3. PROCESOS CON MÁS HILOS ==="
    if ($Muestra -ne "" -and (Test-Path $Muestra)) {
        Write-Host "Datos cargados desde muestra: $Muestra"
    } else {
        $procs = Get-Process
        $totalProc = $procs.Count
        $totalHilos = ($procs | ForEach-Object { $_.Threads.Count } | Measure-Object -Sum).Sum
        $procs | Sort-Object { $_.Threads.Count } -Descending | Select-Object -First 5 | ForEach-Object {
            Write-Host ("PID: {0,-7} | Hilos: {1,-5} | Proceso: {2}" -f $_.Id, $_.Threads.Count, $_.Name)
        }
        Write-Host "Total: $totalProc procesos y $totalHilos hilos"
    }
    $script:Resumen += "Sección 3 (Procesos con más hilos): OK"
    Write-Host ""
}

# Sección 4: Cambios de contexto por segundo
function Show-CambiosContexto {
    Write-Host "=== 4. CAMBIOS DE CONTEXTO POR SEGUNDO ==="
    try {
        $csw = (Get-Counter '\System\Context Switches/sec' -ErrorAction Stop).CounterSamples[0].CookedValue
        Write-Host ("Cambios de contexto totales del sistema/seg: {0:N0}" -f $csw)
    } catch {
        Write-Host "No se pudo leer el contador de cambios de contexto sin permisos elevados."
    }
    $script:Resumen += "Sección 4 (Cambios por segundo): OK"
    Write-Host ""
}

# Sección 5: Prioridades (prioridad base != 8)
function Show-Prioridades {
    Write-Host "=== 5. PRIORIDADES (BASE != 8) ==="
    $noNormal = Get-Process | Where-Object { $_.BasePriority -ne 8 } | Sort-Object BasePriority -Descending | Select-Object -First 10
    if ($noNormal) {
        foreach ($p in $noNormal) {
            Write-Host ("PID: {0,-7} | Prioridad base: {1,-4} | Proceso: {2}" -f $p.Id, $p.BasePriority, $p.Name)
        }
    } else {
        Write-Host "Todos los procesos están en prioridad base normal (8)."
    }
    $script:Resumen += "Sección 5 (Prioridades): OK"
    Write-Host ""
}

# Sección 6: Veredicto final
function Show-Veredicto {
    Write-Host "=== 6. VEREDICTO FINAL ==="
    foreach ($item in $script:Resumen) {
        Write-Host "- $item"
    }
    if ($script:Alertas -gt 0) {
        Write-Host "RESULTADO GLOBAL: ALERTA ($script:Alertas sección/es con alerta) -> Código de salida 1"
        exit 1
    } else {
        Write-Host "RESULTADO GLOBAL: OK -> Código de salida 0"
        exit 0
    }
}

# Ejecución principal
Write-Host "INFORME DEL PLANIFICADOR DE CPU (WINDOWS) - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Host "Equipo: $env:COMPUTERNAME | Umbral de cola: $Umbral"
Write-Host "----------------------------------------------------------------"
Show-CoresSmt
Show-CargaCola
Show-TopHilos
Show-CambiosContexto
Show-Prioridades
Show-Veredicto