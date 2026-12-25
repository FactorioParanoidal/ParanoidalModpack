using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;

// Linux x64 smoke evidence: /proc/<pid>/net/udp is *namespace-wide*.
// A bind is evidence only if its socket inode is also open in the started process.
internal static class OwnedUdpSocket
{
    public static bool IsLoopbackBoundBy(int pid, int port, string procRoot = "/proc")
    {
        var root = Path.Combine(procRoot, pid.ToString(CultureInfo.InvariantCulture));
        var sockets = new HashSet<string>(StringComparer.Ordinal);
        try
        {
            foreach (var fd in Directory.EnumerateFiles(Path.Combine(root, "fd")))
            {
                var target = new FileInfo(fd).LinkTarget;
                if (target is not null && target.StartsWith("socket:[", StringComparison.Ordinal) &&
                    target.EndsWith(']'))
                {
                    sockets.Add(target[8..^1]);
                }
            }
            return OwnsLoopbackEntry(File.ReadLines(Path.Combine(root, "net", "udp")), sockets, port);
        }
        catch (IOException)
        {
            return false; // Process/fd disappeared, or procfs is unavailable; not positive evidence.
        }
        catch (UnauthorizedAccessException)
        {
            return false;
        }
    }

    internal static bool OwnsLoopbackEntry(IEnumerable<string> lines, HashSet<string> sockets, int port)
    {
        // 127.0.0.1 is encoded as 0100007F on the linux64 runner. The inode
        // column must match exactly; the remote endpoint or another PID is irrelevant.
        var endpoint = "0100007F:" + port.ToString("X4", CultureInfo.InvariantCulture);
        foreach (var line in lines)
        {
            var fields = line.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (fields.Length >= 10 && fields[1] == endpoint && fields[2] == "00000000:0000" &&
                fields[3] == "07" && fields[9] != "0" && sockets.Contains(fields[9]))
            {
                return true;
            }
        }
        return false;
    }
}
