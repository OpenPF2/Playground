#requires -Version 7.2
<#
.SYNOPSIS
Run the readiness Blueprint in separate editor processes with a dedicated server and then a listen host.
.DESCRIPTION
Build the Development Editor target first. Gauntlet manages participant startup, verification and teardown.
#>
param(
	[string] $Engine = "$env:ProgramFiles\Epic Games\UE_5.3\Engine",
	[ValidateRange(1024, 65534)]
	[int] $Port = 17871
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$uat = Join-Path $Engine 'Binaries\DotNET\AutomationTool'
$runtime = Get-Content "$uat\AutomationTool.runtimeconfig.json" -Raw | ConvertFrom-Json
$previous = @{}
$settings = @{
	OpenPF2AutomationTool = $uat
	OpenPF2AutomationFramework = $runtime.runtimeOptions.tfm
	DOTNET_MULTILEVEL_LOOKUP = '0'
}

$mapped = $false
try {
	# Gauntlet in 5.3 passes an unquoted project filename to the editor.
	if ($root.Contains(' ')) {
		$drive = 88..68 | ForEach-Object { "$([char]$_):" } | Where-Object { !(Test-Path "$_\") } | Select-Object -First 1
		if (!$drive) { throw 'No free drive for the project path.' }
		subst.exe $drive $root
		if ($LASTEXITCODE) { throw "Cannot map $root to $drive." }
		$mapped = $true
		$root = $drive
	}

	foreach ($key in $settings.Keys) {
		$previous[$key] = [Environment]::GetEnvironmentVariable($key)
		[Environment]::SetEnvironmentVariable($key, $settings[$key])
	}

	$project = "$root\OpenPF2Playground.uproject"
	foreach ($mode in 'Dedicated', 'Listen') {
		$options = @("-ReadyPort=$Port")
		if ($mode -eq 'Listen') { $options = @('-ReadyListen', "-ReadyPort=$($Port + 1)") }

		& "$Engine\Build\BatchFiles\RunUAT.bat" "-ScriptsForProject=$project" "-ScriptDir=$root\Scripts\Gauntlet" `
			-WaitForUATMutex RunUnreal "-project=$project" -build=editor -platform=Win64 '-test=OpenPF2.ReadyCheck' `
			"-TempDir=$root\Saved\ReadyGauntlet\$mode" @options
		if ($LASTEXITCODE) { throw "Gauntlet failed for $mode with exit code $LASTEXITCODE." }
	}
}
finally {
	foreach ($key in $previous.Keys) {
		[Environment]::SetEnvironmentVariable($key, $previous[$key])
	}
	if ($mapped) { subst.exe $drive /D }
}
