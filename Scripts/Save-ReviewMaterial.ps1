#requires -Version 7.2
<#
.SYNOPSIS
Save a file or self-contained study without replacing existing review material.
#>
param(
    [Parameter(Mandatory)] [ValidatePattern('^[\w-]+$')] [string] $Project,
    [Parameter(Mandatory)] [string] $Path,
    [ValidateRange(1, 10000000000)] [long] $LimitBytes = 10000000000
)

$ErrorActionPreference = 'Stop'
$root = Join-Path $HOME 'ReviewMaterial'
$source = Get-Item -LiteralPath $Path -Force
$projectRoot = Join-Path $root $Project
$target = Join-Path $projectRoot $source.Name
if ($source.PSProvider.Name -ne 'FileSystem' -or $source.LinkType -or
    $root.StartsWith($source.FullName.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) -or
    $root -eq $source.FullName) { throw 'Select a regular file or a self-contained study folder.' }

function Get-ReviewSize([string] $Directory) {
    $bytes = 0L
    foreach ($item in Get-ChildItem -LiteralPath $Directory -Force -Recurse) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Review material cannot include links: $($item.FullName)"
        }
        if (!$item.PSIsContainer) { $bytes += $item.Length }
    }
    return $bytes
}

# Serialize the size check and publication across projects.
$mutex = [Threading.Mutex]::new($false, 'Local\ReviewMaterialWriter')
$held = $false
try {
    try { $held = $mutex.WaitOne(30000) }
    catch [Threading.AbandonedMutexException] { $held = $true }
    if (!$held) { throw 'Another review file is being saved. Retry shortly.' }
    if (Test-Path -LiteralPath $target) {
        if (!$source.PSIsContainer -and (Test-Path -LiteralPath $target -PathType Leaf) -and
            (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $source.FullName).Hash) {
            return $target
        }
        throw "Already saved. Choose a distinct name to keep both: $target"
    }
    if ([IO.Directory]::CreateDirectory($root).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Review root cannot be a link: $root"
    }
    $used = Get-ReviewSize $root
    $incoming = if ($source.PSIsContainer) { Get-ReviewSize $source.FullName } else { $source.Length }
    if ($used + $incoming -gt $LimitBytes) {
        throw "Shared review limit reached ($used + $incoming > $LimitBytes bytes). Ask before exceeding it or deleting saved material."
    }
    [IO.Directory]::CreateDirectory($projectRoot) | Out-Null
    $temp = Join-Path $projectRoot ('.partial-' + [Guid]::NewGuid().ToString('N'))
    try {
        Copy-Item -LiteralPath $source.FullName -Destination $temp -Recurse -Force
        if ((Get-ReviewSize $root) -gt $LimitBytes) { throw 'Review material changed during copy and exceeds the shared limit.' }
        if ($source.PSIsContainer) { [IO.Directory]::Move($temp, $target) }
        else { [IO.File]::Move($temp, $target) }
    } finally {
        if (Test-Path -LiteralPath $temp) {
            $resolved = (Resolve-Path -LiteralPath $temp).ProviderPath
            if ($resolved -ne $temp -or (Split-Path $resolved) -ne $projectRoot) { throw "Unexpected temporary path: $resolved" }
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
    return $target
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
