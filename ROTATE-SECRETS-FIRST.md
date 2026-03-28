# Rotate Secrets First

This public staging copy excludes the tracked hackathon/.env, but the original secret values should still be treated as compromised before any public push.

Manual rotations still required:
- WORLD_APP_ID
- WORLD_RP_ID
- RP_SIGNING_KEY
- any funded wallet tied to the exposed deployer, arbiter, or XMTP bot keys

Before pushing to GitHub:
1. Rotate the World ID RP credentials in the World developer dashboard.
2. Rotate or retire the exposed wallet keys.
3. Move any remaining funds out of exposed wallets.
4. Use new private values only in local, untracked env files.
