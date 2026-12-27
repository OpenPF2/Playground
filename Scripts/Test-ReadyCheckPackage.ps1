#requires -Version 7.2
<#
.SYNOPSIS
Cook and run the readiness sample in a fresh project with Core only, then add Optional and repeat.
.DESCRIPTION
Only the sample, project settings, plugins and source are copied. Loose staging makes package membership inspectable.
Each invocation keeps its projects, logs and staged game in a new directory under Saved\ReadyPackages.
#>
param([string] $Engine = "$env:ProgramFiles\Epic Games\UE_5.3\Engine")

$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
$output = Join-Path $source "Saved\ReadyPackages\$([Guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory $output | Out-Null
Write-Host "Packaging evidence in $output"

function Copy-SampleInput([string] $RelativePath) {
	$destination = Join-Path $projectRoot $RelativePath
	[IO.Directory]::CreateDirectory((Split-Path $destination)) | Out-Null
	Copy-Item -LiteralPath (Join-Path $source $RelativePath) -Destination $destination -Recurse
}

function Test-StagedReadiness([string] $Profile) {
	$stage = Join-Path $projectRoot 'Saved\StagedBuilds\Windows\OpenPF2Playground'
	$assets = @(Get-ChildItem $stage -File -Recurse -Filter '*.uasset' | ForEach-Object {
		[IO.Path]::GetRelativePath($stage, $_.FullName).Replace('\', '/')
	} | Sort-Object)
	$assets | Set-Content "$output\$Profile-assets.txt"
	if ($assets -notcontains 'Content/OpenPF2Playground/ReadyCheck/GA_SignalReady.uasset') {
		throw 'Missing readiness Blueprint in the staged game.'
	}
	if (!($assets -match '/OpenPF2/Core/')) { throw 'Missing Core assets.' }
	$optional = @($assets -match '/OpenPF2/Optional/')
	if (($Profile -eq 'WithOptional') -ne ($optional.Count -gt 0)) {
		throw "Unexpected Optional package count of $($optional.Count) for $Profile."
	}

	$log = "$output\$Profile-runtime.log"
	$start = [Diagnostics.ProcessStartInfo]::new("$stage\Binaries\Win64\OpenPF2Playground.exe")
	$start.UseShellExecute = $false
	$start.CreateNoWindow = $true
	$start.WorkingDirectory = Split-Path $start.FileName
	foreach ($argument in @('-NullRHI', '-nosound', '-nosplash', '-unattended', '-benchmark', '-FPS=30',
		'-seconds=10', "-abslog=$log", "-userdir=$output\$Profile-User", '-LogCmds=LogStreaming VeryVerbose')) {
		$start.ArgumentList.Add($argument)
	}
	$game = [Diagnostics.Process]::Start($start)
	try {
		if (!$game.WaitForExit(180000)) {
			$game.Kill($true)
			throw "$Profile timed out."
		}
		if ($game.ExitCode) { throw "$Profile failed with exit code $($game.ExitCode)." }
	}
	finally { $game.Dispose() }

	$lines = Get-Content $log
	if (!($lines -match 'LogExit: Exiting') -or ($lines -match 'Error:|Fatal error|/OpenPF2/Optional/')) {
		throw "Abnormal shutdown, error or Optional asset access. Inspect $log."
	}
	$events = @($lines -match 'ReadyCheck (Request|Commit|Received) Player=')
	if (($events.Count -ne 3) -or (($events -join ' ') -notmatch 'Request Player=(\d+)\b.*Commit Player=\1\b.*Received Player=\1\b')) {
		throw "Expected one request, commit and result for the same player. Inspect $log."
	}
	Write-Host "$Profile passed with $($assets.Count) project assets, including $($optional.Count) Optional."
}

# Keep build paths below UE 5.3's Windows path length limit.
$drive = 88..68 | ForEach-Object { "$([char]$_):" } | Where-Object { !(Test-Path "$_\") } | Select-Object -First 1
if (!$drive) { throw 'No free drive for the package check.' }
subst.exe $drive $output
if ($LASTEXITCODE) { throw "Cannot map $output to $drive." }

try {
	$projectRoot = "$drive\Project"
	$project = "$projectRoot\OpenPF2Playground.uproject"
	foreach ($inputPath in @('OpenPF2Playground.uproject', 'Source', 'Config', 'Content\OpenPF2Playground\ReadyCheck',
		'Plugins\OpenPF2\OpenPF2.uplugin', 'Plugins\OpenPF2\Source', 'Plugins\OpenPF2\Config',
		'Plugins\OpenPF2\Resources', 'Plugins\OpenPF2\Content\OpenPF2\Core',
		'Plugins\EnhancedAutomationSpecs\EnhancedAutomationSpecs.uplugin', 'Plugins\EnhancedAutomationSpecs\Source')) {
		Copy-SampleInput $inputPath
	}

	$settings = "$projectRoot\Config\DefaultEngine.ini"
	(Get-Content $settings) -replace '^(EditorStartupMap|GameDefaultMap)=.*', '$1=/Engine/Maps/Entry' `
		-replace '^GlobalDefaultGameMode=.*', 'GlobalDefaultGameMode=/Script/OpenPF2Playground.ReadyCheckGameMode' |
		Set-Content $settings
	$gameIni = "$projectRoot\Config\DefaultGame.ini"
	# The full Playground scans attack cues. This sample deliberately uses no attack content in either profile.
	(Get-Content $gameIni) -replace '/OpenPF2/OpenPF2/Optional/Abilities/Attacks', '/OpenPF2/OpenPF2/Core' |
		Set-Content $gameIni

	foreach ($target in 'OpenPF2PlaygroundEditor', 'OpenPF2Playground') {
		& "$Engine\Build\BatchFiles\Build.bat" $target Win64 Development "-Project=$project" -WaitMutex -NoHotReloadFromIDE
		if ($LASTEXITCODE) { throw "Build failed for $target." }
	}

	foreach ($profile in 'CoreOnly', 'WithOptional') {
		if ($profile -eq 'WithOptional') {
			Copy-SampleInput 'Plugins\OpenPF2\Content\OpenPF2\Optional'
			Add-Content $gameIni @'

[/Script/UnrealEd.ProjectPackagingSettings]
+DirectoriesToAlwaysCook=(Path="/OpenPF2/OpenPF2/Optional")
'@
		}
		& "$Engine\Build\BatchFiles\RunUAT.bat" -WaitForUATMutex BuildCookRun "-project=$project" -nop4 `
			-platform=Win64 -clientconfig=Development '-map=/Engine/Maps/Entry' -nocompileeditor -cook -stage `
			-unattended -utf8output *> "$output\$profile-cook.log"
		if ($LASTEXITCODE) { throw "$profile cook or stage failed. Inspect $output\$profile-cook.log." }
		Test-StagedReadiness $profile
	}
}
finally {
	subst.exe $drive /D
}
