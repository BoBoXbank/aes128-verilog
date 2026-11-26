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
    $ErrorActionPreference = 'Continue'
    & $vsim -c -do 'scripts/mix_columns_gtkwave.do'
    $simulatorExitCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($simulatorExitCode -ne 0) {
        throw "ModelSim VCD generation exited with code $simulatorExitCode."
    }
    if (-not (Test-Path 'simulation/mix_columns.vcd')) {
        throw 'ModelSim completed without creating simulation/mix_columns.vcd.'
    }
    $gtkwave = Get-Command gtkwave -ErrorAction SilentlyContinue
    if (-not $gtkwave) {
        throw 'GTKWave is not installed or not in PATH; the VCD was generated at simulation/mix_columns.vcd.'
    }
    & $gtkwave.Source 'simulation/mix_columns.vcd'
} finally {
    Pop-Location
}
