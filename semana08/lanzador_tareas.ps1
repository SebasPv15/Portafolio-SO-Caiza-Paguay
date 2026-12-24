# ==============================================================================
# Archivo: lanzador_tareas.ps1
# Autores: Bryan Caiza y Sebastián Paguay (Grupo GR1)
# Fecha:   24/12/2026
# Uso IA:  Asistencia puntual para revisión de sintaxis PowerShell 7 y Start-Process.
# Propósito: Deber 8 - Lanzador de tareas concurrentes en Windows (4 secciones).
# Código de salida: 0 = todas OK | 1 = alguna falló | 2 = error de uso.
# ==============================================================================

param(
    [Parameter(Position = 0)]
    [string]$ArchivoTareas
)

# Verificar argumentos (error de uso -> exit 2)
if ([string]::IsNullOrWhiteSpace($ArchivoTareas) -or -not (Test-Path -LiteralPath $ArchivoTareas -PathType Leaf)) {
    Write-Error "Uso: pwsh -File .\lanzador_tareas.ps1 <archivo_de_tareas.txt>"
    exit 2
}

# ------------------------------------------------------------------------------
# Sección 1: Lista de tareas
# Lee el archivo y descarta líneas vacías y comentarios (#).
# ------------------------------------------------------------------------------
function Leer-Tareas {
    param([string]$Ruta)
    $lista = [System.Collections.Generic.List[string]]::new()
    foreach ($linea in Get-Content -LiteralPath $Ruta) {
        $limpia = $linea.Trim()
        if ([string]::IsNullOrWhiteSpace($limpia) -or $limpia.StartsWith('#')) {
            continue
        }
        $lista.Add($limpia)
    }
    Write-Host "Tareas leídas: $($lista.Count)"
    if ($lista.Count -eq 0) {
        Write-Error "No hay tareas válidas para ejecutar."
        exit 2
    }
    return ,$lista
}

# ------------------------------------------------------------------------------
# Sección 2: Lanzamiento
# Lanza cada orden sin esperar (Start-Process -PassThru) y registra PID y PPID.
# ------------------------------------------------------------------------------
function Lanzar-Tareas {
    param($Tareas)
    Write-Host ""
    Write-Host "--- Lanzamiento de tareas (PPID script: $PID) ---"
    $lanzadas = [System.Collections.Generic.List[hashtable]]::new()
    $i = 0
    foreach ($orden in $Tareas) {
        $i++
        $inicio = [DateTime]::UtcNow
        $proc = Start-Process -FilePath "pwsh" -ArgumentList @("-NoProfile", "-Command", $orden) -NoNewWindow -PassThru
        # Guardar el handle para asegurar la lectura de ExitCode en Windows
        $null = $proc.Handle
        Write-Host "[$i] PID $($proc.Id) PPID $PID $orden"
        $lanzadas.Add(@{
            Numero   = $i
            Proceso  = $proc
            Pid      = $proc.Id
            Orden    = $orden
            Inicio   = $inicio
            Codigo   = $null
            Duracion = $null
        })
    }
    return ,$lanzadas
}

# ------------------------------------------------------------------------------
# Sección 3: Espera
# Espera a cada hijo (HasExited y WaitForExit()) y registra código y duración.
# ------------------------------------------------------------------------------
function Esperar-Tareas {
    param($Lanzadas)
    Write-Host ""
    Write-Host "--- Esperando finalización de tareas ---"
    $pendientes = $Lanzadas.Count
    while ($pendientes -gt 0) {
        foreach ($item in $Lanzadas) {
            if ($null -eq $item.Codigo -and $item.Proceso.HasExited) {
                $item.Proceso.WaitForExit()
                $fin = [DateTime]::UtcNow
                $item.Codigo = $item.Proceso.ExitCode
                $dur = ($fin - $item.Inicio).TotalSeconds
                $item.Duracion = "{0:N2}s" -f $dur
                Write-Host "Finalizó tarea [$($item.Numero)] (PID $($item.Pid)) -> código: $($item.Codigo) | duración: $($item.Duracion)"
                $pendientes--
            }
        }
        if ($pendientes -gt 0) {
            Start-Sleep -Milliseconds 100
        }
    }
}

# ------------------------------------------------------------------------------
# Sección 4: Resumen y veredicto
# Imprime tabla N · PID · CÓDIGO · DURACIÓN · TAREA y retorna 0 o 1.
# ------------------------------------------------------------------------------
function Mostrar-Resumen {
    param($Lanzadas)
    Write-Host ""
    Write-Host "================================================================================"
    Write-Host ("{0,-3} | {1,-8} | {2,-6} | {3,-8} | {4}" -f "N", "PID", "CÓDIGO", "DURACIÓN", "TAREA")
    Write-Host "--------------------------------------------------------------------------------"
    $fallos = 0
    foreach ($item in $Lanzadas) {
        if ($item.Codigo -ne 0) {
            $fallos++
        }
        Write-Host ("{0,-3} | {1,-8} | {2,-6} | {3,-8} | {4}" -f $item.Numero, $item.Pid, $item.Codigo, $item.Duracion, $item.Orden)
    }
    Write-Host "================================================================================"
    if ($fallos -eq 0) {
        Write-Host "VEREDICTO: OK (todas las tareas terminaron con código 0)"
        return 0
    } else {
        Write-Host "VEREDICTO: ERROR ($fallos tarea(s) terminaron con código distinto de 0)"
        return 1
    }
}

# Ejecución principal
$tareas = Leer-Tareas -Ruta $ArchivoTareas
$lanzadas = Lanzar-Tareas -Tareas $tareas
Esperar-Tareas -Lanzadas $lanzadas
$exitCode = Mostrar-Resumen -Lanzadas $lanzadas
exit $exitCode