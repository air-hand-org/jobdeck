namespace apphosts;

internal static class AdminUiBuilder
{
    public static void AddLocalAdminUi(IDistributedApplicationBuilder builder, string repoRoot)
    {
        var adminRoot = Path.Combine(repoRoot, "services", "admin-ui");
        var projectPath = Path.Combine(adminRoot, "src", "Admin.csproj");
        if (!File.Exists(projectPath))
        {
            return;
        }

        var flagsPath = Path.Combine(adminRoot, "flags.json");
        if (!File.Exists(flagsPath))
        {
            try
            {
                File.Copy(Path.Combine(adminRoot, "flags.example.json"), flagsPath, overwrite: false);
            }
            catch (IOException) when (File.Exists(flagsPath))
            {
                // Another AppHost initialized the file. Keep it as-is.
            }
        }

        builder.AddDotnetProject("admin-ui", projectPath, options => options.ExcludeLaunchProfile = true)
            .WithEnvironment("ASPNETCORE_ENVIRONMENT", "Development")
            .WithEnvironment("DOTNET_ENVIRONMENT", "Development")
            .WithEnvironment("FlagsPath", flagsPath)
            .WithUrl("http://127.0.0.1:5187/flags", "Flags editor");
    }
}