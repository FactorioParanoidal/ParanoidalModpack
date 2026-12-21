using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Formats.Tar;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Serilog;
using SharpCompress.Compressors.Xz;
using SharpCompress.IO;

internal static class FactorioLauncher
{
    private static readonly HttpClient Http = new();
    private sealed class StopUnconfirmed(string message, Exception inner) : Exception(message, inner) { }
    internal sealed record Modpack(string Directory, string List, IReadOnlySet<string> Names, bool SpaceAge, string Build);

    public static async Task<string> PrepareAsync(string cache, string version, bool cachedSmoke = false)
    {
        if (!OperatingSystem.IsLinux() || RuntimeInformation.ProcessArchitecture != Architecture.X64)
            throw new PlatformNotSupportedException("Factorio CI smoke requires Linux x64 and procfs");
        var location = Path.GetFullPath(Path.Combine(cache, version));
        if (HasEngineFiles(location))
        {
            // An exact CI cache hit was saved only after a successful smoke. The full modpack
            // still has to start, identify the engine and attest every package on this runner.
            if (cachedSmoke) Log.Information("Reusing validated headless cache for {Version}", version);
            else await RunAsync(location, version);
            return location;
        }

        Directory.CreateDirectory(cache);
        var staging = Path.Combine(cache, $".download-{Guid.NewGuid():N}");
        Directory.CreateDirectory(staging);
        var keepStaging = false;
        try
        {
            await ExtractFactorio(staging, version);
            if (!HasEngineFiles(staging)) throw new InvalidDataException("Incomplete Factorio archive");
            await RunAsync(staging, version);
            if (Directory.Exists(location))
            {
                // Leave partial installations from older builds intact. Do not overwrite another build.
                if (HasEngineFiles(location) || (File.GetAttributes(location) & FileAttributes.ReparsePoint) != 0)
                    throw new IOException($"Refusing to replace existing Factorio installation: {location}");
                var previous = Path.Combine(cache, $"{version}.incomplete-{Guid.NewGuid():N}");
                Directory.Move(location, previous);
                Log.Warning("Kept incomplete Factorio directory at {Previous}", previous);
            }
            Directory.Move(staging, location);
            return location;
        }
        catch (StopUnconfirmed)
        {
            keepStaging = true;
            throw;
        }
        finally
        {
            if (!keepStaging && Directory.Exists(staging)) Directory.Delete(staging, recursive: true);
        }
    }

    private static bool HasEngineFiles(string path) =>
        File.Exists(Path.Combine(path, "bin/x64/factorio")) && File.Exists(Path.Combine(path, "data/core/info.json")) &&
        File.Exists(Path.Combine(path, "data/base/info.json"));

    private static async Task ExtractFactorio(string directory, string version)
    {
        var url = $"https://www.factorio.com/get-download/{version}/headless/linux64";
        Log.Information("Downloading and extracting Factorio archive from {Url}", url);
        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(5));
        using var response = await Http.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, timeout.Token);
        response.EnsureSuccessStatusCode();
        await using var stream = await response.Content.ReadAsStreamAsync(timeout.Token);
        await using var compressed = SharpCompressStream.Create(stream);
        await using var xz = new XZStream(compressed);
        await using var reader = new TarReader(xz, true);
        while (await reader.GetNextEntryAsync(cancellationToken: timeout.Token) is { } entry)
        {
            if (entry.EntryType is TarEntryType.GlobalExtendedAttributes or TarEntryType.Directory) continue;
            var file = HeadlessFiles.MemberPath(directory, entry.EntryType, entry.Name);
            Directory.CreateDirectory(Path.GetDirectoryName(file)!);
            await entry.ExtractToFileAsync(file, overwrite: false, cancellationToken: timeout.Token);
        }
    }

    public static async Task RunAsync(string location, string version, Modpack? pack = null)
    {
        var stage = pack is null ? "vanilla" : "modpack";
        var stand = Directory.CreateTempSubdirectory("factorio-ci-").FullName;
        var stopped = true;
        var passed = false;
        try
        {
            var mods = Directory.CreateDirectory(Path.Combine(stand, "mods")).FullName;
            if (pack != null)
            {
                ModFiles.CopyToProfile(pack.Directory, mods);
                File.WriteAllText(Path.Combine(mods, "mod-list.json"), pack.List);
            }
            var startInfo = HeadlessFiles.StartInfo(location, stand, mods);
            HeadlessFiles.MakeExecutable(startInfo.FileName);
            var evidence = new SmokeEvidence();
            using var process = new Process { StartInfo = startInfo };
            process.OutputDataReceived += (_, args) =>
            {
                if (args.Data is not { } line) return;
                evidence.Observe(line);
                Log.Debug("{FactorioLogEntry}", line);
            };
            process.ErrorDataReceived += (_, args) =>
            {
                if (args.Data is not null) Log.Warning("{FactorioLogEntry}", args.Data);
            };
            var elapsed = Stopwatch.StartNew();
            if (!process.Start()) throw new InvalidOperationException($"Could not start Factorio {stage}");
            stopped = false;
            try
            {
                Log.Information("Started {Stage} Factorio PID {Pid}; checking UDP and InGame", stage, process.Id);
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                await WaitForServer(process, stage, evidence, elapsed);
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
            evidence.Validate(version, pack?.Names, pack?.SpaceAge ?? false);
            if (pack != null) SmokeReport.Write(version, pack.Build, pack.Names.Count, pack.SpaceAge, evidence.Seconds);
            passed = true;
        }
        catch (Exception ex) when (!stopped)
        {
            throw new StopUnconfirmed($"Factorio exit not confirmed; preserved engine {location} and stand {stand}", ex);
        }
        finally
        {
            if (stopped)
            {
                if (!passed) SaveFailureLog(stand, stage);
                Directory.Delete(stand, recursive: true);
            }
        }
    }

    private static async Task WaitForServer(Process process, string stage, SmokeEvidence evidence, Stopwatch elapsed)
    {
        // Reserve five seconds for reaping. A listener by a different PID is not evidence.
        TimeSpan? firstObserved = null;
        while (!process.HasExited && elapsed.Elapsed < TimeSpan.FromSeconds(175))
        {
            // Scanning all PID descriptors during data loading cannot confirm readiness.
            if (evidence.InGame && OwnedUdpSocket.IsLoopbackBoundBy(process.Id, HeadlessFiles.Port))
            {
                firstObserved ??= elapsed.Elapsed;
                if (elapsed.Elapsed - firstObserved.Value >= TimeSpan.FromSeconds(1) && !process.HasExited)
                {
                    Log.Information("Factorio {Stage} PID {Pid} confirmed InGame and loopback UDP", stage, process.Id);
                    return;
                }
            }
            else firstObserved = null;
            await Task.Delay(TimeSpan.FromMilliseconds(250));
        }
        if (process.HasExited)
            throw new InvalidOperationException($"Factorio {stage} exited with code {process.ExitCode} before readiness");
        throw new TimeoutException($"Factorio {stage} readiness timeout: InGame={evidence.InGame}, loopback UDP={firstObserved.HasValue}");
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
}
