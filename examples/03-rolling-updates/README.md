# 03: Rolling updates (deploy and swap)

## Overview

With Rolling Updates, Live keeps serving visitors while the new version starts on a separate **deployment slot**. The pipeline checks the slot, and then swaps it live. If the check fails, the pipeline rejects the deployment and Live keeps running the current version.

This example has the same flow for two CI systems:

| File | CI system | Copy to |
|------|-----------|---------|
| [`github-actions/deploy-rolling.yml`](github-actions/deploy-rolling.yml) | GitHub Actions | `.github/workflows/deploy-rolling.yml` |
| [`azure-pipelines/azure-pipelines.yml`](azure-pipelines/azure-pipelines.yml) | Azure Pipelines | `azure-pipelines.yml` |
| [`scripts/smoke-check.sh`](scripts/smoke-check.sh) | Both | `.github/scripts/smoke-check.sh` (GitHub) or `scripts/smoke-check.sh` (Azure) |

```
build ──► artifacts create ──► deployments create --slot ──► smoke check slot
                                                                            │
                                                          passes ───────────┼─────────── fails / cancelled
                                                            │                            │
                                                  deployments swap               deployments reject
                                                            │                    (Live unchanged)
                                                    smoke check Live
```

> [!IMPORTANT]
> The Umbraco CLI is a pre-release. Its options and output can still change before a stable release. See [Open points](#open-points).

## Prerequisites

- An Umbraco Cloud project that uses Artifact Deployments.
- Rolling Updates enabled for the Live environment in the Cloud Portal. Rolling Updates need a Dedicated plan.
- The project ID and the CI/CD API key from the Cloud Portal.
- A health check path configured in the Cloud Portal, if your front page doesn't return `200 OK`. Umbraco Cloud runs the health check against the slot before it moves traffic.

## Setup

### GitHub Actions

1. Copy the files as shown in the table above, and make the script executable (`git update-index --chmod=+x .github/scripts/smoke-check.sh`).
2. Create a GitHub environment named `umbraco-cloud-live`, and add:

   | Name | Type | Value |
   |------|------|-------|
   | `UMBRACO_CLOUD_API_KEY` | Secret | The CI/CD API key |
   | `UMBRACO_CLOUD_PROJECT_ID` | Variable | The project ID |
   | `UMBRACO_CLOUD_LIVE_URL` | Variable | The Live URL, for example `https://www.example.com` |
   | `UMBRACO_CLOUD_BASIC_AUTH` | Secret | Optional. `user:password` when Live uses basic authentication |

3. Change `PROJECT_PATH` to your website's `.csproj`.

### Azure Pipelines

1. Copy the files as shown in the table above, and make the script executable.
2. Create a variable group named `umbraco-cloud` with `UMBRACO_CLOUD_PROJECT_ID`, `UMBRACO_CLOUD_API_KEY` (secret), `UMBRACO_CLOUD_LIVE_URL` and, when Live uses basic authentication, `UMBRACO_CLOUD_BASIC_AUTH` (secret). Without basic authentication, remove the `SMOKE_BASIC_AUTH` lines from the pipeline.
3. Change the `projectPath` variable to your website's `.csproj`.
4. Create a pipeline from the file. Azure DevOps creates the environment `umbraco-cloud-live` on the first run.

## How it works

1. **Build.** Publishes the website and writes the commit SHA to `wwwroot/build-info.txt`. The smoke check uses this build marker to prove that a URL runs this exact build.
2. **Upload.** `umbraco cloud artifacts create --path publish` uploads the published website and returns the `artifactId`.
3. **Deploy to the slot.** `umbraco cloud deployments create --artifact-id <id> --environment live --slot --no-wait` starts the new version on the deployment slot and returns the `deploymentId` straight away, so the pipeline has it before anything can time out. `umbraco cloud deployments status --deployment-id <id> --wait` then waits until the deployment is `AwaitingSwap`, and returns the `slotUrl`. `--max-swap-wait 30m` makes Umbraco Cloud reject the deployment if nothing swaps it within 30 minutes (whole minutes from `1m` to `24h`; the default is `2h`).
4. **Check the slot.** `smoke-check.sh` retries until the slot returns `200` and serves the expected build marker. Replace or extend it with your own checks, such as end-to-end tests.
5. **Swap.** `umbraco cloud deployments swap --environment live --deployment-id <id>` moves traffic to the new version once the Cloud health check passes. The pipeline then checks Live.
6. **Reject on failure.** If any step before the swap fails, or the run is cancelled, the pipeline runs `umbraco cloud deployments reject --environment live --deployment-id <id>`. Live keeps running the current version. The pipeline records the deployment ID as soon as the deployment starts, so it can always reject the right deployment.

The pipelines pass the deployment ID to `swap` and `reject`, so only the deployment the pipeline checked can go live.

| Command | Exit code 0 | Otherwise |
|---------|-------------|-----------|
| `swap` | The new version is live (`Completed`) | `3` when it wasn't swapped and Live still runs the previous version; `1` when the swap failed and the new version is, or may be, live |
| `reject` | Live still runs the previous version | `1` when a swap was carried out before the reject, or the new version is, or may be, live |

## Things to know

- **The slot uses the Live database.** Database and content migrations run against the Live database as soon as the new version starts on the slot, before the swap. Content edits made on the slot also affect Live.
- **Make database changes backward compatible.** Split breaking schema changes, such as renaming or dropping a column, into two deployments: first *expand* (add the new structure), then *contract* (remove the old one).
- **Major upgrades.** For major upgrades of Umbraco CMS, Forms, Deploy or Commerce, disable Rolling Updates and use a standard deployment, such as [01](../01-azure-pipelines-simple) or [02](../02-github-actions-simple).
- **Roll forward.** If Live has a problem after the swap, fix it and deploy a new version. Swapping back restores the old code, but not the database.
- **Access to the slot.** The slot uses the same basic authentication and IP allow-list as Live. The build agent that runs the smoke check needs the credentials or an allow-listed IP address.
- **Build marker.** `build-info.txt` is public and shows the commit SHA. Use another value, such as the run number, if you don't want to expose it.

## Customise

- **Approval before the swap.** Split the job in two: one that deploys to the slot and checks it, and one that swaps, behind an environment with required reviewers or an approval check. Keep `--max-swap-wait` long enough to cover the approval.
- **Deploy to a test environment first.** Add a standard deployment of the same `artifactId` to a test environment before the rolling update, as in [02](../02-github-actions-simple).

## Open points

These depend on the final Rolling Updates design:

- Whether Rolling Updates are available on environments other than Live. `umbraco cloud environments list` shows which environments have a deployment slot.
