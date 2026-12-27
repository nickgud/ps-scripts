function Send-SynapseAlert {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [psobject]$SynapseConfig,

        [Parameter(Mandatory)]
        [string]$Message
    )

    if (-not $SynapseConfig.Enabled) { return }

    # Кодируем RoomId (символы ! и : в URL) и генерируем уникальный ID транзакции
    $encodedRoom = [System.Uri]::EscapeDataString($SynapseConfig.RoomId)
    $txnId = [guid]::NewGuid().ToString()
    $baseUrl = $SynapseConfig.HomeserverUrl.TrimEnd('/')
    $uri = "$baseUrl/_matrix/client/v3/rooms/$encodedRoom/send/m.room.message/$txnId"

    $headers = @{
        'Authorization' = "Bearer $($SynapseConfig.AccessToken)"
        'Content-Type'  = 'application/json; charset=utf-8'
    }

    $body = @{
        msgtype = 'm.text'
        body    = $Message
    } | ConvertTo-Json -Compress

    Invoke-RestMethod -Uri $uri -Method Put -Headers $headers -Body ([System.Text.Encoding]::UTF8.GetBytes($body)) | Out-Null
}

function Send-EmailAlert {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [psobject]$EmailConfig,

        [Parameter(Mandatory)]
        [string]$Subject,

        [Parameter(Mandatory)]
        [string]$Body
    )

    if (-not $EmailConfig.Enabled) { return }

    $mail = [System.Net.Mail.MailMessage]::new()
    $mail.From = $EmailConfig.From
    $mail.To.Add($EmailConfig.To)
    $mail.Subject = $Subject
    $mail.Body = $Body
    $mail.BodyEncoding = [System.Text.Encoding]::UTF8
    $mail.SubjectEncoding = [System.Text.Encoding]::UTF8

    $smtp = [System.Net.Mail.SmtpClient]::new($EmailConfig.SmtpServer, [int]$EmailConfig.Port)
    $smtp.EnableSsl = [bool]$EmailConfig.UseSsl
    $smtp.Credentials = [System.Net.NetworkCredential]::new($EmailConfig.Username, $EmailConfig.Password)

    try {
        $smtp.Send($mail)
    }
    finally {
        $mail.Dispose()
        $smtp.Dispose()
    }
}

function Send-Alert {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [psobject]$Config,

        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$Message
    )

    $fullText = "[$Title]`n$Message"

    if ($Config.Notifications.Synapse.Enabled) {
        Send-SynapseAlert -SynapseConfig $Config.Notifications.Synapse -Message $fullText
    }

    if ($Config.Notifications.Email.Enabled) {
        Send-EmailAlert -EmailConfig $Config.Notifications.Email -Subject $Title -Body $Message
    }
}

Export-ModuleMember -Function Send-Alert, Send-SynapseAlert, Send-EmailAlert

