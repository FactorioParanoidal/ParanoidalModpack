using System;
using System.IO;
using System.Threading.Tasks;

// Stage on the destination filesystem. A failed producer must not truncate the last good output.
internal static class OutputFiles
{
    public static async Task ReplaceFileAsync(string destination, Func<Stream, Task> write)
    {
        var temporary = destination + ".tmp-" + Guid.NewGuid().ToString("N");
        var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None);
        try
        {
            await using (stream)
                await write(stream);
            File.Move(temporary, destination, overwrite: true);
        }
        finally
        {
            File.Delete(temporary);
        }
    }

    public static void BuildDirectory(string destination, Action<string> build)
    {
        var staging = destination + ".tmp-" + Guid.NewGuid().ToString("N");
        var backup = destination + ".previous-" + Guid.NewGuid().ToString("N");
        Directory.CreateDirectory(staging);
        try
        {
            build(staging);
            if (!Directory.Exists(destination))
            {
                Directory.Move(staging, destination);
                return;
            }

            // Only replace an output directory, never a link or a directory with unrelated data.
            if ((File.GetAttributes(destination) & FileAttributes.ReparsePoint) != 0)
                throw new IOException($"Refusing to replace linked output: {destination}");
            foreach (var entry in new DirectoryInfo(destination).EnumerateFileSystemInfos())
                if (entry is not FileInfo || (entry.Attributes & FileAttributes.ReparsePoint) != 0 ||
                    !entry.Extension.Equals(".zip", StringComparison.OrdinalIgnoreCase))
                    throw new IOException($"Unexpected entry in ZIP output: {entry.FullName}");

            Directory.Move(destination, backup);
            try
            {
                Directory.Move(staging, destination);
            }
            catch
            {
                Directory.Move(backup, destination);
                throw;
            }
            Directory.Delete(backup, recursive: true);
        }
        finally
        {
            if (Directory.Exists(staging)) Directory.Delete(staging, recursive: true);
        }
    }

    public static string ModName(string name)
    {
        if (string.IsNullOrWhiteSpace(name) || name is "." or ".." || name.Contains('/') || name.Contains('\\') ||
            name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
            throw new InvalidDataException($"Invalid mod name for filesystem output: {name}");
        return name;
    }
}
