# Tes mandiri Media Converter
# Pakai: powershell -ExecutionPolicy Bypass -File .\Test-Converter.ps1
# Menjalankan server di port bebas dan menguji API + UI statis.
# ffmpeg TIDAK diperlukan: job dummy hanya harus mencapai status terminal (done/error).
# Data asli di data\ dan output\ tidak diubah: isinya dicadangkan dan dipulihkan di akhir.

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:Pass = 0
$script:Fail = 0
$script:ServerFiles = @()
$script:JobId = ''

function Get-FreePort {
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try { return ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port }
    finally { $listener.Stop() }
}

function Test-Item {
    param([string]$Name, [scriptblock]$Body)
    try {
        & $Body
        Write-Host "  PASS  $Name" -ForegroundColor Green
        $script:Pass++
    } catch {
        Write-Host "  FAIL  $Name" -ForegroundColor Red
        Write-Host "        $($_.Exception.Message)" -ForegroundColor DarkRed
        $script:Fail++
    }
}

function Start-TestServer {
    param([int]$Port)
    $launcher = Join-Path $Root 'Start-Converter.ps1'
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Port {1} -NoBrowser' -f $launcher, $Port
    $outFile = Join-Path $env:TEMP ('converter_selftest_' + [guid]::NewGuid().ToString('N') + '.out')
    $errFile = $outFile -replace '\.out$', '.err'
    $script:ServerFiles += $outFile, $errFile
    $proc = Start-Process powershell -ArgumentList $argLine -PassThru -WindowStyle Hidden -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    return @{ Proc = $proc; Out = $outFile; Err = $errFile }
}

function Wait-TestServer {
    param([int]$Port, $Server)
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 500
        if ($Server.Proc.HasExited) { throw "Server tes berhenti terlalu cepat (exit code $($Server.Proc.ExitCode))" }
        $client = [System.Net.Sockets.TcpClient]::new()
        try {
            $async = $client.ConnectAsync('127.0.0.1', $Port)
            if ($async.Wait(1000) -and $client.Connected) { return }
        } catch { } finally { $client.Dispose() }
    }
    $diag = ''
    if (Test-Path $Server.Out) { $diag += "`n" + (Get-Content $Server.Out -Raw) }
    if (Test-Path $Server.Err) { $diag += "`n" + (Get-Content $Server.Err -Raw) }
    throw "Server tidak siap di port $Port$diag"
}

function Stop-TestServer {
    param($Server)
    if ($Server -and $Server.Proc -and -not $Server.Proc.HasExited) {
        Stop-Process -Id $Server.Proc.Id -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 300
    }
}

function Expect-Status {
    param([int]$Status, [scriptblock]$Body)
    try {
        & $Body | Out-Null
        throw "seharusnya ditolak ($Status)"
    } catch {
        $resp = $_.Exception.Response
        if (-not ($resp -and [int]$resp.StatusCode -eq $Status)) { throw }
    }
}

function Backup-Dir {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) {
        $backup = Join-Path $env:TEMP ((Split-Path -Leaf $Path) + '_backup_' + [guid]::NewGuid().ToString('N'))
        Copy-Item -LiteralPath $Path -Destination $backup -Recurse
        return $backup
    }
    return $null
}

function Restore-Dir {
    param([string]$Path, [string]$Backup)
    if ($Backup) {
        if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue }
        if (-not (Test-Path -LiteralPath $Path)) {
            Move-Item -LiteralPath $Backup -Destination $Path -ErrorAction SilentlyContinue
        } else {
            Write-Warning "Tidak bisa memulihkan $Path otomatis; cadangan ada di $Backup"
        }
    } else {
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ''
Write-Host '  Media Converter - Tes Mandiri' -ForegroundColor Cyan
Write-Host '  -----------------------------' -ForegroundColor Cyan
Write-Host ''

$Port = Get-FreePort
$Base = "http://localhost:$Port"
$server = $null
$tmp = Join-Path $env:TEMP ('converter_test_' + [guid]::NewGuid().ToString('N'))
$dataDir = Join-Path $Root 'data'
$outDir = Join-Path $Root 'output'
$dataBackup = $null
$outBackup = $null

New-Item -ItemType Directory -Path $tmp -Force | Out-Null

try {
    $dataBackup = Backup-Dir $dataDir
    $outBackup = Backup-Dir $outDir

    $server = Start-TestServer -Port $Port
    Wait-TestServer -Port $Port -Server $server

    Test-Item 'API info merespons' {
        $info = Invoke-RestMethod "$Base/api/info"
        if ($info.port -ne $Port) { throw "port salah: $($info.port)" }
        if ($null -eq $info.ffmpeg) { throw 'field ffmpeg tidak ada' }
    }

    Test-Item 'Preset bawaan tersedia' {
        $p = Invoke-RestMethod "$Base/api/presets"
        if (@($p.presets).Count -lt 3) { throw "harusnya >= 3 preset, dapat $(@($p.presets).Count)" }
        foreach ($id in 'video-compress', 'audio-extract', 'image-compress') {
            if (-not (@($p.presets) | Where-Object { $_.id -eq $id })) { throw "preset $id tidak ada" }
        }
    }

    Test-Item 'UI & aset statis tersedia' {
        $html = (Invoke-WebRequest "$Base/" -UseBasicParsing).Content
        if ($html -notmatch 'Media Converter') { throw 'index.html tidak valid' }
        $css = (Invoke-WebRequest "$Base/css/style.css" -UseBasicParsing).Content
        if ($css -notmatch '--lime') { throw 'style.css tidak valid' }
        $js = (Invoke-WebRequest "$Base/js/app.js" -UseBasicParsing).Content
        if ($js -notmatch 'uploadOne') { throw 'app.js tidak valid' }
    }

    Test-Item 'Upload file & nama duplikat diberi akhiran' {
        $src = Join-Path $tmp 'uji.txt'
        Set-Content -LiteralPath $src -Value 'halo converter' -NoNewline
        $up = Invoke-RestMethod "$Base/api/upload?name=uji.txt" -Method Put -InFile $src -ContentType 'application/octet-stream'
        if (-not $up.ok) { throw 'upload gagal' }
        if ($up.name -ne 'uji.txt') { throw "nama salah: $($up.name)" }
        if ([int64]$up.size -ne (Get-Item -LiteralPath $src).Length) { throw "ukuran salah: $($up.size)" }
        $up2 = Invoke-RestMethod "$Base/api/upload?name=uji.txt" -Method Put -InFile $src -ContentType 'application/octet-stream'
        if ($up2.name -ne 'uji (1).txt') { throw "nama unik salah: $($up2.name)" }
    }

    Test-Item 'Antrean & hasil awal kosong' {
        $j = Invoke-RestMethod "$Base/api/jobs"
        if (@($j.items | Where-Object { $_ }).Count -ne 0) { throw 'antrean harus kosong' }
        $o = Invoke-RestMethod "$Base/api/outputs"
        if (@($o.files | Where-Object { $_ }).Count -ne 0) { throw 'hasil harus kosong' }
    }

    Test-Item 'Preset tidak dikenal ditolak (400)' {
        Expect-Status 400 { Invoke-RestMethod "$Base/api/jobs" -Method Post -ContentType 'application/json' -Body (@{ file = 'uji.txt'; preset = 'tidak-ada' } | ConvertTo-Json) }
    }

    Test-Item 'File belum diunggah ditolak (404)' {
        Expect-Status 404 { Invoke-RestMethod "$Base/api/jobs" -Method Post -ContentType 'application/json' -Body (@{ file = 'tidak-ada.mp4'; preset = 'video-compress' } | ConvertTo-Json) }
    }

    Test-Item 'Job masuk antrean' {
        $job = Invoke-RestMethod "$Base/api/jobs" -Method Post -ContentType 'application/json' -Body (@{ file = 'uji.txt'; preset = 'video-compress' } | ConvertTo-Json)
        if (-not $job.ok) { throw 'job gagal dibuat' }
        if (-not $job.item.id) { throw 'id job kosong' }
        $script:JobId = $job.item.id
    }

    Test-Item 'Worker mencapai status terminal (tanpa ffmpeg pun OK)' {
        $status = ''
        for ($i = 0; $i -lt 120; $i++) {
            Start-Sleep -Milliseconds 500
            $item = @((Invoke-RestMethod "$Base/api/jobs").items) | Where-Object { $_.id -eq $script:JobId } | Select-Object -First 1
            if (-not $item) { throw 'job hilang dari antrean' }
            $status = [string]$item.status
            if ($status -eq 'done' -or $status -eq 'error') { break }
        }
        if ($status -ne 'done' -and $status -ne 'error') { throw "job tidak selesai, status akhir: '$status'" }
    }

    Test-Item 'Log job bisa dibaca' {
        $log = Invoke-RestMethod "$Base/api/log?id=$($script:JobId)"
        if (-not $log.log) { throw 'log kosong' }
        if ($log.log -notmatch 'perintah') { throw 'log tidak berisi perintah' }
    }

    Test-Item 'Job bisa dihapus' {
        $del = Invoke-RestMethod "$Base/api/jobs?id=$($script:JobId)" -Method Delete
        if (-not $del.ok) { throw 'hapus gagal' }
        $left = @((Invoke-RestMethod "$Base/api/jobs").items | Where-Object { $_ })
        if ($left | Where-Object { $_.id -eq $script:JobId }) { throw 'job masih ada setelah dihapus' }
    }

    Test-Item 'Hasil yang tidak ada ditolak (404)' {
        Expect-Status 404 { Invoke-WebRequest "$Base/output/tidak-ada.mp4" -UseBasicParsing }
    }
} finally {
    Stop-TestServer $server
    # Beri waktu worker (jika masih jalan) menutup file sebelum folder dipulihkan.
    Start-Sleep -Milliseconds 500
    Restore-Dir $dataDir $dataBackup
    Restore-Dir $outDir $outBackup
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($f in $script:ServerFiles) { Remove-Item $f -Force -ErrorAction SilentlyContinue }
}

Write-Host ''
Write-Host "  Hasil: $script:Pass lulus, $script:Fail gagal" -ForegroundColor $(if ($script:Fail -eq 0) { 'Green' } else { 'Red' })
Write-Host ''
if ($script:Fail -gt 0) { exit 1 }
