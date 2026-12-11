param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[^-\\/"\x00-\x1F][^\\/"\x00-\x1F]*$')]
    [string] $Distribution,
    [ValidateSet('Preview', 'Launch', 'Compact')]
    [string] $Mode = 'Preview'
)

$ErrorActionPreference = 'Stop'
$wsl = Join-Path $env:SystemRoot 'System32\wsl.exe'
$env:WSL_UTF8 = '1'
# wsl.exe can return -1 even when it prints the complete help.
$helpText = & $wsl --help | Out-String
if ($helpText -notmatch '(?m)^\s*--compact\s*$') {
    throw 'This version of WSL does not advertise wsl --manage --compact.'
}

$entries = @(Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' |
    Where-Object { $_.GetValue('DistributionName') -eq $Distribution })
if ($entries.Count -ne 1 -or $entries[0].GetValue('Version') -ne 2) {
    throw "Expected one registered WSL 2 distribution named '$Distribution'."
}
$entry = $entries[0]
$disk = Join-Path $entry.GetValue('BasePath') $entry.GetValue('VhdFileName', 'ext4.vhdx')
$file = Get-Item -LiteralPath $disk
if ($file.Extension -ne '.vhdx') { throw "Expected a VHDX file: $disk" }
$before = $file.Length
Write-Host ('{0}: {1:N2} GiB  {2}' -f $Distribution, ($before / 1GB), $file.FullName)

if ($Mode -eq 'Preview') {
    Write-Host 'Save your work, then run wsl-compact --apply to stop this distribution and compact it.'
    return
}
if ($Mode -eq 'Launch') {
    # Both the worker script and its working directory must survive WSL stopping.
    $arguments = @('-NoLogo', '-NoProfile', '-NoExit', '-File', ('"{0}"' -f $PSCommandPath),
        '-Distribution', ('"{0}"' -f $Distribution), '-Mode', 'Compact')
    Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList $arguments -WorkingDirectory $env:SystemRoot
    return
}

Write-Host "Compacting $Distribution. Wait for completion here before reopening the distribution."
& $wsl --manage $Distribution --compact
if ($LASTEXITCODE -ne 0) { throw "WSL compaction failed (exit $LASTEXITCODE)." }
$after = (Get-Item -LiteralPath $disk).Length
Write-Host ('Finished. VHDX: {0:N2} -> {1:N2} GiB (reduction {2:N2} GiB).' -f
    ($before / 1GB), ($after / 1GB), (($before - $after) / 1GB))
