# Actions

Shared GitHub Actions for BTreeMap projects. They check pull requests, build container images, and publish every commit on the main branch as a version.

| Name | Purpose |
|---|---|
| [`setup-rust`](setup-rust/action.yml) | Install the toolchain in `rust-toolchain.toml` and restore compiled dependencies |
| [`verify-npm-project`](verify-npm-project/action.yml) | Install an npm project and run its `verify` script |
| [`build-rust-container-image.yml`](.github/workflows/build-rust-container-image.yml) | Build the image for amd64 and arm64, and run the project's smoke test on both |
| [`build-rust-dependency-cache.yml`](.github/workflows/build-rust-dependency-cache.yml) | Compile the dependencies of the image once, for later builds |
| [`create-version-tag.yml`](.github/workflows/create-version-tag.yml) | Give the commit a version and a Git tag |
| [`publish-container-image.yml`](.github/workflows/publish-container-image.yml) | Push the image, create the GitHub release and update the image tags |
| [`update-container-image-tags.yml`](.github/workflows/update-container-image-tags.yml) | Point `latest`, `stable` and the version tags at the right images |

The first two are actions, used as a step. The others are reusable workflows, used as a job.

Every name is a verb and an object. `setup`, `verify` and `build` run code of the project and can only read the repository. `create`, `publish` and `update` write, and run no code of the project.

## Versions and releases

Every commit on `main` that passes its checks becomes a version, such as `0.4.14-20261226-1a2b3c4`: the number in `Cargo.toml`, the day of the commit in UTC, and the commit hash. CI publishes it as a pre-release with binaries for Linux, and as a container image.

To release a version, edit it on the Releases page of GitHub and clear the pre-release box. To withdraw it, tick the box again. CI then moves the image tags:

| Image tag | Points to |
|---|---|
| `0.4.14-20261226-1a2b3c4` | This version, permanently |
| `sha-<commit>` | The version of this commit, permanently |
| `0.4.14` | The newest release numbered 0.4.14 |
| `0.4`, `0` | The highest release of this series |
| `stable` | The highest release |
| `latest` | The newest version, released or not |

One number can have several releases, so a fix can replace `0.4.14` under the same number. To deploy an image that never changes, use the full version. If the last release behind a tag is withdrawn, the tag stays where it is.

To start a new number, change `version` in `Cargo.toml` and run `cargo check`, which updates `Cargo.lock`. Releases are never created by hand: one without an image makes CI stop before it moves any tag.

## Use in a project

A project keeps its checks in `.github/workflows/checks.yml`, which runs on `workflow_call`. One of its jobs builds the image:

```yaml
  image:
    name: Image
    permissions:
      contents: read
    cache-mode: read
    uses: BTreeMap/actions/.github/workflows/build-rust-container-image.yml@main
```

`.github/workflows/ci.yml` runs these checks and publishes. It is the same in every project. Publishing waits for all of `checks.yml`, so a new check cannot be left out.

```yaml
name: CI

on:
  pull_request:
  push:
    branches: [main]
  workflow_dispatch:

permissions: {}
cache-mode: none

concurrency:
  group: ci-${{ github.event.pull_request.number || github.sha }}
  cancel-in-progress: true

jobs:
  version:
    name: Version
    if: github.event_name == 'push'
    permissions:
      contents: write
    uses: BTreeMap/actions/.github/workflows/create-version-tag.yml@main

  checks:
    name: Checks
    permissions:
      contents: read
    cache-mode: write
    uses: $/.github/workflows/checks.yml

  dependencies:
    name: Dependency cache
    if: github.event_name == 'push'
    permissions:
      contents: read
    cache-mode: write
    uses: BTreeMap/actions/.github/workflows/build-rust-dependency-cache.yml@main

  publish:
    name: Publish
    needs: [version, checks]
    permissions:
      contents: write
      packages: write
    uses: BTreeMap/actions/.github/workflows/publish-container-image.yml@main
    with:
      version: ${{ needs.version.outputs.version }}
```

`.github/workflows/update-container-image-tags.yml` reacts to changes on the Releases page:

```yaml
name: Update container image tags

on:
  release:
  workflow_dispatch:

permissions: {}
cache-mode: none

jobs:
  tags:
    name: Image tags
    permissions:
      contents: read
      packages: write
    uses: BTreeMap/actions/.github/workflows/update-container-image-tags.yml@main
```

The image build also expects three things from the project; [tests/app](tests/app) is a small example.

- The `Dockerfile` has the binary as its entrypoint and an empty stage `FROM scratch AS build-cache`. The step that runs Cargo mounts `/app/target` with `--mount=type=cache,target=/app/target,from=build-cache`.
- That step also takes the build arguments `BUILD_VERSION`, `CARGO_PROFILE_RELEASE_LTO` and `CARGO_PROFILE_RELEASE_CODEGEN_UNITS`. The first is the version, and the binary prints it with `--version`.
- `.github/smoke-test.sh` starts the image named by its argument and uses it.

## Security

No job both runs project code and has write access. Images and binaries are built and tested in jobs that can only read the repository. The jobs that publish receive them as files and do not execute them. The registry and the repository are written by separate jobs.

Images are built from dependencies that `main` compiled earlier, and from source where these have changed. A pull request cannot write to the caches of `main`, and on `main` only jobs with `cache-mode: write` can. Pull requests leave out link-time optimization, so their images are built faster and are never published. On `main`, the smoke test and the end-to-end tests run on the same image that is then published.

[AGENTS.md](AGENTS.md) has the rules for changes to this repository.
