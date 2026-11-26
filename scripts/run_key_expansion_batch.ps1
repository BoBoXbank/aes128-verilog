$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$vsim = (Get-Command vsim -ErrorAction SilentlyContinue).Source
if (-not $vsim) {
    $fallback = 'D:\Program Files (x86)\modelsim_ase\win32aloem\vsim.exe'
    if (Test-Path $fallback) {
        $vsim = $fallback
    } else {
        throw 'vsim was not found in PATH or at the ModelSim fallback path.'
    }
}

Push-Location $projectRoot
try {
    if (-not (Test-Path 'simulation')) { New-Item -ItemType Directory -Path 'simulation' | Out-Null }
    $transcriptPath = Join-Path $projectRoot 'simulation/transcript_key_expansion.txt'

    # vsim may print notes on stderr; do not let PowerShell turn them into errors
    $ErrorActionPreference = 'Continue'
    $lines = & $vsim -c -do 'scripts/key_expansion_batch.do' 2>&1 | ForEach-Object { "$_" }
    $simulatorExitCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'

    $lines | ForEach-Object { Write-Host $_ }
    # UTF-8 (no BOM) so the transcript is readable in any editor
    [System.IO.File]::WriteAllLines($transcriptPath, [string[]]$lines)

    $text = $lines -join "`n"
    $hasSuccess = $text.Contains('RESULT: ALL TESTS PASSED')
    $hasFailure = $text -match '\[FAIL\]|\[TIMEOUT\]|\*\* Error'
    if (($simulatorExitCode -eq 0) -and $hasSuccess -and (-not $hasFailure)) {
        Write-Host '==> key_expansion: ALL TESTS PASSED' -ForegroundColor Green
        exit 0
    }
    Write-Host "==> key_expansion: FAILED (see $transcriptPath)" -ForegroundColor Red
    exit 1
} finally {
    Pop-Location
}
