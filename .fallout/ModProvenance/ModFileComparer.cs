using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Threading.Tasks;
using ModProvenance.Models;

namespace ModProvenance;

public static partial class ModFileComparer
{
    private static readonly HashSet<string> IgnoredDirectoryNames = new(StringComparer.OrdinalIgnoreCase)
    {
        ".git", ".idea", ".vscode"
    };

    private static readonly HashSet<string> IgnoredFileNames = new(StringComparer.OrdinalIgnoreCase)
    {
        ".DS_Store", ".gitattributes", ".gitignore", "Thumbs.db"
    };

    private static readonly HashSet<string> BinaryExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".7z", ".gif", ".ico", ".jpeg", ".jpg", ".kra", ".mp3", ".mp4", ".ods", ".ogg", ".pdf", ".png", ".swg",
        ".ttf", ".wav", ".xcf", ".zip"
    };

    public static async Task<ArchiveFileSet> ReadArchiveFilesAsync(Stream archiveStream)
    {
        var result = new Dictionary<string, string>(StringComparer.Ordinal);
        await using var archive = new ZipArchive(archiveStream, ZipArchiveMode.Read);
        var files = archive.Entries.Where(x => !string.IsNullOrEmpty(x.Name))
            .Select(entry => (Entry: entry, Path: NormalizePath(entry.FullName))).ToArray();
        if (files.Length == 0) throw new InvalidDataException("Empty Mod Portal archive");
        var root = files[0].Path[..(files[0].Path.IndexOf('/') + 1)];
        var skip = files.All(x => x.Path.StartsWith(root, StringComparison.Ordinal)) ? root.Length : 0;
        var buffer = new byte[81920];
        var normalizedBuffer = new byte[buffer.Length + 1];
        using var fileHash = IncrementalHash.CreateHash(HashAlgorithmName.MD5);
        foreach (var (entry, fullPath) in files)
        {
            var path = fullPath[skip..];
            if (IsIgnored(path)) continue;
            await using var stream = await entry.OpenAsync();
            var pendingCarriageReturn = false;
            var read = await stream.ReadAtLeastAsync(buffer, 8000, throwOnEndOfStream: false);
            var isText = !IsExplicitBinary(path) && IsTextContent(buffer, read);
            while (read > 0)
            {
                if (isText && (pendingCarriageReturn || buffer.AsSpan(0, read).Contains((byte)'\r')))
                {
                    var normalizedLength = NormalizeLineEndings(buffer, read, normalizedBuffer,
                        ref pendingCarriageReturn);
                    fileHash.AppendData(normalizedBuffer, 0, normalizedLength);
                }
                else fileHash.AppendData(buffer, 0, read);

                read = await stream.ReadAsync(buffer);
            }

            if (pendingCarriageReturn) fileHash.AppendData("\n"u8);
            if (!result.TryAdd(path, Convert.ToHexStringLower(fileHash.GetHashAndReset())))
                throw new InvalidDataException($"Duplicate Mod Portal archive entry: {path}");
        }

        if (result.Count == 0) throw new InvalidDataException("Mod Portal archive contains no comparable files");
        return new ArchiveFileSet(result);
    }

    private static bool IsIgnored(string relativePath)
    {
        var pathParts = relativePath.Split('/', StringSplitOptions.RemoveEmptyEntries);
        if (pathParts.Length == 0 || IgnoredFileNames.Contains(pathParts[^1])) return pathParts.Length > 0;

        for (var index = 0; index < pathParts.Length - 1; index++)
        {
            if (IgnoredDirectoryNames.Contains(pathParts[index])) return true;
        }

        return false;
    }

    private static bool IsExplicitBinary(string relativePath)
    {
        if (relativePath.EndsWith(".png.bak", StringComparison.OrdinalIgnoreCase) ||
            relativePath.EndsWith(".xcf.bak", StringComparison.OrdinalIgnoreCase)) return true;
        return BinaryExtensions.Contains(Path.GetExtension(relativePath));
    }

    private static bool IsTextContent(byte[] buffer, int length)
    {
        // Match Git's text=auto classification: a NUL in the first 8000 bytes marks binary content.
        var inspectedLength = Math.Min(length, 8000);
        return Array.IndexOf(buffer, (byte)0, 0, inspectedLength) < 0;
    }

    private static int NormalizeLineEndings(byte[] source, int length, byte[] destination,
        ref bool pendingCarriageReturn)
    {
        var output = 0;
        var index = 0;
        if (pendingCarriageReturn)
        {
            destination[output++] = (byte)'\n';
            if (source[0] == '\n') index++;
            pendingCarriageReturn = false;
        }

        for (; index < length; index++)
        {
            if (source[index] == '\r')
            {
                if (index + 1 == length)
                {
                    pendingCarriageReturn = true;
                    continue;
                }

                if (source[index + 1] == '\n') index++;
                destination[output++] = (byte)'\n';
                continue;
            }

            destination[output++] = source[index];
        }

        return output;
    }

    private static string NormalizePath(string path) => path.Replace('\\', '/').TrimStart('/');
}
