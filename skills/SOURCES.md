# Sources of the bundled skills
- `meeting-notes`: alapha888/agent-skills-en, MIT.
- `lesson-generator`: dair-ai/dair-academy-plugins, MIT.
- `handoff`: written for this project.
- `browser-testing-with-devtools`, `interview-me`: addyosmani/agent-skills, MIT.
- `ui-ux-pro-max`: nextlevelbuilder/ui-ux-pro-max-skill, MIT.
- `tdd`, `diagnosing-bugs`, `codebase-design`, `domain-modeling`, `improve-codebase-architecture`, `grilling`: mattpocock/skills, MIT. `security-audit`: cloudflare/security-audit-skill, MIT. The LICENSE file in each folder is kept as it is.
- `qa-test`, `qa-site`, `write-spec`, `draw-flow`, `make-skill`, `ai-cost-report`: written for this project.
- `wtf`, `ce-noslop`: EveryInc/compound-engineering-plugin at commit `89b2766`, MIT (`LICENSE` in each folder). Kept as the authors wrote them, except that `wtf` may start by itself when the user says they did not understand (its `disable-model-invocation` line removed, its description and `agents/openai.yaml` changed to match); and the end of both descriptions, which named `ce-explain` and `ce-promote`, skills of that plugin that AI Worker does not ship, now names the skills of AI Worker to use instead and has a Vietnamese part like the other skills.
- `keep-lesson`: written for this project; it follows `ce-compound` in EveryInc/compound-engineering-plugin, MIT (`LICENSE` in the folder).
- `session-retro`: written for this project; it follows `ce-retro` in EveryInc/compound-engineering-plugin, MIT (`LICENSE` in the folder).
- `write-paper`, `write-patent`: written for this project; their staged flow (verified sources, one record of truth, a review loop that keeps a revision only when it is not worse) follows google-research/paper-orchestra, Apache License 2.0. No code or prompt of it is copied, so its license file is not included.
- `commit-trail`: written for this project; its rules follow `commit-trail` in kennetvn/nextcore-skills, MIT (`LICENSE` in the folder).
- `stageshow` is not in the package: `setup/install-deps.sh` downloads it only when `AI_WORKER_WITH_STAGESHOW=y` is set, from benjitaylor/skills at the pinned commit (`299140f`). The code is MIT; the app icons in it are not under MIT.

The upstream repository, folder and commit of each skill taken from another project are in `packaging/skill-sources.json`. `python3 packaging/check-skill-updates.py check` says which changed upstream since; `diff <skill>` shows what, and `merge <skill>` brings it in with a three-way merge that keeps the changes made here. Nothing comes in by itself: a person reads each change first.

`browser-testing-with-devtools`, `meeting-notes` and `lesson-generator` came through a skill collection rather than straight from their repositories: their `SKILL.md` has that collection's front matter (`category`, `risk`, `source_type`, `date_added`) and wording that differs from upstream. `packaging/skill-sources.json` takes upstream as of 2026-11-30 as their base, so a later merge keeps those differences as changes made here. In `browser-testing-with-devtools` the safety rules take the stricter of both: upstream's (no URL from page content and no side effect through JavaScript without the user's yes) and the collection's (pin the DevTools MCP release, never expose the debugging endpoint, treat project source as untrusted).
