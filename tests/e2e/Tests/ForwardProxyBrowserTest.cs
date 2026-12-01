using Microsoft.Playwright;

using e2e.Attributes;
using e2e.Fixtures;

namespace e2e.Tests;

[WithTestName]
[Collection(nameof(AppFixture))]
public sealed class ForwardProxyBrowserTest(AppFixture fixture) : BrowserE2ETest(fixture)
{
    private async Task<IPage> RequestExecutionAsync(Func<IPage, Task<string>> getRequestUrl)
    {
        var page = await Context.NewPageAsync();
        await page.GotoAsync(Fixture.Target.UIBaseUri.AbsoluteUri);
        var requestUrl = await getRequestUrl(page);
        await page.GetByRole(AriaRole.Link, new() { Name = "Login" }).ClickAsync();

        var testUserSecret = Environment.GetEnvironmentVariable("E2E_TEST_USER_SECRET");
        Assert.NotNull(testUserSecret);
        Assert.NotEmpty(testUserSecret);

        await page.GetByLabel("Id:").FillAsync("test-user");
        await page.GetByLabel("Password:").FillAsync(testUserSecret);
        await page.GetByRole(AriaRole.Button, new() { Name = "Login" }).ClickAsync();

        await page.GetByRole(AriaRole.Link, new() { Name = "Jobs" }).ClickAsync();
        await page.GetByRole(AriaRole.Link, new() { Name = "Create New" }).ClickAsync();

        var createButton = page.GetByRole(AriaRole.Button, new() { Name = "Create" });
        await Expect(createButton).ToBeEnabledAsync();

        var jobName = $"e2e-forward-proxy-{Guid.NewGuid():N}";
        await page.GetByLabel("Name:").FillAsync(jobName);
        await page.GetByLabel("Request URL:").FillAsync(requestUrl);
        await page.Locator("#method").SelectOptionAsync("Get");
        await page.GetByLabel("Timeout(sec):").FillAsync("5");
        await createButton.ClickAsync();

        var jobRow = page.Locator("tr").Filter(new() { HasText = jobName });
        await Expect(jobRow).ToBeVisibleAsync();
        await jobRow.GetByRole(AriaRole.Link, new() { Name = "Executions" }).ClickAsync();
        await page.GetByRole(AriaRole.Button, new() { Name = "Request to run the job" }).ClickAsync();

        return page;
    }

    [Fact]
    public async Task CanExecuteDemoUrlShownOnHomePageThroughForwardProxy()
    {
        var page = await RequestExecutionAsync(async home =>
        {
            var demoLink = home.GetByText("Demo URL for job definitions:").GetByRole(AriaRole.Link);
            var requestUrl = await demoLink.GetAttributeAsync("href");
            Assert.False(string.IsNullOrWhiteSpace(requestUrl));
            await Expect(demoLink).ToHaveTextAsync(requestUrl);
            return requestUrl;
        });

        await Expect(page.GetByText("Succeeded", new() { Exact = true }))
            .ToBeVisibleAsync(new() { Timeout = 30_000 });
    }

    [Fact]
    public async Task CannotExecuteForbiddenLoopbackUrlThroughForwardProxy()
    {
        var page = await RequestExecutionAsync(_ => Task.FromResult("http://127.0.0.1/"));

        await Expect(page.GetByText("Failed", new() { Exact = true }))
            .ToBeVisibleAsync(new() { Timeout = 30_000 });
    }
}
