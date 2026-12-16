# Windows Tier 0 equivalent of `make verify`: dependency-graph check,
# contract checks, npm tests, and deno edge-function tests when deno is available.
# No iOS tooling runs on Windows; see `make verify-ios` on a Mac.
#
# Usage: powershell -File scripts/verify.ps1 [-SkipNpm] [-SkipDeno]
[CmdletBinding()]
param(
    [switch]$SkipNpm,
    [switch]$SkipDeno
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Find-Python {
    # Windows may have only the Microsoft Store alias stubs for python;
    # accept the first launcher that actually answers --version.
    foreach ($candidate in @('python', 'py', 'python3')) {
        $command = Get-Command $candidate -ErrorAction SilentlyContinue
        if (-not $command) { continue }
        $output = & $candidate --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $output) { return $candidate }
    }
    return $null
}

function Invoke-Checked {
    param(
        [Parameter(Mandatory)] [string]$Label,
        [Parameter(Mandatory)] [string]$File,
        [Parameter(Mandatory)] [string[]]$Arguments
    )
    Write-Host "==> $Label"
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed with exit code $LASTEXITCODE"
    }
}

$python = Find-Python
if (-not $python) {
    throw 'No working Python launcher found (tried python, py, python3). Install Python 3 and retry.'
}

Invoke-Checked 'dependency graph check' $python @('tools/verify_graph.py', '--check')
Invoke-Checked 'contract checks' $python @('tools/check_contracts.py')

if (-not $SkipNpm) {
    $npm = if (Get-Command npm.cmd -ErrorAction SilentlyContinue) { 'npm.cmd' } else { 'npm' }
    Invoke-Checked 'npm test' $npm @('test')
} else {
    Write-Host '==> skipping npm test (-SkipNpm)'
}

if (-not $SkipDeno) {
    if (Get-Command deno -ErrorAction SilentlyContinue) {
        Invoke-Checked 'deno edge tests' 'deno' @('test', '--allow-env', 'supabase/functions/')
    } else {
        Write-Host '==> deno not found; skipping edge tests'
    }
} else {
    Write-Host '==> skipping deno edge tests (-SkipDeno)'
}

Write-Host 'Tier 0 verify passed.'
