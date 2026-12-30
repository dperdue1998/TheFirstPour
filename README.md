# The First Pour

A technology newsletter project.

## Development

- `main`: stable code ready for release.
- `develop`: integration and staging work.
- Feature and fix branches: proposed changes for review.

This repository contains source code and documentation only. Keep API keys, credentials, private editorial drafts, database dumps, and subscriber information out of Git. Configure deployment secrets in the hosting provider's protected settings.

Website deployment and database provisioning are managed separately.

## Project files

- [Architecture and setup](docs/ARCHITECTURE.md)
- [Development status](docs/STATUS.md)
- `apps/reader/`: sanitized newsletter layout template.
- `apps/founder/`: practice dashboard and state-machine tests.
- `db/migrations/` and `db/tests/`: versioned staging database schema and verification scripts.
- `contracts/`: edition data format and validation tests.

The previews use synthetic content and placeholder branding assets. Actual drafts, source registry data, and credentials are excluded.
