#requires -Version 7.2
# Run with pwsh -File Scripts/Tests/Test-AutomationResults.ps1. No editor or project copy required.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../AutomationResults.ps1"

function Assert-Rejected([string] $Reason, [scriptblock] $Check) {
    try { & $Check }
    catch {
        if ($_.Exception.Message -like $Reason) { return }
        throw
    }
    throw "Expected validation to reject: $Reason"
}

$log = [IO.Path]::GetTempFileName()
try {
    $module = '[2026.12.29][  1]    ExampleTests [File: ExampleTests.dll] [Loaded: Yes]'
    $prefix = '[2026.12.29][  2]LogAutomationCommandLine: Display: '
    $header = "${prefix}Found 2 automation tests based on 'Example'"
    $one = "$prefix`tExample.One"
    $two = "$prefix`tExample.Two with spaces"
    $discover = { Get-AutomationSelection Example ExampleTests $log }

    Set-Content -LiteralPath $log -Value @($module, $header, $one, $two)
    $selected = & $discover
    $first = @{ fullTestPath='Example.One'; state='Success'; warnings=0; errors=0 }
    $second = @{ fullTestPath='Example.Two with spaces'; state='Success'; warnings=0; errors=0 }
    $report = @{ succeeded=2; failed=0; notRun=0; inProcess=0; succeededWithWarnings=0; tests=@($second, $first) }
    $check = { Assert-AutomationResults Example $selected $report }
    & $check

    $report.tests = @($first)
    Assert-Rejected '*missing*Example.Two*' $check
    $report.tests = @($first, $first)
    Assert-Rejected 'Duplicate test result*' $check
    $report.tests = @($first, $second)
    $second.fullTestPath = 'Example.one'
    Assert-Rejected 'Unexpected test result*' $check
    $second.fullTestPath = 'Example.Two with spaces'
    foreach ($state in 'NotRun','InProcess','Fail','Skipped') {
        $second.state = $state
        Assert-Rejected "*returned $state *" $check
    }
    $second.state = 'Success'
    $second.warnings = 1
    Assert-Rejected '*1 warnings*' $check
    $second.warnings = 0
    $report.succeeded = 1
    Assert-Rejected '*totals disagree*' $check

    Set-Content -LiteralPath $log -Value @($module.Replace('Yes','No'), $header, $one, $two)
    Assert-Rejected '*requires loaded module*' $discover
    Set-Content -LiteralPath $log -Value @($module, $header, $one, $one)
    Assert-Rejected 'Duplicate discovery*' $discover
    Set-Content -LiteralPath $log -Value @($module, $header, $one)
    Assert-Rejected '*incomplete discovery*' $discover
    Set-Content -LiteralPath $log -Value @($module, $header.Replace('2 automation','0 automation'))
    Assert-Rejected '*empty*' $discover
    Write-Host 'Automation discovery and result checks passed.'
} finally {
    Remove-Item -LiteralPath $log
}
