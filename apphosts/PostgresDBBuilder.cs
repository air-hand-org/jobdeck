using System.Reflection;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;

namespace apphosts;

public sealed record PostgresUser(string User, string Password, string Role);

public sealed class PostgresDBResource(
    IResourceBuilder<PostgresDatabaseResource> db
    , IResourceBuilder<ExecutableResource> provisioner
    , PostgresUser runtimeUser
    , PostgresUser migrateUser
)
{
    public IResourceBuilder<PostgresDatabaseResource> DB { get; init; } = db;
    public IResourceBuilder<ExecutableResource> Provisioner { get; init; } = provisioner;

    public ReferenceExpression UriForRuntime() => UriForLogin(runtimeUser);
    public ReferenceExpression UriForMigrate() => UriForLogin(migrateUser);
    public ReferenceExpression ConnectionStringsForRuntime() => ConnectionStringsForLogin(runtimeUser);
    public ReferenceExpression ConnectionStringsForMigrate() => ConnectionStringsForLogin(migrateUser);
    public string PGOptionsRoleForMigrate() => PGOptionsRole(migrateUser);

    private static string PGOptionsRole(PostgresUser user)
    {
        return $"role={user.Role}";
    }

    private ReferenceExpression UriForLogin(PostgresUser user)
    {
        var server = db.Resource.Parent;
        var credentials = !string.IsNullOrEmpty(user.Password)
            ? ReferenceExpression.Create($"{user.User:uri}:{user.Password:uri}")
            : ReferenceExpression.Create($"{user.User:uri}")
            ;
        return ReferenceExpression.Create(
            $"postgresql://{credentials}@{server.Host}:{server.Port}/{db.Resource.DatabaseName:uri}"
        );
    }

    private ReferenceExpression ConnectionStringsForLogin(PostgresUser user)
    {
        var server = db.Resource.Parent;
        var credentials = !string.IsNullOrEmpty(user.Password)
            ? ReferenceExpression.Create($"Username={user.User};Password={user.Password}")
            : ReferenceExpression.Create($"Username={user.User}")
            ;
        return ReferenceExpression.Create(
            $"Host={server.Host};Port={server.Port};Database=\"{db.Resource.DatabaseName}\";{credentials}"
        );
    }
}

public sealed class PostgresDBBuilder(
    IDistributedApplicationBuilder builder
    , IResourceBuilder<PostgresServerResource> postgres
    , string repoRoot
)
{
    public PostgresDBResource ProvisionDB(string serviceName)
    {
        var db = postgres.AddDatabase($"{serviceName}db");
        return InitDB(serviceName, db);
    }

    private PostgresDBResource InitDB(string serviceName, IResourceBuilder<PostgresDatabaseResource> db)
    {
        var createFunctions = builder.AddGoApp(
            name: $"{serviceName}-db-create-functions",
            appDirectory: "../tools/postgres",
            packagePath: "./cmd/execsqlfile"
        )
        .WithArgs("-sqlfile", Path.Combine(repoRoot, "iac/app/sql/custom_role_functions.sql"))
        .WithReference(db)
        .WithEnvironment("POSTGRESDB_URI", db.Resource.UriExpression)
        .WaitFor(db)
        ;

        var createRoles = builder.AddGoApp(
            name: $"{serviceName}-db-create-roles",
            appDirectory: "../tools/postgres",
            packagePath: "./cmd/createrole"
        )
        .WithArgs("-service", serviceName)
        .WithReference(db)
        .WithEnvironment("POSTGRESDB_URI", db.Resource.UriExpression)
        .WaitFor(db)
        .WaitForCompletion(createFunctions)
        ;

        var runtimeUser = new PostgresUser($"{serviceName}_runtime_user", string.Empty, $"{serviceName}_runtime");
        var migrateUser = new PostgresUser($"{serviceName}_migrate_user", string.Empty, $"{serviceName}_migrator");

        var temp = Path.GetTempFileName();
        using var file = File.CreateText(temp);
        var template = """
        DO $$
        BEGIN
            IF NOT EXISTS (
                SELECT FROM pg_roles WHERE rolname = '{0}'
            ) THEN
                CREATE USER {0};
            END IF;
        END $$;

        GRANT {1} TO {0};
        """;
        file.WriteLine(string.Format(template, runtimeUser.User, runtimeUser.Role));
        file.WriteLine(string.Format(template, migrateUser.User, migrateUser.Role));

        var createUsers = builder.AddGoApp(
            name: $"{serviceName}-db-create-users",
            appDirectory: "../tools/postgres",
            packagePath: "./cmd/execsqlfile"
        )
        .WithArgs("-sqlfile", temp)
        .WithReference(db)
        .WithEnvironment("POSTGRESDB_URI", db.Resource.UriExpression)
        .WaitFor(db)
        .WaitForCompletion(createRoles)
        ;

        return new PostgresDBResource(
            db,
            createUsers,
            runtimeUser,
            migrateUser
        );
    }
}
