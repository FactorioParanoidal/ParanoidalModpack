using System;
using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using FactorioParanoidal.FactorioMods;
using FactorioParanoidal.FactorioMods.ModLists;
using FactorioParanoidal.FactorioMods.Mods;
using FactorioParanoidal.ModSettingsDat;
using Fallout.Common;
using Fallout.Common.Git;
using ModDescriptions;
using Serilog;
using JsonSerializer = System.Text.Json.JsonSerializer;

[SuppressMessage("ReSharper", "AllUnderscoreLocalParameterName")]
partial class Build : FalloutBuild
{
    public static int Main() => Execute<Build>(x => x.PrintInfo);

    [GitRepository] GitRepository GitRepo = null!;

    Target PrintInfo => _ => _
        .Executes(() =>
        {
            Log.Information("Root directory: {RootDirectory}", RootDirectory);
            Log.Information("Branch: {BranchName}", GitRepo.Branch);
            Log.Information("Commit: {CommitHash}", GitRepo.Commit);
        });

    Target ConvertModSettingsToJson => _ => _
        .Executes(async () =>
        {
            var modSettingsDatPath = RootDirectory / "mods" / "mod-settings.dat";
            var modSettingsJsonPath = RootDirectory / "mods" / "mod-settings.json";
            if (!File.Exists(modSettingsDatPath))
            {
                throw new FileNotFoundException($"File {modSettingsDatPath} not found. Ensure that this file exists",
                    modSettingsDatPath);
            }

            Log.Information("Starting reading {Path}", modSettingsDatPath);
            await using var datFileStream = File.OpenRead(modSettingsDatPath);
            var modSettings = ModSettingsConverter.Deserialize(datFileStream);
            Log.Information("{Path} successfully parsed", modSettingsDatPath);

            Log.Information("Opening {Path} file to write JSON", modSettingsJsonPath);
            await OutputFiles.ReplaceFileAsync(modSettingsJsonPath,
                stream => JsonSerializer.SerializeAsync(stream, modSettings, SerializerOptions));
            Log.Information("{Path} successfully written", modSettingsJsonPath);
        });

    Target ConvertModSettingsFromJson => _ => _
        .Executes(async () =>
        {
            var modSettingsDatPath = RootDirectory / "mods" / "mod-settings.dat";
            var modSettingsJsonPath = RootDirectory / "mods" / "mod-settings.json";
            if (!File.Exists(modSettingsJsonPath))
            {
                throw new FileNotFoundException($"File {modSettingsJsonPath} not found. Ensure that this file exists",
                    modSettingsJsonPath);
            }

            Log.Information("Starting reading {Path}", modSettingsJsonPath);
            await using var jsonFileStream = File.OpenRead(modSettingsJsonPath);
            var modSettings = await JsonSerializer.DeserializeAsync<ModSettings>(jsonFileStream, SerializerOptions)
                              ?? throw new InvalidDataException("Mod settings JSON cannot be null");
            Log.Information("{Path} successfully parsed", modSettingsJsonPath);

            Log.Information("Writing binary settings to {Path}", modSettingsDatPath);
            await OutputFiles.ReplaceFileAsync(modSettingsDatPath, stream =>
            {
                ModSettingsConverter.Serialize(modSettings, stream);
                return Task.CompletedTask;
            });
            Log.Information("{Path} successfully written", modSettingsDatPath);
        });

    Target ZipMods => _ => _
        .Executes(async () =>
        {
            var targetDirectory = RootDirectory / "zipped-mods";
            var modsDirectory = RootDirectory / "mods";
            Log.Information("Discovering mods in {ModsDirectory}", modsDirectory);
            var modpack = await FactorioModpack.LoadFromDirectory(modsDirectory);
            var archives = modpack.Mods.OfType<FolderFactorioMod>().ToDictionary(
                mod => $"{OutputFiles.ModName(mod.Info.Name)}_{mod.Info.Version}.zip", StringComparer.OrdinalIgnoreCase);
            if (archives.Count == 0) throw new InvalidOperationException("No folder mods to package");
            Log.Information("Zipping {Count} mods to {TargetDirectory}", archives.Count, targetDirectory);
            OutputFiles.BuildDirectory(targetDirectory, staging =>
            {
                Parallel.ForEach(archives, archive =>
                    ModFiles.Zip(Path.Combine(staging, archive.Key), archive.Value.Directory));
            });
        });

    Target CheckModDescriptions => _ => _
        .Description("Checks the complete inventory against the description catalogue without a portal request")
        .Executes(() =>
        {
            var mods = ModDescriptionsChecker.Check(RootDirectory, requireComplete: true);
            Log.Information("Verified descriptions for {Count} mods", mods.Count);
        });

    Target PrepareHeadless => _ => _
        .Unlisted()
        .Executes((Func<Task>)(() => RunFactorioAsync(withMods: false)));

    Target EnsureLaunchability => _ => _
        .Description("Checks headless Factorio, then verifies InGame, owned UDP and the loaded mod set")
        .Executes((Func<Task>)(() => RunFactorioAsync(withMods: true)));

    private async Task RunFactorioAsync(bool withMods)
    {
        var mods = RootDirectory / "mods";
        var core = await FolderFactorioMod.LoadFromDirectory(mods / "zzzparanoidal");
        var engine = core.GetBaseGameRequiredVersion().ToString(3);
        var cache = RootDirectory / "factorio_headless";
        if (!withMods)
        {
            await FactorioLauncher.PrepareAsync(cache, engine);
            return;
        }

        // Reject a contradictory profile before a download or a subprocess.
        var ci = Environment.GetEnvironmentVariable("GITHUB_ACTIONS") == "true";
        var names = ci ? ModDescriptionsChecker.Check(RootDirectory, requireComplete: true)
            : ModDescriptionsChecker.Inventory(mods);
        var branch = Environment.GetEnvironmentVariable("GITHUB_HEAD_REF");
        if (string.IsNullOrEmpty(branch)) branch = Environment.GetEnvironmentVariable("GITHUB_REF_NAME");
        var spaceAge = SmokeEvidence.ExpectSpaceAge(branch, names);
        var disabled = core.Info.Dependencies?.Where(d => d.IsIncompatible)
            .Select(d => new FactorioModListItem { Name = d.Name, Enabled = false }).ToArray() ?? [];
        var forbidsSpaceAge = disabled.Any(x => x.Name == "space-age");
        if (spaceAge == forbidsSpaceAge)
            throw new InvalidDataException("Space Age branch target conflicts with zzzparanoidal dependencies");
        var list = JsonSerializer.Serialize(new FactorioModList { Mods = disabled });
        Log.Information("Expecting {Count} packaged mods, Space Age: {SpaceAge}", names.Count, spaceAge);
        var cachedSmoke = ci && Environment.GetEnvironmentVariable("FACTORIO_CI_VALIDATED_CACHE") == "true";
        var location = await FactorioLauncher.PrepareAsync(cache, engine, cachedSmoke);
        await FactorioLauncher.RunAsync(location, engine,
            new FactorioLauncher.Modpack(mods, list, names, spaceAge, core.Info.Version.ToString()));
    }

    Target NormalizeModFolderNames => _ => _
        .Executes(async () =>
        {
            var modsDirectory = RootDirectory / "mods";
            var modpack = await FactorioModpack.LoadFromDirectory(modsDirectory);
            foreach (var factorioMod in modpack.Mods.OfType<FolderFactorioMod>())
            {
                var directoryName = Path.GetFileName(factorioMod.Directory);
                if (directoryName != factorioMod.Info.Name)
                {
                    var destination = modsDirectory / OutputFiles.ModName(factorioMod.Info.Name);
                    Log.Information("Moving {OldPath} to {NewPath}", factorioMod.Directory, destination);
                    Directory.Move(factorioMod.Directory, destination);
                }
            }
        });
}