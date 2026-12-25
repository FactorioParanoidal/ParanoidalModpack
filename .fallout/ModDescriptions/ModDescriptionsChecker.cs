using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json;

namespace ModDescriptions;

// Physical inventory, not the user's enablement settings or a list derived from the catalogue.
internal static class ModDescriptionsChecker
{
    public static HashSet<string> Check(string root, bool requireComplete = false)
    {
        var names = Inventory(Path.Combine(root, "mods"));
        using var catalog = JsonDocument.Parse(File.ReadAllText(Path.Combine(root, "mods-metadata", "!descriptions.json")));
        var described = new HashSet<string>(StringComparer.Ordinal);
        var failures = new List<string>();
        foreach (var item in catalog.RootElement.EnumerateObject())
        {
            if (!described.Add(item.Name)) failures.Add($"{item.Name}: duplicate description");
            if (!names.Contains(item.Name)) failures.Add($"{item.Name}: mod does not exist in mods/");
            if (item.Value.ValueKind != JsonValueKind.String || string.IsNullOrWhiteSpace(item.Value.GetString()))
                failures.Add($"{item.Name}: description must be a non-empty string");
        }
        if (requireComplete)
            foreach (var absent in names.Except(described).Order(StringComparer.Ordinal))
                failures.Add($"{absent}: missing description");
        if (failures.Count != 0)
            throw new InvalidDataException("Mod descriptions check failed:\n- " + string.Join("\n- ", failures));
        return names;
    }

    // The portal checker works on folders only. A ZIP or a disabled folder must never
    // look like a removed mod to a maintenance run that can delete declarations.
    public static void RequireFullFolderSet(HashSet<string> inventory, IEnumerable<string> folders)
    {
        if (!inventory.SetEquals(folders))
            throw new InvalidDataException("Incomplete folder set; refusing provenance maintenance. Use a clean folder-only checkout.");
    }

    public static HashSet<string> Inventory(string directory)
    {
        var names = new HashSet<string>(StringComparer.Ordinal);
        void Add(string json, string source)
        {
            try
            {
                using var info = JsonDocument.Parse(json.TrimStart('\uFEFF'));
                if (info.RootElement.ValueKind != JsonValueKind.Object || !info.RootElement.TryGetProperty("name", out var key) ||
                    key.ValueKind != JsonValueKind.String || string.IsNullOrWhiteSpace(key.GetString()))
                    throw new InvalidDataException($"Missing mod name in {source}");
                var name = key.GetString()!;
                if (!names.Add(name)) throw new InvalidDataException($"Duplicate mod name '{name}' in {source}");
            }
            catch (JsonException ex) { throw new InvalidDataException($"Invalid info.json in {source}", ex); }
        }

        foreach (var entry in new DirectoryInfo(directory).EnumerateFileSystemInfos())
        {
            var path = entry.FullName;
            if ((entry.Attributes & FileAttributes.ReparsePoint) != 0)
                throw new IOException($"Linked mod source refused: {path}");
            if (entry is DirectoryInfo)
            {
                var info = Path.Combine(path, "info.json");
                if (File.Exists(info)) Add(File.ReadAllText(info), info);
                continue;
            }
            if (!entry.Extension.Equals(".zip", StringComparison.OrdinalIgnoreCase)) continue;
            using var archive = ZipFile.OpenRead(path);
            var entries = archive.Entries.Where(x => x.FullName.EndsWith("/info.json", StringComparison.Ordinal) &&
                x.FullName.Count(c => c == '/') == 1).Take(2).ToArray();
            if (entries.Length != 1) throw new InvalidDataException($"Expected one mod root in {path}");
            using var reader = new StreamReader(entries[0].Open());
            Add(reader.ReadToEnd(), path);
        }
        if (names.Count == 0) throw new InvalidDataException("No mods found in " + directory);
        return names;
    }
}
