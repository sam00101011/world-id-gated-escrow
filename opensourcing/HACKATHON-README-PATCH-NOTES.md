# Hackathon README Patch Notes

Recommended cleanups for hackathon/README.md before public release.

## 1. Keep the current honesty section

The What is Live vs What is Dev-Mode section is a strength.
Do not soften it for publication.
It increases trust.

## 2. Add one explicit sentence about secrets

Near the quick-start or env section, add a reminder like:

- Never commit .env; use .env.example as the template and keep all private keys local.

## 3. Clarify the arbiter trust model in one line

Suggested wording:
- World ID proves the arbiter is a unique human, not that the arbiter is always correct or honest.

This idea is already present, but it is central enough to keep prominent.

## 4. Keep the x402 fallback language precise

Current framing is good:
- x402 is wired
- fallback is graceful
- health endpoint reports whether enforcement is active

That is much better than overstating enforcement.

## 5. Consider adding one contributor-oriented setup note

Suggested short block:
- install dependencies
- copy .env.example
- run backend
- run web
- optionally note that Base Sepolia and World App are required for the full demo path

## 6. Optional polish

If you want one more public-facing improvement, add a short Who should use this repo? section:
- protocol readers
- hackathon judges
- developers who want to study the integration pattern
