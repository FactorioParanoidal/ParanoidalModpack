using System;
using System.Collections.Generic;
using System.IO;
using Fallout.Common.IO;

namespace ModProvenance;

// Keep the lock format and on-disk hashes owned by Fallout. Archive comparison needs no SDK packages.
public static partial class ModFileComparer
{
    public static string GetDirectoryHash(AbsolutePath directory) =>
        directory.GetDirectoryHash(path => !IsIgnored(NormalizePath(Path.GetRelativePath(directory, path))));

    public static IReadOnlyDictionary<string, string> ReadDirectoryFiles(AbsolutePath directory)
    {
        var files = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var path in Directory.EnumerateFiles(directory, "*", SearchOption.AllDirectories))
        {
            var relative = NormalizePath(Path.GetRelativePath(directory, path));
            if (!IsIgnored(relative)) files.Add(relative, AbsolutePath.Create(path).GetFileHash());
        }
        return files;
    }
}
