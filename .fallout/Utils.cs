using System;
using System.IO;
using System.Net.Http;
using System.Text.Json.Nodes;
using System.Threading.Tasks;

public static class Utils {
    public const string LocalizationModFolderPullAddress = "https://gitlab.com/paranoidal/locale/-/archive/main/locale-main.zip?path=ParanoidalLocale";
    public static readonly HttpClient HttpClient = new();
    public static string GetFactorioDownloadLinkForCurrentOs(string build = "latest", string version = "alpha", string? os = null) {
        return $"https://www.factorio.com/get-download/{build}/{version}/{os ?? GetFactorioDistroNameForCurrentOs()}";
    }

    public static string GetFactorioDistroNameForCurrentOs() {
        return true switch {
            _ when OperatingSystem.IsWindows() => "win64-manual",
            _ when OperatingSystem.IsMacOS()   => "osx",
            _ when OperatingSystem.IsLinux()   => "linux64",
            _ => throw new NotSupportedException("Unknown OS")
        };
    }

    public static void Chmod(string path) {
        if (!OperatingSystem.IsLinux()) return;
        var mode = File.GetUnixFileMode(path);
        if ((mode & UnixFileMode.UserExecute) == 0)
            File.SetUnixFileMode(path, mode | UnixFileMode.UserExecute);
    }

    public static async Task<string> GetLatestVersion() {
        var latestVersionString = await HttpClient.GetStringAsync("https://factorio.com/api/latest-releases");
        var jsonObject = JsonNode.Parse(latestVersionString)!.AsObject();
        return jsonObject["experimental"]!["headless"]!.GetValue<string>();
    }
}