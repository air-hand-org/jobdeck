using System.Security.Cryptography.X509Certificates;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Yarp;
using Aspire.Hosting.Yarp.Transforms;
using Microsoft.Extensions.Configuration;

namespace apphosts;

public sealed class UiBuilder(
    IDistributedApplicationBuilder builder,
    EndpointReference demoContainerEndpoint,
    EndpointReference jobApiGrpcEndpoint,
    EndpointReference authGrpcEndpoint,
    PostgresDBBuilder postgres,
    string imageTag,
    string repoRoot,
    bool useLocal
)
{
    private const string Image = "ghcr.io/air-hand-org/jobdeck-ui";

    private readonly string? localProjectPath = GetLocalProjectPath(repoRoot, useLocal);

    public IResourceBuilder<YarpResource> Build()
    {
        var db = postgres.ProvisionDB("ui");

        IResourceBuilder<IResource> migrator = localProjectPath is null
            ? ConfigureMigrator(builder.AddContainer("ui-db-migrator", "ghcr.io/air-hand-org/jobdeck-ui-migrator", imageTag), db)
            : ConfigureMigrator(LocalMigrator(localProjectPath), db);

        var backend = localProjectPath is null
            ? ContainerBackend(db, migrator)
            : LocalBackend(db, migrator);

        return builder.AddYarp("ui")
            .WithExternalHttpEndpoints()
            .WithHostHttpsPort(port: 7055)
            .WithConfiguration(yarp => yarp.AddRoute(backend)
                .WithTransformUseOriginalHostHeader(useOriginal: true)
                .WithTransformRequestHeader("X-Forwarded-Proto", "https", append: false))
            .WithHttpHealthCheck("/health/ready");
    }

    private EndpointReference ContainerBackend<T>(
        PostgresDBResource db
        , IResourceBuilder<T> migrator
    )
        where T : class, IResource
    {
        return ConfigureBackend(
                builder.AddContainer(
                    name: "ui-backend",
                    image: Image,
                    tag: imageTag
                )
                .WithHttpEndpoint(
                    name: "http",
                    targetPort: 8080
                )
                , db
                , migrator
            )
            .GetEndpoint("http");
    }

    private EndpointReference LocalBackend<T>(
        PostgresDBResource db
        , IResourceBuilder<T> migrator
    )
        where T : class, IResource
    {
        return ConfigureBackend(
                builder.AddProject(
                    name: "ui-backend",
                    projectPath: localProjectPath!,
                    configure: options => options.ExcludeLaunchProfile = true
                )
                .WithHttpEndpoint(
                    name: "http",
                    env: "ASPNETCORE_HTTP_PORTS"
                )
                .WithEnvironment("ASPNETCORE_ENVIRONMENT", "Development")
                , db
                , migrator
            )
            .GetEndpoint("http");
    }

    private IResourceBuilder<T> ConfigureBackend<T, U>(
        IResourceBuilder<T> backend
        , PostgresDBResource db
        , IResourceBuilder<U> migrator
    )
        where T : IResource, IResourceWithEnvironment, IResourceWithEndpoints, IResourceWithWaitSupport
        where U : class, IResource
    {
        var githubAppOAuthClientID = builder.AddParameter("github-oauth-client-id", secret: false);
        var githubAppOAuthClientSecret = builder.AddParameter("github-oauth-client-secret", secret: true);
        var certFactory = new LocalCertificateParameterFactory(builder, string.Empty, builder.Configuration["UI_CERT_DIR"]);
        var dataProtectionCert = certFactory.AddParameterAsBase64("ui-dataprotection", X509KeyUsageFlags.KeyEncipherment);
        var openidEncryptionCert = certFactory.AddParameterAsBase64("ui-openid-encryption", X509KeyUsageFlags.KeyEncipherment);
        var openidSigningCert = certFactory.AddParameterAsBase64("ui-openid-signing", X509KeyUsageFlags.DigitalSignature);

        return backend
            .WithReference(jobApiGrpcEndpoint)
            .WithReference(authGrpcEndpoint)
            .WithReference(db.DB)
            .WithEnvironment("ASPNETCORE_FORWARDEDHEADERS_ENABLED", "true")
            .WithEnvironment(context =>
            {
                context.EnvironmentVariables["DEMO_URL"] = demoContainerEndpoint.Property(EndpointProperty.Url);
                context.EnvironmentVariables["JOB_API_GRPC_ENDPOINT"] = jobApiGrpcEndpoint.Property(EndpointProperty.Url);
                context.EnvironmentVariables["AUTH_GRPC_ENDPOINT"] = authGrpcEndpoint.Property(EndpointProperty.Url);
                context.EnvironmentVariables["ConnectionStrings__Postgres"] = db.ConnectionStringsForRuntime();

                context.EnvironmentVariables["GITHUB_OAUTH_CLIENT_ID"] = githubAppOAuthClientID;
                context.EnvironmentVariables["GITHUB_OAUTH_CLIENT_SECRET"] = githubAppOAuthClientSecret;

                context.EnvironmentVariables["CERT_DATAPROTECTION_BASE64"] = dataProtectionCert;
                context.EnvironmentVariables["CERT_OPENID_ENCRYPTION_BASE64"] = openidEncryptionCert;
                context.EnvironmentVariables["CERT_OPENID_SIGNING_BASE64"] = openidSigningCert;
            })
            .WaitForCompletion(migrator)
            .WithHttpHealthCheck("/health/ready");
    }

    private IResourceBuilder<ExecutableResource> LocalMigrator(string projectPath)
    {
        var uiRoot = Path.Combine(repoRoot, "services", "ui");
        if (builder.Configuration.GetValue<bool>("USE_PREBUILT_UI_MIGRATOR"))
        {
            var bundle = Path.Combine(Path.GetDirectoryName(projectPath)!, "bin", "migrator");
            return builder.AddExecutable("ui-db-migrator", bundle, uiRoot);
        }

        return builder.AddExecutable("ui-db-migrator", "mise", uiRoot,
            "exec", "--", "dotnet", "ef", "database", "update", "--project", projectPath);
    }

    private static IResourceBuilder<T> ConfigureMigrator<T>(IResourceBuilder<T> migrator, PostgresDBResource db)
        where T : IResource, IResourceWithEnvironment, IResourceWithWaitSupport
    {
        return migrator
            .WithReference(db.DB)
            .WithEnvironment("MIGRATOR_EXECUTE", "true")
            .WithEnvironment("ConnectionStrings__Postgres", db.ConnectionStringsForMigrate())
            .WithEnvironment("PGOPTIONS", $"-c {db.PGOptionsRoleForMigrate()}")
            .WaitFor(db.DB)
            .WaitForCompletion(db.Provisioner)
            ;
    }

    private static string? GetLocalProjectPath(string repoRoot, bool useLocal)
    {
        if (!useLocal)
        {
            return null;
        }

        var projectPath = Path.Combine(repoRoot, "services", "ui", "src", "bff", "ui.csproj");
        if (!File.Exists(projectPath))
        {
            // Keep released checkouts usable while the BFF layout is adopted.
            projectPath = Path.Combine(repoRoot, "services", "ui", "src", "ui.csproj");
        }
        if (!File.Exists(projectPath))
        {
            return null;
        }

        return projectPath;
    }
}
