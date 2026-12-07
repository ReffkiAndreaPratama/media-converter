param(
    [int]$Port = 0,
    [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $Root 'server\HttpServer.ps1')
. (Join-Path $Root 'server\Queue.ps1')
. (Join-Path $Root 'server\Routes.ps1')

$configPath = Join-Path $Root 'config\converter.json'
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($Port -le 0) {
    if ($config.port) { $Port = [int]$config.port } else { $Port = 8766 }
}

Initialize-Queue -DataDir (Join-Path $Root 'data')

$ip = Get-LanIpAddress
Write-Host ''
Write-Host '  Media Converter' -ForegroundColor Cyan
Write-Host '  ---------------' -ForegroundColor Cyan
Write-Host "  HP : http://${ip}:$Port/" -ForegroundColor Yellow
Write-Host "  PC : http://localhost:$Port/" -ForegroundColor Yellow
Write-Host ''
if (-not $NoBrowser) { Start-Process "http://localhost:$Port/" }

try {
    Start-ConverterServer -Port $Port -Handler {
        param($req, $stream)
        Invoke-ConverterRoute -Request $req -Stream $stream -Root $Root -Port $Port -Config $config
    }
} catch [System.Net.Sockets.SocketException] {
    Write-Host "Tidak bisa memakai port $Port. Coba -Port 8767." -ForegroundColor Red
} finally {
    Write-Host 'Server berhenti.' -ForegroundColor DarkGray
}
