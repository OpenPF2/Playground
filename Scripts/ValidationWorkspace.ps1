#requires -Version 7.2
# A lease is held exclusively for the lifetime of each disposable workspace.
function Get-ValidationRoot {
    $parent = [IO.Path]::GetFullPath("$PSScriptRoot\..\Intermediate\OpenPF2Validation")
    foreach ($item in @((Split-Path $parent), $parent)) {
        if ((Test-Path -LiteralPath $item) -and ([IO.File]::GetAttributes($item) -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to use a linked validation directory: $item"
        }
    }
    return $parent
}

function Remove-ValidationWorkspace([string] $Directory) {
    $parent = Get-ValidationRoot
    $path = (Resolve-Path -LiteralPath $Directory -ErrorAction Stop).ProviderPath
    if ([IO.Path]::GetDirectoryName($path) -ne $parent -or
        [IO.Path]::GetFileName($path) -notmatch '^[0-9a-f]{32}$') {
        throw "Unexpected validation directory: $path"
    }
    if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to clean through a link: $path"
    }
    Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
}

function Clear-InterruptedValidation {
    $parent = Get-ValidationRoot
    if (!(Test-Path -LiteralPath $parent)) { return }
    foreach ($marker in Get-ChildItem -LiteralPath $parent -Filter '*.lease' -File) {
        if ($marker.BaseName -notmatch '^[0-9a-f]{32}$' -or $marker.LinkType) { continue }
        try { $lease = $marker.Open('Open', 'ReadWrite', 'None') }
        catch [IO.IOException] { continue } # Another invocation is still running.
        try {
            $path = Join-Path $parent $marker.BaseName
            if (Test-Path -LiteralPath $path) {
                # A terminated shell may have left an Unreal process using the short path.
                $aliases = @(& "$env:SystemRoot\System32\subst.exe" | Where-Object {
                    $_.EndsWith("=> $path", [StringComparison]::OrdinalIgnoreCase)
                } | ForEach-Object { $_.Substring(0, 2) })
                if ($LASTEXITCODE) { throw 'Could not check validation drive aliases.' }
                $commands = @(Get-CimInstance Win32_Process -ErrorAction Stop | ForEach-Object { $_.CommandLine })
                foreach ($prefix in @($path) + $aliases) {
                    if ($commands -match [regex]::Escape("$prefix\")) {
                        throw "A process still uses interrupted validation workspace $path."
                    }
                }
                foreach ($alias in $aliases) {
                    & "$env:SystemRoot\System32\subst.exe" $alias /d
                    if ($LASTEXITCODE) { throw "Cannot release $alias for $path." }
                }
                Remove-ValidationWorkspace $path
            }
        } finally { $lease.Dispose() }
        Remove-Item -LiteralPath $marker.FullName
    }
}

function Invoke-ValidationWorkspace([scriptblock] $Action) {
    $parent = Get-ValidationRoot
    [IO.Directory]::CreateDirectory($parent) | Out-Null
    $path = Join-Path $parent ([Guid]::NewGuid().ToString('N'))
    $lease = [IO.File]::Open("$path.lease", 'CreateNew', 'Write', 'None')
    $mapped = $false
    try {
        New-Item -ItemType Directory -Path $path -ErrorAction Stop | Out-Null
        # Keep UE 5.3 build paths below its Windows path length limit.
        $occupied = [IO.Directory]::GetLogicalDrives()
        $drive = 90..68 | ForEach-Object { "$([char]$_):" } |
            Where-Object { "$_\" -notin $occupied } | Select-Object -First 1
        if (!$drive) { throw 'No free drive for validation.' }
        & "$env:SystemRoot\System32\subst.exe" $drive $path
        if ($LASTEXITCODE) { throw "Cannot map $path to $drive." }
        $mapped = $true
        & $Action $path $drive
    } finally {
        try {
            if ($mapped) {
                & "$env:SystemRoot\System32\subst.exe" $drive /d
                if ($LASTEXITCODE) { throw "Cannot release $drive for $path." }
            }
            if (Test-Path -LiteralPath $path) { Remove-ValidationWorkspace $path }
        } finally { $lease.Dispose() }
        Remove-Item -LiteralPath "$path.lease"
    }
}
