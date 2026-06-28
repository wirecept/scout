# Scout Schema

This directory contains the JSON Schema definition for the Scout manifest format.

## Schema location

`schema/v1/manifest.json` — JSON Schema (Draft-07) for `scout.manifest.json`.

## Hosting

This file can be served at `https://scout-standard.dev/schema/v1/manifest.json` (via the
`scout-standard.dev` domain), or directly from the GitHub raw URL.

If hosting via GitHub Pages (from `docs/` on the `main` branch), add a `_config.yml`:

```yaml
# docs/_config.yml
include:
  - schema
```

And the schema will be available at:
```
https://<org>.github.io/<repo>/schema/v1/manifest.json
```

## Validation

Validate a `scout.manifest.json` with any JSON Schema Draft-07 validator:

```sh
# Using ajv-cli
npx ajv-cli validate -s docs/schema/v1/manifest.json -d .scout/manifest.json

# Using jsonschema (Python)
python -m jsonschema -i .scout/manifest.json docs/schema/v1/manifest.json
```
