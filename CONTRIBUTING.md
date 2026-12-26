# Contributing

Issues and pull requests are welcome. Nabız must stay dependency-free, sandboxed and private: no network access, no telemetry.

## Branches

- `develop` is where work happens. Branch from it and open your pull request against it.
- `main` is what is released. It only receives merges from `develop`, and it publishes the website from `docs/`.

## Build and test

```bash
cd app
NABIZ_DEV=1 ./build.zsh                              # "Nabız Dev", runs next to an installed Nabız
"build/dev/Nabiz Dev.app/Contents/MacOS/Nabiz" --self-test
./check.zsh "build/dev/Nabiz Dev.app"                # signature, sandbox and live metric checks
```

This needs a code signing identity (set `NABIZ_SIGN_IDENTITY` unless you have exactly one *Developer ID Application*). Without one you can still compile and run the self tests. GitHub does not run them, so please run them before a pull request:

```bash
NABIZ_CI=1 ./build.zsh
build/ci/Nabiz.app/Contents/MacOS/Nabiz --self-test
```

A `NABIZ_CI=1` build is ad-hoc signed and only for testing. Do not install or share it.

For a change users will notice, add a line under "Unreleased" in [CHANGELOG.md](CHANGELOG.md).

## Releasing (maintainers)

1. Run the self tests. On `develop`, set `version` and `build_number` in `app/build.zsh` and rename the "Unreleased" section of `CHANGELOG.md` to `## X.Y`. `./app/release.zsh check` confirms they agree and that nothing is left unreleased.
2. Merge `develop` into `main` with a pull request.
3. Tag that commit on `main` as `vX.Y` and push the tag.
4. Approve the run in the `production` environment. It signs with Developer ID, notarizes and creates a **draft** release with a universal zip and its SHA-256.
5. Check the draft, then publish it.

The `production` environment must exist with required reviewers before the first tag. Its secrets are listed at the top of [release.yml](.github/workflows/release.yml).

The Mac App Store version is built separately (`NABIZ_APPSTORE=1`) and is not part of this workflow.
