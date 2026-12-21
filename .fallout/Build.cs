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
using Fallout.Common.IO;
using Serilog;
using JsonSerializer = System.Text.Json.JsonSerializer;

[SuppressMessage("ReSharper", "AllUnderscoreLocalParameterName")]
partial class Build : FalloutBuild
{
    /// Support plugins are available for:
    ///   - JetBrains ReSharper        https://nuke.build/resharper
    ///   - JetBrains Rider            https://nuke.build/rider
    ///   - Microsoft VisualStudio     https://nuke.build/visualstudio
    ///   - Microsoft VSCode           https://nuke.build/vscode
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
                {
                    var zipPath = AbsolutePath.Create(Path.Combine(staging, archive.Key));
                    Zip(zipPath, archive.Value.Directory);
                });
            });
        });

    Target PrepareHeadless => _ => _
        .Unlisted()
        .Executes(async () =>
        {
            if (!OperatingSystem.IsLinux())
            {
                throw new PlatformNotSupportedException("This launchability check needs Linux");
            }

            var paranoidalMod = await FolderFactorioMod.LoadFromDirectory(RootDirectory / "mods" / "zzzparanoidal");
            var requiredFactorioVersion = paranoidalMod.GetBaseGameRequiredVersion();

            await FactorioLauncher.DownloadFactorioIfRequired(RootDirectory / "factorio_headless",
                requiredFactorioVersion, "headless", "linux64");

            Log.Information("Factorio {RequiredVersion} vanilla smoke passed", requiredFactorioVersion);
        });

    Target EnsureLaunchability => _ => _
        .Unlisted()
        .DependsOn(PrepareHeadless)
        .Executes(async () =>
        {
            var paranoidalMod = await FolderFactorioMod.LoadFromDirectory(RootDirectory / "mods" / "zzzparanoidal");
            var requiredFactorioVersion = paranoidalMod.GetBaseGameRequiredVersion();
            var factorioServerLocation = RootDirectory / "factorio_headless" / requiredFactorioVersion.ToString(3);

            var disabledMods = paranoidalMod.Info.Dependencies?
                .Where(dependency => dependency.IsIncompatible)
                .Select(dependency => new FactorioModListItem { Name = dependency.Name, Enabled = false })
                .ToArray() ?? [];
            var factorioModList = new FactorioModList { Mods = disabledMods };
            var modListContent = JsonSerializer.Serialize(factorioModList);
            Log.Information("Generating mod-list.json that exclude unsupported mods {UnsupportedMods}",
                disabledMods.Select(m => m.Name));
            Log.Information("Testing PARANOIDAL launchability in a private stand");
            if (!await FactorioLauncher.EnsureFactorioServerCanLaunch(factorioServerLocation, RootDirectory / "mods", modListContent))
            {
                throw new Exception("Factorio launchability check failed. Check log for details.");
            }
        });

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