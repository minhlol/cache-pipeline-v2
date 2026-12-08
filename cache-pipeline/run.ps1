[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Target = 'lint',
    [Parameter(Position = 1)][string]$Name = '',
    [switch]$BreakData,
    [switch]$Large
)

# Exit codes: 0 every stage passed, 1 a stage failed, 3 a stage is blocked
# because an input file it needs does not exist. A blocked stage is never a
# pass, and `all` never returns 0 when a stage is blocked.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$rtl = Join-Path $root 'rtl'
$tests = Join-Path $root 'tests'
$build = Join-Path $root 'build'
$results = Join-Path $root 'results'
if (-not (Test-Path $build)) { New-Item -ItemType Directory -Path $build | Out-Null }

$defs = @()
if ($Large) { $defs += '-DLARGE_GEOM=1' }

$rtlFiles = @(Get-ChildItem -Path $rtl -Filter *.sv | Sort-Object Name | ForEach-Object { $_.FullName })

function Invoke-Iverilog {
    param([string[]]$Files, [string]$Top, [string]$Out)
    $args = @('-g2012', '-I', $rtl) + $defs + @('-s', $Top, '-o', $Out) + $Files
    & iverilog @args
    if ($LASTEXITCODE -ne 0) { throw "iverilog failed for top $Top" }
}

function Invoke-Lint {
    $mods = @('cache_pipeline', 'mshr_controller', 'bank_arbiter', 'replay_queue', 'store_buffer', 'cache_top')
    $out = Join-Path $build 'lint.vvp'
    foreach ($m in $mods) {
        Invoke-Iverilog -Files $rtlFiles -Top $m -Out $out
        Write-Host "lint $m ok"
    }
    Invoke-Iverilog -Files ($rtlFiles + (Join-Path $tests 'smoke_top.sv')) -Top 'smoke_top' -Out $out
    & vvp $out | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'smoke_top failed' }
    Write-Host 'lint ok'
}

function Invoke-Sim {
    param([string]$Case)
    $tb = Join-Path $tests ("tb_{0}.sv" -f $Case)
    if (-not (Test-Path $tb)) { throw "missing $tb" }
    $out = Join-Path $build ("tb_{0}.vvp" -f $Case)
    Invoke-Iverilog -Files ($rtlFiles + $tb) -Top ("tb_{0}" -f $Case) -Out $out
    & vvp $out | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "tb_$Case failed" }
}

function Write-Blocked {
    param([string]$Stage, [string]$Path)
    Write-Host "BLOCKED $Stage`: missing $Path"
}

function Test-Inputs {
    param([string]$Stage, [string[]]$Relative)
    $missing = @()
    foreach ($rel in $Relative) {
        if (-not (Test-Path (Join-Path $root $rel))) { $missing += $rel }
    }
    if ($missing.Count -eq 0) { return $true }
    foreach ($rel in $missing) { Write-Blocked $Stage $rel }
    return $false
}

function Invoke-Python {
    param([string[]]$PythonArgs)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & python -X utf8 @PythonArgs 2>&1 | Out-Host
    $code = $LASTEXITCODE
    $ErrorActionPreference = $previous
    return $code
}

function Invoke-PowerShellScript {
    param([string]$Path)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $exe = Get-Command powershell -ErrorAction SilentlyContinue
    if ($exe) {
        & $exe.Source -NoProfile -ExecutionPolicy Bypass -File $Path 2>&1 | Out-Host
        $code = $LASTEXITCODE
    } else {
        & $Path 2>&1 | Out-Host
        if ($?) { $code = 0 } else { $code = 1 }
    }
    $ErrorActionPreference = $previous
    return $code
}

function Step-Lint {
    Invoke-Lint
    return 'PASS'
}

function Step-Sim {
    param([string]$Case)
    Invoke-Sim $Case
    return 'PASS'
}

function Step-Model {
    $inputs = @('model/cache_model.py', 'model/export_trace.py', 'tests/test_model.py')
    if (-not (Test-Inputs 'model' $inputs)) { return 'BLOCKED' }
    foreach ($script in $inputs) {
        Write-Host "model $script"
        $code = Invoke-Python @($script)
        if ($code -ne 0) {
            Write-Host "model $script failed with exit $code"
            return 'FAIL'
        }
    }
    Write-Host 'model ok'
    return 'PASS'
}

function Step-Demo {
    $tb = 'demo/tb_cache_top.sv'
    if (-not (Test-Inputs 'demo' @($tb))) { return 'BLOCKED' }
    $out = Join-Path $build 'tb_cache_top.vvp'
    Invoke-Iverilog -Files ($rtlFiles + (Join-Path $root $tb)) -Top 'tb_cache_top' -Out $out

    $plusargs = @()
    if ($BreakData) { $plusargs = @('+BREAK_DATA') }

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $log = (& vvp $out @plusargs 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $ErrorActionPreference = $previous
    if ($log) {
        Write-Host $log.TrimEnd()
        $logPath = Join-Path $root 'results/demo.log'
        $logDir = Split-Path -Parent $logPath
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
        Set-Content -Path $logPath -Value $log.TrimEnd() -Encoding UTF8
    }

    if (-not $BreakData) {
        if ($code -ne 0) {
            Write-Host "demo failed with exit $code"
            return 'FAIL'
        }
        Write-Host 'demo ok'
        return 'PASS'
    }

    # -BreakData injects a data fault, so a clean exit means the fault was not
    # detected. Any non-zero exit is accepted, and the log must also report at
    # least one data error so a crashed run does not count as the expected error.
    $dataErrors = 0
    if ($log -match '(?i)data[\s_]*errors?\s*[:=]\s*(\d+)') { $dataErrors = [int]$Matches[1] }
    if ($code -eq 0) {
        Write-Host 'demo -BreakData exited 0; the injected data fault was not detected'
        return 'FAIL'
    }
    if ($dataErrors -le 0) {
        Write-Host ("demo -BreakData exited {0} but reported no data error" -f $code)
        return 'FAIL'
    }
    Write-Host ("demo -BreakData ok (exit {0}, data errors {1})" -f $code, $dataErrors)
    return 'PASS'
}

function Step-Traces {
    $script = 'demo/run_trace.ps1'
    if (-not (Test-Inputs 'traces' @($script))) { return 'BLOCKED' }
    $code = Invoke-PowerShellScript (Join-Path $root $script)
    if ($code -ne 0) {
        Write-Host "traces failed with exit $code"
        return 'FAIL'
    }
    Write-Host 'traces ok'
    return 'PASS'
}

function Step-Mutation {
    $script = 'verify/mutation.py'
    if (-not (Test-Inputs 'mutation' @($script))) { return 'BLOCKED' }
    $code = Invoke-Python @($script)
    if ($code -ne 0) {
        Write-Host "mutation failed with exit $code"
        return 'FAIL'
    }
    Write-Host 'mutation ok'
    return 'PASS'
}

function Step-Numbers {
    if (-not (Test-Inputs 'numbers' @('verify/check_numbers.py'))) { return 'BLOCKED' }
    if (-not (Test-Path (Join-Path $root 'results/model/model.json'))) {
        Write-Blocked 'numbers' 'results/model/model.json'
        return 'BLOCKED'
    }
    $csv = @(Get-ChildItem -Path (Join-Path $root 'results/rtl') -Filter *.csv -ErrorAction SilentlyContinue)
    if ($csv.Count -eq 0) {
        Write-Blocked 'numbers' 'results/rtl/*.csv'
        return 'BLOCKED'
    }
    $code = Invoke-Python @('verify/check_numbers.py')
    if ($code -eq 0) {
        $map = Invoke-Python @('verify/numbers_map.py')
        if ($map -ne 0) {
            Write-Host "numbers map failed with exit $map"
            return 'FAIL'
        }
        Write-Host 'numbers ok'
        return 'PASS'
    }
    if ($code -eq 3) { return 'BLOCKED' }
    Write-Host "numbers failed with exit $code"
    return 'FAIL'
}

function Get-YosysRunner {
    # Resolution order is fixed. PATH first, then the per-user pip script
    # directory for Python 3.14, then `python -m yowasp_yosys`. Some releases
    # ship only the console script, and pip drops it in a directory that is
    # often not on PATH. The module form is probed with -V because a release
    # can install the package without a runnable __main__, and the probe is the
    # only way to know whether the form really works.
    $exe = Get-Command yowasp-yosys -ErrorAction SilentlyContinue
    if ($exe) { return @{ Kind = 'PATH'; Command = $exe.Source; Arguments = @() } }

    if ($env:APPDATA) {
        $candidate = Join-Path $env:APPDATA 'Python\Python314\Scripts\yowasp-yosys.exe'
        if (Test-Path $candidate) {
            return @{ Kind = 'pip-scripts'; Command = $candidate; Arguments = @() }
        }
    }

    if (Get-Command python -ErrorAction SilentlyContinue) {
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & python -m yowasp_yosys -V 2>&1 | Out-Null
        $moduleWorks = ($LASTEXITCODE -eq 0)
        $ErrorActionPreference = $previous
        if ($moduleWorks) {
            return @{ Kind = 'module'; Command = 'python'; Arguments = @('-m', 'yowasp_yosys') }
        }
    }
    return $null
}

function Step-Yosys {
    $tcl = 'verify/yosys_check.tcl'
    if (-not (Test-Inputs 'yosys' @($tcl))) { return 'BLOCKED' }
    $runner = Get-YosysRunner
    if ($null -eq $runner) {
        Write-Host 'BLOCKED yosys: not installed'
        return 'BLOCKED'
    }

    if (-not (Test-Path $results)) { New-Item -ItemType Directory -Path $results | Out-Null }
    $logPath = Join-Path $results 'yosys.log'
    # yosys -p takes a command string, not a script path, so the file goes in
    # through yosys's own `script` command.
    $arguments = $runner.Arguments + @('-p', ('script {0}' -f $tcl))
    Write-Host ("yosys runner: {0} ({1})" -f $runner.Kind, $runner.Command)

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $log = (& $runner.Command @arguments 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $ErrorActionPreference = $previous

    # Yosys reports its own wall-clock time in the trailer. Dropping it keeps the log as
    # evidence while letting a rerun produce the same file, so a rebuild is not a diff.
    $log = [regex]::Replace($log, 'time: [0-9.]+s, user: [0-9.]+s, system: [0-9.]+s',
                            'time: <elapsed>')
    $log = [regex]::Replace($log, '(?m)^Time spent:.*$', 'Time spent: <elapsed>')
    Set-Content -Path $logPath -Value $log -Encoding UTF8

    $version = 'unknown'
    foreach ($line in ($log -split "`r?`n")) {
        if ($line -match '^\s*Yosys\s+[0-9]') { $version = $line.Trim(); break }
    }
    Write-Host ("yosys version: {0}" -f $version)
    Write-Host 'yosys log: results/yosys.log'

    if ($code -ne 0) {
        ($log -split "`r?`n" | Select-Object -Last 20) | ForEach-Object { Write-Host $_ }
        Write-Host ("yosys check FAILED (exit {0})" -f $code)
        return 'FAIL'
    }
    Write-Host 'yosys check PASS'
    return 'PASS'
}

function Step-All {
    $stages = @(
        @{ Name = 'lint'; Body = { Step-Lint } },
        @{ Name = 'yosys'; Body = { Step-Yosys } },
        @{ Name = 'model'; Body = { Step-Model } },
        @{ Name = 'demo'; Body = { Step-Demo } },
        @{ Name = 'traces'; Body = { Step-Traces } },
        @{ Name = 'mutation'; Body = { Step-Mutation } },
        @{ Name = 'numbers'; Body = { Step-Numbers } }
    )
    foreach ($stage in $stages) {
        Write-Host ("--- {0}" -f $stage.Name)
        $status = 'FAIL'
        try {
            $produced = @(& $stage.Body)
            if ($produced.Count -gt 0) { $status = [string]$produced[$produced.Count - 1] }
        } catch {
            Write-Host ("{0} error: {1}" -f $stage.Name, $_.Exception.Message)
            $status = 'FAIL'
        }
        if (-not $status) { $status = 'FAIL' }
        Write-Host ("STAGE {0} {1}" -f $stage.Name, $status)
        if ($status -ne 'PASS') { return $status }
    }
    Write-Host ("STAGE all PASS ({0} stages)" -f $stages.Count)
    return 'PASS'
}

$status = 'FAIL'
try {
    Push-Location $root
    switch ($Target) {
        'lint'     { $status = Step-Lint }
        'sim'      { if (-not $Name) { throw 'sim needs a case name, e.g. run.ps1 sim pipeline' }; $status = Step-Sim $Name }
        'model'    { $status = Step-Model }
        'demo'     { $status = Step-Demo }
        'traces'   { $status = Step-Traces }
        'mutation' { $status = Step-Mutation }
        'numbers'  { $status = Step-Numbers }
        'yosys'    { $status = Step-Yosys }
        'all'      { $status = Step-All }
        default    { throw "unknown target '$Target'. Use lint, sim, model, demo, traces, mutation, numbers, yosys or all." }
    }
} finally {
    Pop-Location
}

if ($status -eq 'PASS') { exit 0 }
if ($status -eq 'BLOCKED') { exit 3 }
exit 1