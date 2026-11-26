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
    & $vsim -gui -do 'scripts/round_controller_modelsim.do'
    if ($LASTEXITCODE -ne 0) {
        throw "ModelSim exited with code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}
