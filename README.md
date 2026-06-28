# Scout — Application Capability Intelligence

> **Make your Flutter app explain what it can do — at compile time, zero runtime overhead.**

Scout generates a `scout.manifest.json` from your Flutter source: a structured capability graph that AI coding assistants query directly instead of scanning dozens of files.

```
You: What can a teacher do in this app?

Claude: A teacher has 10 capabilities across 4 categories:
  Attendance → Mark, View, Export
  Academic   → Submit Grades, Create Assessment, Export Report
  Leave      → Apply for Leave, Approve Leave
  ...

  Called get_role_capabilities({ role: "teacher" }) — 1 round-trip, 1,500 tokens
  (vs scanning 34 source files at ~47,000 tokens)
```

---

## Token economics

| Query | Tokens | Reduction |
|---|---|---|
| Full codebase scan | ~47,000 | baseline |
| Full manifest | ~14,000 | **70% less** |
| Role-scoped query | ~1,500 | **97% less** |
| Single capability | ~305 | **99.4% less** |

---

## 5-minute quickstart

```sh
# 1. Install the CLI
dart pub global activate scout_cli

# 2. Check your project setup
cd your_flutter_app
scout doctor

# 3. Initialize Scout
scout init

# 4. Add build dependencies (pubspec.yaml)
#    dev_dependencies:
#      build_runner: ^2.4.0
#      scout_builder: ^0.1.0

# 5. Generate the capability manifest
scout scan

# 6. Start the MCP server
dart run scout_mcp:scout_serve --mcp --transport stdio
```

Add to `.claude/settings.json`:

```json
{
  "mcpServers": {
    "scout": {
      "command": "dart",
      "args": ["run", "scout_mcp:scout_serve", "--mcp", "--transport", "stdio"]
    }
  }
}
```

---

## Commands

| Command | What it does |
|---|---|
| `scout doctor` | Diagnose setup — checks Dart, Flutter, build.yaml, router file, manifest |
| `scout init` | Bootstrap Scout — creates `.scout/config.yaml`, installs git hook |
| `scout scan` | Regenerate `scout.manifest.json` via build_runner |
| `scout validate` | Check manifest correctness — CI gate, exits 1 on failures |
| `scout diff <base> <head>` | Compare two manifests — exits 1 on breaking changes |
| `scout graph show` | List capabilities grouped by category |
| `scout graph stats` | Summary counts: capabilities, routes, categories |
| `scout visualize` | Generate a self-contained HTML capability map |
| `scout export [md\|csv\|json]` | Export manifest for stakeholders |
| `scout audit gdpr` | GDPR Article 30 data processing record |
| `scout audit permissions` | Role × capability permission matrix |
| `scout audit owners` | Team ownership and coverage report |

---

## Monorepo Management

This project is managed as a monorepo using [Melos](https://melos.invertase.dev/). 

For instructions on how to bootstrap the project, run tests, format code, and publish all packages, please refer to the **[Monorepo Guide](docs/melos.md)**.

---

## Packages

| Package | Description | Version |
|---|---|---|
| [`scout_annotations`](packages/scout_annotations/) | `@Capability`, `@Permission`, `@Workflow`, `@FeatureFlag`, `@Owner` — zero dependencies | 0.1.0 |
| [`scout_builder`](packages/scout_builder/) | build_runner plugin: three-pass AST analysis → `scout.manifest.json` | 0.1.0 |
| [`scout_cli`](packages/scout_cli/) | All commands: init, scan, doctor, validate, diff, visualize, export, audit | 0.1.0 |
| [`scout_mcp`](packages/scout_mcp/) | MCP server (7 tools) + HTTP REST API on :4242 | 0.1.0 |
| [`scout_openapi`](packages/scout_openapi/) | `@ApiService`/`@Endpoint` annotations → OpenAPI 3.0 JSON/YAML | 0.1.0 |
| [`scout_router`](packages/scout_router/) | go_router static analyser → route manifests (JSON, YAML, Markdown) | 0.1.0 |
| [`scout`](packages/scout/) | Umbrella: annotations + `ScoutManifest` typed model | 0.1.0 |

---

## How it works

```
Flutter app source
│
▼
┌─────────────────────────────────────────────┐
│ scout_builder (build_runner plugin)         │
│                                             │
│ Tier 1: Route inference  (zero config)      │
│ Tier 2: @Capability annotations             │
│ Tier 3: AI-assisted discovery (opt-in)      │
└─────────────────────────────────────────────┘
│
▼
scout.manifest.json  ← committed to git
│
┌────┴────┐
▼         ▼
scout_cli  scout_mcp
(validate, (MCP server — 7 tools)
 diff,      ↕
 visualize) Claude Code / Cursor / Windsurf
```

**Tier 1** — Route inference: Scout parses your go_router config statically. Route names like `markAttendanceScreen` become `mark_attendance` with a confidence score. Works cold on day one.

**Tier 2** — `@Capability` annotations: Add to screens that need precise descriptions, permissions, GDPR classification, or owner attribution. Tier 2 always wins over inference.

**Tier 3** — AI-assisted (opt-in): For legacy screens with no go_router and no annotation, Scout can call an AI to propose a capability declaration for human review.

---

## CI integration

```yaml
# .github/workflows/ci.yml
- name: Scout capability check
  run: |
    dart pub global activate scout_cli
    scout scan
    scout validate
    git show HEAD~1:scout.manifest.json > /tmp/scout-base.json 2>/dev/null \
      || cp scout.manifest.json /tmp/scout-base.json
    scout diff /tmp/scout-base.json scout.manifest.json
```

`scout diff` exits 1 when a capability is **removed**, **permissions are narrowed**, or **access is gated**. The `[owner: team-name]` annotation in the output identifies exactly which team caused the break.

---

## MCP server tools

| Tool | Description |
|---|---|
| `list_capabilities` | All capabilities with optional filters (role, category, access, search) |
| `get_capability` | Full detail for a single capability by ID |
| `get_role_capabilities` | All capabilities for a role — the "what can a teacher do?" tool |
| `get_permission_matrix` | Full role × capability matrix |
| `check_access` | Boolean: can this role use this capability? |
| `find_capability_for_route` | Which capability owns a route path |
| `get_app_context` | Full app summary for broad questions |

---

## Example: `@Capability` annotation

```dart
@Capability(
  id: 'mark_attendance',
  label: 'Mark Attendance',
  category: 'attendance',
  description: 'Record student attendance. Supports bulk mark and individual override.',
  permissions: ['teacher:write', 'admin:write'],
  gdprClass: GdprClass.personal,
  offlineCapable: true,
  owner: 'academics-team',
)
class MarkAttendanceScreen extends StatelessWidget { … }
```

---

## Example fixture

[`example/school_app/`](example/school_app/) contains a complete `scout.manifest.json` for a school ERP app (22 capabilities, 4 roles, 2 workflows). Use it to try the CLI without building first:

```sh
# Generate a visual capability map
scout visualize --manifest example/school_app/scout.manifest.json

# Check for breaking changes between v3.2.1 and v3.3.0
scout diff example/school_app/scout.manifest.json example/school_app/scout.manifest.v2.json

# GDPR audit
scout audit gdpr --manifest example/school_app/scout.manifest.json

# Permission matrix
scout audit permissions --manifest example/school_app/scout.manifest.json
```

---

## License

MIT — see individual package directories for details.
