# Adversarial review skill

This is a Claude Code skill that sends a commit to several AI reviewers and collects their findings. Every reviewer receives the same request, reviews the same commit and follows the same review guide. The reviewers are a fresh Claude agent and Gemini, through the `agy` (Antigravity) command. Codex can be added on request.

The repository also contains the `CLAUDE.md` and the writing standard that the skill was written to work with. Both are optional.

## Privacy

A review sends the tracked files of your commit to the services behind the reviewers you run: Anthropic for Claude, Google for `agy` and OpenAI for `codex`. The reviewers can also read files outside the project, and anything they read is sent too. Do not use the external reviewers on code that you are not permitted to share with those services.

## Requirements

- Claude Code
- git 2.41 or later
- GNU `timeout`, which is part of coreutils (`brew install coreutils` on macOS)
- `agy`, `codex` or both, installed and signed in

The skill has been tested on macOS with git 2.54.0, `agy` 1.6.5 and `codex` 0.180.0. It has not been tested on Linux or Windows.

## Installation

Copy the skill into your personal skills directory:

```bash
mkdir -p ~/.claude/skills
cp -R skills/requesting-adversarial-review ~/.claude/skills/
```

To use the project instructions as well, copy `CLAUDE.md` and the `doc` directory into the root of your project. `CLAUDE.md` expects the skill in the location above and the writing standard at `doc/natural-language-editorial-standard.md`. Add your own details under its "Project-specific notes" heading. `AGENTS.md` is a link to `CLAUDE.md` for tools that read that name.

## Use

Commit your work, then ask Claude for an adversarial review or type `/requesting-adversarial-review`. Claude writes the review request, runs the reviewers, checks their findings against the code and reports the result. Each external review has a limit of 30 minutes by default.

The script can also be run by itself from inside a git repository:

```bash
~/.claude/skills/requesting-adversarial-review/scripts/external-review.sh \
  --reviewer agy --commit HEAD --base main --request request.md
```

Run it with `--help` for the options and exit codes. The default `agy` model is Gemini Neon (High). If your account does not offer it, choose another from `agy models` and pass it with `--model`.

## How your repository is protected

The external reviewers work on a temporary copy of the commit, which is deleted afterwards. The copy contains the committed content without git filters, so files encrypted with a tool such as git-crypt stay encrypted.

`agy` runs in plan mode with only `grep` and `ls` allowed, and `codex` runs in its read-only sandbox. In testing, `agy` refused every attempt to write a file. That depends on the behaviour of the installed version and on your own `agy` settings, so treat it as a precaution and not a guarantee.

## Tests

```bash
skills/requesting-adversarial-review/scripts/test-external-review.sh
```

The tests use stand-ins for `agy` and `codex`. They need no network access and use no quota.

## Licence

MIT. See `LICENSE`.
