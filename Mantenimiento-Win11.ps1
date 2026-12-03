<#
===============================================================================
  MANTENIMIENTO Y SEGURIDAD - WINDOWS 11
===============================================================================
  Autor base : Script de mantenimiento preventivo (herramientas nativas)
  Uso        : Diagnostico + reparacion de integridad + analisis antivirus
               (Microsoft Defender) + limpieza + chequeo de disco.
  Requiere   : Ejecutarse como Administrador (el script se auto-eleva).
  Seguridad  : Solo usa utilidades firmadas de Windows. Las operaciones
               destructivas estan desactivadas por defecto y comentadas.

  PARAMETROS:
    -FullScan   Hace analisis COMPLETO de Defender (lento) en vez del rapido.
    -FixDisk    Programa reparacion de disco con /f (requiere reinicio).
    -SkipDISM   Omite DISM/SFC (utiles pero lentos) si solo quieres lo rapido.

  EJEMPLO:
    powershell -ExecutionPolicy Bypass -File .\Mantenimiento-Win11.ps1
    powershell -ExecutionPolicy Bypass -File .\Mantenimiento-Win11.ps1 -FullScan
===============================================================================
#>

param(
    [switch]$FullScan,
    [switch]$FixDisk,
    [switch]$SkipDISM
)

# --- Auto-elevacion: si no corre como Admin, se relanza elevado -------------
$identidad = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identidad)
$esAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $esAdmin) {
    Write-Host "Elevando privilegios (Administrador)..." -ForegroundColor Yellow
    $argumentos = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($FullScan) { $argumentos += " -FullScan" }
    if ($FixDisk)  { $argumentos += " -FixDisk" }
    if ($SkipDISM) { $argumentos += " -SkipDISM" }
    Start-Process powershell -ArgumentList $argumentos -Verb RunAs
    exit
}

# --- Preparacion de log ------------------------------------------------------
$fecha      = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$carpetaLog = Join-Path $env:USERPROFILE "Desktop"
$log        = Join-Path $carpetaLog "Mantenimiento-Win11_$fecha.txt"
Start-Transcript -Path $log -Append | Out-Null

function Titulo($texto) {
    Write-Host ""
    Write-Host "===============================================================" -ForegroundColor Cyan
    Write-Host "  $texto" -ForegroundColor Cyan
    Write-Host "===============================================================" -ForegroundColor Cyan
}
function OK($t)   { Write-Host "[ OK ]  $t" -ForegroundColor Green }
function Info($t) { Write-Host "[info]  $t" -ForegroundColor Gray }
function Warn($t) { Write-Host "[!!!!]  $t" -ForegroundColor Yellow }

$inicio = Get-Date
Titulo "MANTENIMIENTO WINDOWS 11 - $fecha"

# ===========================================================================
# 1. INFORMACION DEL SISTEMA
# ===========================================================================
Titulo "1. INFORMACION DEL SISTEMA"
try {
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    Info "Equipo        : $($cs.Name)"
    Info "SO            : $($os.Caption) (build $($os.BuildNumber))"
    Info "Arquitectura  : $($os.OSArchitecture)"
    $uptime = (Get-Date) - $os.LastBootUpTime
    Info ("Tiempo encendido: {0} dias {1} h {2} min" -f $uptime.Days, $uptime.Hours, $uptime.Minutes)
    $ramGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
    Info "RAM total     : $ramGB GB"
} catch { Warn "No se pudo leer informacion del sistema: $_" }

# ===========================================================================
# 2. ESTADO DE DISCOS (salud SMART + espacio libre)
# ===========================================================================
Titulo "2. SALUD Y ESPACIO DE DISCOS"
try {
    Get-PhysicalDisk | Select-Object FriendlyName, MediaType,
        @{N='Tamano(GB)';E={[math]::Round($_.Size/1GB,0)}}, HealthStatus |
        Format-Table -AutoSize
} catch { Warn "No se pudo leer salud fisica del disco: $_" }

try {
    Get-Volume | Where-Object DriveLetter | Select-Object DriveLetter, FileSystemLabel,
        @{N='Libre(GB)';E={[math]::Round($_.SizeRemaining/1GB,1)}},
        @{N='Total(GB)';E={[math]::Round($_.Size/1GB,1)}},
        @{N='% Libre';E={ if($_.Size){[math]::Round(($_.SizeRemaining/$_.Size)*100,0)} }} |
        Format-Table -AutoSize

    # Aviso si alguna unidad tiene menos de 10% o 15 GB libres
    Get-Volume | Where-Object { $_.DriveLetter -and $_.Size -gt 0 } | ForEach-Object {
        $pct = ($_.SizeRemaining / $_.Size) * 100
        if ($pct -lt 10 -or $_.SizeRemaining -lt 15GB) {
            Warn ("Unidad {0}: poco espacio libre ({1}%)." -f $_.DriveLetter, [math]::Round($pct,0))
        }
    }
} catch { Warn "No se pudo leer el espacio de disco: $_" }

# ===========================================================================
# 3. MICROSOFT DEFENDER - ANTIVIRUS
# ===========================================================================
Titulo "3. ANTIVIRUS (MICROSOFT DEFENDER)"
try {
    Info "Actualizando firmas de Defender..."
    Update-MpSignature -ErrorAction Stop
    OK "Firmas actualizadas."
} catch { Warn "No se pudieron actualizar firmas (revisa internet/VPN): $_" }

try {
    $def = Get-MpComputerStatus
    Info "Proteccion en tiempo real : $($def.RealTimeProtectionEnabled)"
    Info "Antivirus habilitado      : $($def.AntivirusEnabled)"
    Info "Version de firmas         : $($def.AntivirusSignatureVersion)"
    Info "Ultimo analisis rapido    : $($def.QuickScanStartTime)"

    if ($FullScan) {
        Warn "Iniciando analisis COMPLETO (puede tardar bastante)..."
        Start-MpScan -ScanType FullScan
    } else {
        Info "Iniciando analisis RAPIDO..."
        Start-MpScan -ScanType QuickScan
    }
    OK "Analisis finalizado."

    $amenazas = Get-MpThreatDetection -ErrorAction SilentlyContinue
    if ($amenazas) {
        Warn "SE DETECTARON AMENAZAS:"
        $amenazas | Select-Object ThreatID, InitialDetectionTime, ActionSuccess |
            Format-Table -AutoSize
    } else {
        OK "Sin amenazas detectadas."
    }
} catch { Warn "Error durante el analisis de Defender: $_" }

# ===========================================================================
# 4. INTEGRIDAD DEL SISTEMA (DISM + SFC)
# ===========================================================================
if (-not $SkipDISM) {
    Titulo "4. INTEGRIDAD DE ARCHIVOS DEL SISTEMA (DISM + SFC)"
    try {
        Info "DISM /CheckHealth..."
        DISM /Online /Cleanup-Image /CheckHealth
        Info "DISM /ScanHealth (puede tardar)..."
        DISM /Online /Cleanup-Image /ScanHealth
        Info "DISM /RestoreHealth (repara la imagen si hace falta)..."
        DISM /Online /Cleanup-Image /RestoreHealth
        OK "DISM finalizado."
    } catch { Warn "Error en DISM: $_" }

    try {
        Info "SFC /scannow (verifica y repara archivos protegidos)..."
        sfc /scannow
        OK "SFC finalizado."
    } catch { Warn "Error en SFC: $_" }
} else {
    Info "DISM/SFC omitidos por -SkipDISM."
}

# ===========================================================================
# 5. CHEQUEO DE DISCO (CHKDSK en modo seguro/online)
# ===========================================================================
Titulo "5. CHEQUEO DEL SISTEMA DE ARCHIVOS (CHKDSK)"
try {
    if ($FixDisk) {
        Warn "Programando reparacion con /f en C: (se aplicara al reiniciar)."
        # 'S' responde 'si' a programar el chequeo en el proximo arranque
        "S" | chkdsk C: /f
    } else {
        Info "chkdsk C: /scan (analisis online, no destructivo, sin reinicio)..."
        chkdsk C: /scan
    }
    OK "Chequeo de disco finalizado."
} catch { Warn "Error en chkdsk: $_" }

# ===========================================================================
# 6. LIMPIEZA DE ARCHIVOS TEMPORALES
# ===========================================================================
Titulo "6. LIMPIEZA DE TEMPORALES"
$rutasTemp = @(
    "$env:TEMP",
    "$env:WINDIR\Temp",
    "$env:LOCALAPPDATA\Temp"
)
$liberado = 0
foreach ($ruta in $rutasTemp) {
    if (Test-Path $ruta) {
        try {
            $antes = (Get-ChildItem $ruta -Recurse -Force -ErrorAction SilentlyContinue |
                      Measure-Object Length -Sum).Sum
            Get-ChildItem $ruta -Recurse -Force -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            if ($antes) { $liberado += $antes }
            Info "Limpiado: $ruta"
        } catch { Warn "No se pudo limpiar $ruta (archivos en uso es normal)." }
    }
}
OK ("Espacio liberado aprox.: {0} MB" -f [math]::Round($liberado/1MB,0))

# Limpieza de componentes antiguos de Windows Update (seguro, recupera espacio)
try {
    Info "DISM StartComponentCleanup (limpia versiones viejas de componentes)..."
    DISM /Online /Cleanup-Image /StartComponentCleanup
    OK "Limpieza de componentes finalizada."
} catch { Warn "Error en StartComponentCleanup: $_" }

# ===========================================================================
# 7. RED (cache DNS)
# ===========================================================================
Titulo "7. MANTENIMIENTO DE RED"
try {
    ipconfig /flushdns | Out-Null
    OK "Cache DNS vaciada."
} catch { Warn "No se pudo vaciar la cache DNS: $_" }

# ===========================================================================
# 8. PROGRAMAS DE INICIO (revision)
# ===========================================================================
Titulo "8. PROGRAMAS DE INICIO (revisa que no haya nada raro)"
try {
    Get-CimInstance Win32_StartupCommand |
        Select-Object Name, Command, Location | Format-Table -AutoSize
} catch { Warn "No se pudo listar el inicio: $_" }

# ===========================================================================
# 9. ULTIMOS ERRORES CRITICOS DEL SISTEMA (ultimas 24 h)
# ===========================================================================
Titulo "9. ERRORES CRITICOS RECIENTES (ultimas 24 h)"
try {
    $desde = (Get-Date).AddHours(-24)
    $errs = Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=$desde} -ErrorAction SilentlyContinue |
            Select-Object -First 15 TimeCreated, Id, ProviderName, Message
    if ($errs) {
        $errs | Format-Table -AutoSize -Wrap
    } else {
        OK "Sin errores criticos/graves en las ultimas 24 h."
    }
} catch { Info "No se encontraron eventos relevantes." }

# ===========================================================================
# RESUMEN FINAL
# ===========================================================================
$dur = (Get-Date) - $inicio
Titulo "MANTENIMIENTO COMPLETADO"
OK ("Duracion total: {0} min {1} seg" -f [math]::Floor($dur.TotalMinutes), $dur.Seconds)
Info "Log guardado en: $log"
Write-Host ""
Write-Host "Revisa el log por si hubo [!!!!] (advertencias) o amenazas." -ForegroundColor Yellow

Stop-Transcript | Out-Null

Write-Host ""
Write-Host "Presiona una tecla para cerrar..." -ForegroundColor DarkGray
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
