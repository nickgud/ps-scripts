function Write-Log {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Message,

        [ValidateSet('INFO', 'WARN', 'ERROR')]
        [string]$Level = 'INFO',

        [Parameter(Mandatory)]
        [string]$LogFile
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$timestamp] [$Level] $Message"

    # Вывод в консоль с подсветкой
    switch ($Level) {
        'INFO' { Write-Host $line -ForegroundColor Gray }
        'WARN' { Write-Host $line -ForegroundColor Yellow }
        'ERROR' { Write-Host $line -ForegroundColor Red }
    }

    # Запись в файл (UTF-8 без BOM хорошо читается и на Mac, и в Windows)
    Add-Content -Path $LogFile -Value $line -Encoding utf8
}

Export-ModuleMember -Function Write-Log
