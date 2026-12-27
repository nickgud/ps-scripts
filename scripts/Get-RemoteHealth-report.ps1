<#
.SYNOPSIS
    Шаблон скрипта со сбором результатов, логированием, подгрузкой JSON-конфига, удалённым запуском по SSH и отправкой единого сводного отчёта.i
    ./scripts/Get-RemoteHealth.ps1 — присылает полный отчёт после каждого запуска (удобно для утренних проверок по расписанию).
    ./scripts/Get-RemoteHealth.ps1 -OnlyOnError — молчит, если все серверы в порядке, и присылает сводку только при сбоях (удобно для частых проверок каждые 5–10 минут).
#>
[CmdletBinding()]
param (
    [string]$ConfigPath,
    # Если передать -OnlyOnError, отчёт уйдёт только при наличии ошибок или предупреждений
    [switch]$OnlyOnError
)

$ErrorActionPreference = 'Stop'

# --- 1. Определение путей и подключение модулей ---
$ProjectRoot = Split-Path -Path $PSScriptRoot -Parent
$ScriptName = [System.IO.Path]::GetFileNameWithoutExtension($PSCommandPath)

if (-not $ConfigPath) {
    $ConfigPath = Join-Path -Path $ProjectRoot -ChildPath 'config' 'config.local.json'
}

$LogDir = Join-Path -Path $ProjectRoot -ChildPath 'logs'
if (-not (Test-Path -Path $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}
$LogFile = Join-Path -Path $LogDir -ChildPath "$ScriptName`_$(Get-Date -Format 'yyyy-MM-dd').log"

# Подключаем модули логирования и уведомлений 
Import-Module (Join-Path -Path $ProjectRoot -ChildPath 'modules' 'Logger.psm1') -Force
Import-Module (Join-Path -Path $ProjectRoot -ChildPath 'modules' 'Notifier.psm1') -Force

# Коллекция для сбора результатов по всем серверам
$ReportItems = [System.Collections.Generic.List[object]]::new()
$StartTime = Get-Date

# --- 2. Основной блок выполнения ---
try {
    Write-Log -Message "Запуск скрипта '$ScriptName'" -LogFile $LogFile

    if (-not (Test-Path -Path $ConfigPath)) {
        throw "Файл конфигурации не найден: $ConfigPath"
    }

    $Config = Get-Content -Path $ConfigPath -Raw -Encoding utf8 | ConvertFrom-Json
    Write-Log -Message "Конфигурация загружена. Серверов в списке: $($Config.Servers.Count)" -LogFile $LogFile

    # Пример цикла по серверам из конфига (подключение по SSH)
    foreach ($Server in $Config.Servers) {
        $Target = "$($Config.SshUser)@$Server"
        Write-Log -Message "Проверка $Target..." -LogFile $LogFile

        try {
            $Info = Invoke-Command -HostName $Target -SSHTransport -ScriptBlock {
                [PSCustomObject]@{
                    ComputerName = $env:COMPUTERNAME
                    FreeRAM_GB   = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 2)
                }
            }

            $Details = "$($Info.ComputerName) | Свободно ОЗУ: $($Info.FreeRAM_GB) ГБ"
            Write-Log -Message "OK: $Details" -LogFile $LogFile

            $ReportItems.Add([PSCustomObject]@{
                    Server  = $Server
                    Status  = 'OK'
                    Details = $Details
                })
        }
        catch {
            $ErrText = $_.Exception.Message
            Write-Log -Message "ERROR ($Server): $ErrText" -Level 'ERROR' -LogFile $LogFile

            $ReportItems.Add([PSCustomObject]@{
                    Server  = $Server
                    Status  = 'ERROR'
                    Details = $ErrText
                })
        }
    }

    # --- 3. Формирование и отправка сводного отчёта ---
    $Duration = [math]::Round(((Get-Date) - $StartTime).TotalSeconds, 1)
    $TotalCount = $ReportItems.Count
    $ErrorItems = @($ReportItems | Where-Object { $_.Status -eq 'ERROR' })
    $OkCount = $TotalCount - $ErrorItems.Count

    $HeaderStatus = if ($ErrorItems.Count -gt 0) { "⚠️ ЕСТЬ ОШИБКИ ($($ErrorItems.Count) из $TotalCount)" } else { "✅ ВСЕ В НОРМЕ ($OkCount/$TotalCount)" }
    $ReportTitle = "[$ScriptName] $HeaderStatus"

    # Собираем текст отчёта (сначала проблемные серверы, затем остальные)
    $Lines = [System.Collections.Generic.List[string]]::new()
    $Lines.Add("Время проверки: $(Get-Date -Format 'dd.MM.yyyy HH:mm') (заняло $Duration сек.)")
    $Lines.Add("Успешно: $OkCount | С ошибками: $($ErrorItems.Count)")
    $Lines.Add("-" * 40)

    foreach ($Item in ($ReportItems | Sort-Object { $_.Status -ne 'ERROR' })) {
        $Icon = if ($Item.Status -eq 'ERROR') { '❌' } else { '✅' }
        $Lines.Add("$Icon $($Item.Server): $($Item.Details)")
    }

    $ReportBody = $Lines -join "`n"

    # Отправляем отчёт (всегда либо только при наличии ошибок, если указан -OnlyOnError)
    if (-not $OnlyOnError -or $ErrorItems.Count -gt 0) {
        Send-Alert -Config $Config -Title $ReportTitle -Message $ReportBody
        Write-Log -Message "Сводный отчёт отправлен." -LogFile $LogFile
    }

    # --- 4. Очистка старых логов ---
    if ($Config.LogRetentionDays -gt 0) {
        $CutoffDate = (Get-Date).AddDays(-$Config.LogRetentionDays)
        Get-ChildItem -Path $LogDir -Filter '*.log' |
        Where-Object { $_.LastWriteTime -lt $CutoffDate } |
        Remove-Item -Force
    }
}
catch {
    # Критическая ошибка самого скрипта (например, повреждён config.local.json)
    $FatalMsg = "Сбой выполнения скрипта '$ScriptName': $($_.Exception.Message)"
    Write-Log -Message $FatalMsg -Level 'ERROR' -LogFile $LogFile
    if ($Config) {
        Send-Alert -Config $Config -Title "🔥 Критический сбой [$ScriptName]" -Message $FatalMsg
    }
    exit 1
}