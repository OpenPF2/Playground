#requires -Version 7.2
# Run the Network stage with stand-in processes and real logs, without starting Unreal.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot '../Test-UnrealCompatibility.ps1'
$ast = [scriptblock]::Create([IO.File]::ReadAllText($runner)).Ast
$functions = 'Read-RuntimeLog', 'Assert-RuntimeLog', 'Wait-LogMatch', 'Stop-OwnedProcess'
foreach ($definition in $ast.FindAll({
    param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -in $functions
}, $true)) {
    . ([scriptblock]::Create($definition.Extent.Text))
}
$switch = $ast.Find({
    param($node)
    $node -is [Management.Automation.Language.SwitchStatementAst] -and $node.Condition.Extent.Text -eq '$phase'
}, $true)
$network = $switch.Clauses | Where-Object { $_.Item1.Value -eq 'Network' }
$run = [scriptblock]::Create($network.Item2.Extent.Text.Trim('{}'))

# Evaluate the runner's assignments without running its preflight or starting Unreal.
foreach ($variable in '$map', '$worldStartedPattern') {
    $assignment = $ast.EndBlock.Statements | Where-Object {
        $_ -is [Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq $variable
    }
    . ([scriptblock]::Create($assignment.Extent.Text))
}
$startup = 'LogWorld: Bringing World /Game/OpenPF2Playground/Maps/Lvl_SoulCave_PF2.Lvl_SoulCave_PF2 up for play (max tick rate 120)'
if ($startup -notmatch $worldStartedPattern) { throw 'Soul Cave startup was not recognized' }
if ($startup.Replace('Lvl_SoulCave_PF2', 'OtherMap') -match $worldStartedPattern) { throw 'Accepted a different map' }

$editor = $project = 'fixture'
$editorFlags = @()
$logs = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($logs) | Out-Null

function Start-OwnedProcess($Executable, $Arguments) {
    $role = if ($Arguments -contains '-server') { 'Server' } else { 'Client' }
    $log = Join-Path $logs "Network-$role.log"
    Set-Content -LiteralPath $log -Value "IpNetDriver listening on port $port`n$startup`nWelcomed by server`nJoin succeeded"
    $command = if ($role -eq $exiting) { "exit $code" } else { 'Start-Sleep -Seconds 30' }
    $process = Start-Process -FilePath "$PSHOME/pwsh.exe" -ArgumentList "-NoProfile -Command $command" -WindowStyle Hidden -PassThru
    $children[$role] = [Diagnostics.Process]::GetProcessById($process.Id)
    return $process
}

# Simulate the end of the observation period deterministically.
function Start-Sleep([int] $Seconds) {
    if ($Seconds -ne 5) { throw 'Unexpected observation interval' }
    if ($exiting -and !$children[$exiting].WaitForExit(10000)) { throw 'Fixture exit timed out' }
    if ($errorRole) { Add-Content -LiteralPath "$logs/Network-$errorRole.log" -Value 'NetworkFailure' }
}

function Test-Observation($exiting = '', $code = 0, $errorRole = '') {
    $children = @{}
    $phaseResult = @{}
    $failure = $null
    try {
        try { & $run } catch { $failure = $_.Exception.Message }
        if ($children.Count -ne 2) { throw "Expected both processes. $failure" }
        foreach ($child in $children.Values) {
            if (!$child.HasExited) { throw 'Network cleanup left a process running' }
        }
        if ($exiting) {
            if ($failure -ne "Network $exiting exited unexpectedly with code $code.") { throw "Unexpected result for $exiting exit $code. $failure" }
        } elseif ($errorRole) {
            if ($failure -notlike '*Runtime errors*NetworkFailure*') { throw "Missed $errorRole log error. $failure" }
        } elseif ($failure -or !$phaseResult.Port) { throw "Healthy connection failed. $failure" }
        if ($failure -and $phaseResult.ContainsKey('Port')) { throw 'Recorded success after failure' }
    } finally {
        foreach ($child in $children.Values) { Stop-OwnedProcess $child }
    }
}

try {
    Test-Observation
    foreach ($role in 'Server', 'Client') {
        Test-Observation -exiting $role -code 0
        Test-Observation -exiting $role -code 17
        Test-Observation -errorRole $role
    }
    Write-Host 'Seven Network observation and cleanup checks passed.'
} finally {
    foreach ($role in 'Server', 'Client') {
        $log = Join-Path $logs "Network-$role.log"
        if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log }
    }
    [IO.Directory]::Delete($logs)
}
