using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;

// Shared traversal for the isolated profile and the packager. Never follow links out of a mod.
internal static class ModFiles
{
    private static IEnumerable<string> Files(string directory, bool profileRoot = false)
    {
        var root = new DirectoryInfo(directory);
        if ((root.Attributes & FileAttributes.ReparsePoint) != 0)
            throw new IOException($"Linked mod source refused: {root.FullName}");
        foreach (var entry in root.EnumerateFileSystemInfos())
        {
            if (profileRoot && entry.Name is ("mod-list.json" or "mod-settings.dat" or "mod-settings.json")) continue;
            if ((entry.Attributes & FileAttributes.ReparsePoint) != 0)
                throw new IOException($"Linked mod member refused: {entry.FullName}");
            if (entry is DirectoryInfo)
            {
                foreach (var file in Files(entry.FullName)) yield return file;
            }
            else if (!profileRoot || entry.Extension.Equals(".zip", StringComparison.OrdinalIgnoreCase))
                yield return entry.FullName;
        }
    }

    public static void CopyToProfile(string source, string destination)
    {
        var directories = new HashSet<string>(StringComparer.Ordinal);
        foreach (var file in Files(source, profileRoot: true))
        {
            var target = Path.Combine(destination, Path.GetRelativePath(source, file));
            var parent = Path.GetDirectoryName(target)!;
            if (directories.Add(parent)) Directory.CreateDirectory(parent);
            File.Copy(file, target);
        }
    }

    // The caller owns a fresh staging directory and rolls back the entire set on any failure.
    public static void Zip(string target, string source)
    {
        var parent = Directory.GetParent(Path.TrimEndingDirectorySeparator(Path.GetFullPath(source)))!.FullName;
        using var archive = ZipFile.Open(target, ZipArchiveMode.Create);
        var added = false;
        foreach (var file in Files(source))
        {
            var relative = Path.GetRelativePath(parent, file).Replace('\\', '/');
            archive.CreateEntryFromFile(file, relative, CompressionLevel.Optimal);
            added = true;
        }
        if (!added) throw new InvalidDataException($"Empty mod directory: {source}");
    }
}
