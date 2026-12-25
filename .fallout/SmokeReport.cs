using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;

// Only confirmed modpack launches reach this report. Historical data is not a test oracle.
internal static class SmokeReport
{
    internal sealed record Sample(string Branch, string Engine, bool SpaceAge, string Revision, double Seconds);

    internal static (double? Baseline, Sample[] History) Compare(Sample current, IEnumerable<Sample> history)
    {
        var previous = history.Where(x => x is not null && x.Engine == current.Engine && x.Branch == current.Branch &&
                x.SpaceAge == current.SpaceAge && x.Revision != current.Revision && x.Seconds is > 0 and < 180 &&
                x.Revision is { Length: 40 } && x.Revision.All(char.IsAsciiHexDigit))
            .DistinctBy(x => x.Revision).Take(5).ToArray();
        var sorted = previous.Select(x => x.Seconds).Order().ToArray();
        var n = sorted.Length;
        double? median = n == 0 ? null : (sorted[(n - 1) / 2] + sorted[n / 2]) / 2;
        return (median, previous.Prepend(current).Take(5).ToArray());
    }

    internal static bool Slower(double seconds, double median) => seconds >= median * 1.25 && seconds - median >= 10;

    public static void Write(string engine, string build, int count, bool spaceAge, double seconds)
    {
        static string Time(double value) => value.ToString("0.000", CultureInfo.InvariantCulture) + " с";
        var summary = $"## PARANOIDAL {build} — запуск подтверждён\n\n" +
            $"| Показатель | Результат |\n|---|---|\n| Factorio | {engine} |\n| Моды сборки | {count}/{count} |\n" +
            $"| Quality · Elevated Rails · Recycler | включены |\n| Space Age | {(spaceAge ? "включён" : "выключен")} |\n" +
            $"| Сервер | InGame · собственный UDP 127.0.0.1:{HeadlessFiles.Port} |\n| До InGame | {Time(seconds)} |\n";
        var path = Environment.GetEnvironmentVariable("FACTORIO_CI_HISTORY");
        var revision = Environment.GetEnvironmentVariable("GITHUB_SHA");
        var branch = Environment.GetEnvironmentVariable("GITHUB_REF");
        if (!string.IsNullOrEmpty(path) && !string.IsNullOrEmpty(branch) &&
            revision is { Length: 40 } && revision.All(char.IsAsciiHexDigit))
        {
            var sample = new Sample(branch, engine, spaceAge, revision, seconds);
            try
            {
                var file = new FileInfo(path);
                Sample[] history = [];
                if (file.Exists && file.Length <= 16384)
                {
                    try { history = JsonSerializer.Deserialize<Sample[]>(File.ReadAllText(path)) ?? []; }
                    catch (JsonException) { Console.WriteLine("::warning::Ignoring malformed Factorio timing history"); }
                }
                var (median, updated) = Compare(sample, history);
                if (median is double baseline)
                {
                    summary += $"| Медиана предыдущих запусков | {Time(baseline)} |\n";
                    if (Slower(seconds, baseline))
                    {
                        var warning = $"До InGame: {Time(seconds)}, медиана: {Time(baseline)}. Проверьте время загрузки сборки.";
                        Console.WriteLine("::warning title=Factorio startup::" + warning);
                        summary += "\n⚠️ " + warning + "\n";
                    }
                }
                else summary += "\nПока нет сопоставимых запусков.\n";
                summary += "\nПоследние успешные запуски: " + string.Join(" · ", updated.Select(x =>
                    $"`{x.Revision[..8]}` {Time(x.Seconds)}")) + "\n";
                File.WriteAllText(path, JsonSerializer.Serialize(updated));
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                Console.WriteLine("::warning::Cannot read or save Factorio timing history");
            }
        }
        Console.WriteLine(summary);
        var destination = Environment.GetEnvironmentVariable("GITHUB_STEP_SUMMARY");
        if (!string.IsNullOrEmpty(destination)) File.AppendAllText(destination, summary);
    }
}
