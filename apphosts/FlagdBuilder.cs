using Aspire.Hosting.ApplicationModel;

namespace apphosts;

internal sealed record FlagSource(
    IResourceBuilder<ContainerResource> Storage,
    string Bucket,
    IResourceBuilder<IResourceWithEndpoints> Initializer);

internal sealed class FlagdBuilder(IDistributedApplicationBuilder builder, FlagSource source)
{
    public IResourceBuilder<ContainerResource> Build(string name)
    {
        var storage = source.Storage.GetEndpoint("http", KnownNetworkIdentifiers.DefaultAspireContainerNetwork);
        return builder.AddContainer(name, "open-feature/flagd", "v0.19.0")
            .WithImageRegistry("ghcr.io")
            .WithArgs("start", "--uri", $"gs://{source.Bucket}/flags.json")
            .WithEnvironment("STORAGE_EMULATOR_HOST", storage.Property(EndpointProperty.HostAndPort))
            .WithEndpoint(name: "rpc", targetPort: 8013, scheme: "tcp")
            // flagd exits if flags.json has not been seeded yet.
            .WaitFor(source.Initializer);
    }
}
