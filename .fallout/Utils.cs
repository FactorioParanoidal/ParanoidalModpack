using System;
using System.Diagnostics;
using System.Formats.Tar;
using System.IO;
using System.Linq;

internal static class HeadlessFiles
{
    public const int Port = 34197;

    public static ProcessStartInfo StartInfo(string location, string stand, string mods)
    {
        location = Path.GetFullPath(location);
        var config = Path.Combine(stand, "config.ini");
        File.WriteAllText(config, $"[path]\nread-data={Path.Combine(location, "data")}\nwrite-data={stand}\n" +
            "[other]\nenable-crash-log-uploading=false\n");
        var info = new ProcessStartInfo
        {
            UseShellExecute = false,
            WorkingDirectory = stand,
            FileName = Path.Combine(location, "bin/x64/factorio"),
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var arg in new[] {"--config", config, "--mod-directory", mods,
                     "--start-server-load-scenario", "base/freeplay", "--bind", $"127.0.0.1:{Port}"})
            info.ArgumentList.Add(arg);
        return info;
    }

    public static string MemberPath(string directory, TarEntryType type, string name)
    {
        const string prefix = "factorio/";
        if (type is not (TarEntryType.RegularFile or TarEntryType.V7RegularFile) ||
            !name.StartsWith(prefix, StringComparison.Ordinal) || name.Contains('\\') || name.Contains(':') ||
            name[prefix.Length..].Split('/').Any(part => part is "" or "." or ".."))
            throw new InvalidDataException($"Unexpected Factorio archive member: {name}");
        return Path.Combine(directory, name[prefix.Length..]);
    }

    public static void MakeExecutable(string path)
    {
        if (!OperatingSystem.IsLinux()) throw new PlatformNotSupportedException("Linux headless only");
        var mode = File.GetUnixFileMode(path);
        if ((mode & UnixFileMode.UserExecute) == 0)
            File.SetUnixFileMode(path, mode | UnixFileMode.UserExecute);
    }
}
