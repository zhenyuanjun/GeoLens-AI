# Contributing

GeoLens AI uses a lightweight GitHub flow. Keep `main` releasable and make all
new work on a short-lived branch.

## Branches

Create branches from the latest `main` and use one of these prefixes:

- `feature/` for user-visible capabilities.
- `fix/` for bug fixes.
- `docs/` for documentation-only changes.
- `chore/` for tooling, dependencies, and maintenance.
- `release/` only for final version and changelog preparation.

Keep each branch focused. Open a pull request back to `main`, run the relevant
checks, and delete the branch after merge. Never force-push `main` or move a
published version tag.

Recommended GitHub protection for `main`:

- Require changes through a pull request.
- Block force pushes and branch deletion.
- Require unresolved review conversations to be completed.
- Require backend and iOS status checks after CI workflows are added.
- Require one approval when the repository has a second maintainer.

## Commits

Use Conventional Commit-style messages:

```text
<type>(optional-scope): short imperative summary
```

Common types are `feat`, `fix`, `docs`, `test`, `refactor`, and `chore`.
Prefer a small number of meaningful commits over many checkpoint commits. Do
not mix unrelated backend, iOS, and release changes when they can be reviewed
independently.

## Checks

Run the standalone development-tooling suites from the repository root:

```bash
bash -n dev.sh scripts/*.sh scripts/providers/*.sh tests/*.sh
bash tests/test_tunnel_url.sh
bash tests/test_tunnel_validation.sh
bash tests/test_providers.sh
```

Run backend tests from the repository root:

```bash
cd backend
source .venv/bin/activate
pytest -q
```

Run an iOS compile check from the repository root:

```bash
xcodebuild \
  -project app-ios/GeoLensAI.xcodeproj \
  -scheme GeoLensAI \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /private/tmp/GeoLensAI-DerivedData \
  build CODE_SIGNING_ALLOWED=NO
```

Also run `git diff --check` and confirm `git status --short` contains no local
secrets, generated output, or unintended files before committing.

For changes to provider startup or live networking, also run the relevant
environment-dependent smoke checks:

```bash
./dev.sh --provider auto
./dev.sh doctor
./dev.sh test
./dev.sh stop
```

Do not commit `.env`, `.dev/`, `app-ios/Development.xcconfig`, backend image
data, AI debug traces, Xcode user state, or credentials. Provider failures are
expected to preserve managed processes for inspection; use `./dev.sh stop`
when the investigation is complete.

## Versions and Releases

Product releases use Semantic Versioning and annotated Git tags such as
`v0.2.0-alpha.1`. During the pre-1.0 phase, minor releases may change APIs and
pre-release identifiers mark validation snapshots.

For a release:

1. Create `release/vX.Y.Z[-prerelease]` from `main` if release-only edits are needed.
2. Move the relevant entries from `Unreleased` in `CHANGELOG.md` into a dated version.
3. Update the backend package version and iOS marketing/build versions.
4. Run all checks and merge the release change into `main`.
5. Create an annotated tag on the release commit: `git tag -a vX.Y.Z -m "GeoLens AI vX.Y.Z"`.
6. Push `main` and the tag without `--force`.
7. Create a GitHub Release from the matching changelog section.

The backend uses the PEP 440 spelling for pre-releases (for example `0.2.0a1`),
while the Git tag and changelog use the SemVer spelling (`v0.2.0-alpha.1`).
