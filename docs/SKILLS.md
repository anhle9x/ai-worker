[Tiếng Việt](SKILLS.vi.md) | English <!-- i18n-allow -->

# Skills and rules

**Every skill comes with the plugin.** These are for everyday work: `meeting-notes`, `lesson-generator`, `handoff`, `make-skill`, `wtf`, `write-paper`, `write-patent`. The others are for people who write code or run systems: testing, coding, security and UI, `write-spec` for specifications, `draw-flow` for Mermaid diagrams, `commit-trail` for commit messages that say what was proven and measured, `prove-it` to run a real check before a job is called done, `ce-noslop` for plain English or Vietnamese writing with no AI tells, `keep-lesson` to keep what a solved problem taught so the next change does not learn it again, `session-retro` to find what in a repository keeps tripping Claude up, `ai-cost-report` for the cost and speed of an AI project or application your team built. The plugin also ships the `planner` assistant, the rules for technical work, and the guidance and security rules (on only in the team package). Type `/ai-worker:help` in a session to see the list on your computer.

**The tools some of those skills need come with the installer, for people who write code.** The last step of the staff installer installs Node.js and adds MCP Playwright and MCP Chrome DevTools to the AI Lead you chose (Claude Code, Codex or Cursor), with no question. A team can turn this off with `"devTools": false` in `packaging/company.json`. Windows uses `winget` to install Python, Chrome and ffmpeg when missing; a Mac can install those only if Homebrew is writable, and otherwise the installer lists at the end what is still missing. `stageshow` and `video-shotcraft` are no longer offered: they install only when `AI_WORKER_WITH_STAGESHOW=y` or `AI_WORKER_WITH_VIDEO=y` is set before running `setup/install-deps.sh` (Windows: `install-deps.ps1`) from the package. Without the tools the skills are still there; `qa-test`, `qa-site` and `browser-testing-with-devtools` cannot drive a browser. To test a phone app, `qa-test` also needs a mobile MCP, which this step does not install: the skill names the one line to run when it finds none.

`video-shotcraft` uses Remotion, which has its own license, and some audio of unclear source: check before making videos for your organisation.

Sources and licenses of the skills: `skills/SOURCES.md`. The skills written by others are kept as their authors wrote them.

## Every skill

| Skill | For | What it does | Author | License |
|---|---|---|---|---|
| `meeting-notes` | Everyone | Turns rough meeting notes into minutes: decisions, actions with an owner and a deadline | Muse (alapha888/agent-skills-en) | MIT |
| `lesson-generator` | Everyone | Builds a short multi-lesson course with flashcards and quizzes | Elvis Saravia, DAIR.AI | MIT |
| `handoff` | Everyone | Writes the handoff note so the next session can carry on | This project | MIT |
| `make-skill` | Everyone | Turns a document or a team's procedure into a new skill: refuses a source holding secrets, checks its own draft, keeps it as a draft, switches it on only after a yes | This project | MIT |
| `wtf` | Everyone | Explains the last answer, a file, a link or a passage in plain words; starts when you say you did not understand, or type its name | Every (EveryInc/compound-engineering-plugin) | MIT |
| `write-paper` | Everyone | Writes a journal article or a conference paper from your own notes and results: an outline first, references each found in a bibliographic source, every number traced to the results record, and a review loop that keeps a revision only when it is not worse, with ChatGPT and Gemini as second opinions when they are installed and you agree | This project, after google-research/paper-orchestra | MIT |
| `write-patent` | Everyone | Drafts a patent or utility model application for you and your patent representative: an invention disclosure, prior art that was each opened, a chart of what is new, claims and description, and an examiner-style review; not legal advice | This project, after google-research/paper-orchestra | MIT |
| `qa-test` | Coding and systems | Tests one flow of a website, or of an iOS or Android app on a simulator or phone, and writes a bug report | This project | MIT |
| `qa-site` | Coding and systems | Tests a whole web project, flow by flow, into one report | This project | MIT |
| `write-spec` | Coding and systems | Writes a specification: goal, scope, roles, numbered requirements | This project | MIT |
| `commit-trail` | Coding and systems | Writes or checks a commit message: the kind of change, a fix's proven cause, the command that was run and what it showed | This project, after NextCore's commit-trail | MIT |
| `prove-it` | Coding and systems | Before Claude says a job is done, fixed or passing, runs the smallest real check that could prove it wrong, shows the result, and says what was not checked | Dead Internet Studios (100x-engineer-skill) | MIT |
| `keep-lesson` | Coding and systems | Keeps the lesson of a solved, checked problem in the cheapest form that stops the repeat (a test, a line in the coding standards, or a short note in `docs/lessons/`), and reads those notes before the next change in the same area | This project, after Every's ce-compound | MIT |
| `session-retro` | Coding and systems | Looks back over Claude Code sessions in a repository (this one by default) for what in the repository keeps costing Claude effort or leading it into mistakes, proposes at most five fixes the evidence supports, and changes nothing until you approve; starts when you ask for a look back, or type its name | This project, after Every's ce-retro | MIT |
| `ce-noslop` | Coding and systems | Rewrites, checks or drafts English or Vietnamese prose so it reads plainly and has no AI writing tells, keeping every fact; Vietnamese has its own list of tells, and other languages get only its general tests | Every (EveryInc/compound-engineering-plugin); the Vietnamese list by this project | MIT |
| `draw-flow` | Coding and systems | Draws how a system really works as checked Mermaid diagrams | This project | MIT |
| `ai-cost-report` | Coding and systems | Adds a small meter to an AI project or application your team built, with any LLM provider (one file for Python, JavaScript, TypeScript, C#, Go, Java (and Kotlin), Rust or C/C++, a line format for any other language), and turns what it measured into a cost and speed report, HTML and CSV | This project | MIT |
| `browser-testing-with-devtools` | Coding and systems | Tests pages through Chrome DevTools: DOM, console, network | Addy Osmani | MIT |
| `interview-me` | Coding and systems | Asks one question at a time until the real need is clear | Addy Osmani | MIT |
| `ui-ux-pro-max` | Coding and systems | Interface and UX guidance with searchable styles and palettes | Next Level Builder | MIT |
| `tdd` | Coding and systems | Test-driven development, red-green-refactor | Matt Pocock | MIT |
| `diagnosing-bugs` | Coding and systems | A loop for hard bugs and slowdowns | Matt Pocock | MIT |
| `codebase-design` | Coding and systems | Vocabulary for designing deep modules | Matt Pocock | MIT |
| `domain-modeling` | Coding and systems | Builds the project's glossary and decision records | Matt Pocock | MIT |
| `improve-codebase-architecture` | Coding and systems | Finds where the code can be deepened and reports it | Matt Pocock | MIT |
| `grilling` | Coding and systems | Stress-tests a plan or idea with hard questions | Matt Pocock | MIT |
| `security-audit` | Coding and systems | Security review of code, APIs and services | Cloudflare, Inc. | MIT |

`stageshow` and `video-shotcraft` are not in this repository; they are downloaded only when asked for with an environment variable (see above).
