# Routing HTTP media converter

function Get-LanIpAddress {
    try {
        $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
        if ($route) {
            $addr = Get-NetIPAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($addr -and $addr.IPAddress) { return $addr.IPAddress }
        }
    } catch { }
    return '127.0.0.1'
}

function Get-SafeName {
    param([string]$Name)
    $n = [System.IO.Path]::GetFileName([string]$Name)
    $n = $n -replace '[<>:"/\\|?*\x00-\x1F]', '_'
    $n = $n.Trim().TrimEnd('.')
    if (-not $n) { $n = 'file.bin' }
    return $n
}

function Get-UniquePath {
    param([string]$Dir, [string]$Name)
    $candidate = Join-Path $Dir $Name
    if (-not (Test-Path -LiteralPath $candidate)) { return $candidate }
    $base = [System.IO.Path]::GetFileNameWithoutExtension($Name)
    $ext = [System.IO.Path]::GetExtension($Name)
    for ($i = 1; $i -lt 1000; $i++) {
        $candidate = Join-Path $Dir ("$base ($i)$ext")
        if (-not (Test-Path -LiteralPath $candidate)) { return $candidate }
    }
    throw "Tidak bisa membuat nama unik: $Name"
}

function Invoke-ConverterRoute {
    param($Request, $Stream, [string]$Root, [int]$Port, $Config)

    $method = $Request.Method
    $path = $Request.Path
    $uploadDir = Join-Path (Join-Path $Root 'data') 'uploads'
    $outDir = [string]$Config.outDir
    if (-not [System.IO.Path]::IsPathRooted($outDir)) { $outDir = Join-Path $Root $outDir }

    try {
        if ($path -eq '/api/info') {
            Send-JsonResponse -Stream $Stream -Data @{ ip = Get-LanIpAddress; port = $Port; hostname = $env:COMPUTERNAME; ffmpeg = [string]$Config.ffmpeg }
            return
        }

        if ($path -eq '/api/presets') {
            $list = @()
            foreach ($p in $Config.presets.PSObject.Properties) {
                $list += @{ id = $p.Name; label = [string]$p.Value.label; ext = [string]$p.Value.ext }
            }
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true; presets = $list }
            return
        }

        if ($path -eq '/api/upload') {
            if ($method -ne 'PUT' -and $method -ne 'POST') {
                Send-JsonResponse -Stream $Stream -StatusCode 405 -Data @{ ok = $false; message = 'Gunakan PUT' }
                return
            }
            if (-not (Test-Path $uploadDir)) { New-Item -ItemType Directory -Path $uploadDir -Force | Out-Null }
            $name = 'file.bin'
            if ($Request.Query.ContainsKey('name')) { $name = [string]$Request.Query['name'] }
            $target = Get-UniquePath -Dir $uploadDir -Name (Get-SafeName -Name $name)
            Read-BodyToFile -Request $Request -Path $target
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true; name = (Split-Path -Leaf $target); size = (Get-Item -LiteralPath $target).Length }
            return
        }

        if ($path -eq '/api/jobs' -and $method -eq 'POST') {
            $text = Read-BodyText -Request $Request
            $payload = $null
            try { $payload = $text | ConvertFrom-Json } catch {
                Send-JsonResponse -Stream $Stream -StatusCode 400 -Data @{ ok = $false; message = 'Body bukan JSON valid' }
                return
            }
            $fileName = [string]$payload.file
            $presetId = [string]$payload.preset
            $inputPath = Join-Path $uploadDir (Get-SafeName -Name $fileName)
            if (-not (Test-Path -LiteralPath $inputPath -PathType Leaf)) {
                Send-JsonResponse -Stream $Stream -StatusCode 404 -Data @{ ok = $false; message = 'File belum diunggah' }
                return
            }
            if (-not $Config.presets.PSObject.Properties[$presetId]) {
                Send-JsonResponse -Stream $Stream -StatusCode 400 -Data @{ ok = $false; message = 'Preset tidak dikenal' }
                return
            }
            $preset = $Config.presets.$presetId
            if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
            $outName = [System.IO.Path]::GetFileNameWithoutExtension($fileName) + '.' + [string]$preset.ext
            $outputPath = Get-UniquePath -Dir $outDir -Name $outName

            $command = @([string]$Config.ffmpeg, '-y', '-i', $inputPath)
            $command += @($preset.args)
            $command += $outputPath

            $item = Add-QueueItem -File $fileName -Preset $presetId -Command $command -Output (Split-Path -Leaf $outputPath)
            $started = Start-NextJob -Root $Root -Config $Config
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true; item = $item; started = $started }
            return
        }

        if ($path -eq '/api/jobs' -and $method -eq 'GET') {
            # lazy scheduler: jalankan job berikutnya bila tidak ada yang berjalan
            try { Start-NextJob -Root $Root -Config $Config | Out-Null } catch { }
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true; items = @(Get-QueueItems) }
            return
        }

        if ($path -eq '/api/jobs' -and $method -eq 'DELETE') {
            $id = ''
            if ($Request.Query.ContainsKey('id')) { $id = [string]$Request.Query['id'] }
            Remove-QueueItem -Id $id
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true }
            return
        }

        if ($path -eq '/api/log') {
            $id = ''
            if ($Request.Query.ContainsKey('id')) { $id = [string]$Request.Query['id'] }
            $safe = $id -replace '[^a-zA-Z0-9]', ''
            $logPath = Join-Path (Join-Path (Join-Path $Root 'data') 'logs') "$safe.log"
            $log = ''
            if (Test-Path -LiteralPath $logPath) { $log = Get-Content -LiteralPath $logPath -Raw -Encoding UTF8 }
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true; id = $safe; log = $log }
            return
        }

        if ($path -eq '/api/outputs') {
            $files = @()
            if (Test-Path -LiteralPath $outDir) {
                $files = @(Get-ChildItem -LiteralPath $outDir -File | Sort-Object LastWriteTime -Descending | ForEach-Object {
                    @{ name = $_.Name; size = $_.Length; modified = $_.LastWriteTime.ToString('yyyy-MM-dd HH:mm') }
                })
            }
            Send-JsonResponse -Stream $Stream -Data @{ ok = $true; files = $files }
            return
        }

        if ($path.StartsWith('/output/')) {
            $name = [System.Uri]::UnescapeDataString($path.Substring(8))
            $safe = Get-SafeName -Name $name
            $target = Join-Path $outDir $safe
            if (Test-Path -LiteralPath $target -PathType Leaf) {
                $ext = [System.IO.Path]::GetExtension($target).ToLowerInvariant()
                $mime = 'application/octet-stream'
                if ($script:MimeTypes.ContainsKey($ext)) { $mime = $script:MimeTypes[$ext] }
                Send-HttpResponse -Stream $Stream -StatusCode 200 -ContentType $mime -Body ([System.IO.File]::ReadAllBytes($target)) -ExtraHeaders @{
                    'Content-Disposition' = "attachment; filename*=UTF-8''$([System.Uri]::EscapeDataString($safe))"
                }
                return
            }
            Send-HttpResponse -Stream $Stream -StatusCode 404 -ContentType 'text/plain' -Body ([System.Text.Encoding]::UTF8.GetBytes('Tidak ada'))
            return
        }

        # ---------- static ----------
        if ($path -eq '/') { $path = '/index.html' }
        if ($path -match '\.\.') {
            Send-JsonResponse -Stream $Stream -StatusCode 400 -Data @{ ok = $false; message = 'Path tidak valid' }
            return
        }
        $relative = $path.TrimStart('/') -replace '/', [System.IO.Path]::DirectorySeparatorChar
        $full = Join-Path (Join-Path $Root 'public') $relative
        if (Test-Path -LiteralPath $full -PathType Leaf) {
            $ext = [System.IO.Path]::GetExtension($full).ToLowerInvariant()
            $mime = 'application/octet-stream'
            if ($script:MimeTypes.ContainsKey($ext)) { $mime = $script:MimeTypes[$ext] }
            Send-HttpResponse -Stream $Stream -StatusCode 200 -ContentType $mime -Body ([System.IO.File]::ReadAllBytes($full))
            return
        }
        Send-HttpResponse -Stream $Stream -StatusCode 404 -ContentType 'text/plain; charset=utf-8' -Body ([System.Text.Encoding]::UTF8.GetBytes('Not found'))
    } catch {
        try { Send-JsonResponse -Stream $Stream -StatusCode 500 -Data @{ ok = $false; message = $_.Exception.Message } } catch { }
    }
}
