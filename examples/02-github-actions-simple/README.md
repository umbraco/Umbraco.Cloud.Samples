# 02: Simple deployment with GitHub Actions

## Overview

This workflow builds an Umbraco website, uploads it to Umbraco Cloud as an artifact, and deploys it to one environment. It uses a standard deployment, so the environment restarts while the new version starts. For a deployment without downtime, see [03: Rolling updates](../03-rolling-updates).

```
build job                       deploy job (GitHub environment)
dotnet publish ──► workflow ──► umbraco cloud artifacts create ──► umbraco cloud deployments create
                   artifact
```

> [!IMPORTANT]
> The Umbraco CLI is a pre-release. Its options and output can still change before a stable release.

## Prerequisites

- An Umbraco Cloud project that uses Artifact Deployments.
- The project ID and the CI/CD API key from the Cloud Portal.
- A GitHub repository with your Umbraco website.

## Setup

1. Copy `deploy.yml` to `.github/workflows/deploy.yml` in your repository.
2. In **Settings** > **Environments**, create an environment named `umbraco-cloud-live`.
3. Add these to the environment, or to the repository:

   | Name | Type | Value |
   |------|------|-------|
   | `UMBRACO_CLOUD_API_KEY` | Secret | The CI/CD API key |
   | `UMBRACO_CLOUD_PROJECT_ID` | Variable | The project ID |

4. Change `PROJECT_PATH` to your website's `.csproj`, and `ENVIRONMENT_ALIAS` to the environment you deploy to.

## How it works

1. **build job.** Publishes the website with `dotnet publish` and stores the output as the workflow artifact `site`. `include-hidden-files` keeps files such as `.well-known/` in the upload.
2. **deploy job.** Runs in the GitHub environment `umbraco-cloud-live`.
   - Installs the Umbraco CLI as a .NET tool.
   - Uploads the published website with `umbraco cloud artifacts create` and reads the `artifactId` from the JSON output.
   - Deploys the artifact with `umbraco cloud deployments create --artifact-id <id> --environment <alias>`, and writes the result to the job summary. The command waits until the deployment completes, and fails the step when the deployment fails (exit code `3`) or doesn't complete within the timeout (exit code `4`).

The `concurrency` group makes sure only one deployment runs at a time. A second run waits instead of cancelling the first.

## Customise

- **Approvals.** Add required reviewers to the `umbraco-cloud-live` environment. The deploy job then waits for approval.
- **More environments.** Add a job per environment, for example `deploy-stage`, then `deploy-live` with `needs: deploy-stage`. Upload the artifact once in the first job, expose the `artifactId` as a job output, and deploy the same artifact in the later jobs.
- **Deployment timeout.** `deployments create` waits up to 15 minutes for the deployment to complete. Add `--timeout 30m` for a site that takes longer to start.
- **Pin the CLI version.** The workflow installs the latest prerelease. Add `--version <x.y.z>` to `dotnet tool install` when a stable version is on NuGet.
