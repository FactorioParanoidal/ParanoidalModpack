using System;
using System.Collections.Generic;
using System.Linq;

namespace ModProvenance.Models;

public sealed record ArchiveFileSet(IReadOnlyDictionary<string, string> Files)
{
    // Only differences are reported. Do not materialise and sort a union of unchanged files.
    public IReadOnlyList<FileChange> Compare(IReadOnlyDictionary<string, string> current)
    {
        var changes = new List<FileChange>();
        foreach (var (path, hash) in Files)
        {
            if (!current.TryGetValue(path, out var actual)) changes.Add(new(path, ChangeKind.Removed));
            else if (actual != hash) changes.Add(new(path, ChangeKind.Changed));
        }
        foreach (var path in current.Keys)
            if (!Files.ContainsKey(path)) changes.Add(new(path, ChangeKind.Added));
        return changes.OrderBy(change => change.Path, StringComparer.Ordinal).ToArray();
    }
}
