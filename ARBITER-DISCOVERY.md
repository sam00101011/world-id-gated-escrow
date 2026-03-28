# Arbiter Discovery

## Goal

Replace the raw `Arbiter Address` field with a suggested pool of active, credible arbiters that is hard to game and still easy for users to understand.

The product goal is not to create a public leaderboard.
It is to create a trustworthy `recommended arbiter pool`.

## Why this matters

Right now, asking the user to paste an arbiter address creates three problems:

- it assumes the user already knows who to trust
- it makes the product feel technical instead of guided
- it pushes discovery off-platform

A suggested arbiter picker would make the deal flow much stronger, especially if it is:
- World ID aware
- activity aware
- reputation aware
- hard to manipulate

## Design principle

Do not rank arbiters with a simple highest-score-wins leaderboard.

That is easy to game.

Instead:
- filter to an eligible pool
- score for quality and reliability
- sample recommendations with weighted randomness
- cap visibility so the same arbiter does not dominate the funnel

## Eligibility gate

Only show arbiters who pass all of these checks:

- World ID verified
- one-human-one-profile via app-scoped nullifier
- currently accepting tasks
- reachable through the product, ideally XMTP-bound
- active in the last 7 to 30 days
- below overload threshold
- not suspended
- minimum judgment history or trusted bootstrap status

Recommended hard minimums:
- at least 3 completed judgments in the last 90 days
- no-show rate below 15%
- dispute or reversal rate below 10%
- median response time below 48 hours
- backlog below a defined active-task cap

## Suggested scoring model

Use a hidden internal score for selection, not a public number on the profile.

### Normalized inputs

Each arbiter gets these subscores, normalized to 0 to 1.

#### 1. Reliability score

Measures whether the arbiter actually completes judgments.

Formula:
- `reliability = 1 - noShowRate90d`

Example:
- 2 no-shows out of 20 assigned judgments
- `reliability = 1 - 0.10 = 0.90`

#### 2. Response speed score

Measures how quickly the arbiter usually scores.

Suggested normalization:
- `speed = clamp(1 - (medianHoursToScore / 72), 0, 1)`

Examples:
- median 6 hours -> `0.92`
- median 24 hours -> `0.67`
- median 72+ hours -> `0.00`

#### 3. Recency score

Favors arbiters who are currently active.

Suggested normalization:
- `recency = exp(-daysSinceLastJudgment / 14)`

Examples:
- last judgment today -> `1.00`
- 7 days ago -> `0.61`
- 30 days ago -> `0.12`

#### 4. Breadth score

Rewards trust from distinct depositors, not repeated use by one friend.

Suggested normalization:
- `breadth = min(distinctDepositors90d / 20, 1)`

This makes 20 distinct depositors enough to max out the subscore.

#### 5. Expertise match score

Measures fit between the task category and the arbiter's history.

Suggested normalization:
- `expertise = categoryMatches / recentJudgmentsInCategoryWindow`
- or a hand-tuned score from category tags and history

Examples:
- strong history in `research` tasks -> high score for research deals
- no history in `code review` -> low score for code review deals

#### 6. Dispute penalty

Punishes bad outcomes.

Suggested normalization:
- `disputePenalty = disputeRate180d`

This is subtracted rather than added.

#### 7. Stake or bond score

Optional, but useful if you want stronger economic trust.

Suggested normalization:
- `bond = min(sqrt(bondAmount / targetBondAmount), 1)`

Square root prevents giant bonds from overpowering the system.

## Final quality score

Recommended formula:

`qualityScore =`
`0.30 * reliability +`
`0.20 * speed +`
`0.15 * recency +`
`0.15 * breadth +`
`0.10 * expertise +`
`0.10 * bond -`
`0.15 * disputePenalty`

Then apply two additional controls:

- `loadPenalty = clamp(activeAssignedTasks / maxActiveTasks, 0, 1)`
- `visibilityCap = capped impression multiplier to avoid one arbiter taking over`

Final selection score:

`selectionScore = qualityScore * (1 - 0.5 * loadPenalty) * visibilityCap`

## Anti-gaming rules

### 1. One human, one arbiter profile

Use World ID nullifier binding so one person cannot create many arbiter identities.

### 2. Count distinct depositors, not just raw volume

Do not reward one arbiter farming 100 tasks from one friendly account.

### 3. Use Bayesian or minimum-sample smoothing

Do not let someone with 2 perfect judgments outrank someone with 50 strong ones.

Example:
- blend observed reliability with a prior baseline until at least 20 judgments

### 4. Hide the raw score

Show quality bands and operational stats, not the exact internal ranking formula.

### 5. Cap repeated exposure

Do not always show the same top arbiter first.
Sample from the top eligible pool with capped weights.

### 6. Penalize overload

A great arbiter with too many active tasks should appear less often.

### 7. Slow down sudden spikes

If an arbiter appears to gain volume abnormally fast, throttle visibility until the activity looks organic.

## Recommendation algorithm

Recommended flow:

1. Filter to eligible arbiters.
2. Remove arbiters at or above capacity.
3. Score remaining arbiters with the selection model.
4. Take the top quality band, for example top 20 eligible arbiters.
5. Sample 5 to 8 arbiters with weighted randomness.
6. Shuffle lightly so the same order is not fixed every time.
7. Record impressions to enforce visibility caps.
8. Let the user still enter a manual address if they want.

This creates:
- strong recommendations
- non-deterministic exposure
- lower gaming pressure
- better marketplace fairness

## What the user should see

Do not show:
- raw ranking numbers
- public "best arbiter" claims
- giant volume-first leaderboards

Show:
- verified human badge
- active now or replies in about X hours
- number of completed judgments
- expertise tags
- reliability band
- whether they are accepting new tasks

## UI copy

### Deal form field

**Suggested Arbiters**

Pick a verified human who can judge whether the work is good enough to get paid.
You can choose a recommended arbiter below or enter an address manually.

### Helper text

Recommended arbiters are selected from active, World ID-verified humans based on reliability, responsiveness, and recent activity.
This is not a public leaderboard.

### Card title

`\${handle}`
`World ID verified`

### Card metadata

- `Usually replies in ~\${X}h`
- `\${N} judgments completed`
- `Accepting new tasks`
- `Best for: \${research}, \${code review}, \${summaries}`

### Quality badges

Use bands, not scores:
- `Highly reliable`
- `Fast responder`
- `Recently active`
- `Strong in research`
- `Strong in code review`

### Primary CTA

`Choose Arbiter`

### Secondary CTA

`View profile`

### Manual entry section

**Use a specific address instead**

Already know who should judge this task?
Enter an arbiter address manually.

### Manual entry helper text

The arbiter must be a valid address and should be a World ID-verified human if you want the strongest trust guarantees.

### Empty state

**No recommended arbiters right now**

No active arbiters match this task at the moment.
You can enter an address manually or try again later.

## Best first implementation

For the first version, keep it simpler than the full model.

Use:
- World ID verified
- active in the last 30 days
- XMTP-bound or reachable
- completed judgments
- no-show rate
- median response time
- expertise tags
- overload threshold
- weighted random sampling from the top pool

That is enough to feel smart, useful, and hard to game.

## Strong product framing

The right product language is:

- not `top arbiters`
- not `arbiter leaderboard`

Instead:
- `Suggested arbiters`
- `Active verified arbiters`
- `Recommended for this task`

That framing keeps the system useful without inviting obvious ranking games.
