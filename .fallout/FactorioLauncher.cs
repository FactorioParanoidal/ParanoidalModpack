using System;
using System.Diagnostics;
using System.Formats.Tar;
using System.IO;
using System.Linq;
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
        if (HasEngineFiles(headlessPath))
        {
            Log.Information("Factorio found. Checking vanilla launchability");
            if (await EnsureFactorioServerCanLaunch(headlessPath))
            {
                return headlessPath;
            }

            throw new InvalidOperationException("Cached Factorio smoke failed; preserved for inspection. See log.");
        }

        Directory.CreateDirectory(path);
        var staging = path / $".download-{Guid.NewGuid():N}";
        Directory.CreateDirectory(staging);
        try
        {
            await ExtractFactorio(staging, factorioVersion, factorioDistribution, factorioOs);
            if (!HasEngineFiles(staging)) throw new InvalidDataException("Incomplete Factorio archive");
            Log.Information("Checking downloaded Factorio launchability before caching");
            if (!await EnsureFactorioServerCanLaunch(staging))
                throw new InvalidOperationException("Downloaded Factorio vanilla smoke failed");

            // Preserve a partial download left by older builds. Never replace a concurrent successful install.
            if (Directory.Exists(headlessPath))
            {
                if (HasEngineFiles(headlessPath) || (File.GetAttributes(headlessPath) & FileAttributes.ReparsePoint) != 0)
                    throw new IOException($"Refusing to replace existing Factorio installation: {headlessPath}");
                var previous = path / $"{factorioVersion.ToString(3)}.incomplete-{Guid.NewGuid():N}";
                Directory.Move(headlessPath, previous);
                Log.Warning("Kept incomplete Factorio directory at {Previous}", previous);
            }
            Directory.Move(staging, headlessPath);
            return headlessPath;
        }
        finally
        {
            if (Directory.Exists(staging)) Directory.Delete(staging, recursive: true);
        }
    }

    private static bool HasEngineFiles(AbsolutePath path) =>
        File.Exists(path / "bin/x64/factorio") && File.Exists(path / "data/core/info.json") &&
        File.Exists(path / "data/base/info.json");

    private static async Task ExtractFactorio(AbsolutePath downloadPath, Version factorioVersion,
        string factorioDistribution, string factorioOs)
    {
        var factorioVersionString = factorioVersion.ToString(3);

        var factorioDownloadLink = Utils.GetFactorioDownloadLinkForCurrentOs(factorioVersionString,
            factorioDistribution, factorioOs);
        Log.Information("Downloading and extracting Factorio archive from {Url}", factorioDownloadLink);

        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(5));
        using var responseMessage = await Utils.HttpClient.GetAsync(factorioDownloadLink,
            HttpCompletionOption.ResponseHeadersRead, timeout.Token);
        responseMessage.EnsureSuccessStatusCode();
        await using var responseStream = await responseMessage.Content.ReadAsStreamAsync(timeout.Token);
        await using var sharpCompressStream = SharpCompressStream.Create(responseStream);

        await using var xzStream = new XZStream(sharpCompressStream);
        await using var reader = new TarReader(xzStream, true);
        const string prefix = "factorio/";
        while (await reader.GetNextEntryAsync(cancellationToken: timeout.Token) is { } entry)
        {
            if (entry.EntryType is TarEntryType.GlobalExtendedAttributes or TarEntryType.Directory) continue;
            if (entry.EntryType is not (TarEntryType.RegularFile or TarEntryType.V7RegularFile) ||
                !entry.Name.StartsWith(prefix, StringComparison.Ordinal) ||
                entry.Name[prefix.Length..].Split('/').Any(part => part is "" or "." or ".."))
                throw new InvalidDataException($"Unexpected Factorio archive member: {entry.Name}");
            var filePath = downloadPath / entry.Name[prefix.Length..];
            filePath.CreateDirectoryForFile();
            await entry.ExtractToFileAsync(filePath, overwrite: false, cancellationToken: timeout.Token);
        }
    }

    public static async Task<bool> EnsureFactorioServerCanLaunch(AbsolutePath factorioServerLocation,
        string? modsPath = null, string? modList = null)
    {
        if (!OperatingSystem.IsLinux())
            throw new PlatformNotSupportedException("Factorio CI smoke requires Linux procfs");
        var serverFile = Path.GetFullPath(factorioServerLocation / "bin/x64/factorio");
        if (!File.Exists(serverFile)) throw new FileNotFoundException("Missing Factorio executable", serverFile);
        var stage = modsPath is null ? "vanilla" : "modpack";
        if ((modsPath is null) != (modList is null))
            throw new ArgumentException("Supply the checkout mods path and CI mod list together");

        // The checkout, engine cache, locks, settings and saves are not write targets.
        var stand = Directory.CreateTempSubdirectory("factorio-ci-").FullName;
        var stopped = true;
        var passed = false;
        try
        {
            var mods = Path.Combine(stand, "mods");
            Directory.CreateDirectory(mods);
            if (modsPath is not null)
            {
                CopyMods(new DirectoryInfo(modsPath), mods, top: true);
                File.WriteAllText(Path.Combine(mods, "mod-list.json"), modList!);
            }
            // Factorio runs from the temporary stand, not the checkout containing factorio_headless.
            var dataPath = Path.GetFullPath(factorioServerLocation / "data");
            var config = Path.Combine(stand, "config.ini");
            File.WriteAllText(config, $"[path]\nread-data={dataPath}\nwrite-data={stand}\n" +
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
            Log.Information("Started {Stage} Factorio PID {Pid}; checking its own loopback UDP bind on {Port}", stage, process.Id, port);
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
                            passed = true;
                            return true;
                        }
                    }
                    else firstObserved = null;
                    await Task.Delay(TimeSpan.FromMilliseconds(250));
                }
                if (process.HasExited)
                    Log.Error("Factorio {Stage} exited with code {Code} before confirming its UDP bind", stage, process.ExitCode);
                else
                    Log.Error("Factorio {Stage}: no confirmed loopback UDP bind after 175 seconds", stage);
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
            if (stopped)
            {
                if (!passed) SaveFailureLog(stand, stage);
                Directory.Delete(stand, recursive: true);
            }
            else Log.Error("Owned Factorio exit not confirmed; kept private stand {Stand}", stand);
        }
    }

    private static void SaveFailureLog(string stand, string stage)
    {
        var source = Path.Combine(stand, "factorio-current.log");
        if (!File.Exists(source)) return;
        try
        {
            var logDirectory = Environment.GetEnvironmentVariable("FACTORIO_CI_LOG_DIR");
            var directory = string.IsNullOrWhiteSpace(logDirectory)
                ? Directory.CreateTempSubdirectory("factorio-failure-")
                : Directory.CreateDirectory(logDirectory);
            var target = Path.Combine(directory.FullName, $"{stage}-{Guid.NewGuid():N}.log");
            File.Copy(source, target);
            Log.Error("Factorio {Stage} log: {Path}\n{Tail}", stage, target,
                string.Join(Environment.NewLine, File.ReadLines(target).TakeLast(20)));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException)
        {
            Log.Warning(ex, "Could not archive Factorio {Stage} log", stage);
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
