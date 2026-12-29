#requires -Version 7.2
# Exercise the runner's reuse check without building a project.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot '../Test-UnrealCompatibility.ps1'
$ast = [scriptblock]::Create([IO.File]::ReadAllText($runner)).Ast
$guard = $ast.Find({
    param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Assert-SnapshotInputs'
}, $true)
. ([scriptblock]::Create($guard.Extent.Text))

$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$expected = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$inputs = @(
    'Platforms/Windows/Config/WindowsEngine.ini'
    'Plugins/A/Platforms/Windows/Config/WindowsGame.ini'
    'Plugins/A/Plugins/B/Source/Extra.cpp'
    'Plugins/Category/C/Content/Extra.uasset'
    'Plugins/A/Plugins/B/Plugins/C/Config/DefaultGame.ini'
    'Plugins/A/Plugins/B/Platforms/Windows/Source/Extra.cpp'
)
$generated = @(
    'Intermediate/Source/Generated.cpp'
    'Plugins/A/Intermediate/Source/Generated.cpp'
    'Plugins/A/Plugins/B/Saved/Config/Windows/Game.ini'
    'Plugins/A/Binaries/Win64/Module.dll'
)
function Add-FixtureFile([string] $RelativePath) {
    $path = Join-Path $root $RelativePath
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
    [IO.File]::WriteAllText($path, 'fixture')
}

try {
    foreach ($file in $generated) { Add-FixtureFile $file }
    Assert-SnapshotInputs $root $expected
    $missed = @()
    foreach ($file in $inputs) {
        Add-FixtureFile $file
        try {
            Assert-SnapshotInputs $root $expected
            $missed += $file
        } catch {
            if (!$_.Exception.Message.StartsWith("Unexpected input in validation copy: $(Join-Path $root $file).")) { throw }
        }
        [void]$expected.Add($file)
        Assert-SnapshotInputs $root $expected
    }
    if ($missed.Count) { throw "Unexpected inputs accepted: $($missed -join ', ')" }
    Write-Host 'Snapshot input checks passed.'
} finally {
    if (Test-Path -LiteralPath $root) {
        $resolved = (Resolve-Path -LiteralPath $root).ProviderPath
        if ($resolved -ne $root -or (Get-Item -LiteralPath $root).LinkType) { throw "Unexpected fixture path: $resolved" }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
