using System;
using System.Collections.Generic;
using System.Formats.Tar;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using ModDescriptions;
using ModProvenance;
using ModProvenance.Models;

internal static class Checks
{
    private static void Require(bool ok, string detail)
    {
        if (!ok) throw new Exception(detail);
    }

    private static void Reject<T>(Action action) where T : Exception
    {
        try { action(); }
        catch (T) { return; }
        throw new Exception("Expected " + typeof(T).Name + " from " + action.Method.Name);
    }

    public static async Task Main(string[] args)
    {
        if (args.Any(arg => arg is not ("--tests" or "--catalog")))
            throw new ArgumentException("Expected --tests and/or --catalog");
        if (args.Contains("--catalog"))
        {
            var names = ModDescriptionsChecker.Check(Environment.CurrentDirectory, requireComplete: true);
            Console.WriteLine($"Verified descriptions for {names.Count} mods");
            if (!args.Contains("--tests")) return;
        }
        var root = Directory.CreateTempSubdirectory("build checks with spaces-").FullName;
        try
        {
            CheckPaths(root);
            CheckCatalogAndZip(root);
            await CheckArchiveComparison();
            await CheckOutput(root);
            CheckUdp();
            CheckEvidence();
            CheckTiming();
            Console.WriteLine("Build checks passed: paths, inventory, ZIP, rollback, UDP, InGame/DLC, timing.");
        }
        finally { Directory.Delete(root, true); }
    }

    private static void CheckPaths(string root)
    {
        var engine = Path.Combine(root, "engine dir");
        var stand = Directory.CreateDirectory(Path.Combine(root, "private stand")).FullName;
        var mods = Path.Combine(stand, "mods");
        var start = HeadlessFiles.StartInfo(Path.GetRelativePath(Environment.CurrentDirectory, engine), stand, mods);
        Require(start.FileName == Path.Combine(engine, "bin/x64/factorio") && start.WorkingDirectory == stand,
            "Executable must be independent of the process working directory");
        var config = Path.Combine(stand, "config.ini");
        Require(start.ArgumentList.SequenceEqual(new[] {"--config", config, "--mod-directory", mods,
            "--start-server-load-scenario", "base/freeplay", "--bind", "127.0.0.1:34197"}), "Launch arguments");
        var lines = File.ReadAllLines(config);
        Require(lines.Contains("read-data=" + Path.Combine(engine, "data")) && lines.Contains("write-data=" + stand)
            && lines.Contains("enable-crash-log-uploading=false"), "Read and write roots");
        string Member(string path) => HeadlessFiles.MemberPath(engine, TarEntryType.RegularFile, path);
        Require(Member("factorio/data/core/info.json") == Path.Combine(engine, "data/core/info.json"), "Tar member");
        foreach (var name in new[] {"elsewhere/file", "factorio/../mod", "factorio//absolute", "factorio/C:/file", "factorio/..\\other"})
            Reject<InvalidDataException>(() => Member(name));
        Reject<InvalidDataException>(() => HeadlessFiles.MemberPath(engine, TarEntryType.SymbolicLink, "factorio/link"));
        Reject<InvalidDataException>(() => OutputFiles.ModName("../loose"));
    }

    private static void CheckCatalogAndZip(string root)
    {
        var mods = Directory.CreateDirectory(Path.Combine(root, "mods")).FullName;
        var copy = Directory.CreateDirectory(Path.Combine(root, "copy")).FullName;
        var folder = Directory.CreateDirectory(Path.Combine(mods, "different-folder")).FullName;
        var other = Directory.CreateDirectory(Path.Combine(root, "archive_1.0.0")).FullName;
        var metadata = Directory.CreateDirectory(Path.Combine(root, "mods-metadata")).FullName;
        var catalog = Path.Combine(metadata, "!descriptions.json");
        Reject<InvalidDataException>(() => ModDescriptionsChecker.Inventory(mods));
        Reject<InvalidDataException>(() => ModFiles.Zip(Path.Combine(root, "empty.zip"), folder));
        File.WriteAllText(Path.Combine(folder, "info.json"), """{"name":"one"}""");
        File.WriteAllText(Path.Combine(other, "info.json"), """{"name":"two"}""");
        var zip = Path.Combine(mods, "archive_1.0.0.zip");
        ModFiles.Zip(zip, other + Path.DirectorySeparatorChar);
        using (var read = ZipFile.OpenRead(zip))
            Require(read.GetEntry("archive_1.0.0/info.json") != null, "Missing ZIP root");
        foreach (var file in new[] {"mod-list.json", "mod-settings.dat", "mod-settings.json"})
            File.WriteAllText(Path.Combine(mods, file), "private");
        ModFiles.CopyToProfile(mods, copy);
        Require(Directory.GetFiles(copy).Length == 1 && File.Exists(Path.Combine(copy, Path.GetFileName(zip))), "Private settings copied");
        File.WriteAllText(catalog, """{"one":"a","two":"b"}""");
        var inventory = ModDescriptionsChecker.Check(root, true);
        Require(inventory.SetEquals(["one", "two"]), "Folder and archive inventory");
        Reject<InvalidDataException>(() => ModDescriptionsChecker.RequireFullFolderSet(inventory, ["one"]));
        ModDescriptionsChecker.RequireFullFolderSet(inventory, ["two", "one"]);
        Require(ModDescriptionsChecker.Inventory(copy).SetEquals(["one", "two"]), "Copy differs from input");
        foreach (var invalid in new[] {"""{"one":"a"}""", """{"one":"a","two":" "}""",
            """{"one":"a","two":"b","extra":"x"}""", """{"one":"a","two":"b","two":"c"}"""})
        {
            File.WriteAllText(catalog, invalid);
            Reject<InvalidDataException>(() => ModDescriptionsChecker.Check(root, true));
        }
        File.WriteAllText(Path.Combine(copy, "broken.zip"), "incomplete");
        Reject<InvalidDataException>(() => ModDescriptionsChecker.Inventory(copy));
        File.WriteAllText(Path.Combine(folder, "info.json"), """{"name":"two"}""");
        Reject<InvalidDataException>(() => ModDescriptionsChecker.Inventory(mods));
        if (OperatingSystem.IsLinux())
        {
            File.CreateSymbolicLink(Path.Combine(folder, "link"), catalog);
            Reject<IOException>(() => ModFiles.Zip(Path.Combine(root, "linked.zip"), folder));
        }
    }

    private static async Task CheckArchiveComparison()
    {
        static string Hash(string value) => Convert.ToHexStringLower(MD5.HashData(Encoding.UTF8.GetBytes(value)));
        static MemoryStream Archive(params (string Path, string Body)[] entries)
        {
            var stream = new MemoryStream();
            using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, leaveOpen: true))
                foreach (var (path, body) in entries)
                {
                    using var file = zip.CreateEntry("mod_1/" + path, CompressionLevel.NoCompression).Open();
                    file.Write(Encoding.UTF8.GetBytes(body));
                }
            stream.Position = 0;
            return stream;
        }

        var prefix = new string('x', 81919);
        var upstream = await ModFileComparer.ReadArchiveFilesAsync(Archive(
            ("z.lua", "remove"), ("same.lua", prefix + "\r\nnext\r"), ("image.png", "a\r\nb"),
            ("binary", "\0\r\n"), ("middle.lua", "change"), (".git/ignored", "ignore")));
        var changes = upstream.Compare(new Dictionary<string, string>(StringComparer.Ordinal)
        {
            ["same.lua"] = Hash(prefix + "\nnext\n"), ["image.png"] = Hash("a\r\nb"),
            ["binary"] = Hash("\0\r\n"), ["middle.lua"] = Hash("changed"), ["Z.lua"] = Hash("remove")
        });
        Require(changes.SequenceEqual([new FileChange("Z.lua", ChangeKind.Added),
            new FileChange("middle.lua", ChangeKind.Changed), new FileChange("z.lua", ChangeKind.Removed)]),
            "Portal diff order, case, EOL or binary identity");
        foreach (var bad in new[] { Archive((".git/ignored", "x")), Archive(("a.lua", "a"), ("a.lua", "b")) })
        {
            try { await ModFileComparer.ReadArchiveFilesAsync(bad); }
            catch (InvalidDataException) { continue; }
            throw new Exception("Empty or duplicate portal files accepted");
        }
    }

    private static async Task CheckOutput(string root)
    {
        var file = Path.Combine(root, "output");
        File.WriteAllText(file, "original");
        try
        {
            await OutputFiles.ReplaceFileAsync(file, stream => { stream.WriteByte(1); throw new IOException(); });
            throw new Exception("Write failure swallowed");
        }
        catch (IOException) { }
        Require(File.ReadAllText(file) == "original", "Existing file truncated");
        await OutputFiles.ReplaceFileAsync(file, stream => stream.WriteAsync(new byte[] { 65 }).AsTask());
        Require(File.ReadAllText(file) == "A", "Replacement missing");
        var output = Directory.CreateDirectory(Path.Combine(root, "archives")).FullName;
        var old = Path.Combine(output, "old.zip");
        File.WriteAllText(old, "old");
        Reject<IOException>(() => OutputFiles.BuildDirectory(output, dir =>
        {
            File.WriteAllText(Path.Combine(dir, "new.zip"), "partial");
            throw new IOException();
        }));
        Require(File.ReadAllText(old) == "old", "Lost previous archive set");
        OutputFiles.BuildDirectory(output, dir => File.WriteAllText(Path.Combine(dir, "ok.zip"), "done"));
        Require(!File.Exists(old) && File.Exists(Path.Combine(output, "ok.zip")), "Archive swap");
        File.WriteAllText(Path.Combine(output, "keep.txt"), "user data");
        Reject<IOException>(() => OutputFiles.BuildDirectory(output, _ => { }));
    }

    private static void CheckUdp()
    {
        const string row = " 1: 0100007F:8595 00000000:0000 07 0 0 0 1000 0 4455 2";
        bool Match(string line, string inode) => OwnedUdpSocket.OwnsLoopbackEntry([line], [inode], 34197);
        Require(Match(row, "4455") && !Match(row, "445") && !Match(row.Replace("0100007F", "00000000"), "4455")
            && !Match(row.Replace("8595", "8596"), "4455"), "Wrong owner, interface or port accepted");
        if (!OperatingSystem.IsLinux()) return;
        using var udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        int port = ((IPEndPoint)udp.Client.LocalEndPoint!).Port;
        Require(OwnedUdpSocket.IsLoopbackBoundBy(Environment.ProcessId, port), "Cannot see own UDP socket via procfs");
    }

    private static void CheckEvidence()
    {
        var mods = new HashSet<string> { "zzzparanoidal", "optional" };
        var probe = new SmokeEvidence();
        probe.Observe("   0.000 2026-12-21 11:01:05; Factorio 2.1.24 (build 87808, linux64, headless, space-age)");
        foreach (var name in new[] {"base", "quality", "elevated-rails", "zzzparanoidal", "optional"})
            probe.Observe($"  59.680 Checksum of {name}: 123");
        probe.Observe("  70.000 Script @mod:1: changing state from(CreatingGame) to(InGame)");
        Require(!probe.InGame, "Non-engine text accepted");
        probe.Observe("  70.190 Info ServerMultiplayerManager.cpp:809: updateTick(0) changing state from(CreatingGame) to(InGame)");
        Require(probe.InGame && probe.Seconds == 70.19, "Missing InGame event or wrong clock");
        Reject<InvalidDataException>(() => probe.Validate("2.1.24", mods, false));
        probe.Observe("  59.680 Checksum of recycler: 4294967295");
        probe.Validate("2.1.24", mods, false);
        Reject<InvalidDataException>(() => probe.Validate("2.1.25", mods, false));
        Reject<InvalidDataException>(() => probe.Validate("2.1.24", mods, true));
        Reject<InvalidDataException>(() => probe.Validate("2.1.24", new HashSet<string> { "zzzparanoidal" }, false));
        mods.Add("absent");
        Reject<InvalidDataException>(() => probe.Validate("2.1.24", mods, false));
        mods.Remove("absent");
        probe.Observe("  59.680 Checksum of space-age: 0");
        probe.Validate("2.1.24", mods, true);
        Reject<InvalidDataException>(() => probe.Validate("2.1.24", mods, false));
        Require(!SmokeEvidence.ExpectSpaceAge("pre_release_2.1", mods) &&
            SmokeEvidence.ExpectSpaceAge("pre_release_2.1_space_age", mods), "Branch expectations mixed up");
        probe.Observe("  60.000 Checksum of optional: 123");
        Reject<InvalidDataException>(() => probe.Validate("2.1.24", mods, true));
        probe.Observe("  71.500 Info ServerMultiplayerManager.cpp:912: updateTick(1) changing state from(InGame) to(Closed)");
        Require(!probe.InGame, "Stale InGame");
    }

    private static void CheckTiming()
    {
        var current = new SmokeReport.Sample("main", "2.1.24", false, new string('a', 40), 90);
        var prior = current with { Revision = new string('b', 40), Seconds = 60 };
        var (median, saved) = SmokeReport.Compare(current, [current, prior, prior, prior with { Branch = "fork", Revision = new string('c', 40) },
            prior with { Engine = "2.1.25", Revision = new string('d', 40) }, prior with { SpaceAge = true, Revision = new string('e', 40) },
            prior with { Seconds = 80, Revision = new string('f', 40) }]);
        Require(median == 70 && saved.Length == 3 && saved[0] == current, "Incompatible timing history");
        Require(SmokeReport.Slower(90, 70) && !SmokeReport.Slower(80, 70) && !SmokeReport.Slower(12, 8), "Timing thresholds");
    }
}
