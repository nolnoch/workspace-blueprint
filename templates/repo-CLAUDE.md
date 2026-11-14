# <repo> rules

<!-- A product repo's own CLAUDE.md: only what is true of THIS repo. Lanes load it from their worktree on top of the
     workspace CLAUDE.md; on a conflict this file wins inside the repo, and the human fixes one side. Draft it from
     must-ask 2 and 3, then propose it to the human as a commit in the repo; don't commit it unasked. Fill every
     <angle-bracket> value and delete lines that don't apply. -->

## Push and deploy
- Lanes may push: <feature branches only | main directly | nothing>.
- Branch deploys: <branch> deploys to <environment>; <branch> deploys nowhere.
- Merge PRs with <a merge commit | squash>; who merges: <the PM after green CI | the human>.

## Build and test
- Install: `<command>`. Test only what the change covers: `<command for one test file>`; the full suite runs in CI.
- Lint/format before commit: `<command>`.

## Live environments
- <environment>: read-only by hand; changes only through <CI | promotion>. Commands that touch it: `<kubectl --context …, terraform …>` (the guard asks on these).

## Repo-specific conventions
- <one line each: layout rules, generated files never edited by hand, migration process>.
