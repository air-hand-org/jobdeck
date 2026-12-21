using System.Runtime.InteropServices;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Yarp;
using Aspire.Hosting.Yarp.Transforms;

namespace apphosts;

internal static class AdminUiBuilder
{
    private const string AllowedHosts = "localhost;127.0.0.1";
    private const string Image = "ghcr.io/air-hand-org/jobdeck-admin-ui";

    public static void AddAdminUi(IDistributedApplicationBuilder builder, string repoRoot, string imageTag, bool useLocal)
    {
        var projectPath = Path.Combine(repoRoot, "services", "admin-ui", "src", "Admin.csproj");
        if (useLocal && !File.Exists(projectPath))
        {
            throw new InvalidOperationException("Run make clone-service-repo before enabling the local admin UI.");
        }

        string? containerUser = null;
        if (!useLocal && OperatingSystem.IsLinux())
        {
            var uid = GetEffectiveUserId();
            if (uid == 0)
            {
                throw new InvalidOperationException("Run the admin UI AppHost as a non-root user on Linux.");
            }

            containerUser = FormattableString.Invariant($"{uid}:{GetEffectiveGroupId()}");
        }

        var flagsDirectory = Path.Combine(repoRoot, ".local", "admin-ui");
        var flagsPath = Path.Combine(flagsDirectory, "flags.json");
        if (OperatingSystem.IsWindows())
        {
            Directory.CreateDirectory(flagsDirectory);
        }
        else
        {
            Directory.CreateDirectory(flagsDirectory,
                UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute
                | UnixFileMode.GroupRead | UnixFileMode.GroupExecute
                | UnixFileMode.OtherRead | UnixFileMode.OtherExecute);
        }
        if (!File.Exists(flagsPath))
        {
            try
            {
                File.Copy(Path.Combine(repoRoot, "apphosts", "flags.example.json"), flagsPath, overwrite: false);
            }
            catch (IOException) when (File.Exists(flagsPath))
            {
                // Another AppHost initialized the file. Keep it as-is.
            }
        }

        EndpointReference backend;
        if (useLocal)
        {
            var project = ConfigureBackend(builder.AddDotnetProject("admin-ui-backend", projectPath,
                    options => options.ExcludeLaunchProfile = true), flagsPath)
                .WithHttpEndpoint(name: "http");
            backend = project.GetEndpoint("http");
            project.WithEnvironment("ASPNETCORE_URLS", ReferenceExpression.Create($"http://127.0.0.1:{backend.Property(EndpointProperty.TargetPort)}"));
        }
        else
        {
            // The editor replaces flags.json atomically, so mount its directory, not the file.
            var container = ConfigureBackend(builder.AddContainer("admin-ui-backend", Image, imageTag), "/flags/flags.json")
                .WithBindMount(flagsDirectory, "/flags", isReadOnly: false)
                .WithHttpEndpoint(name: "http", targetPort: 8080, env: "ASPNETCORE_HTTP_PORTS");
            if (containerUser is not null)
            {
                container.WithContainerRuntimeArgs("--user", containerUser);
            }

            backend = container.GetEndpoint("http");
        }

        builder.AddYarp("admin-ui")
            .WithHostPort(5187)
            .WithReference(backend)
            .WithConfiguration(yarp => yarp.AddRoute(backend)
                .WithMatchHosts("localhost", "127.0.0.1")
                .WithTransformUseOriginalHostHeader(useOriginal: true));
    }

    private static IResourceBuilder<T> ConfigureBackend<T>(IResourceBuilder<T> backend, string flagsPath)
        where T : IResourceWithEnvironment
    {
        return backend
            .WithEnvironment("ASPNETCORE_ENVIRONMENT", "Development")
            .WithEnvironment("DOTNET_ENVIRONMENT", "Development")
            .WithEnvironment("AllowedHosts", AllowedHosts)
            .WithEnvironment("FlagsPath", flagsPath);
    }

    [DllImport("libc", EntryPoint = "geteuid")]
    private static extern uint GetEffectiveUserId();

    [DllImport("libc", EntryPoint = "getegid")]
    private static extern uint GetEffectiveGroupId();
}
