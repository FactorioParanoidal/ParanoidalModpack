using System;
using System.Diagnostics;
using System.Formats.Tar;
using System.IO;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using Fallout.Common;
using Fallout.Common.IO;
using Serilog;
using SharpCompress.Compressors.Xz;
using SharpCompress.IO;
using Process = System.Diagnostics.Process;
using ProcessStartInfo = System.Diagnostics.ProcessStartInfo;

public static class FactorioLauncher
{
    public static async Task<AbsolutePath> DownloadFactorioIfRequired(AbsolutePath path, Version factorioVersion,
        string factorioDistribution, string factorioOs)
    {
        var headlessPath = path / factorioVersion.ToString(3);
        if (Directory.Exists(headlessPath))
        {
            Log.Information("Factorio found. Checking vanilla launchability");
            if (await EnsureFactorioServerCanLaunch(headlessPath))
            {
                return headlessPath;
            }

            throw new InvalidOperationException("Cached Factorio smoke failed; preserved for inspection. See log.");
        }

        headlessPath = await DownloadFactorio(path, factorioVersion, factorioDistribution, factorioOs);
        Log.Information("Checking downloaded Factorio launchability");
        if (await EnsureFactorioServerCanLaunch(headlessPath)) return headlessPath;
        throw new InvalidOperationException("Downloaded Factorio smoke failed; preserved for inspection. See log.");
    }

    public static async Task<AbsolutePath> DownloadFactorio(AbsolutePath path, Version factorioVersion,
        string factorioDistribution, string factorioOs)
    {
        var factorioVersionString = factorioVersion.ToString(3);
        var downloadPath = path / factorioVersionString;
        if (Directory.Exists(downloadPath))
            throw new IOException($"Headless path already exists: {downloadPath}");
        Directory.CreateDirectory(downloadPath);

        var factorioDownloadLink = Utils.GetFactorioDownloadLinkForCurrentOs(factorioVersionString,
            factorioDistribution, factorioOs);
        Log.Information("Downloading and extracting Factorio archive from {Url}", factorioDownloadLink);

        using var responseMessage = await Utils.HttpClient.GetAsync(factorioDownloadLink,
            HttpCompletionOption.ResponseHeadersRead);
        await using var responseStream = await responseMessage.Content.ReadAsStreamAsync();
        await using var sharpCompressStream = SharpCompressStream.Create(responseStream);

        await using var xzStream = new XZStream(sharpCompressStream);
        await using var reader = new TarReader(xzStream, true);
        while (await reader.GetNextEntryAsync() is { } entry)
        {
            if (entry.EntryType is TarEntryType.GlobalExtendedAttributes or TarEntryType.Directory) continue;
            var filePath = downloadPath / entry.Name.Replace("factorio/", "");
            filePath.CreateDirectoryForFile();
            await entry.ExtractToFileAsync(filePath, true);
        }

        Log.Information("Factorio downloaded");
        return downloadPath;
    }

    public static async Task<bool> EnsureFactorioServerCanLaunch(AbsolutePath factorioServerLocation,
        string? modsPath = null, string? modList = null)
    {
        if (!OperatingSystem.IsLinux())
            throw new PlatformNotSupportedException("Factorio CI smoke requires Linux procfs");
        var serverFile = factorioServerLocation / "bin/x64/factorio";
        if (!serverFile.Exists()) return false;
        if ((modsPath is null) != (modList is null))
            throw new ArgumentException("Supply the checkout mods path and CI mod list together");

        // The checkout, engine cache, locks, settings and saves are not write targets.
        var stand = Directory.CreateTempSubdirectory("factorio-ci-").FullName;
        var stopped = true;
        try
        {
            var mods = Path.Combine(stand, "mods");
            Directory.CreateDirectory(mods);
            if (modsPath is not null)
            {
                CopyMods(new DirectoryInfo(modsPath), mods, top: true);
                File.WriteAllText(Path.Combine(mods, "mod-list.json"), modList!);
            }
            var config = Path.Combine(stand, "config.ini");
            File.WriteAllText(config, $"[path]\nread-data={factorioServerLocation / "data"}\nwrite-data={stand}\n" +
                "[other]\nenable-crash-log-uploading=false\n");

            const int port = 34197;
            var startInfo = new ProcessStartInfo
            {
                UseShellExecute = false,
                WorkingDirectory = stand,
                FileName = serverFile,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
            };
            foreach (var arg in new[] {"--config", config, "--mod-directory", mods,
                         "--start-server-load-scenario", "base/freeplay", "--bind", $"127.0.0.1:{port}"})
                startInfo.ArgumentList.Add(arg);

            Utils.Chmod(serverFile);
            using var process = new Process { StartInfo = startInfo };
            process.OutputDataReceived += (_, args) =>
            {
                if (args.Data is not null) Log.Debug("{FactorioLogEntry}", args.Data);
            };
            process.ErrorDataReceived += (_, args) =>
            {
                if (args.Data is not null) Log.Warning("{FactorioLogEntry}", args.Data);
            };
            var elapsed = Stopwatch.StartNew();
            if (!process.Start()) return false;
            stopped = false;
            Log.Information("Started Factorio PID {Pid}; checking its own loopback UDP bind on {Port}", process.Id, port);
            try
            {
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                // Leave five seconds for termination and reaping. PID/socket ownership,
                // not an arbitrary listener on the port or a canceled task, is evidence.
                TimeSpan? firstObserved = null;
                while (!process.HasExited && elapsed.Elapsed < TimeSpan.FromSeconds(175))
                {
                    if (OwnedUdpSocket.IsLoopbackBoundBy(process.Id, port) && !process.HasExited)
                    {
                        firstObserved ??= elapsed.Elapsed;
                        if (elapsed.Elapsed - firstObserved.Value >= TimeSpan.FromSeconds(1))
                        {
                            Log.Information("Owned Factorio PID {Pid} bound UDP port {Port}", process.Id, port);
                            return true;
                        }
                    }
                    else firstObserved = null;
                    await Task.Delay(TimeSpan.FromMilliseconds(250));
                }
                Log.Error("Owned Factorio did not establish its loopback UDP bind; process exited: {Exited}", process.HasExited);
                return false;
            }
            finally
            {
                try
                {
                    if (!process.HasExited) process.Kill(entireProcessTree: true);
                }
                catch (InvalidOperationException) when (process.HasExited) { }
                var remaining = TimeSpan.FromSeconds(180) - elapsed.Elapsed;
                using var reap = new CancellationTokenSource(remaining > TimeSpan.Zero ? remaining : TimeSpan.Zero);
                await process.WaitForExitAsync(reap.Token);
                stopped = true;
            }
        }
        finally
        {
            if (stopped) Directory.Delete(stand, recursive: true);
            else Log.Error("Owned Factorio exit not confirmed; kept private stand {Stand}", stand);
        }
    }

    private static void CopyMods(DirectoryInfo source, string destination, bool top)
    {
        if ((source.Attributes & FileAttributes.ReparsePoint) != 0)
            throw new IOException($"Linked mod source refused: {source.FullName}");
        foreach (var entry in source.EnumerateFileSystemInfos())
        {
            // CI uses defaults and its generated list, never a user's installed settings.
            if (top && entry.Name is ("mod-list.json" or "mod-settings.dat")) continue;
            if ((entry.Attributes & FileAttributes.ReparsePoint) != 0)
                throw new IOException($"Linked mod member refused: {entry.FullName}");
            var target = Path.Combine(destination, entry.Name);
            if (entry is DirectoryInfo directory)
            {
                Directory.CreateDirectory(target);
                CopyMods(directory, target, top: false);
            }
            else File.Copy(entry.FullName, target);
        }
    }
}
