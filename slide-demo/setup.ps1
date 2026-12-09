[CmdletBinding()]
param(
    # Install missing prerequisites automatically, then verify.
    [switch]$Install,
    # After setup succeeds, run every slide experiment.
    [switch]$Run
)

# Exit codes: 0 ready (and demo passed when -Run), 3 a prerequisite is missing
# and -Install was not given, 1 an install, check or demo failed.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$iverilogDir = 'C:\iverilog\bin'

# Windows PowerShell 5.1 does not always negotiate TLS 1.2 for Invoke-WebRequest.
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {
    # Older runtimes may not expose Tls12; the download will report its own error.
}

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "== $Message" -ForegroundColor Cyan
}

function Write-Ok([string]$Message) {
    Write-Host "OK   $Message" -ForegroundColor Green
}

function Write-Bad([string]$Message) {
    Write-Host "MISS $Message" -ForegroundColor Yellow
}

function Update-ProcessPath {
    # Pick up PATH changes made by an installer without requiring a new shell.
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @($env:Path, $machine, $user, $iverilogDir) |
        Where-Object { $_ } |
        ForEach-Object { $_.Split(';') } |
        Where-Object { $_ } |
        Select-Object -Unique
    $env:Path = ($parts -join ';')
}

function Find-Python {
    $local = $env:LOCALAPPDATA
    $candidates = @(
        @{ Exe = 'python'; Prefix = @() },
        @{ Exe = 'py'; Prefix = @('-3') }
    )
    if ($local) {
        $candidates += @{ Exe = (Join-Path $local 'Programs\Python\Python314\python.exe'); Prefix = @() }
        $candidates += @{ Exe = (Join-Path $local 'Programs\Python\Python312\python.exe'); Prefix = @() }
    }
    foreach ($candidate in $candidates) {
        if (-not $candidate.Exe) { continue }
        $command = Get-Command $candidate.Exe -ErrorAction SilentlyContinue
        if (-not $command) { continue }
        $arguments = @($candidate.Prefix) + @(
            '-c', 'import sys; print(sys.version_info[0] * 100 + sys.version_info[1])'
        )
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $output = & $command.Source @arguments 2>$null
        $code = $LASTEXITCODE
        $ErrorActionPreference = $previous
        $version = ($output | Select-Object -First 1)
        if ($code -ne 0 -or "$version".Trim() -notmatch '^\d+$') { continue }
        $numeric = [int]"$version".Trim()
        if ($numeric -lt 310) { continue }
        $display = '{0}.{1}' -f [math]::Floor($numeric / 100), ($numeric % 100)
        return @{ Exe = $command.Source; Prefix = @($candidate.Prefix); Version = $display }
    }
    return $null
}

function Find-Tool([string]$Name) {
    $command = Get-Command $Name -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $fallback = Join-Path $iverilogDir ($Name + '.exe')
    if (Test-Path $fallback) { return $fallback }
    return $null
}

function Install-Python {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Host "winget is not available. Install Python 3.10+ from https://www.python.org/downloads/ and enable 'Add python.exe to PATH'."
        return $false
    }
    Write-Host "Installing Python 3.14 with winget..."
    & winget install --id Python.Python.3.14 --exact --source winget `
        --accept-package-agreements --accept-source-agreements `
        --disable-interactivity --silent
    if ($LASTEXITCODE -ne 0) {
        Write-Host "winget failed with exit $LASTEXITCODE. Install Python manually from https://www.python.org/downloads/."
        return $false
    }
    Update-ProcessPath
    return $true
}

function Install-Icarus {
    $installer = Join-Path $env:TEMP 'iverilog-v14-x64-setup.exe'
    $url = 'https://bleyer.org/icarus/iverilog-v14-20260804-x64_setup.exe'
    Write-Host "Downloading Icarus Verilog 14.0..."
    try {
        Invoke-WebRequest -Uri $url -OutFile $installer -UseBasicParsing
    } catch {
        Write-Host "Download failed: $($_.Exception.Message)"
        Write-Host "Install Icarus Verilog manually from https://bleyer.org/icarus/."
        return $false
    }
    Write-Host "Running the silent installer (Windows may ask for administrator approval)..."
    try {
        $process = Start-Process -FilePath $installer -Wait -PassThru -ArgumentList @(
            '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-'
        )
    } catch {
        Write-Host "Installer could not start: $($_.Exception.Message)"
        Write-Host "Install Icarus Verilog manually from https://bleyer.org/icarus/."
        return $false
    }
    if ($process.ExitCode -ne 0) {
        Write-Host "Installer exited $($process.ExitCode). Install Icarus Verilog manually from https://bleyer.org/icarus/."
        return $false
    }
    Update-ProcessPath
    if (Test-Path (Join-Path $iverilogDir 'iverilog.exe')) {
        Persist-IcarusPath
    }
    return $true
}

function Persist-IcarusPath {
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $entries = @($user -split ';' | Where-Object { $_ })
    if ($entries -notcontains $iverilogDir) {
        [Environment]::SetEnvironmentVariable('Path', (($entries + $iverilogDir) -join ';'), 'User')
        Write-Host "Added $iverilogDir to the user PATH. Open a new terminal to see it there."
    }
}

Push-Location $root
try {
    Write-Step 'Checking Python 3.10+'
    Update-ProcessPath
    $python = Find-Python
    if (-not $python) {
        Write-Bad 'Python 3.10+'
        if (-not $Install) {
            Write-Host 'Run this script with -Install, or install Python from https://www.python.org/downloads/.'
            exit 3
        }
        if (-not (Install-Python)) { exit 1 }
        $python = Find-Python
    }
    if (-not $python) {
        Write-Host 'Python is still not resolvable after installation. Open a new terminal and rerun this script.'
        exit 1
    }
    Write-Ok "Python $($python.Version) at $($python.Exe) $($python.Prefix -join ' ')"

    Write-Step 'Checking Icarus Verilog (iverilog and vvp)'
    $iverilog = Find-Tool 'iverilog'
    $vvp = Find-Tool 'vvp'
    if (-not $iverilog -or -not $vvp) {
        Write-Bad 'Icarus Verilog'
        if (-not $Install) {
            Write-Host 'Run this script with -Install, or install Icarus Verilog from https://bleyer.org/icarus/ and add C:\iverilog\bin to PATH.'
            exit 3
        }
        if (-not (Install-Icarus)) { exit 1 }
        $iverilog = Find-Tool 'iverilog'
        $vvp = Find-Tool 'vvp'
    }
    if (-not $iverilog -or -not $vvp) {
        Write-Host 'Icarus is still not resolvable after installation. Open a new terminal and rerun this script.'
        exit 1
    }
    Write-Ok "iverilog at $iverilog"
    Write-Ok "vvp at $vvp"

    Write-Step 'Running the readiness check'
    & $python.Exe @($python.Prefix) @('-X', 'utf8', (Join-Path $root 'run.py'), 'doctor')
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'Readiness check failed.'
        exit 1
    }

    if ($Run) {
        Write-Step 'Running every slide experiment'
        & $python.Exe @($python.Prefix) @('-X', 'utf8', (Join-Path $root 'run.py'), 'all')
        if ($LASTEXITCODE -ne 0) {
            Write-Host 'The experiment run failed.'
            exit 1
        }
        Write-Step 'Setup and demo complete'
        Write-Host "Report: $(Join-Path $root 'results\slide_report.md')"
    } else {
        Write-Step 'Setup complete'
        Write-Host 'Run the full demo with:'
        Write-Host '  powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1'
        Write-Host 'Or rerun this script with -Run.'
    }
    exit 0
} finally {
    Pop-Location
}
