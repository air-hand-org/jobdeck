using System.Net;
using Microsoft.Extensions.Configuration;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Yarp;

namespace apphosts;

public sealed class DemoBuilder(
    IDistributedApplicationBuilder builder,
    string imageTag,
    string repoRoot,
    bool useLocal,
    IResourceBuilder<ContainerResource> flagd
)
{
    private readonly string? localAppDirectory = GetLocalAppDirectory(repoRoot, useLocal);

    public EndpointReference Build(int port, NetworkIdentifier networkId)
    {
        var backend = Backend();
        return ReverseProxy(port, backend, networkId);
    }

    private EndpointReference ReverseProxy(int port, EndpointReference backend, NetworkIdentifier networkId)
    {
        var yarp = builder.AddYarp("demo")
            .WithExternalHttpEndpoints()
            .WithHostHttpsPort(port)
            .WithConfiguration(yarp =>
            {
                yarp.AddRoute(backend);
            })
            ;
        return yarp.GetEndpoint("https", networkId);
    }

    private EndpointReference Backend()
    {
        return localAppDirectory is null
            ? ContainerBackend()
            : LocalBackend();
    }

    private EndpointReference ContainerBackend()
    {
        return ConfigureFlagd(builder.AddContainer(
            name: "demo-backend",
            image: "ghcr.io/air-hand-org/jobdeck-demo",
            tag: imageTag
        )
        .WithHttpEndpoint(
            name: "http",
            targetPort: 8080
        ))
        .GetEndpoint("http");
    }

    private EndpointReference LocalBackend()
    {
        return ConfigureFlagd(builder.AddGoApp(
            name: "demo-backend",
            appDirectory: localAppDirectory!,
            packagePath: "./cmd/server"
        )
        .WithHttpEndpoint(
            name: "http",
            env: "PORT"
        ))
        .GetEndpoint("http")
        ;
    }

    private IResourceBuilder<T> ConfigureFlagd<T>(IResourceBuilder<T> demo)
        where T : IResource, IResourceWithEnvironment, IResourceWithWaitSupport
    {
        var rpc = flagd.GetEndpoint("rpc");
        return demo.WithEnvironment(context =>
        {
            context.EnvironmentVariables["FLAGD_HOST"] = rpc.Property(EndpointProperty.Host);
            context.EnvironmentVariables["FLAGD_PORT"] = rpc.Property(EndpointProperty.Port);
        }).WaitFor(flagd);
    }

    private static string? GetLocalAppDirectory(string repoRoot, bool useLocal)
    {
        if (!useLocal)
        {
            return null;
        }

        var path = Path.Combine(repoRoot, "services", "demo");
        if (!Directory.Exists(path))
        {
            return null;
        }

        if (!File.Exists(Path.Combine(path, "go.mod")))
        {
            throw new InvalidOperationException(
                $"The local jobdeck-demo checkout at '{path}' does not contain a go.mod file."
            );
        }

        return path;
    }
}
