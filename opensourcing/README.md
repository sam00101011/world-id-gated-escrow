# Open-Source Pack

This folder collects the pieces needed to turn ThresholdGatedDrain into a safe public repository.

## Start here

1. REPO-SPECIFIC-AUDIT.md
2. OPEN-SOURCE-CHECKLIST.md
3. SANITIZE-AND-PUBLISH.md
4. PUBLISHING-SEQUENCE.md
5. COPY-TO-ROOT-COMMANDS.md
6. GITHUB-PUBLISH-COMMANDS.md
7. GITHUB-REPO-METADATA.md
8. GITHUB-ABOUT-SECTION.md
8. GITHUB-ABOUT-SECTION.md

## Ready-to-copy root files

- .gitignore — starter ignore file for the project root
- LICENSE — MIT license text
- CONTRIBUTING.md — contributor onboarding notes
- SECURITY.md — vulnerability reporting policy

## Patch notes

- ROOT-README-PATCH-NOTES.md
- HACKATHON-README-PATCH-NOTES.md

## Biggest current blockers

- hackathon/.env contains committed private keys and World ID signing material.
- The project has no root .gitignore.
- Vendored node_modules directories are present under hackathon/.
- The repo says MIT in the README, but there is no actual LICENSE file yet.

## Operating rule

Everything in this folder is self-contained planning and starter material.
Nothing here modifies the live project until you explicitly copy or apply it.
