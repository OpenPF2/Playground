# Unreal Engine compatibility

OpenPF2, Playground, and EnhancedUnrealSpecs have passed the Win64 matrix below. The project association is 5.3, which is also the asset-authoring baseline. Invoke another installed engine explicitly when building or testing that version.

## Compatibility results before native tag migration

Validation completed on 2026-12-29 UTC using the same source and asset fingerprint, `87FF673D21AD3A14B3C0708AB4A0A04D5758192DBE36BAC5EFD50785253B08B1`.

| Engine patch | MSVC selected | Windows SDK | Offscreen RHI | Blueprint warnings | All six stages |
| --- | --- | --- | --- | --- | --- |
| 5.3.2 | 14.36.32548 | 10.0.26100.0 | D3D11, SM5 | 0 | Passed |
| 5.4.4 | 14.38.33145 | 10.0.26100.0 | D3D12 | 0 | Passed |
| 5.5.4 | 14.38.33145 | 10.0.22621.0 | D3D12 | 0 | Passed |
| 5.6.1 | 14.38.33145 | 10.0.22621.0 | D3D12 | 0 | Passed |
| 5.7.4 | 14.44.35228 | 10.0.22621.0 | D3D12 | 2 | Passed |
| 5.8.4 | 14.44.35228 | 10.0.22621.0 | D3D12 | 2 | Passed |

Every row passed Development Editor and Game builds, all 1,887 OpenPF2 and 71 EnhancedUnrealSpecs cases, compilation of 257 Blueprints, Soul Cave cooking and packaging, delayed offscreen rendering with normal shutdown, and a loopback server/client connection. There were zero C++, C#, or linker warnings, zero failed or skipped tests, and zero Blueprint errors or load failures. The automated smoke check required a screenshot from each run. This table predates the native tag changes.

The installed MSVC directories are `14.36.32532`, `14.38.33130`, and `14.44.35207`; the table records the actual toolchain versions reported by UBT. The local result table (`results.md` in the output directory) links each engine's logs, test reports, screenshot, and package. Full warnings and toolchain paths are retained in each `result.json`.

### Rendering scope

UE 5.3.2's D3D12 `-RenderOffscreen` path emits a handled `SwapChain4.GetReference()` ensure during viewport initialization in this installed engine. Its validated offscreen run uses the project's supported D3D11 SM5 backend through `-d3d11`. UE 5.4.4 through 5.8.4 use D3D12. The runner keeps runtime error and ensure checks enabled; it does not count the failing D3D12 offscreen probe as a pass.

This matrix validates the listed backends and patch releases on Win64. It does not establish support for UE 5.3.2 D3D12 offscreen rendering or other untested graphics backends.

## Validated source revisions

The compatibility matrix above used OpenPF2 `27c081b85bde91ca6007c9178a1065ea84f4d3f2` and EnhancedUnrealSpecs `9c64a341e50385bab1e00a24f31208dfc84743b2`. Each engine ran in sequence using the same project inputs. Generated outputs were cleaned between runs.

The earlier 2026-10-19 matrix used OpenPF2 `c63f159` and EnhancedUnrealSpecs `a5a2677`. It covered UE 5.8.3 and 1,886 OpenPF2 tests.

## Target rules

Both the Editor and Game targets select named settings through UnrealBuildTool's engine-version preprocessor symbols.

| Engine | Build settings | Include order |
| --- | --- | --- |
| 5.3 | `BuildSettingsVersion.V4` | `EngineIncludeOrderVersion.Unreal5_3` |
| 5.4 | `BuildSettingsVersion.V5` | `EngineIncludeOrderVersion.Unreal5_4` |
| 5.5 | `BuildSettingsVersion.V5` | `EngineIncludeOrderVersion.Unreal5_5` |
| 5.6 | `BuildSettingsVersion.V5` | `EngineIncludeOrderVersion.Unreal5_6` |
| 5.7 | `BuildSettingsVersion.V6` | `EngineIncludeOrderVersion.Unreal5_7` |
| 5.8 | `BuildSettingsVersion.V7` | `EngineIncludeOrderVersion.Unreal5_8` |

The targets reject versions outside this range. Modules inherit the selected target include order. Changes to the supported range require an explicit rules update and validation.

## Source and asset contracts

- Use `Misc/EngineVersionComparison.h` and `UE_VERSION_OLDER_THAN` for C++ API boundaries. Keep reflected layouts and Blueprint interfaces consistent across engines.
- UE 5.4 introduced the array shrinking enum and reflected-map iterator accessor used by OpenPF2. UE 5.3 uses their older equivalents.
- UE 5.5 introduced the ability asset-tag accessors, dynamic ability-spec tag accessor, replication/PIE accessors, and scoped automation flags used here.
- On UE 5.8, the ability system component destructor detaches its active-effect container owner before base destruction. During the October 2026 validation, UE 5.8.3 logged that owner's full path while deleting pending effects, after its outer actor could already have been purged. Detaching the dying owner prevents a shutdown access violation and leaves pending-effect cleanup enabled.
- `AddDefaultAbilityTag` composes a new tag container without modifying its input. Ability constructors assign that result through the API available in their engine.
- The spec declaration macros retain their invocation syntax. Use `EnhancedAutomationApplicationContextMask` for a context mask that compiles on every supported engine.
- Author and save shared assets in UE 5.3. The validation runner marks its copied assets read-only and runs Blueprint compilation without resaving source packages.
- The mapped-abilities widget handles an empty selected character during startup or possession changes. It unbinds the previous component, subscribes only to a valid new component, and retains empty-slot placeholders. This correction was saved with UE 5.3.2.
- The additional-party-member spawn tries to adjust its location and always retains required party members. The previous inherited collision policy rejected Twin Blast on the UE 5.5 server and left a dying actor to receive ownership and ability initialization. This correction was also saved with UE 5.3.2. Failed required-party spawns fail the runtime checks.

## Run the matrix

### Native gameplay tag migration

For a new migration, first merge the plugin’s gameplay tag redirects into the project settings before opening older content. Use `Scripts/Migrate-NativeGameplayTags.ps1 -Mode Resave` with the UE 5.3 editor built from the current source. It loads every tracked Playground and OpenPF2 asset, validates the plugin's legacy-name redirects, refreshes and compiles every Blueprint, and saves Blueprints and other packages containing tags. The report compares canonical tag values before and after Blueprint reconstruction and refuses to save a package that loses values or retains invalid tags.

After a successful resave, remove the copied redirects from Playground's `Config/DefaultGameplayTags.ini` and run the script with `-Mode Audit`. This starts a fresh editor process, requires zero active redirects, loads the same complete manifest, and compares the serialized values with the resave baseline. Keep the plugin's redirect map for consuming projects that still have older assets. Reports and logs are under `Saved/TagMigration-20261025`.

The migration was validated on 2026-10-26 with OpenPF2 `a8776f7` and EnhancedUnrealSpecs `9c64a34`. The rename PR pins Plugin #79 (`48f9a15`) for `PF2RenameGameplayTags`. The earlier migration run loaded all 7,802 tracked packages, refreshed and saved all 259 Blueprints, and saved 262 packages in total. The fresh redirect-free audit matched 6,011 serialized tag-value entries with zero invalid tags, legacy references, or comparison failures. Empty output-pin defaults that Blueprint reconstruction regenerates and Unreal discards on reload are excluded from the comparison; nonempty input and output defaults remain checked. Integration probes confirmed that missing nonempty input or output values fail the audit.

Playground now has zero gameplay-tag redirects. OpenPF2 retains 723 redirects for older consuming projects. Ordinary framework tags use `PF2.*`; gameplay cues and trigger categories retain `GameplayCue.PF2.*` and `TriggerTagCategory.PF2.*`. The migration completes this existing naming scheme, including singular `PF2.CurrencyUnit.Coin.*`.

The manifest includes all tracked `.uasset` and `.umap` files in both repositories, including third-party content and maps with embedded Blueprints. Missing packages, Git LFS pointers, legacy references, invalid tags, compilation errors, and changed baseline values fail the migration. Add new assets before creating the baseline so they enter the tracked manifest.

The earlier migration matrix passed on UE 5.3.2 through 5.8.4 with 1,890 OpenPF2 and 71 EnhancedUnrealSpecs tests per engine (fingerprint `F5DE705FBA27CA7DEAFDC052D5CAD7811B1604E64DEA9D058B49BCA90153BD77`).

### Compatibility matrix

Install PowerShell 7.2 or later, Git with Git LFS, the selected Unreal engines, Visual Studio C++ tools, and Windows SDKs accepted by those engines. Initialize both submodules and materialize their Git LFS assets before running. The runner discovers installed tools and records the compiler and SDK selected by UnrealBuildTool. It regenerates each target's build graph and recompiles the small Playground entry source so reused copies do not retain stale source lists and otherwise up-to-date builds still report their toolchains. It requires room for the selected materialized project copies plus at least 30 GiB of build/cook headroom.

SDK preflight checks the engine's allowed and software-version bounds before preparing its copy. UE 5.3 predates `Windows_SDK.json`; its explicit bounds match `MicrosoftPlatformSDK.Versions.cs`, including the 10.0.18362.0 software minimum. Newer engines use their installed JSON policy.

Avoid concurrent Unreal builds outside the runner. Installed engines share the user's marketplace build-rules cache, and an unrelated build can hold that file open while another engine tries to regenerate it.

From the project directory in PowerShell:

```powershell
# Full validation for all six engine versions.
& .\Scripts\Test-UnrealCompatibility.ps1

# Find compiler failures before cooking.
& .\Scripts\Test-UnrealCompatibility.ps1 -Phases Build

# Verify prerequisites and prepare copies without repeating acceptance stages.
& .\Scripts\Test-UnrealCompatibility.ps1 -Phases @()

# Run a subset, or resume selected checks after fixing a failure.
& .\Scripts\Test-UnrealCompatibility.ps1 -EngineVersions '5.3','5.8' -Phases Tests,Blueprints,Package,Smoke,Network
```

The default engine root is `C:\Program Files\Epic Games`; `-EngineRoot` overrides it. `-OutputRoot` defaults to `$HOME/OpenPF2-Playground-Compatibility`. Use a subdirectory there or a dedicated `$HOME/OpenPF2-Playground-<name>` directory for a separate run. A temporary unused drive alias keeps generated paths short enough for UE 5.3 and is removed on normal completion or an exception.

The runner copies materialized tracked files from Playground, OpenPF2, and EnhancedUnrealSpecs. It hashes build inputs, verifies new copies, and reuses previously verified read-only assets only while their hashes and metadata still match. Copied C++ files are also read-only so Unreal's adaptive unity heuristic treats them as clean sources. The isolated copies have no Git metadata; leaving every C++ file writable would mark every file as modified and exclude them all from unity builds. The runner still updates the Playground entry source timestamp to verify toolchain selection. It rejects unexpected source, content, or default configuration files in reused copies. Each engine has separate project, intermediate, binary, configuration, cook, package, and report directories. Commit new source files before running so they are included in the snapshot.

## Acceptance and evidence

An engine passes only when all stages pass for the same source fingerprint, full engine version, changelist and editor module build ID. Without a build ID, the runner starts fresh. Each stage writes to a new log directory. Only warnings from the latest attempt of each retained stage appear in the summary. The six stages are

1. Development Editor and Game builds, including the applicable OpenPF2 modules.
2. At least 1,890 passing OpenPF2 tests and 71 passing EnhancedUnrealSpecs tests, with zero failed, unrun, or warning results.
3. Blueprint compilation with zero compilation errors or packages that fail to load.
4. A complete Soul Cave cook, stage, package, and archive using that engine.
5. Packaged map startup, an offscreen screenshot after 300 gameplay ticks, and a normal zero-code shutdown of that same rendered process. Benchmark mode advances at 30 simulated frames per second and exits after 30 simulated seconds. The screenshot's render-delay setting alone does not advance gameplay.
6. A client joins a loopback editor server and loads the replicated Soul Cave map. Both processes must still be running after the five-second observation period, with no runtime errors in either log.

Earlier Network passes did not check whether both processes stayed alive. To verify an existing compatible build, rerun `-Phases Network` with the same engine and output directory. Runs that omit Network can still show the earlier result.

`<OutputRoot>/results.md` summarizes the matrix. Each engine's `result.json`, `Logs`, `Reports`, `Packages`, and `Runtime` directories contain its evidence. A repeated Build stage invalidates dependent stage results; a repeated Package stage invalidates its Smoke result. Compiler and engine warnings remain visible in the result file.

Rendered screenshots need visual inspection, and these smoke checks do not replace an interactive gameplay test. Other platforms and untested patch releases require their own validation.

## Warning categories

The runner preserves warning text in each engine's `result.json`. Warnings observed during validation include:

- Legacy Paragon assets reference missing retarget rigs and invalid animation-test-map build data. The developer test AI controller references the removed `PawnActionsComponent` class.
- The developer-only `GE_BonusToPerceptionRolls` effect references the stale `PerceptionModifier` attribute.
- `GetIdForLogs` in two interfaces produces a Python exposure-name collision.
- Newer Blueprint compilers warn that the instant `GE_InitializeEncounterPoints` and `GE_ResetEncounterPoints_Instant` effects cannot stack.
- Older gameplay-tag configuration files stage without explicit allow/deny entries. Newer engines deprecate the existing `MatchSubstring` core redirects.
- Editor networking can report unsupported camera visualization components, a null particle notify, and navigation-data regeneration. These warnings do not prevent the loopback connection.
- Installed-engine/editor warnings include missing AudioWidgets resources, editor data-storage widget and menu registration, trace-server availability, a timed-out HTTP connectivity probe, and a shader-worker job-object completion-port warning. UE 5.5 also reports capitalization differences when resolving the temporary drive alias to its physical path.

These remaining warnings did not fail the documented acceptance stages. No warning has been hidden through compiler switches or test exclusions. Consult the per-engine logs for exact messages and affected packages.
