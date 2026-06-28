# Monorepo Management with Melos

This repository is a monorepo containing multiple Dart and Flutter packages (such as `scout`, `scout_cli`, `scout_builder`, etc.). We use [Melos](https://melos.invertase.dev/) to efficiently manage dependencies, run scripts across all packages, and publish them.

## Setup

First, activate Melos globally:

```bash
dart pub global activate melos
```

**Important:** Ensure that the Dart global binaries directory is in your system `PATH`. Add the following to your `~/.bashrc`, `~/.zshrc`, or equivalent:

```bash
export PATH="$PATH":"$HOME/.pub-cache/bin"
```

## Bootstrapping

Whenever you clone the repository, add a new package, or change dependencies in any `pubspec.yaml`, you must run:

```bash
melos bootstrap
```
This links all internal packages together so they can reference each other locally during development without fetching from `pub.dev`.

## Common Commands

We have configured several custom scripts in `melos.yaml` to help you manage the workspace efficiently. You can run these from the root of the repository:

### 1. Formatting Code
Formats Dart code across all packages in the workspace:
```bash
melos run format
```

### 2. Linting/Analyzing
Runs the Dart analyzer across all packages to catch errors:
```bash
melos run analyze
```

### 3. Testing
Runs all tests in all packages that have a `test/` directory:
```bash
melos run test
```

### 4. Publishing
Systematically versions and publishes all packages to pub.dev:
```bash
melos run publish:all
# or use the built-in command: melos publish
```

## Adding a New Package

1. Create the new package inside the `packages/` directory (e.g., `packages/scout_new_feature`).
2. Run `melos bootstrap` from the root directory.
3. The new package is now part of the monorepo and will be included in all `melos run` commands.
