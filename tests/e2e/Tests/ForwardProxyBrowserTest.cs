using Microsoft.Playwright;

using e2e.Attributes;
using e2e.Fixtures;

namespace e2e.Tests;

[WithTestName]
[Collection(nameof(AppFixture))]
public sealed class ForwardProxyBrowserTest(AppFixture fixture) : BrowserE2ETest(fixture)
{
    private async Task AssertExecutionAsync(Func<IPage, Task<string>> getRequestUrl, string expectedResult)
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

        var jobRow = page.GetByRole(AriaRole.Row).Filter(new() { HasText = jobName });
        Uri? deleteUri = null;
        var executionPassed = false;
        try
        {
            await Expect(jobRow).ToBeVisibleAsync();
            var editPath = await jobRow.GetByRole(AriaRole.Link, new() { Name = "Edit", Exact = true }).GetAttributeAsync("href");
            Assert.NotNull(editPath);
            Assert.EndsWith("/edit", editPath);
            deleteUri = new Uri(Fixture.Target.UIBaseUri, editPath[..^"/edit".Length] + "/delete");

            await jobRow.GetByRole(AriaRole.Link, new() { Name = "Executions" }).ClickAsync();
            await page.GetByRole(AriaRole.Button, new() { Name = "Request to run the job" }).ClickAsync();
            await Expect(page.GetByText(expectedResult, new() { Exact = true }))
                .ToBeVisibleAsync(new() { Timeout = 30_000 });
            executionPassed = true;
        }
        finally
        {
            if (deleteUri is not null)
            {
                try
                {
                    await page.GotoAsync(deleteUri.AbsoluteUri);
                    await page.GetByRole(AriaRole.Button, new() { Name = "Delete", Exact = true }).ClickAsync();
                    await Expect(page.GetByRole(AriaRole.Heading, new() { Name = "Jobs list" })).ToBeVisibleAsync();
                    await Expect(jobRow).ToHaveCountAsync(0);
                }
                catch (Exception) when (!executionPassed)
                {
                    TestContext.Current.AddWarning("Could not clean up the job after an execution test failure.");
                }
            }
        }
    }

    [Fact]
    public async Task CanExecuteDemoUrlShownOnHomePageThroughForwardProxy()
    {
        await AssertExecutionAsync(async home =>
        {
            var demoLink = home.GetByText("Demo URL for job definitions:").GetByRole(AriaRole.Link);
            var requestUrl = await demoLink.GetAttributeAsync("href");
            Assert.False(string.IsNullOrWhiteSpace(requestUrl));
            await Expect(demoLink).ToHaveTextAsync(requestUrl);
            return requestUrl;
        }, "Succeeded");
    }

    [Fact]
    public async Task CannotExecuteForbiddenLoopbackUrlThroughForwardProxy()
    {
        await AssertExecutionAsync(_ => Task.FromResult("http://127.0.0.1/"), "Failed");
    }
}
