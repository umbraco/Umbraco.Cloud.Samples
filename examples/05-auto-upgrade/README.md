# 05: Scheduled Umbraco upgrades with Dependabot

## Overview

A scheduled pipeline runs [Dependabot](https://github.com/dependabot/cli) to find **minor and patch** updates of the **Umbraco packages** in your website, and then either:

1. **Opens a pull request** (`auto-upgrade-pr.yml`). The pipeline checks that the website builds with the updates, and opens one pull request, or updates the one that is already open. You review and merge it, and your regular deploy pipeline takes it from there.
2. **Updates in place and deploys** (`auto-upgrade-deploy.yml`). The pipeline builds the website with the updates, deploys it to Live with a standard deployment, and then commits the updates to the default branch. Nobody reviews the change.

Both pipelines run the same Dependabot job, for both CI systems:

| File | CI system | Copy to |
|------|-----------|---------|
| [`github-actions/auto-upgrade-pr.yml`](github-actions/auto-upgrade-pr.yml) | GitHub Actions | `.github/workflows/auto-upgrade-pr.yml` |
| [`github-actions/auto-upgrade-deploy.yml`](github-actions/auto-upgrade-deploy.yml) | GitHub Actions | `.github/workflows/auto-upgrade-deploy.yml` |
| [`azure-pipelines/auto-upgrade-pr.yml`](azure-pipelines/auto-upgrade-pr.yml) | Azure Pipelines | `pipelines/auto-upgrade-pr.yml` |
| [`azure-pipelines/auto-upgrade-deploy.yml`](azure-pipelines/auto-upgrade-deploy.yml) | Azure Pipelines | `pipelines/auto-upgrade-deploy.yml` |
| [`dependabot/umbraco-updates.yml`](dependabot/umbraco-updates.yml) | Both | `.github/dependabot/umbraco-updates.yml` (GitHub) or `dependabot/umbraco-updates.yml` (Azure) |
| [`scripts/run-dependabot.sh`](scripts/run-dependabot.sh) | Both | `.github/scripts/` (GitHub) or `scripts/` (Azure) |
| [`scripts/apply-updates.sh`](scripts/apply-updates.sh) | Both | `.github/scripts/` (GitHub) or `scripts/` (Azure) |

Use one of the two pipelines, not both: they would upgrade the same packages.

```
1. Pull request
   schedule ──► Dependabot ──► apply updates ──► dotnet build ──► push auto-upgrade/umbraco ──► open or update PR
   (read-only)                                                    (write)                       you merge it

2. Update in place
   schedule ──► Dependabot ──► apply updates ──► dotnet publish ──► artifacts create ──► deployments create ──► commit to main
   (read-only)                                                      (Live, standard deployment)              (write)
```

> [!IMPORTANT]
> The Dependabot CLI job file format isn't formally documented yet, and can still change. Pin the Dependabot CLI version you have tested.

## What gets updated

The Dependabot job in [`dependabot/umbraco-updates.yml`](dependabot/umbraco-updates.yml) is limited to:

- **Umbraco packages only.** `allowed-updates` lists the package prefixes published by Umbraco HQ: `Umbraco.Cms*`, `Umbraco.Cloud.*`, `Umbraco.Deploy*`, `Umbraco.Forms*`, `Umbraco.Commerce*`, `Umbraco.Workflow*`, `Umbraco.UIBuilder*` and `Umbraco.StorageProviders*`. Other packages, including community packages such as `Umbraco.Community.*`, are left alone.
- **Minor and patch versions only.** An `ignore-conditions` rule skips every `semver-major` update, so a site on Umbraco 17 stays on 17.x. Major upgrades need a planned upgrade.
- **One change for all of them.** A dependency group puts every Umbraco update in one pull request or commit, so products that are released together, such as CMS and Forms, move together.

## Prerequisites

- An Umbraco Cloud project that uses Artifact Deployments.
- Your website's packages in a `.csproj` or `Directory.Packages.props` (central package management). Dependabot updates these files and `packages.lock.json`, when you use one.
- Docker on the build agent. The Dependabot CLI runs the updater in a container. The GitHub-hosted and Microsoft-hosted `ubuntu-latest` agents have Docker.
- For **update in place**: the project ID and the CI/CD API key from the Cloud Portal.

## Setup

### GitHub Actions

1. Copy the files as shown in the table above. Copy only the workflow you want.
2. In `umbraco-updates.yml`, set `directory` to the folder with your `.sln`, `.csproj` or `Directory.Packages.props`.
3. In the workflow, change `PROJECT_PATH` to your website's `.csproj`.
4. **Pull request workflow:** in **Settings** > **Actions** > **General**, select **Allow GitHub Actions to create and approve pull requests**.
5. **Deploy workflow:**
   - Create a GitHub environment named `umbraco-cloud-live` with the secret `UMBRACO_CLOUD_API_KEY` and the variable `UMBRACO_CLOUD_PROJECT_ID`, as in [02](../02-github-actions-simple). Don't add required reviewers.
   - The workflow pushes to the default branch with `GITHUB_TOKEN`. If the branch is protected, allow GitHub Actions to bypass the rule, or push with a GitHub App token instead.

### Azure Pipelines

1. Copy the files as shown in the table above, and create a pipeline from the YAML file you want.
2. In `umbraco-updates.yml`, set `directory` to the folder with your `.sln`, `.csproj` or `Directory.Packages.props`.
3. In the pipeline, change `projectPath` to your website's `.csproj`, and the schedule's branch if your default branch isn't `main`.
4. In **Project settings** > **Repositories** > your repository > **Security**, give the build service (`<project> Build Service (<organization>)`) these permissions:

   | Pipeline | Permissions |
   |----------|-------------|
   | Pull request | **Contribute**, **Create branch**, **Contribute to pull requests** |
   | Deploy | **Contribute**, and **Bypass policies when pushing** if the branch has branch policies |

5. **Deploy pipeline:** create a variable group named `umbraco-cloud` with `UMBRACO_CLOUD_PROJECT_ID` and `UMBRACO_CLOUD_API_KEY` (secret), as in [01](../01-azure-pipelines-simple). Azure DevOps creates the environment `umbraco-cloud-live` on the first run. Don't add an approval to it.

## How it works

Both pipelines split the work into a read-only part and a part that writes, so code from packages never runs with write access:

1. **Run Dependabot (read-only).** `run-dependabot.sh` downloads a pinned version of the Dependabot CLI, checks its checksum, and runs the job with `--local .`, so Dependabot reads the files from the checkout. The result is a list of proposed updates in JSON lines. The script fails when Dependabot reports an error, so a broken run never looks like "no updates".
2. **Apply the updates (read-only).** `apply-updates.sh` writes the updated files to the working tree, and saves the title, description and commit message Dependabot generated. When nothing changed, the pipeline stops here: the packages are up to date.
3. **Build (read-only).** The pull request pipeline runs `dotnet build`. The deploy pipeline runs `dotnet publish`. The changes are stored as a patch for the next job.

Then, for the **pull request** pipeline:

4. **Push and open the pull request (write).** The pipeline applies the patch to a fresh `auto-upgrade/umbraco` branch from the default branch, force-pushes it, and opens a pull request, or updates the title and description of the open one. The next run rebuilds the branch, so the pull request always proposes the latest versions.

And for the **deploy** pipeline:

4. **Deploy (Live).** `umbraco cloud artifacts create` and `umbraco cloud deployments create` deploy the website, as in [01](../01-azure-pipelines-simple) and [02](../02-github-actions-simple). This is a standard deployment, so Live restarts with the new version.
5. **Commit (write).** Once the deployment succeeded, the pipeline commits the patch to the default branch, so the repository matches what Live runs. If the deployment fails, nothing is committed, and the next scheduled run tries again. The commit doesn't start your regular deploy again: pushes with `GITHUB_TOKEN` don't start workflows, and the Azure Pipelines commit message has `[skip ci]`.

## Things to know

- **Update in place has no review.** A minor or patch release can still change behaviour. Use update in place for sites where a short outage after a bad release is acceptable, and a fix forward is quick. For other sites, use the pull request pipeline.
- **Live restarts.** A standard deployment restarts Live, and database migrations of the new version run when it starts. Schedule the run at a quiet time. The schedules are in UTC on both CI systems.
- **Pull requests from `GITHUB_TOKEN` don't start workflows.** Your regular pull request checks don't run on the upgrade pull request. That's why the workflow builds the website itself. To run your checks, create the pull request with a GitHub App token instead.
- **Branch moved during the run.** The deploy pipeline deploys the commit it started from. If someone pushed to the branch in the meantime, the commit job warns, and still commits the updates on top. If the new commits changed the same lines, the commit fails, and you commit the updates by hand.
- **One deployment at a time.** The GitHub deploy workflow uses the same `concurrency` group as [02](../02-github-actions-simple). In Azure DevOps, add an **Exclusive lock** check to the `umbraco-cloud-live` environment so the two pipelines don't deploy at the same time.

## Customise

- **Schedule.** Change the `cron` expression. The examples run on Mondays; the pull request pipeline at 05:00 UTC, the deploy pipeline at 02:00 UTC.
- **Packages.** Remove the products you don't use from `allowed-updates`, or add your own prefixes. Keep the `ignore-conditions` rule to stay on minor and patch versions.
- **Patch versions only.** Add `version-update:semver-minor` to `update-types` in `ignore-conditions`.
- **Wait before upgrading.** Uncomment `cooldown` in the job file, so Dependabot only proposes versions that have been out for a few days.
- **Private feeds.** Add a `nuget_feed` credential to the job file, as shown in its comments, and pass the token as an environment variable to `run-dependabot.sh`.
- **Check Live after the deployment.** Add a smoke check after the deploy step, such as `smoke-check.sh` from [03](../03-rolling-updates).
- **Deploy to a test environment first.** In the deploy pipeline, deploy the same `artifactId` to a test environment, check it, and then deploy to Live.
- **Hosted Dependabot on GitHub.** For the pull request scenario only, GitHub's built-in Dependabot version updates can do the same with a `.github/dependabot.yml` (`allow`, `ignore` with `update-types`, and `groups`). This example uses the Dependabot CLI so both CI systems, and both pipelines, share one job.
