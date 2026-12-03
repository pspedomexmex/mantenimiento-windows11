# Mantenimiento y Seguridad para Windows 11

[![PSScriptAnalyzer](https://github.com/pspedomexmex/mantenimiento-windows11/actions/workflows/powershell-lint.yml/badge.svg)](https://github.com/pspedomexmex/mantenimiento-windows11/actions/workflows/powershell-lint.yml)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?logo=powershell&logoColor=white)](https://learn.microsoft.com/powershell/)
[![Platform](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)](#requisitos)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Script de **PowerShell** para dar mantenimiento preventivo y revisión de seguridad a equipos con **Windows 11**, usando **únicamente herramientas nativas y firmadas de Windows** (sin software de terceros).

Pensado para técnicos, administradores de sistemas y usuarios avanzados que quieren un chequeo rápido, repetible y auditable de su equipo.

---

## Características

El script ejecuta, en orden, las siguientes rutinas:

1. **Información del sistema** — versión/build de Windows, arquitectura, RAM y tiempo encendido.
2. **Salud y espacio de discos** — estado SMART (`HealthStatus`) y espacio libre, con alerta si una unidad baja del 10 %.
3. **Antivirus (Microsoft Defender)** — actualiza firmas, muestra el estado de protección y lanza un análisis (rápido o completo), reportando amenazas detectadas.
4. **Integridad del sistema** — `DISM /RestoreHealth` + `SFC /scannow` para detectar y reparar archivos de sistema dañados.
5. **Chequeo del sistema de archivos** — `chkdsk` en modo online (no destructivo), con opción de reparación programada.
6. **Limpieza** — elimina temporales y purga componentes antiguos de Windows Update para recuperar espacio.
7. **Red** — vacía la caché DNS.
8. **Programas de inicio** — lista las entradas de arranque para detectar software sospechoso.
9. **Errores críticos** — eventos graves del sistema en las últimas 24 horas.

Toda la ejecución se registra en un **log con fecha** en el Escritorio.

---

## Requisitos

- Windows 11 (también compatible con Windows 10).
- PowerShell 5.1 o superior (incluido en Windows).
- Privilegios de **Administrador** (el script se auto-eleva mediante UAC).

---

## Uso

Descarga `Mantenimiento-Win11.ps1`, colócalo en una carpeta y ejecútalo:

```powershell
powershell -ExecutionPolicy Bypass -File .\Mantenimiento-Win11.ps1
```

> Al lanzarlo con `-ExecutionPolicy Bypass`, PowerShell ignora el bloqueo de "archivo descargado de internet" para ese proceso, por lo que no necesitas `Unblock-File`.

### Parámetros

| Parámetro   | Descripción                                                                 |
|-------------|------------------------------------------------------------------------------|
| `-FullScan` | Realiza un análisis **completo** de Defender en lugar del rápido (más lento).|
| `-FixDisk`  | Programa la reparación de disco con `/f` (requiere reinicio).                |
| `-SkipDISM` | Omite las rutinas de `DISM`/`SFC` para una corrida más rápida.               |

Ejemplos:

```powershell
# Análisis completo de Defender
powershell -ExecutionPolicy Bypass -File .\Mantenimiento-Win11.ps1 -FullScan

# Programar reparación de disco (se aplica al reiniciar)
powershell -ExecutionPolicy Bypass -File .\Mantenimiento-Win11.ps1 -FixDisk

# Corrida rápida, sin DISM/SFC
powershell -ExecutionPolicy Bypass -File .\Mantenimiento-Win11.ps1 -SkipDISM
```

---

## Seguridad y buenas prácticas

- **Revisa el código antes de ejecutarlo.** Nunca corras un `.ps1` con privilegios de administrador sin leerlo antes.
- Las operaciones potencialmente destructivas (`chkdsk /f`) están **desactivadas por defecto** y solo se activan con `-FixDisk`.
- La limpieza de temporales ignora de forma segura los archivos en uso.
- El script no se conecta a servidores externos salvo para que **Defender** actualice sus firmas desde Microsoft.

### Frecuencia sugerida

- Mantenimiento ligero (secciones 1–3, 6–9): **semanal**.
- DISM/SFC y análisis completo de Defender: **mensual** o cuando notes fallas.

---

## Licencia

Distribuido bajo la licencia **MIT**. Consulta el archivo [`LICENSE`](LICENSE) para más detalles.

---

## Aviso

Este script se proporciona "tal cual", sin garantía de ningún tipo. Úsalo bajo tu propia responsabilidad y prueba en un entorno controlado antes de desplegarlo de forma masiva.
