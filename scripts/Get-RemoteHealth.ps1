<#
.SYNOPSIS
    Шаблон скрипта с логированием, подгрузкой JSON-конфига и удалённым запуском по SSH.
#>
[CmdletBinding()]
param (
    [string]$ConfigPath
)

# Останавливать выполнение при критических ошибках
$ErrorActionPreference = 'Stop'

# --- 1. Определение путей (кроссплатформенно для macOS и Windows) ---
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


# --- 2. Основной блок выполнения ---
try {
    Write-Log -Message "Запуск скрипта '$ScriptName'" -LogFile $LogFile

    if (-not (Test-Path -Path $ConfigPath)) {
        throw "Файл конфигурации не найден: $ConfigPath. Скопируйте config.example.json в config.local.json."
    }

    $Config = Get-Content -Path $ConfigPath -Raw -Encoding utf8 | ConvertFrom-Json
    Write-Log -Message "Конфигурация загружена. Серверов в списке: $($Config.Servers.Count)" -LogFile $LogFile

    # Пример цикла по серверам из конфига (подключение по SSH)
    foreach ($Server in $Config.Servers) {
        $Target = "$($Config.SshUser)@$Server"
        Write-Log -Message "Подключение к $Target..." -LogFile $LogFile

        try {
            $Result = Invoke-Command -HostName $Target -SSHTransport -ScriptBlock {
                [PSCustomObject]@{
                    ComputerName = $env:COMPUTERNAME
                    OS           = (Get-CimInstance Win32_OperatingSystem).Caption
                    FreeRAM_GB   = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 2)
                }
            }

            Write-Log -Message "Успешно: $($Result.ComputerName) | Свободно ОЗУ: $($Result.FreeRAM_GB) ГБ" -LogFile $LogFile
        }
        catch {
            $errMsg = "Ошибка при опросе $Target : $($_.Exception.Message)"
            Write-Log -Message $errMsg -Level 'ERROR' -LogFile $LogFile
            Send-Alert -Config $Config -Title "Ошибка скрипта $ScriptName" -Message $errMsg
        }
    }

    # --- 3. Очистка старых логов ---
    if ($Config.LogRetentionDays -gt 0) {
        $CutoffDate = (Get-Date).AddDays(-$Config.LogRetentionDays)
        Get-ChildItem -Path $LogDir -Filter '*.log' |
        Where-Object { $_.LastWriteTime -lt $CutoffDate } |
        Remove-Item -Force
    }

    Write-Log -Message "Работа скрипта завершена." -LogFile $LogFile
}
catch {
    Write-Log -Message "Критическая ошибка: $($_.Exception.Message)" -Level 'ERROR' -LogFile $LogFile
    exit 1
}
