# Antrean konversi: data/queue.json + status per job di data/jobs/<id>.json

$script:QueuePath = $null
$script:JobsDir = $null
$script:LogsDir = $null

function Initialize-Queue {
    param([string]$DataDir)
    $script:QueuePath = Join-Path $DataDir 'queue.json'
    $script:JobsDir = Join-Path $DataDir 'jobs'
    $script:LogsDir = Join-Path $DataDir 'logs'
    foreach ($d in @($DataDir, $script:JobsDir, $script:LogsDir)) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }
    if (-not (Test-Path -LiteralPath $script:QueuePath)) {
        [System.IO.File]::WriteAllText($script:QueuePath, '{"items":[]}', (New-Object System.Text.UTF8Encoding($false)))
    }
}

function Get-QueueItems {
    try {
        $obj = Get-Content -LiteralPath $script:QueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $items = @($obj.items | Where-Object { $_ })
    } catch { $items = @() }

    $merged = @()
    foreach ($item in $items) {
        $statusFile = Join-Path $script:JobsDir ("$($item.id).json")
        $status = 'queued'
        $finished = ''
        $exitCode = $null
        if (Test-Path -LiteralPath $statusFile) {
            try {
                $st = Get-Content -LiteralPath $statusFile -Raw -Encoding UTF8 | ConvertFrom-Json
                $status = [string]$st.status
                $finished = [string]$st.finished
                $exitCode = $st.exit
            } catch { }
        }
        $merged += @{
            id      = $item.id
            file    = $item.file
            preset  = $item.preset
            created = $item.created
            status  = $status
            finished = $finished
            exit    = $exitCode
            output  = $item.output
        }
    }
    return $merged
}

function Save-QueueItems {
    param($Items)
    $obj = @{ items = @($Items | Where-Object { $_ } | ForEach-Object {
        @{ id = $_.id; file = $_.file; preset = $_.preset; created = $_.created; output = $_.output; command = $_.command }
    }) }
    $json = $obj | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($script:QueuePath, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Add-QueueItem {
    param([string]$File, [string]$Preset, [string[]]$Command, [string]$Output)
    $items = @(Get-QueueItems)
    $item = @{
        id      = [guid]::NewGuid().ToString('N').Substring(0, 10)
        file    = $File
        preset  = $Preset
        created = (Get-Date).ToString('HH:mm:ss')
        output  = $Output
        command = $Command
    }
    $items = @($item) + $items
    Save-QueueItems -Items $items
    return $item
}

function Remove-QueueItem {
    param([string]$Id)
    $items = @(Get-QueueItems | Where-Object { $_.id -ne $Id -and $_.status -ne 'running' })
    Save-QueueItems -Items $items
    Remove-Item -LiteralPath (Join-Path $script:JobsDir "$Id.json") -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $script:LogsDir "$Id.log") -Force -ErrorAction SilentlyContinue
}

function Start-NextJob {
    param([string]$Root, $Config)
    $items = @(Get-QueueItems)
    if ($items | Where-Object { $_.status -eq 'running' }) { return $null }
    $next = $items | Where-Object { $_.status -eq 'queued' } | Select-Object -Last 1
    if (-not $next) { return $null }

    $raw = Get-Content -LiteralPath $script:QueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $entry = @($raw.items) | Where-Object { $_.id -eq $next.id } | Select-Object -First 1
    $command = @()
    if ($entry -and $entry.command) { $command = @($entry.command) }
    if (-not $command.Count) { return $null }

    $jobFile = Join-Path $script:JobsDir ("$($next.id).job.json")
    $job = @{
        id         = $next.id
        command    = $command
        logPath    = (Join-Path $script:LogsDir ("$($next.id).log"))
        statusPath = (Join-Path $script:JobsDir ("$($next.id).json"))
    }
    [System.IO.File]::WriteAllText($jobFile, ($job | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))

    $worker = Join-Path $Root 'worker.ps1'
    Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$worker`"", '-JobFile', "`"$jobFile`"") -WindowStyle Hidden | Out-Null
    return $next
}
