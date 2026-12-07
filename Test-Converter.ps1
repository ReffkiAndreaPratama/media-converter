$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSCommandPath

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('media_converter_test_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
Copy-Item (Join-Path $Root 'Start-Converter.ps1') $tmp
Copy-Item (Join-Path $Root 'worker.ps1') $tmp
Copy-Item (Join-Path $Root 'server') $tmp -Recurse
Copy-Item (Join-Path $Root 'public') $tmp -Recurse
Copy-Item (Join-Path $Root 'config') $tmp -Recurse

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$listener.Start()
$port = ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port
$listener.Stop()

$base = "http://127.0.0.1:$port"
$proc = Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $tmp 'Start-Converter.ps1'), '-Port', $port, '-NoBrowser' -PassThru -WindowStyle Hidden

$script:Pass = 0
$script:Fail = 0
function Test-Item {
    param([string]$Name, [scriptblock]$Block)
    try {
        & $Block
        Write-Host "  PASS  $Name" -ForegroundColor Green
        $script:Pass++
    } catch {
        Write-Host "  FAIL  $Name" -ForegroundColor Red
        Write-Host "        $($_.Exception.Message)" -ForegroundColor Red
        $script:Fail++
    }
}

try {
    Write-Host ''
    Write-Host '  Media Converter - Self Test' -ForegroundColor Cyan
    Write-Host '  ---------------------------' -ForegroundColor Cyan
    Write-Host ''

    $ready = $false
    for ($i = 0; $i -lt 40; $i++) {
        try { Invoke-WebRequest "$base/api/info" -UseBasicParsing -TimeoutSec 2 | Out-Null; $ready = $true; break } catch { Start-Sleep -Milliseconds 250 }
    }
    if (-not $ready) { throw "Server tidak merespons di port $port." }

    $presetCount = 0
    Test-Item 'GET /api/presets mengembalikan daftar preset' {
        $res = Invoke-RestMethod "$base/api/presets"
        if (-not $res.ok) { throw 'ok bukan true' }
        $script:presetCount = @($res.presets).Count
        if ($script:presetCount -lt 1) { throw 'tidak ada preset' }
    }

    Test-Item 'PUT /api/upload menyimpan file' {
        $r = Invoke-RestMethod "$base/api/upload?name=contoh.mp4" -Method Put -Body ([byte[]](1..128)) -ContentType 'application/octet-stream'
        if (-not $r.ok) { throw 'ok bukan true' }
        if ($r.name -ne 'contoh.mp4') { throw "nama: $($r.name)" }
        if ([int64]$r.size -ne 128) { throw "ukuran: $($r.size)" }
    }

    Test-Item 'job dengan preset tidak dikenal ditolak (400)' {
        try {
            Invoke-WebRequest "$base/api/jobs" -Method Post -Body '{"file":"contoh.mp4","preset":"tidak-ada"}' -ContentType 'application/json' -UseBasicParsing | Out-Null
            throw 'preset asing diterima'
        } catch {
            $resp = $_.Exception.Response
            if (-not ($resp -and [int]$resp.StatusCode -eq 400)) { throw }
        }
    }

    Test-Item 'job tanpa file terunggah ditolak (404)' {
        try {
            Invoke-WebRequest "$base/api/jobs" -Method Post -Body '{"file":"hantu.mp4","preset":"audio-extract"}' -ContentType 'application/json' -UseBasicParsing | Out-Null
            throw 'file hantu diterima'
        } catch {
            $resp = $_.Exception.Response
            if (-not ($resp -and [int]$resp.StatusCode -eq 404)) { throw }
        }
    }

    $jobId = $null
    Test-Item 'POST /api/jobs menambah antrean' {
        $preset = (Invoke-RestMethod "$base/api/presets").presets[0].id
        $body = '{"file":"contoh.mp4","preset":"' + $preset + '"}'
        $res = Invoke-RestMethod "$base/api/jobs" -Method Post -Body $body -ContentType 'application/json'
        if (-not $res.ok) { throw 'ok bukan true' }
        $script:jobId = [string]$res.item.id
        if (-not $script:jobId) { throw 'id kosong' }
        if ($res.item.preset -ne $preset) { throw "preset: $($res.item.preset)" }
    }

    Test-Item 'GET /api/jobs memuat item antrean' {
        $res = Invoke-RestMethod "$base/api/jobs"
        if (-not $res.ok) { throw 'ok bukan true' }
        $found = @($res.items | Where-Object { $_.id -eq $jobId })
        if ($found.Count -ne 1) { throw "item tidak ditemukan: $($found.Count)" }
    }

    Test-Item 'GET /api/log mengembalikan status ok' {
        $res = Invoke-RestMethod "$base/api/log?id=$jobId"
        if (-not $res.ok) { throw 'ok bukan true' }
    }

    Test-Item 'DELETE /api/jobs?id= menghapus item' {
        Invoke-RestMethod "$base/api/jobs?id=$jobId" -Method Delete | Out-Null
        $res = Invoke-RestMethod "$base/api/jobs"
        if (@($res.items | Where-Object { $_.id -eq $jobId }).Count -ne 0) { throw 'item masih ada' }
    }

    Test-Item 'GET /api/outputs mengembalikan daftar' {
        $res = Invoke-RestMethod "$base/api/outputs"
        if (-not $res.ok) { throw 'ok bukan true' }
        if ($null -eq $res.files) { throw 'files tidak ada' }
    }

    Test-Item 'halaman utama tersedia' {
        $html = (Invoke-WebRequest "$base/" -UseBasicParsing).Content
        if ($html -notmatch 'Converter') { throw 'index.html tidak berisi Converter' }
    }
} finally {
    if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ''
    Write-Host "  Hasil: $($script:Pass) lulus, $($script:Fail) gagal" -ForegroundColor $(if ($script:Fail -eq 0) { 'Green' } else { 'Red' })
    Write-Host ''
}

if ($script:Fail -gt 0) { exit 1 }
