using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

// One instance per PID. Only the stdout reader writes; validate after draining that reader.
internal sealed class SmokeEvidence
{
    private static readonly Regex Header = new(@"^\s*\d+\.\d+ \d{4}-\d\d-\d\d [\d:]+; Factorio (\d+\.\d+\.\d+) \(build ");
    private static readonly Regex Checksum = new(@"^\s*\d+\.\d+ Checksum of (.+): \d+\s*$");
    private static readonly Regex Transition = new(@"^\s*(\d+\.\d+) Info ServerMultiplayerManager\.cpp:\d+: updateTick\(\d+\) changing state from\(\w+\) to\((\w+)\)\s*$");
    private static readonly string[] Required = ["base", "quality", "elevated-rails", "recycler"];
    private readonly HashSet<string> _loaded = new(StringComparer.Ordinal);
    private string? _engine;
    private string? _duplicate;
    private volatile bool _inGame;
    private double _seconds;

    public bool InGame => _inGame;
    public double Seconds => _seconds;

    public void Observe(string line)
    {
        if (line.Contains("Checksum of ", StringComparison.Ordinal))
        {
            var match = Checksum.Match(line);
            if (match.Success && !_loaded.Add(match.Groups[1].Value)) _duplicate = match.Groups[1].Value;
        }
        else if (line.Contains("ServerMultiplayerManager.cpp:", StringComparison.Ordinal))
        {
            var state = Transition.Match(line);
            if (!state.Success) return;
            _inGame = state.Groups[2].Value == "InGame" &&
                double.TryParse(state.Groups[1].Value, CultureInfo.InvariantCulture, out _seconds) &&
                _seconds is > 0 and < 180;
        }
        else if (line.Contains("; Factorio ", StringComparison.Ordinal))
        {
            var header = Header.Match(line);
            if (header.Success) _engine = header.Groups[1].Value;
        }
    }

    public static bool ExpectSpaceAge(string? branch, IReadOnlySet<string> mods) => branch switch
    {
        "pre_release_2.1_space_age" => true,
        "master" or "pre_release_2.1" => false,
        _ => mods.Contains("paranoidal-space-age-filter")
    };

    // A distribution labelled 'space-age' can run with the DLC disabled. Only checksum rows
    // identify loaded packages, including mods without data.lua. Do not mix in the vanilla run.
    public void Validate(string engine, IReadOnlySet<string>? mods, bool spaceAge)
    {
        if (!_inGame) throw new InvalidDataException("Factorio did not reach or stay in InGame");
        if (_engine != engine) throw new InvalidDataException($"Expected Factorio {engine}, got {_engine ?? "no version"}");
        if (_duplicate != null) throw new InvalidDataException($"Duplicate checksum for {_duplicate}");
        if (!_loaded.Contains("base")) throw new InvalidDataException("Missing Factorio base checksum");
        if (mods is null) return;

        var expected = new HashSet<string>(Required, StringComparer.Ordinal);
        if (spaceAge) expected.Add("space-age");
        if (mods.Count == 0 || !mods.Contains("zzzparanoidal") || expected.Overlaps(mods) || mods.Contains("space-age"))
            throw new InvalidDataException("Invalid modpack inventory: missing zzzparanoidal or shadowed built-in mod");
        expected.UnionWith(mods);
        if (expected.SetEquals(_loaded)) return;
        var missing = string.Join(", ", expected.Except(_loaded).Order(StringComparer.Ordinal));
        var extra = string.Join(", ", _loaded.Except(expected).Order(StringComparer.Ordinal));
        throw new InvalidDataException($"Loaded mod set mismatch. Missing: [{missing}]. Unexpected: [{extra}].");
    }
}
