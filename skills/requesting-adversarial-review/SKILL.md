---
name: requesting-adversarial-review
description: Use when a large chunk of work is finished and needs an adversarial review before it is called done, when the user asks for a review from agy, Gemini, codex or a second model, or when fixes from an earlier review need a re-review.
---

# Requesting an adversarial review

## Overview

The aim is one review round that finds every material problem. Every reviewer receives the same compact request, reviews the same commit and follows the same reviewer guide. The reviewers are a fresh Claude subagent and agy (Gemini). Add codex when the user or the project's instructions ask for it. If the user names specific reviewers, run only those.

Two guides sit beside this file. `requesting-llm-code-review-guidelines.md` governs how the request is written. `adversarial-llm-code-review-guidelines-final.md` governs how a review is conducted; follow it yourself whenever you are the reviewer.

## Steps

1. **Pin the code state.** Reviewers see one commit. The script gives agy and codex an export of the files that git tracks at that commit, with no git history, so uncommitted and ignored files are not in it. The export holds the committed content, so encrypted files stay encrypted and Git LFS files are pointers. If the work is not committed, ask the user before committing it. The Claude reviewer reads the working tree, so check with `git status` that the tree is clean and that HEAD is the commit, and do not edit files or switch branches until that reviewer has finished. If the tree is not clean, ask the user how to proceed.

2. **Write the request.** Read `requesting-llm-code-review-guidelines.md` and fill in its section 20 template (section 21 for a re-review). Save the request to a file outside the repository. State intent, invariants, claims and validation results with their scope. Do not argue that the change is correct and do not include your reasoning. Complete the checklist at the end of that guide before going on.

3. **Start the reviewers in parallel.**

   For agy, run the script from inside the repository, in the background, with the review redirected to a file outside the repository. A review can take a little over 30 minutes. Pass `--base` when the review is of a change: the reviewer then receives the diff from the merge base of that revision to the commit. Leave it out to review the whole tree.

   ```bash
   ~/.claude/skills/requesting-adversarial-review/scripts/external-review.sh \
     --reviewer agy --commit <commit> --base <base branch or commit> \
     --request <request file> > <review file> 2> <log file>
   ```

   For Claude, start a fresh general-purpose agent with the Agent tool. Do not use a fork, because a fork inherits your context and your conclusions, and do not use an agent type that brings its own review method. Its prompt contains the repository path, the commit and the base, the absolute path to `adversarial-llm-code-review-guidelines-final.md`, the path to the request file, and these rules: follow the guide, end with its standard review outcome, do not change files, and do not rerun the validation listed in the request. Do not add your own view of the change.

   The export does not confine the reviewers. Both agy and codex can read other files on the machine, and what they read goes to an outside service. Tell the user this before the first external review of a sensitive project.

   For codex, use the same script with `--reviewer codex`, and `--model` when the project names one.

4. **Check that each review happened.** The script exits with 0 only when the reply ends with the standard review outcome and names exactly one disposition; apply the same test to the Claude reviewer's reply. The script checks the form of the reply and cannot judge its content, so read every review before relying on it. Any other exit code means there is no accepted review from that reviewer. Read the log file, fix the cause if there is one and run it again once. agy returns an empty reply (exit code 4) when it tries a command that the session denies, and one retry is enough for that too. If a reviewer still has not produced an accepted review, tell the user and do not present the remaining reviews as the full result. On exit code 4 the log file holds the whole reply; if it reads as a complete review, show it to the user and let them decide whether to count it. Run the script with `--help` for the exit codes and options.

5. **Verify, then report.** Check every finding against the code before acting on it. Two reviewers agreeing is weaker evidence than a demonstration. Tell the user what each reviewer found, which findings you confirmed and which you rejected, with the reason for each rejection. Direction challenges are the user's decision. Fix confirmed defects only after reporting them, and ask before committing, as in step 1.

6. **Re-review after fixes.** Commit the fixes, write a new request from the section 21 template with the previous findings, and send it to the same reviewers.

## Common mistakes

| Mistake | Correction |
|---|---|
| Summarising the reviewer guide in the subagent prompt | Give the path to the guide; a summary drops the reporting threshold and the passes |
| Telling the reviewer what you think is right or wrong | Send the request file only |
| Reviewing a working tree with uncommitted changes | Commit first, so that all reviewers see the same code |
| Reading a failed run's output as a review | A non-zero exit code is never a review |
| Dropping a finding without telling the user | Report every finding and its outcome |
