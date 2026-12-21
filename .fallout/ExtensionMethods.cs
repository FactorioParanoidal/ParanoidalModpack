using System;
using System.Linq;
using FactorioParanoidal.FactorioMods.Mods;

public static class ExtensionMethods
{
    public static Version GetBaseGameRequiredVersion(this IFactorioMod factorioMod)
    {
        var factorioDependency = factorioMod.Info.Dependencies?.FirstOrDefault(dep => dep.Name == "base");
        if (factorioDependency?.EqualityVersion is null)
        {
            throw new Exception("No factorio version dependency specified in zzzparanoidal mod");
        }

        return factorioDependency.EqualityVersion.Version;
    }
}