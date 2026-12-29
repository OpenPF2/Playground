#requires -Version 7.2
# Read the selection printed by Automation RunTests before it starts executing tests.
# Use the same editor process, suite filter and application settings as the JSON report.
function Get-AutomationSelection([string] $Suite, [string] $ModuleName, [string] $LogPath) {
    $modulePattern = '^(?:\[[^\]]*\])*\s*' + [regex]::Escape($ModuleName) + ' \[File: .+\] \[Loaded: Yes\]\s*$'
    $header = "^Found (\d+) automation tests based on '" + [regex]::Escape($Suite) + "'$"
    $paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $loaded = $false
    $expected = $null
    $reader = [IO.File]::OpenText($LogPath)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -match $modulePattern) { $loaded = $true }
            if ($line -notmatch 'LogAutomationCommandLine: Display: (.*)$') { continue }
            $message = $Matches[1]
            if ($message -cmatch $header) {
                if (!$loaded) { throw "$Suite requires loaded module $ModuleName before discovery." }
                if ($null -ne $expected) { throw "Multiple discovery lists for $Suite." }
                $expected = [int]$Matches[1]
            } elseif ($null -ne $expected -and $message -match '^\s+(.+)$') {
                $name = $Matches[1]
                if (!$name.StartsWith("$Suite.", [StringComparison]::Ordinal)) { throw "Unexpected discovery path: $name" }
                if (!$paths.Add($name)) { throw "Duplicate discovery path: $name" }
            }
        }
    } finally { $reader.Dispose() }
    if (!$expected -or $paths.Count -ne $expected) {
        throw "Missing, empty or incomplete discovery list for $Suite. Found $($paths.Count) paths, expected '$expected'."
    }
    return ,$paths
}

function Assert-AutomationResults([string] $Suite, $Selection, $Report) {
    $remaining = [Collections.Generic.HashSet[string]]::new($Selection, [StringComparer]::Ordinal)
    foreach ($test in $Report.tests) {
        $name = $test.fullTestPath
        if (!$Selection.Contains($name)) { throw "Unexpected test result: $name" }
        if (!$remaining.Remove($name)) { throw "Duplicate test result: $name" }
    }
    if ($remaining.Count) {
        throw "$Suite is missing $($remaining.Count) results. First missing test: $($remaining | Select-Object -First 1)"
    }
    foreach ($test in $Report.tests) {
        if ($test.state -cne 'Success' -or $test.errors -ne 0 -or $test.warnings -ne 0) {
            throw "$($test.fullTestPath) returned $($test.state) with $($test.errors) errors and $($test.warnings) warnings."
        }
    }
    if ($Report.succeeded -ne $Selection.Count -or $Report.failed -ne 0 -or $Report.notRun -ne 0 -or
        $Report.inProcess -ne 0 -or $Report.succeededWithWarnings -ne 0) {
        throw "$Suite report totals disagree with $($Selection.Count) successful test results."
    }
}
