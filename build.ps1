param(
    [switch]$Run,
    [switch]$KeepRunning
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src = Join-Path $root 'src'
$assets = Join-Path $root 'assets'
$exe = Join-Path $root 'SnowIsland.exe'
$fw = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319'
$csc = Join-Path $fw 'csc.exe'

if (-not (Test-Path $csc)) { throw "Не найден компилятор C#: $csc" }

# Иконка
if (-not (Test-Path (Join-Path $assets 'app.ico'))) {
    python (Join-Path $root 'tools\make_icon.py')
    if ($LASTEXITCODE -ne 0) { throw 'Не удалось создать иконку' }
}

$sources = Get-ChildItem (Join-Path $src '*.cs') | ForEach-Object { $_.FullName }

$refs = @(
    (Join-Path $fw 'WPF\PresentationCore.dll'),
    (Join-Path $fw 'WPF\PresentationFramework.dll'),
    (Join-Path $fw 'WPF\WindowsBase.dll'),
    (Join-Path $fw 'System.Xaml.dll'),
    (Join-Path $fw 'System.dll'),
    (Join-Path $fw 'System.Core.dll'),
    (Join-Path $fw 'System.Net.Http.dll'),
    (Join-Path $fw 'System.Web.Extensions.dll'),
    (Join-Path $fw 'System.Drawing.dll'),
    (Join-Path $fw 'System.Windows.Forms.dll')
)

$argsList = @(
    '/nologo',
    '/preferreduilang:en-US',
    '/target:winexe',
    '/platform:anycpu',
    '/optimize+',
    '/debug-',
    '/highentropyva+',
    '/warn:4',
    "/out:$exe",
    "/win32icon:$(Join-Path $assets 'app.ico')",
    "/win32manifest:$(Join-Path $src 'app.manifest')",
    "/resource:$(Join-Path $src 'IslandView.xaml'),IslandView.xaml",
    "/resource:$(Join-Path $src 'SettingsView.xaml'),SettingsView.xaml",
    "/resource:$(Join-Path $assets 'app.ico'),app.ico"
)
foreach ($r in $refs) { $argsList += "/r:$r" }
$argsList += $sources

& $csc @argsList
if ($LASTEXITCODE -ne 0) { throw "Сборка не удалась (код $LASTEXITCODE)" }

$signer = Join-Path $root 'sign.ps1'
if (Test-Path $signer) { & $signer -Exe $exe }

Write-Host "Готово: $exe"

if ($Run) {
    Get-Process SnowIsland -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 300
    if ($KeepRunning) {
        Start-Process -FilePath $exe
    } else {
        $p = Start-Process -FilePath $exe -PassThru
        Start-Sleep -Seconds 5
        Write-Host "PID: $($p.Id)  HasExited: $($p.HasExited)"
    }
}
