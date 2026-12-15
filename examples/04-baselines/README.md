# 04: Baseline projects

## Overview

On Git Deployments, Umbraco Cloud links a Baseline project to its child projects and pushes changes from the baseline to the children. Artifact Deployments projects have no Git repository on the environment, so the built-in Baseline feature isn't available. You can build a similar setup yourself, and this example shows the pipelines for it.

The setup keeps the baseline and all children in **one repository**:

| Branch | Umbraco Cloud project | Holds |
|--------|-----------------------|-------|
| `baseline` | The baseline project | Shared code, schema, package versions, and the pipeline files |
| `child/customer-a` | The project of the child `customer-a` | The baseline, plus code and configuration only this child needs |
| `child/customer-b`, … | One project per child | Same as above |

Every project, the baseline included, is a standalone Artifact Deployments project with its own project ID and API key. Umbraco Cloud doesn't know the projects belong together.

Changes reach the children through merges:

```
change ──► PR into baseline ──► PR from baseline into child/customer-a ──► merge ──► pipeline deploys customer-a
                            └─► PR from baseline into child/customer-b ──► merge ──► pipeline deploys customer-b
```

The example has two scenarios, for GitHub Actions and Azure Pipelines:

| Scenario | GitHub Actions | Azure Pipelines |
|----------|----------------|-----------------|
| Shared build and deploy of one child | [`deploy-child-template.yml`](github-actions/deploy-child-template.yml) (reusable workflow) | [`templates/deploy-child.yml`](azure-pipelines/templates/deploy-child.yml) (jobs template) |
| 1. One pipeline that rolls out all children | [`rollout-all-children.yml`](github-actions/rollout-all-children.yml) | [`rollout-all-children.yml`](azure-pipelines/rollout-all-children.yml) |
| 2. A pipeline per child | [`deploy-child.yml`](github-actions/deploy-child.yml) | [`deploy-customer-a.yml`](azure-pipelines/deploy-customer-a.yml), one copy per child |

Both scenarios use the same shared file, so a child is built and deployed the same way whichever scenario you pick.

The example assumes that:

- **Each child has one environment: Live.** The pipelines deploy straight to it. For more environments, see [Customise](#customise).
- **Deployments are standard deployments.** The environment restarts while the new version starts. For deployments without downtime, see [03: Rolling updates](../03-rolling-updates).
- **You open the pull requests from `baseline` into the child branches** yourself, or with your own automation. The pipelines start once the pull request is merged.

> [!IMPORTANT]
> The Umbraco CLI is a pre-release. Its options and output can still change before a stable release.

## Choose a scenario

| | 1. One pipeline for all children | 2. A pipeline per child |
|-|----------------------------------|-------------------------|
| Good fit when | One team owns every child project | Children have different owners or release schedules |
| Starts | Manually, after the baseline is merged into the child branches | Automatically, on a merge into a child branch |
| Access to API keys | The one pipeline can use every child's API key | Each run can only use its own child's API key |
| A failing child | Doesn't stop the other children, but you follow up in one run | Only affects that child's run |
| Run time | Grows with the number of children | Constant per child |
| Maintenance | One pipeline file | One pipeline per child, from a shared template |

Use one scenario per repository. With both, a merge into a child branch deploys that child, and the rollout deploys it again.

## Prerequisites

- An Umbraco Cloud project that uses Artifact Deployments for the baseline and for every child. Create each through the normal Create Project wizard.
- The project ID and the CI/CD API key of every project, from **Deployments** > **Pipelines** in the Cloud Portal.
- One repository with a `baseline` branch and a `child/<name>` branch for every child. Child names use lowercase letters, digits and hyphens, for example `customer-a`.

## Setup

### GitHub Actions

1. On the `baseline` branch, copy to `.github/workflows/`:
   - `deploy-child-template.yml`, and
   - `rollout-all-children.yml` (scenario 1) **or** `deploy-child.yml` (scenario 2).

   Merge `baseline` into every child branch, so the files are there too.
2. In **Settings** > **Environments**, create an environment named `umbraco-cloud-<name>` for every child, for example `umbraco-cloud-customer-a`. For scenario 2, also create `umbraco-cloud-baseline` for the baseline project. Add these to every environment:

   | Name | Type | Value |
   |------|------|-------|
   | `UMBRACO_CLOUD_API_KEY` | Secret | The CI/CD API key of that project |
   | `UMBRACO_CLOUD_PROJECT_ID` | Variable | The project ID of that project |

   Use the same names in every environment. The deploy job picks the environment, and with it the right project.
3. Under **Deployment branches and tags** of every environment, limit which branches can deploy to it:
   - Scenario 1: the branch you start the rollout from, `baseline`.
   - Scenario 2: that child's branch only, for example `child/customer-a`.
4. Scenario 1: change the `CHILDREN` list in `rollout-all-children.yml`. The first child is the pilot.
5. Change the default of `project-path` in `deploy-child-template.yml` to your website's `.csproj`.

### Azure Pipelines

1. On the `baseline` branch, copy to `pipelines/`:
   - `templates/deploy-child.yml`, and
   - `rollout-all-children.yml` (scenario 1) **or** `deploy-customer-a.yml` (scenario 2). For scenario 2, make a copy per child, for example `deploy-customer-b.yml`, and change the branch and the child name in each. For the baseline project, add `deploy-baseline.yml` with the branch `baseline` and the child `baseline`.

   Merge `baseline` into every child branch, so the files are there too.
2. In **Pipelines** > **Library**, create a variable group named `umbraco-cloud-<name>` for every child (and `umbraco-cloud-baseline` for scenario 2), with:

   | Variable | Value | Secret |
   |----------|-------|--------|
   | `UMBRACO_CLOUD_PROJECT_ID` | The project ID of that project | No |
   | `UMBRACO_CLOUD_API_KEY` | The CI/CD API key of that project | **Yes** |

3. Scenario 1: change the `children` and `pilot` parameters in `rollout-all-children.yml`.
4. Change the default of `projectPath` in `templates/deploy-child.yml` to your website's `.csproj`.
5. In **Pipelines**, create the pipelines from the files on the `baseline` branch:
   - Scenario 1: one pipeline from `rollout-all-children.yml`.
   - Scenario 2: one pipeline per child, each from its own `deploy-<name>.yml`.

   The first run asks you to authorise the variable groups and environments. In scenario 2, authorise each pipeline for its own child's variable group and environment only. Azure DevOps creates the environments `umbraco-cloud-<name>` on the first run.

## How it works

### The shared build and deploy

The shared file builds one branch and deploys it to one project, in two jobs:

1. **Build.** Checks out the branch, publishes the website with `dotnet publish`, and stores the output as the pipeline artifact `site-<child>`. Every child gets its own artifact, because the rollout builds several children in one run.
2. **Deploy.** Runs against the environment `umbraco-cloud-<child>` (a GitHub environment, or an Azure DevOps environment plus the variable group of the same name), which provides the child's project ID and API key.
   - Installs the Umbraco CLI as a .NET tool.
   - Uploads the website with `umbraco cloud artifacts create` and reads the `artifactId` from the JSON output.
   - Deploys the artifact with `umbraco cloud deployments create --artifact-id <id> --environment live`. The command waits until the deployment completes, and fails the job when the deployment fails (exit code `3`) or doesn't complete within the timeout (exit code `4`).

Keep the shared file on the `baseline` branch. A change to it reaches every child with the next baseline merge.

### Scenario 1: one pipeline that rolls out all children

You start the rollout manually from the `baseline` branch, after merging the baseline into the child branches. The pipeline builds every child from its own branch, so each child gets its own code and configuration.

1. **Pilot.** Deploys the pilot child first.
2. **Roll out.** When the pilot succeeds, deploys the other children in parallel. A failing child doesn't stop the others. The run shows which children failed, so you can fix them and deploy them again.

To deploy one child, for example after fixing it, start the pipeline with the child's name instead of `all`.

- **GitHub Actions.** The `plan` job splits the `CHILDREN` list into the pilot and the rest. The `pilot` and `rollout` jobs call the reusable workflow in a matrix, with `fail-fast: false`. `max-parallel` limits how many children deploy at the same time.
- **Azure Pipelines.** The `Pilot` stage holds the pilot's jobs, and the `Roll out` stage holds the jobs of the other children. The jobs of each child are independent, so they run in parallel, limited by the number of agents you have.

### Scenario 2: a pipeline per child

A merge into a child branch starts a run that deploys that child only.

- **GitHub Actions.** `deploy-child.yml` runs on a push to `baseline` or any `child/*` branch. The `resolve` job turns the branch name into the child name (`child/customer-a` becomes `customer-a`), and the deploy job uses the environment of that child only. The deployment branch rule on each environment makes sure only that child's branch can use its API key.
- **Azure Pipelines.** Each child has its own pipeline, triggered by its own branch. Because each pipeline is authorised for one variable group and one environment, it can only use its own child's API key.

## Things to know

- **Branch policies.** Restrict who can push to `baseline`, because a change there affects every child. Require pull requests and reviews into `baseline` and into the child branches, and limit push rights on each child branch to the people responsible for that child.
- **Read access.** Branch policies control who can change a branch, not who can read it. Everyone with read access to the repository can see every child's code. If children belong to different customers whose code must stay separate, use a repository per child instead.
- **Merge regularly.** Child branches that fall behind the baseline collect more merge conflicts. Keep shared schema, such as Document Types, on `baseline`, and limit schema on child branches to what only that child needs.
- **Upgrades.** Umbraco Cloud doesn't upgrade Artifact Deployments projects automatically. Update the package versions on `baseline`, then merge the upgrade into each child branch. Roll it out to the pilot first.
- **No Cloud Portal overview.** The Cloud Portal doesn't show which projects are children of a baseline. The `CHILDREN` list, the pipelines, and the branches are your overview.

## Customise

- **Approvals.** Add required reviewers (GitHub) or an approval check (Azure DevOps) to a child's environment. That child's deploy job then waits for approval.
- **More environments per child.** Add a deploy job per environment, for example a test environment before Live. Upload the artifact once in the first deploy job and pass the `artifactId` to the next, so every environment gets the same build, as described in [01](../01-azure-pipelines-simple) and [02](../02-github-actions-simple).
- **Rolling updates.** Replace the deploy job in the shared file with the steps from [03: Rolling updates](../03-rolling-updates).
- **Per-child settings.** To give a child a different project path or .NET version, add it to that child's entry in the `CHILDREN` list or `children` parameter, and pass it to the shared file.
- **Deployment timeout.** `deployments create` waits up to 15 minutes for the deployment to complete. Add `--timeout 30m` for a site that takes longer to start.
- **Pin the CLI version.** The pipelines install the latest prerelease. Add `--version <x.y.z>` to `dotnet tool install` when a stable version is on NuGet.
