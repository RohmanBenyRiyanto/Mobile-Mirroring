# Contributing

Thanks for helping. Benz Mirror is a beta, so bug reports with clear steps are the most useful contribution.

## Build and test

1. Install Xcode (newest), `brew install xcodegen android-platform-tools`.
2. `scripts/generate-project.sh` creates the Xcode project from `project.yml`.
3. `scripts/test.sh` runs the DesignSystem, Core and Features test suites.
4. `scripts/install-local.sh` builds a Release copy and installs it in /Applications.

More detail: `docs/developers/building.md` and `docs/developers/architecture.md`.

## Pull requests

- Branch from `release/development` and open the pull request against it. `release/production` only receives promotions.
- Keep a change focused, and add or update tests. Run `scripts/test.sh` first.
- UI text goes in `Resources/Localizable.xcstrings` for all 13 languages; `python3 scripts/localize.py check` must report nothing missing.
- No code comments except `// MARK:` lines.

## Releasing

Maintainer only; see `docs/developers/release.md`.
