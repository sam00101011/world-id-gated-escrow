# Open-Source Checklist

## P0: Must do before publishing

- Rotate every secret currently present in `hackathon/.env`.
- Remove `hackathon/.env` from the public repo.
- Ensure the root repo ignores `.env`, `node_modules`, build outputs, and caches.
- Remove vendored dependencies:
  - `hackathon/node_modules`
  - `hackathon/web/node_modules`
- Add a real `LICENSE` file at the repository root.
- Re-check all docs for hardcoded secrets, private endpoints, or personal infrastructure.
- Fix any README links that point to files that do not exist at the documented paths.

## P1: Strongly recommended before publishing

- Add a root `CONTRIBUTING.md`.
- Add a root `SECURITY.md`.
- Confirm that `.env.example` is complete and does not contain live values.
- Make sure the root README explains what is production-ready vs demo-only.
- Confirm the setup instructions work from a clean clone.
- Document which contracts are deployed and on which network.
- Remove stray local files like `.DS_Store`.

## P2: Nice to have

- Add issue templates and a PR template.
- Add a changelog.
- Add a short architecture diagram image for the repo homepage.
- Add a public roadmap note separating core protocol from the hackathon integration layer.

## Release gate

Do not publish until:
- no live secrets remain in tracked files
- a clean clone can install and run
- the root metadata files exist
- the README is accurate
