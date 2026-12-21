using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Yarp;
using Aspire.Hosting.Yarp.Transforms;

namespace apphosts;

internal static class AdminUiBuilder
{
    private const string AllowedHosts = "localhost;127.0.0.1";
    private const string Image = "ghcr.io/air-hand-org/jobdeck-admin-ui";
    private const string StorageName = "admin-ui-storage";
    private const string FlagsBucket = "jobdeck-flags";

    public static IResourceBuilder<ContainerResource> AddAdminUiWithFlagd(IDistributedApplicationBuilder builder, string repoRoot, string imageTag, bool useLocal, bool useVolumes)
    {
        var projectPath = Path.Combine(repoRoot, "services", "admin-ui", "src", "Admin.csproj");
        if (useLocal && !File.Exists(projectPath))
        {
            throw new InvalidOperationException("Run make clone-service-repo before enabling the local admin UI.");
        }

        // Native GCS sync reads object content through the emulator's public-host route.
        var storage = builder.AddContainer(StorageName, "fsouza/fake-gcs-server", "1.56.1")
            .WithArgs("-scheme", "http", "-port", "4443", "-backend", "filesystem", "-filesystem-root", "/storage",
                "-public-host", $"{StorageName}.dev.internal")
            .WithHttpEndpoint(name: "http", targetPort: 4443)
            .WithHttpHealthCheck("/storage/v1/b?project=jobdeck");
        if (useVolumes)
        {
            storage.WithVolume("jobdeck-admin-ui-storage", "/storage");
        }

        var storageEndpoint = storage.GetEndpoint("http");
        var flagd = builder.AddContainer("demo-flagd", "open-feature/flagd", "v0.19.0")
            .WithImageRegistry("ghcr.io")
            .WithArgs("start", "--uri", $"gs://{FlagsBucket}/flags.json")
            .WithEnvironment("STORAGE_EMULATOR_HOST", storage.GetEndpoint("http", KnownNetworkIdentifiers.DefaultAspireContainerNetwork).Property(EndpointProperty.HostAndPort))
            .WithEndpoint(name: "rpc", targetPort: 8013, scheme: "tcp");
        var backend = useLocal
            ? ConfigureBackend(builder.AddDotnetProject("admin-ui-backend", projectPath,
                    options => options.ExcludeLaunchProfile = true)
                .WithHttpEndpoint(name: "http", env: "ASPNETCORE_HTTP_PORTS"))
            : ConfigureBackend(builder.AddContainer("admin-ui-backend", Image, imageTag)
                .WithHttpEndpoint(name: "http", targetPort: 8080));

        builder.AddYarp("admin-ui")
            .WithExternalHttpEndpoints()
            .WithHostHttpsPort(port: 7056)
            .WithReference(backend)
            .WithConfiguration(yarp => yarp.AddRoute(backend)
                .WithMatchHosts("localhost", "127.0.0.1")
                .WithTransformUseOriginalHostHeader(useOriginal: true)
                .WithTransformRequestHeader("X-Forwarded-Proto", "https", append: false));

        return flagd;

        EndpointReference ConfigureBackend<T>(IResourceBuilder<T> resource)
            where T : class, IResourceWithEnvironment, IResourceWithEndpoints, IResourceWithWaitSupport
        {
            resource
                .WithEnvironment("ASPNETCORE_ENVIRONMENT", "Development")
                .WithEnvironment("DOTNET_ENVIRONMENT", "Development")
                .WithEnvironment("ASPNETCORE_FORWARDEDHEADERS_ENABLED", "true")
                .WithEnvironment("AllowedHosts", AllowedHosts)
                .WithEnvironment("FLAGS_BUCKET", FlagsBucket)
                .WithEnvironment(context => context.EnvironmentVariables["STORAGE_EMULATOR_HOST"] = storageEndpoint.Property(EndpointProperty.Url))
                .WaitFor(storage)
                .WithHttpHealthCheck("/flags");
            // The editor seeds flags.json before becoming healthy; flagd exits if it is missing.
            flagd.WaitFor(resource);
            return resource.GetEndpoint("http");
        }
    }
}
