using System;
using System.Net;
using System.Diagnostics;
using System.IO;
using System.Linq;

internal static class MpvProxyLauncher
{
    private static string DetectWindowsProxy()
    {
        var target = new Uri("https://www.bilibili.com/");
        var route = WebRequest.GetSystemWebProxy().GetProxy(target);
        if (route == null || route.Equals(target)) return "";
        if (route.Scheme != "http" && route.Scheme != "https")
            throw new NotSupportedException("The Windows proxy must support HTTP CONNECT.");
        return route.AbsoluteUri;
    }

    private static string Quote(string value)
    {
        if (value.Length == 0) return "\"\"";
        if (!value.Any(char.IsWhiteSpace) && !value.Contains('"')) return value;
        value = System.Text.RegularExpressions.Regex.Replace(value, "(\\\\*)\"", "$1$1\\\"");
        return "\"" + System.Text.RegularExpressions.Regex.Replace(value, "(\\\\+)$", "$1$1") + "\"";
    }

    public static int Main(string[] args)
    {
        var baseDir = AppDomain.CurrentDomain.BaseDirectory;
        var realMpv = Path.Combine(baseDir, "mpv.com");
        if (!File.Exists(realMpv)) realMpv = Path.Combine(baseDir, "mpv.exe");
        if (!File.Exists(realMpv)) return 2;

        var overrideFile = Path.Combine(baseDir, "mpv-handler", "playback-proxy.conf");
        var proxy = File.Exists(overrideFile) ? File.ReadAllText(overrideFile).Trim() : "";
        if (proxy.Length == 0) proxy = DetectWindowsProxy();
        var psi = new ProcessStartInfo
        {
            FileName = realMpv,
            WorkingDirectory = baseDir,
            UseShellExecute = false,
            Arguments = String.Join(" ", args.Select(Quote))
        };

        foreach (var name in new[] { "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY" })
            psi.EnvironmentVariables.Remove(name);
        if (!String.IsNullOrEmpty(proxy))
        {
            psi.EnvironmentVariables["HTTP_PROXY"] = proxy;
            psi.EnvironmentVariables["HTTPS_PROXY"] = proxy;
            psi.EnvironmentVariables["ALL_PROXY"] = proxy;
        }

        if (String.IsNullOrEmpty(proxy))
            psi.EnvironmentVariables["NO_PROXY"] = "*";

        using (var process = Process.Start(psi))
        {
            process.WaitForExit();
            return process.ExitCode;
        }
    }
}
