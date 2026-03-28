# Copy To Root Commands

These commands are intentionally limited to copying files from opensourcing/ into the ThresholdGatedDrain repo root.

They do not delete anything.
They do not touch your other workspace folder.
They are meant to be run only when you are ready to apply the pack.

## 1. Review what will be copied

    cd /Users/samuelzeller/conductor/ThresholdGatedDrain
    find opensourcing -maxdepth 1 -type f | sort

## 2. Copy the root metadata files into place

    cd /Users/samuelzeller/conductor/ThresholdGatedDrain
    cp opensourcing/.gitignore .gitignore
    cp opensourcing/LICENSE LICENSE
    cp opensourcing/CONTRIBUTING.md CONTRIBUTING.md
    cp opensourcing/SECURITY.md SECURITY.md

## 3. Keep the planning docs in opensourcing

No copy is required for these unless you want them visible in the public repo:
- REPO-SPECIFIC-AUDIT.md
- OPEN-SOURCE-CHECKLIST.md
- SANITIZE-AND-PUBLISH.md
- PUBLISHING-SEQUENCE.md
- ROOT-README-PATCH-NOTES.md
- HACKATHON-README-PATCH-NOTES.md

You can leave them in opensourcing/ as internal release notes.

## 4. Optional: copy the checklist into the repo root for contributors

Only do this if you want the checklist to stay public:

    cd /Users/samuelzeller/conductor/ThresholdGatedDrain
    cp opensourcing/OPEN-SOURCE-CHECKLIST.md OPEN-SOURCE-CHECKLIST.md

## 5. Verify the copied files exist

    cd /Users/samuelzeller/conductor/ThresholdGatedDrain
    ls -la .gitignore LICENSE CONTRIBUTING.md SECURITY.md

## 6. Recommended manual steps after copying

Run these by hand when you are ready:
- remove tracked hackathon/.env
- remove vendored hackathon/node_modules
- remove vendored hackathon/web/node_modules
- fix README path mismatches
- re-run tests and builds from a clean clone

## 7. Safe sequencing reminder

Best order:
1. rotate secrets
2. copy root metadata files
3. remove tracked secret files and vendored dependencies
4. fix docs
5. verify from a clean clone
6. publish

## 8. Non-goals of these commands

These commands do not:
- rotate secrets
- delete secrets
- rewrite git history
- touch /Users/samuelzeller/conductor/mpp hyperresearch prime rl

They are only the low-risk copy step.
