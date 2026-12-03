# 01: Simple deployment with Azure Pipelines

## Overview

This pipeline builds an Umbraco website, uploads it to Umbraco Cloud as an artifact, and deploys it to one environment. It uses a standard deployment, so the environment restarts while the new version starts. For a deployment without downtime, see [03: Rolling updates](../03-rolling-updates).

```
Build stage                     Deploy stage (Azure DevOps environment)
dotnet publish ──► pipeline ──► umbraco cloud artifacts create ──► umbraco cloud deployments create
                   artifact
```

> [!IMPORTANT]
> The Umbraco CLI is a pre-release. Its options and output can still change before a stable release.

## Prerequisites

- An Umbraco Cloud project that uses Artifact Deployments.
- The project ID and the CI/CD API key from the Cloud Portal.
- An Azure DevOps project with permission to create pipelines, variable groups and environments.

## Setup

1. Copy `azure-pipelines.yml` to your repository.
2. In **Pipelines** > **Library**, create a variable group named `umbraco-cloud` with these variables:

   | Variable | Value | Secret |
   |----------|-------|--------|
   | `UMBRACO_CLOUD_PROJECT_ID` | The project ID | No |
   | `UMBRACO_CLOUD_API_KEY` | The CI/CD API key | **Yes** |

3. Change the `projectPath` variable to your website's `.csproj`, and `environmentAlias` to the environment you deploy to.
4. In **Pipelines**, create a new pipeline from the existing `azure-pipelines.yml` file. The first run asks you to authorise the variable group and the environment.

## How it works

1. **Build stage.** Publishes the website with `dotnet publish` and stores the output as the pipeline artifact `site`.
2. **Deploy stage.** Runs as a deployment job against the Azure DevOps environment `umbraco-cloud-<alias>`. Azure DevOps creates the environment on the first run.
   - Installs the Umbraco CLI as a .NET tool.
   - Uploads the published website with `umbraco cloud artifacts create` and reads the `artifactId` from the JSON output.
   - Deploys the artifact with `umbraco cloud deployments create --artifact-id <id> --environment <alias>`. The command waits until the deployment completes, and fails the step when the deployment fails (exit code `3`) or doesn't complete within the timeout (exit code `4`).

The API key is a secret variable. Azure Pipelines does not pass secret variables to scripts automatically, so the deploy step maps both variables in its `env:` block.

## Customise

- **Approvals.** In **Pipelines** > **Environments**, open `umbraco-cloud-<alias>` and add an approval check. The Deploy stage then waits for approval.
- **More environments.** Copy the Deploy stage for each environment, for example `stage`, then `live`. Upload the artifact once in the first stage, and pass the `artifactId` to the later stages as an output variable, so every environment gets the same build.
- **Deployment timeout.** `deployments create` waits up to 15 minutes for the deployment to complete. Add `--timeout 30m` for a site that takes longer to start.
- **Pin the CLI version.** The pipeline installs the latest prerelease. Add `--version <x.y.z>` to `dotnet tool install` when a stable version is on NuGet.
