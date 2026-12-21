using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using FactorioParanoidal.FactorioApi;
using FactorioParanoidal.FactorioApi.DependencyInjection;
using FactorioParanoidal.FactorioApi.ModPortal;
using FactorioParanoidal.FactorioMods.Mods;
using Fallout.Common.IO;
using Microsoft.Extensions.DependencyInjection;
using ModProvenance.Models;
using Serilog;

namespace ModProvenance;

public sealed class ModProvenanceChecker(AbsolutePath rootDirectory, JsonSerializerOptions serializerOptions)
{
    const string ExpectedModsFile = "!expected.json";
    const string ModMetadataFolder = "mods-metadata";
    private readonly AbsolutePath _lockPath = rootDirectory / ModMetadataFolder / ExpectedModsFile;

    public async Task<ModProvenanceReport> CheckAsync(ModProvenanceOptions options,
        IReadOnlyList<FolderFactorioMod> mods)
    {
        var failures = new List<string>();
        var results = new List<ModProvenanceResult>();
        Log.Debug("Loaded {ModCount} folder mods from {ModsDirectory}", mods.Count, rootDirectory / "mods");
        if (mods.Count == 0)
            throw new InvalidOperationException("No folder mods found; refusing to verify or clear provenance");
        if (options.Maintenance && options.Prepare)
            throw new ArgumentException("Prepare and maintenance are separate operations");
        var metadata = LoadModMetadata();
        var expected = LoadExpected();
        Log.Debug("Loaded {MetadataCount} metadata declarations and {ExpectedCount} expected entries from {LockPath}",
            metadata.Count, expected.Mods.Count, _lockPath);
        var modNames = mods.Select(x => x.Info.Name).ToHashSet(StringComparer.Ordinal);
        if (modNames.Count != mods.Count) throw new InvalidDataException("Duplicate folder mod names");
        var obsoleteMetadata = new List<string>();
        var maintenanceChanges = false;
        foreach (var orphanedMetadata in metadata.Values
                     .Where(x => !modNames.Contains(x.Mod))
                     .OrderBy(x => x.Mod, StringComparer.Ordinal))
        {
            const string error = "metadata file exists, but the corresponding mod is missing from the modpack";
            if (options.Maintenance)
            {
                obsoleteMetadata.Add(orphanedMetadata.Mod);
                maintenanceChanges = true;
            }
            else
            {
                Log.Warning("Orphaned metadata found for {Mod}: {Error}", orphanedMetadata.Mod, error);
                results.Add(new ModProvenanceResult(orphanedMetadata.Mod, null, ModProvenanceStatus.MetadataWithoutMod,
                    [], error));
                failures.Add($"{orphanedMetadata.Mod}: {error}");
            }
        }

        var updatedEntries = expected.Mods
            .Where(x => modNames.Contains(x.Name))
            .ToDictionary(x => x.Name, StringComparer.Ordinal);
        var lockMismatchCount = 0;
        var acceptedCount = 0;
        await using var services = CreateFactorioApiServices();

        foreach (var mod in mods)
        {
            var name = mod.Info.Name;
            var version = mod.Info.Version;
            metadata.TryGetValue(name, out var declaration);
            var isLocal = declaration?.Source == "local";
            var expectedEntry = expected.Mods.SingleOrDefault(x => x.Name == name);
            var metadataHash = GetMetadataHash(declaration);
            if (isLocal)
            {
                var localEntryMatches = expectedEntry is not null && expectedEntry.Version == version &&
                                        expectedEntry.ContentHash is null &&
                                        expectedEntry.MetadataHash == metadataHash;
                if (localEntryMatches)
                {
                    Log.Debug("Expected local project entry matched for {Mod} version {Version}", name, version);
                    results.Add(new ModProvenanceResult(name, version, ModProvenanceStatus.ProjectMod, [],
                        ChangeReason: declaration!.ChangeReason));
                    continue;
                }

                lockMismatchCount++;
                if (options.Maintenance)
                {
                    Log.Information("Updating local project entry for {Mod} without a content hash", name);
                    updatedEntries[name] = new ModProvenanceExpectedEntry(name, version, null, metadataHash);
                    acceptedCount++;
                    results.Add(new ModProvenanceResult(name, version, ModProvenanceStatus.ProjectMod, [],
                        ChangeReason: declaration!.ChangeReason));
                }
                else
                {
                    const string error =
                        "local project metadata or version differs from the provenance lock; run maintenance to update it";
                    Log.Warning("{Mod} local project entry mismatch: {Error}", name, error);
                    results.Add(new ModProvenanceResult(name, version, ModProvenanceStatus.ProjectMod, [], error,
                        ChangeReason: declaration!.ChangeReason));
                    failures.Add($"{name}: {error}");
                }

                continue;
            }

            var currentDirectory = AbsolutePath.Create(mod.Directory);
            var currentHash = ModFileComparer.GetDirectoryHash(currentDirectory);
            Log.Debug("Inspecting {Mod} version {Version}: directory hash {ContentHash}", name, version,
                currentHash);

            var requiresMetadataMigration = options.Maintenance && declaration is not null &&
                                            expectedEntry?.MetadataHash is null;
            if (!requiresMetadataMigration && expectedEntry is not null && expectedEntry.Version == version &&
                expectedEntry.ContentHash == currentHash &&
                (expectedEntry.MetadataHash is null || expectedEntry.MetadataHash == metadataHash))
            {
                Log.Debug("Expected entry matched for {Mod}: version {Version}, hash {ContentHash}",
                    name, version, currentHash);
                results.Add(new ModProvenanceResult(name, version, ModProvenanceStatus.Unchanged, [],
                    ChangeReason: declaration?.ChangeReason));

                continue;
            }

            Log.Debug(
                "Expected miss for {Mod}: expected version={ExpectedVersion}, hash={ExpectedHash}; actual version={Version}, hash={CurrentHash}",
                name, expectedEntry?.Version, expectedEntry?.ContentHash ?? "<none>", version, currentHash);
            lockMismatchCount++;

            if (!options.VerifyUpstream)
            {
                const string error =
                    "mod differs from upstream lock; run with --check-mod-portal to verify the current version";
                Log.Warning("{Mod} lock mismatch: {Error}", name, error);
                results.Add(new ModProvenanceResult(name, version, ModProvenanceStatus.LockMismatch, [], error,
                    ChangeReason: declaration?.ChangeReason));
                failures.Add($"{name}: {error}");

                continue;
            }

            var currentFiles = ModFileComparer.ReadDirectoryFiles(currentDirectory);
            Log.Debug("Calculated per-file hashes for {FileCount} files in {Mod} after lock miss",
                currentFiles.Count, name);

            var upstreamResult = await CheckUpstreamAsync(mod, version, currentFiles, currentHash,
                declaration, expectedEntry, metadataHash, options, services.GetRequiredService<IFactorioApi>());
            results.Add(upstreamResult.Result with { ChangeReason = declaration?.ChangeReason });
            if (upstreamResult.IsAccepted)
            {
                acceptedCount++;
                updatedEntries[name] = upstreamResult.ExpectedEntry! with
                {
                    MetadataHash = upstreamResult.Result.Status == ModProvenanceStatus.Modified ? metadataHash : null
                };
            }
            else
                failures.Add($"{name}: {upstreamResult.Result.Error ?? "current files do not match upstream"}");
        }

        foreach (var removed in expected.Mods.Where(x => !modNames.Contains(x.Name)))
        {
            const string error = "mod is present in lock but missing from the current modpack";
            if (options.Maintenance)
            {
                Log.Information("Removing obsolete lock entry for {Mod}", removed.Name);
                results.Add(new ModProvenanceResult(removed.Name, removed.Version, ModProvenanceStatus.Removed, []));
                maintenanceChanges = true;
            }
            else
            {
                results.Add(new ModProvenanceResult(removed.Name, removed.Version, ModProvenanceStatus.Removed, [],
                    error));
                failures.Add($"{removed.Name}: {error}");
                lockMismatchCount++;
            }
        }

        if (options.Maintenance)
        {
            if (lockMismatchCount == acceptedCount && failures.Count == 0)
            {
                if (lockMismatchCount > 0 || maintenanceChanges)
                {
                    await SaveLockAsync(new ModProvenanceExpected(1,
                        updatedEntries.Values.OrderBy(x => x.Name, StringComparer.Ordinal).ToArray()));
                    foreach (var name in obsoleteMetadata)
                    {
                        var metadataPath = rootDirectory / ModMetadataFolder / $"{name}.json";
                        File.Delete(metadataPath);
                        Log.Information("Removed obsolete metadata file {MetadataPath}", metadataPath);
                        results.Add(new ModProvenanceResult(name, null, ModProvenanceStatus.MetadataRemoved, []));
                    }
                    Log.Information("Updated provenance expected file with {UpdateCount} accepted updates",
                        acceptedCount);
                }
                else
                    Log.Information("Provenance lock is already up to date");
            }
            else
                failures.Add("expected update refused: every change must be exact upstream, local, or documented");
        }

        Log.Debug("Provenance check completed: {ResultCount} results, {FailureCount} failures", results.Count,
            failures.Count);
        return new ModProvenanceReport(results, failures);
    }

    private async Task<UpstreamCheckResult> CheckUpstreamAsync(FolderFactorioMod mod, FactorioVersion version,
        IReadOnlyDictionary<string, string> currentFiles, string currentHash,
        ModMetadata? declaration, ModProvenanceExpectedEntry? previousExpected, string? metadataHash,
        ModProvenanceOptions options, IFactorioApi api)
    {
        var name = mod.Info.Name;
        try
        {
            Log.Debug("Requesting Mod Portal file for {Mod}", name);
            await using var archive = await api.DownloadAsync(name, version);
            var upstream = await ModFileComparer.ReadArchiveFilesAsync(archive);
            var changes = ModFileComparer.Compare(currentFiles, upstream.Files);
            Log.Debug("Compared {Mod}: upstream hash {UpstreamHash}, {FileCount} upstream files, {ChangeCount} changes",
                name, upstream.ContentHash, upstream.Files.Count, changes.Count);
            foreach (var change in changes.Take(10))
                Log.Debug("{Mod} file difference: {ChangeKind} {Path}", name, change.Kind, change.Path);
            if (changes.Count > 10)
                Log.Debug("{Mod}: {RemainingChangeCount} additional file differences omitted", name,
                    changes.Count - 10);
            if (changes.Count == 0)
                return new UpstreamCheckResult(
                    new ModProvenanceResult(name, version, ModProvenanceStatus.ExactUpstream, changes),
                    new ModProvenanceExpectedEntry(name, version, currentHash), true);

            if (ValidateDeclaredChange(name, version, declaration, previousExpected, currentHash, metadataHash,
                    out var metadataError))
                return new UpstreamCheckResult(
                    new ModProvenanceResult(name, version, ModProvenanceStatus.Modified, changes),
                    new ModProvenanceExpectedEntry(name, version, currentHash), true);

            var metadataTemplate = declaration is null ? SerializeMetadataTemplate(name, version) : null;
            if (metadataTemplate is not null && options.Prepare)
                CreateMetadataTemplate(name, metadataTemplate);

            return new UpstreamCheckResult(
                new ModProvenanceResult(name, version, ModProvenanceStatus.Modified, changes, metadataError,
                    metadataTemplate),
                null, false);
        }
        catch (ModPortalHttpException exception) when (exception.StatusCode == HttpStatusCode.NotFound)
        {
            var error = declaration is null
                ? "not found on the Mod Portal; add mods-metadata/<mod>.json with source 'local' if this mod is not hosted on the Mod Portal"
                : "not found on the Mod Portal for the current mod name/version";
            Log.Warning("Mod Portal source not found for {Mod} version {Version}: {Error}", name, version, error);
            return new UpstreamCheckResult(
                new ModProvenanceResult(name, version, ModProvenanceStatus.SourceNotFound, [], error), null,
                false);
        }
        catch (UpstreamReleaseNotFoundException exception)
        {
            Log.Warning("Mod Portal release missing for {Mod} version {Version}", name, version);
            return new UpstreamCheckResult(
                new ModProvenanceResult(name, version, ModProvenanceStatus.ReleaseNotFound, [], exception.Message),
                null, false);
        }
        catch (Exception exception) when (exception is HttpRequestException or IOException)
        {
            Log.Warning(exception, "Upstream verification failed for {Mod} version {Version}", name, version);
            return new UpstreamCheckResult(
                new ModProvenanceResult(name, version, ModProvenanceStatus.CheckFailed, [], exception.Message), null,
                false);
        }
        catch (Exception exception)
        {
            Log.Error(exception, "Unexpected provenance verification error for {Mod} version {Version}", name, version);
            return new UpstreamCheckResult(
                new ModProvenanceResult(name, version, ModProvenanceStatus.CheckFailed, [], exception.Message), null,
                false);
        }
    }

    private string SerializeMetadataTemplate(string modName, Version version) =>
        JsonSerializer.Serialize(new
        {
            Mod = modName,
            Source = "portal",
            UpstreamVersion = version,
            ChangeReason = string.Empty
        }, serializerOptions);

    private void CreateMetadataTemplate(string modName, string metadataTemplate)
    {
        var path = rootDirectory / ModMetadataFolder / $"{OutputFiles.ModName(modName)}.json";
        if (File.Exists(path)) return;

        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        using (var stream = new FileStream(path, FileMode.CreateNew, FileAccess.Write))
        using (var writer = new StreamWriter(stream))
            writer.WriteLine(metadataTemplate);
        Log.Information("Created metadata template {MetadataPath}", path);
    }

    private string? GetMetadataHash(ModMetadata? metadata)
    {
        if (metadata is null) return null;
        var json = JsonSerializer.Serialize(metadata, serializerOptions);
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(json))).ToLowerInvariant();
    }

    private static bool ValidateDeclaredChange(string modName, Version version, ModMetadata? declaration,
        ModProvenanceExpectedEntry? previousExpected, string currentHash, string? metadataHash, out string error)
    {
        if (declaration is null || string.IsNullOrWhiteSpace(declaration.ChangeReason))
        {
            error = $"current files differ from the exact Mod Portal release; add a change reason in mods-metadata/{modName}.json";
            return false;
        }

        if (declaration.UpstreamVersion != version)
        {
            error = $"metadata upstreamVersion must be {version}, but is {declaration.UpstreamVersion}";
            return false;
        }

        if (previousExpected is not null && previousExpected.ContentHash != currentHash &&
            previousExpected.MetadataHash == metadataHash)
        {
            error = $"mod changed since its last accepted state, but mods-metadata/{modName}.json was not updated";
            return false;
        }

        error = string.Empty;
        return true;
    }

    private Dictionary<string, ModMetadata> LoadModMetadata()
    {
        var metadataDirectory = rootDirectory / ModMetadataFolder;
        if (!Directory.Exists(metadataDirectory))
        {
            Log.Debug("Metadata directory does not exist: {MetadataDirectory}", metadataDirectory);
            return new Dictionary<string, ModMetadata>(StringComparer.Ordinal);
        }

        var result = new Dictionary<string, ModMetadata>(StringComparer.Ordinal);
        foreach (var path in Directory.EnumerateFiles(metadataDirectory, "*.json", SearchOption.TopDirectoryOnly)
                      .Where(x => !Path.GetFileName(x).StartsWith('!')))
        {
            ModMetadata metadata;
            try
            {
                metadata = JsonSerializer.Deserialize<ModMetadata>(File.ReadAllText(path), serializerOptions)
                           ?? throw new JsonException("Metadata must be a JSON object.");
            }
            catch (JsonException exception)
            {
                throw new Exception($"Could not deserialize metadata file '{path}': {exception}", exception);
            }
            ValidateMetadata(metadata, path);
            if (!string.Equals(Path.GetFileNameWithoutExtension(path), metadata.Mod, StringComparison.Ordinal))
                throw new InvalidOperationException(
                    $"Metadata file name must match mod name: expected {metadata.Mod}.json, got {Path.GetFileName(path)}.");
            if (!result.TryAdd(metadata.Mod, metadata))
                throw new InvalidOperationException($"Duplicate metadata for mod {metadata.Mod}.");
        }

        Log.Debug("Loaded metadata declarations: {MetadataCount}", result.Count);
        return result;
    }

    private static void ValidateMetadata(ModMetadata metadata, string path)
    {
        if (metadata.Source == "portal") return;
        if (metadata.Source != "local")
            throw new InvalidDataException($"Unsupported metadata source '{metadata.Source}' in {path}; expected portal or local");
        if (string.IsNullOrWhiteSpace(metadata.ChangeReason))
            throw new InvalidOperationException($"Local mod metadata {path} must explain why the mod is local.");
        if (metadata.Original is null)
            return;
        if (string.IsNullOrWhiteSpace(metadata.Original.Name))
            throw new InvalidOperationException($"Local mod metadata {path} must specify the original mod name.");
        if (metadata.Original.Authors.Count == 0 || metadata.Original.Authors.Any(string.IsNullOrWhiteSpace))
            throw new InvalidOperationException($"Local mod metadata {path} must specify original authors.");
        if (string.IsNullOrWhiteSpace(metadata.Original.Portal.Name) ||
            string.IsNullOrWhiteSpace(metadata.Original.Portal.Url))
            throw new InvalidOperationException(
                $"Original in {path} must specify its Mod Portal name and URL.");
    }

    private ModProvenanceExpected LoadExpected()
    {
        if (!File.Exists(_lockPath))
        {
            Log.Debug("Provenance expected file does not exist: {ExpectedPath}", _lockPath);
            return new ModProvenanceExpected(1, []);
        }

        var expected =
            JsonSerializer.Deserialize<ModProvenanceExpected>(File.ReadAllText(_lockPath), serializerOptions)
            ?? throw new JsonException($"Could not deserialize {_lockPath}.");
        if (expected.SchemaVersion != 1)
            throw new InvalidOperationException(
                $"Unsupported mod provenance expected version {expected.SchemaVersion}.");
        Log.Debug("Loaded provenance expected file {ExpectedPath}: schema {SchemaVersion}, {EntryCount} entries",
            _lockPath, expected.SchemaVersion, expected.Mods.Count);
        return expected;
    }

    private async Task SaveLockAsync(ModProvenanceExpected provenanceExpected)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(_lockPath)!);
        await OutputFiles.ReplaceFileAsync(_lockPath, async stream =>
        {
            await JsonSerializer.SerializeAsync(stream, provenanceExpected, serializerOptions);
            stream.WriteByte((byte)'\n');
        });
        Log.Debug("Saved provenance lock {LockPath}: {EntryCount} entries", _lockPath, provenanceExpected.Mods.Count);
    }

    private static ServiceProvider CreateFactorioApiServices()
    {
        var services = new ServiceCollection();
        services.AddFactorioModPortal().UseRe146ModDownloader();
        return services.BuildServiceProvider();
    }

}
