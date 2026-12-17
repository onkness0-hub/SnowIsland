param(
    [string]$Exe = (Join-Path $PSScriptRoot 'SnowIsland.exe'),
    [string]$Thumbprint = '',
    [string]$PfxPath = '',
    [string]$PfxPassword = '',
    [string]$TimestampServer = 'http://timestamp.digicert.com',
    [switch]$RequireCert,
    [switch]$Quiet
)

# Подпись SnowIsland.exe (Authenticode, SHA-256, метка времени DigiCert).
# По умолчанию используется локальный сертификат "CN=Snow Island" из хранилища
# текущего пользователя (создаётся скриптом tools\setup-signing.ps1).
# Для настоящего сертификата удостоверяющего центра передайте -Thumbprint или -PfxPath.

$ErrorActionPreference = 'Stop'

function Write-Info([string]$text) { if (-not $Quiet) { Write-Host $text } }

if (-not (Test-Path -LiteralPath $Exe)) { throw "Не найден файл для подписи: $Exe" }

$cert = $null
if ($PfxPath) {
    if (-not (Test-Path -LiteralPath $PfxPath)) { throw "Не найден PFX-файл: $PfxPath" }
    $secure = $null
    if ($PfxPassword) { $secure = ConvertTo-SecureString $PfxPassword -AsPlainText -Force }
    else { $secure = Read-Host -AsSecureString "Пароль от $PfxPath" }
    $flags = [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet
    $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($PfxPath, $secure, $flags)
} else {
    $candidates = Get-ChildItem 'Cert:\CurrentUser\My' | Where-Object {
        $_.HasPrivateKey -and $_.Subject -eq 'CN=Snow Island' -and
        ($_.EnhancedKeyUsageList | Where-Object { $_.ObjectId -eq '1.3.6.1.5.5.7.3.3' })
    }
    if ($Thumbprint) { $cert = $candidates | Where-Object { $_.Thumbprint -eq $Thumbprint } | Select-Object -First 1 }
    else { $cert = $candidates | Sort-Object NotAfter -Descending | Select-Object -First 1 }
}

if (-not $cert) {
    $msg = 'Сертификат для подписи не найден. Запустите tools\setup-signing.ps1 (локальный самоподписанный сертификат) или укажите -PfxPath / -Thumbprint.'
    if ($RequireCert) { throw $msg }
    Write-Warning ($msg + ' Файл останется без подписи.')
    exit 0
}
if (-not $cert.HasPrivateKey) { throw 'У выбранного сертификата нет закрытого ключа.' }

try {
    Set-AuthenticodeSignature -FilePath $Exe -Certificate $cert -HashAlgorithm SHA256 -TimestampServer $TimestampServer -ErrorAction Stop | Out-Null
} catch {
    Write-Warning "Не удалось поставить метку времени ($($_.Exception.Message)). Подписываю без неё."
    Set-AuthenticodeSignature -FilePath $Exe -Certificate $cert -HashAlgorithm SHA256 -ErrorAction Stop | Out-Null
}

$check = Get-AuthenticodeSignature -FilePath $Exe
if (-not $check.SignerCertificate) { throw 'Подпись не была записана в файл.' }
$ts = if ($check.TimeStamperCertificate) { $check.TimeStamperCertificate.Subject } else { 'нет' }
Write-Info ("Подпись: {0} | статус: {1} | метка времени: {2}" -f $check.SignerCertificate.Subject, $check.Status, $ts)
if ($check.Status -ne 'Valid' -and -not $Quiet) {
    Write-Warning "Статус подписи: $($check.Status) ($($check.StatusMessage)). Для локального сертификата установите доверие: tools\setup-signing.ps1."
}
