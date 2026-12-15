# Umbraco Cloud Samples

Reference CI/CD pipelines for deploying to [Umbraco Cloud](https://umbraco.com/products/umbraco-cloud/) with **Artifact Deployments** and the [Umbraco CLI](https://github.com/umbraco/Umbraco.Cli).

With Artifact Deployments, your own pipeline builds and publishes the website, uploads the output to Umbraco Cloud as an artifact, and deploys that artifact to an environment. The examples in this repository show how to do that in common CI systems, and are used as reference material for the Umbraco Cloud documentation.

> [!IMPORTANT]
> The examples use the `umbraco cloud` commands of the Umbraco CLI (`umbraco cloud artifacts create`, `umbraco cloud deployments create`, …). The CLI is a pre-release, published to the Umbraco pre-releases feed on MyGet, and its options and output can still change before a stable release.

## Examples

| # | Example | CI system | Scenario |
|---|---------|-----------|----------|
| 01 | [Simple deployment](examples/01-azure-pipelines-simple) | Azure Pipelines | Build, upload an artifact, deploy it to one environment |
| 02 | [Simple deployment](examples/02-github-actions-simple) | GitHub Actions | Build, upload an artifact, deploy it to one environment |
| 03 | [Rolling updates](examples/03-rolling-updates) | GitHub Actions and Azure Pipelines | Deploy to the deployment slot, check it, then swap or reject |
| 04 | [Baseline projects](examples/04-baselines) | GitHub Actions and Azure Pipelines | Deploy a baseline and its child projects from one repository: all children in one pipeline, or a pipeline per child |
| 05 | [Scheduled Umbraco upgrades](examples/05-auto-upgrade) | GitHub Actions and Azure Pipelines | Dependabot finds minor and patch updates of Umbraco packages, then opens a pull request or deploys them to Live |

## Prerequisites

- An Umbraco Cloud project that uses Artifact Deployments.
- The project ID and the CI/CD API key, from the Cloud Portal.
- The [.NET SDK](https://dotnet.microsoft.com/download) 10 or later on the build agent.
- The Umbraco CLI, which every pipeline installs as a .NET tool:

  ```bash
  dotnet tool install --global Umbraco.Cli --prerelease \
    --add-source https://www.myget.org/F/umbracoprereleases/api/v3/index.json
  ```

## Conventions

All examples follow the same conventions, so you can compare them side by side.

- **Self-contained.** Each example folder has everything it needs. Copy one folder into your own repository; examples do not share files.
- **Secrets only as environment variables.** The CLI reads `UMBRACO_CLOUD_API_KEY` and `UMBRACO_CLOUD_PROJECT_ID` from the environment. Store the API key in your CI system's secret store, and never commit it.
- **Upload once, deploy by ID.** The pipeline uploads the published output once with `umbraco cloud artifacts create`, and deploys that artifact by its ID. Every environment gets exactly the same build.
- **Explicit environment.** Every `deployments` command that acts on an environment gets its alias with `--environment` (`-e`).
- **Machine-readable output.** Commands run with `--output json --no-progress`, and the pipeline reads values such as `artifactId` and `deploymentId` with `jq`.
- **Exit codes.** The CLI waits for each deployment and fails the step when it doesn't succeed: `3` when the deployment failed, `4` when it timed out waiting (the deployment continues on Umbraco Cloud), `5` when Umbraco Cloud rejected the credentials.
- **Fail fast.** Scripts run in bash with `pipefail`, so a failing CLI call fails the step.
- **Placeholder project.** Pipelines build `src/MySite/MySite.csproj`. Change the project path variable to match your repository.

Workflow files live inside `examples/`, not in `.github/workflows/` of this repository, so they never run here. Each example README says where to copy the file.

## Repository structure

```
examples/
  01-azure-pipelines-simple/       Azure Pipelines: build and deploy
  02-github-actions-simple/        GitHub Actions: build and deploy
  03-rolling-updates/              Deploy to a slot, check, swap or reject
    github-actions/
    azure-pipelines/
    scripts/
  04-baselines/                    Baseline and child projects, one branch per child
    github-actions/
    azure-pipelines/
  05-auto-upgrade/                 Scheduled Umbraco upgrades: pull request or deploy in place
    github-actions/
    azure-pipelines/
    dependabot/
    scripts/
```

## Adding an example

1. Create a folder named `examples/NN-<ci-system>-<scenario>`, using the next free number.
2. Keep it self-contained: pipeline files, any scripts, and a `README.md`.
3. Structure the README with these sections: **Overview**, **Prerequisites**, **Setup**, **How it works**, **Customise**.
4. Add the example to the table above.

## Related

- [Umbraco CLI](https://github.com/umbraco/Umbraco.Cli)
- Umbraco Cloud documentation: Artifact Deployments and Rolling Updates (link to follow once published)
