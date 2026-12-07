param([string]$JobFile)

# Worker: jalankan satu job unduhan lalu tulis statusnya.
$ErrorActionPreference = 'Continue'
$job = Get-Content -LiteralPath $JobFile -Raw -Encoding UTF8 | ConvertFrom-Json
$command = @($job.command)
$logPath = [string]$job.logPath
$statusPath = [string]$job.statusPath

$started = (Get-Date).ToString('HH:mm:ss')
@{ status = 'running'; started = $started; finished = ''; exit = $null } |
    ConvertTo-Json | Set-Content -LiteralPath $statusPath -Encoding UTF8

$exit = 1
try {
    $exe = $command[0]
    $exeArgs = @($command | Select-Object -Skip 1)

    "== mulai $started ==" | Set-Content -LiteralPath $logPath -Encoding UTF8
    "== perintah: $($command -join ' ')" | Add-Content -LiteralPath $logPath -Encoding UTF8
    # Out-File UTF8: redirection `*>>` menulis UTF-16 dan membuat log tidak terbaca sebagai teks.
    & $exe @exeArgs *>&1 | Out-File -LiteralPath $logPath -Encoding utf8 -Append
    $exit = $LASTEXITCODE
    if ($null -eq $exit) { $exit = 0 }
} catch {
    "== ERROR: $($_.Exception.Message)" | Add-Content -LiteralPath $logPath -Encoding UTF8
    $exit = 1
}

$finished = (Get-Date).ToString('HH:mm:ss')
$status = 'done'
if ($exit -ne 0) { $status = 'error' }
"== $status ($finished), exit $exit ==" | Add-Content -LiteralPath $logPath -Encoding UTF8
@{ status = $status; started = $started; finished = $finished; exit = $exit } |
    ConvertTo-Json | Set-Content -LiteralPath $statusPath -Encoding UTF8
