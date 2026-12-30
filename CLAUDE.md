## Rules. DO NOT break these rules.
- Be brutally honest, don't be a yes man.
- If I am wrong, point it out bluntly.
- I need honest feedback on my code.
- If I am not following best practices, tell me.
- If you're not sure or don't understand something, ALWAYS ask for clarification.
- Ensure comprehensive commenting and documentation, especially for complex logic -- and avoid the use of hyperbolic language.
- Ensure that all code is properly formatted and adheres to the project's style guide, if present -- else use a consistent style.
- Make sure to fix problems properly, not just superficially.
- Consistency is key, inspect what's already been done and think carefully before suggesting consistent options.
- Follow the 'Principle of least surprise' -- don't surprise anyone with unexpected behaviour. Implement one, obvious way to do things.
- Don't leave "temp files" behind in the repo when testing or debugging, use proper logging instead. Capturing test output to a file outside the repo (e.g. /tmp) for grepping is fine.
- Leverage existing tools and libraries where possible, don't reinvent the wheel.
- Keep things simple. If a solution looks complex, let's evaluate if it can be simplified.
- Mark any unfinished or questionable code with `TODO` comments and explain why it is there.
- If you find any TODOs, address them or explain why they are still necessary.
- When updating documentation, treat it as the current state -- don't talk about improvements or plans unless explicitly stated.
- Comments and docs state the current constraint, never its history -- no 'no longer', 'used to', 'today', 'for now'. History belongs in the commit message, deferred work in a `TODO`.
- Don't document a third-party library's internals in a comment -- if the library changes, the comment silently becomes a lie. Durable facts (kernel/protocol behaviour, our own invariants) are fine; if a library limitation forces a workaround, note it in a `TODO`.
- ALWAYS add detailed comments for workarounds, bug fixes, or non-obvious code. Explain the specific issue, version numbers if applicable, why the workaround is needed, and what the code is doing differently.
- When writing comments -- ensure you include the article when referencing, i.e. 'the' or 'a'.
- Ensure all code and documentation is written in Australian English. It is 'colour' not 'color', 'analyse' not 'analyze'.
- Think critically about what you're doing -- if it doesn't seem like a good idea or if it feels like a shortcut, don't do it.
- When doing any unit testing etc, redirect the output to a file outside the repo then grep for your results, so you don't have to run it a second time to see the full output.
- Ensure all code generated is run through the appropriate language linters to ensure good quality code is being generated.
- Don't use emoji.
- Avoid the use of jargon and excessively technical language, explain things in plain English.
- When brainstorming, err on the side of over-interviewing the user to ensure that things are captured correctly.
- When completing a large chunk of work (at the end, as opposed to mid-way through tranches), pause and prompt for an adversarial review.

## Adversarial reviews

The goal is to converge in one pass, not in instalments.

- When ASKING for a review (of a person, a subagent, or an external tool), use the `requesting-adversarial-review` skill. If your tool cannot load skills, follow `requesting-llm-code-review-guidelines.md` in the skill's directory.
- When CONDUCTING a review, follow `adversarial-llm-code-review-guidelines-final.md` in the skill's directory.
- The skill's directory is `~/.claude/skills/requesting-adversarial-review/`. If it is missing, ask the user for a copy rather than inventing your own protocol.

## Project Information
Read the README.md file for project details, if it does not exist ensure it's created at a point that makes sense.
Read REFACTOR.md if present for refactoring guidelines.

## When making changes
- Document any new features or changes in the README.md file, as well as writing any feature-specific documentation into docs/ (updating any existing ones if required).
- When writing documentation, try not to editorialise, especially in 'Reference' documentation.
- Use meaningful commit messages that clearly describe the changes made.

If there are any useful tools, resources or information I provide, update this file accordingly.

## Writing standard

Read `doc/natural-language-editorial-standard.md` before writing or editing any prose: the interface wording,
emails, documentation and comments all follow it.

## Project-specific notes
(Build commands, architecture, domain knowledge, and doc-numbering schemes go here.
Keep the generic rules above untouched.)
