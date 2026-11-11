# Audit acceptance

## Establish the loading boundary

Inspect project and ancestor AGENTS.md / CLAUDE.md, global instructions, unscoped and paths-scoped rules, skill descriptions, supported host settings/hooks and actual active catalog. A cached package is not an enabled skill. Name/description discovery is distinct from reading SKILL.md or references. Count Unicode characters consistently; do not label character counts as tokens.

For installed skills, descriptions contain capability, trigger and exclusions. Move synonyms into an entrypoint “When to use” section, not unsupported frontmatter keys. Move mode-specific examples/schema/procedure into references linked at a real trigger. Preserve supported metadata and invocation policy.

## Classify each proposed change

- Repair: a stale statement, broken link or inaccessible source; provide the current evidence.
- Delete: exact redundant line or explicitly unwanted capability; explain the behavioral effect.
- Move: original paragraph and explicit destination, byte/line preservation first.
- Rewrite: goal, completion condition and necessary evidence; preserve every substantive constraint.
- Keep: user-specific preference, environment, non-obvious constraint or unresolved ambiguity.

Generic “read before edit / test / consider boundaries” is not automatically useful. Decide sentence by sentence whether it adds non-default behavior. Keep order only when the order itself matters, such as confirmation before deletion or verification before publication. A short domain term may replace repeated style slogans, not money/permission/privacy gates.

NO: “be concise, do not be verbose, keep the answer short.”
OK: “Avoid report-like prose: NO ‘a comprehensive optimization initiative’; OK ‘removed duplicate refreshes; verified hide/resume’.”

## Route, do not hide

Keep root instructions for actions that may arise at any time. Docs need a root trigger. Deterministic transformations use a script; interpretation belongs in skills. Inject the relevant reference via a host-supported hook when available. Test the host rather than assuming Claude and Codex share conditional rules or hooks; provide a manual root route for hosts without the hook. Avoid unconditional injection of all references and duplicate injection on every read.

## Validate meaning and loading

Record every source line lost from its original location, with approved ID and whether moved, rewritten or deleted. Search old filenames and check every configured paths glob against real files. Only install-enabled roots count toward skill discovery savings.

Give a new independent reviewer only the disappeared lines and repository. Ask it to search key nouns and meanings, not exact complete sentences; no author conclusions. Restore unintended losses verbatim, except skills explicitly removed by the user. Recheck changed evidence after restoration.

For injection, temporarily place a random marker in the destination. Use two independent new sessions without the marker or prior answers in their prompts. Read a matching file then ask for the marker; in the negative session read only a nonmatching file. Verify the actual Read and hook transcript. The negative session must not search the injection file. Remove the marker afterwards and retain results, not a permanent password. Also verify every host reads root constraints; absent support is a reported limit, not a pass.

Record model/host version, baseline, approved changes, line ledger and test outcomes. Re-run after model upgrades without treating past deletions as authorization for new ones. Respect the project's build/restart or release rules after changing executable scripts. Never publish, push or migrate personal data just because context maintenance is authorized.
