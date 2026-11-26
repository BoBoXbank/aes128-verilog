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
    & $vsim -c -do 'scripts/key_expansion_gtkwave.do'
    if ($LASTEXITCODE -ne 0) {
        throw "ModelSim VCD generation exited with code $LASTEXITCODE."
    }
    if (-not (Test-Path 'simulation/key_expansion.vcd')) {
        throw 'ModelSim completed without creating simulation/key_expansion.vcd.'
    }

    $gtkwave = Get-Command gtkwave -ErrorAction SilentlyContinue
    if (-not $gtkwave) {
        throw 'GTKWave is not installed or not in PATH; the VCD was generated successfully.'
    }
    & $gtkwave.Source 'simulation/key_expansion.vcd'
} finally {
    Pop-Location
}