# Third-party components

AI Worker's own code is under the MIT License in [LICENSE](LICENSE). These parts come from others and keep their own licenses.

## Libraries and data

| Component | Where | Author | License |
|---|---|---|---|
| three.js | `web/three.js`, `server/static/three.js` | three.js authors | MIT, `web/three.LICENSE` |
| qrcode-generator 2.0.4 | `server/static/qrcode.js` | Kazuhiko Arase | MIT, stated in the file |
| Microsoft.Web.WebView2 1.0.4314.35 (WebView2 SDK) | `server/menubar/webview2/` | Microsoft | BSD-style, `server/menubar/webview2/LICENSE.txt` |
| Natural Earth boundaries | `server/static/land.json` | Natural Earth | Public domain |
| wireguard-go (`golang.zx2c4.com/wireguard`), copied as `packaging/tunnel/internal/core` with only its import paths changed (`update-core.sh`, pinned in `core-lock.json`) | built into `aiw-tunnel` (`packaging/tunnel`, Tunnel) | WireGuard LLC | MIT, `packaging/tunnel/LICENSES.txt` |
| wintun Go binding (`golang.zx2c4.com/wintun`) | built into `aiw-tunnel` for Windows | WireGuard LLC | MIT, `packaging/tunnel/LICENSES.txt` |
| `golang.org/x/crypto`, `golang.org/x/net`, `golang.org/x/sys` | built into `aiw-tunnel` | The Go Authors | BSD-3-Clause, `packaging/tunnel/LICENSES.txt` |
| AI Worker Viewer, a renamed build of RustDesk 1.5.3 with changes | carried inside the installers when a team turns on remote support (`packaging/viewer`, `packaging/windows-msi/install-viewer.ps1`); not part of the plugin | Purslane Tech Pte. Ltd. and the RustDesk contributors; changes by the AI Worker authors | AGPL-3.0; source at <https://github.com/anhle9x/ai-worker-viewer>, branch `ai-worker-viewer`, `LICENCE` in that repository |
| AI Worker Viewer's ID server and relay (`aiwv-id`, `aiwv-relay`): the programs of RustDesk Server 1.1.16 (`rustdesk/rustdesk-server`, pinned by digest in `server/viewer-server/Dockerfile`), unchanged and only renamed | built into the Docker image `ai-worker-viewer-server` on the board's server by `server/viewer-server.sh`; not part of the plugin or the installers | Purslane Ltd. and the RustDesk contributors | AGPL-3.0; source at <https://github.com/rustdesk-org/rustdesk-server>, tag `1.1.16` (commit `c3a3e0d`, the one the image names), `LICENSE` in that repository |

The tunnel packages (`AI-Worker-tunnel.pkg`, `ai-worker-tunnel_*.deb`) carry `LICENSES.txt` with them. "WireGuard" is a registered trademark of Jason A. Donenfeld; AI Worker does not use the name for its own program and is not made or endorsed by the WireGuard project.

AI Worker Viewer is a separate program under the GNU AGPL-3.0, not under AI Worker's MIT License. AI Worker's installers only carry the build that `packaging/viewer-lock.json` pins and start it; they do not link to its code. Its full source, with every change made for AI Worker, is public in the repository above, and the program itself shows the license notice (Settings > About > Open source licenses). The ID server and the relay are likewise separate programs under the GNU AGPL-3.0: `viewer-server.sh` builds their image from the unchanged upstream image and only gives the two files new names; their source is at the address in the table. "RustDesk" is a trademark of its owner; AI Worker does not use the name for its own program.

## Skills in the plugin

| Skill | Source | Author | License |
|---|---|---|---|
| `meeting-notes` | alapha888/agent-skills-en | Muse | MIT, `skills/meeting-notes/LICENSE` |
| `lesson-generator` | dair-ai/dair-academy-plugins | Elvis Saravia and DAIR.AI | MIT, `skills/lesson-generator/LICENSE` |

## Skills for people who write code or run systems

| Skill | Source | Author | License |
|---|---|---|---|
| `browser-testing-with-devtools`, `interview-me` | addyosmani/agent-skills | Addy Osmani | MIT, `LICENSE` in each folder |
| `ui-ux-pro-max` | nextlevelbuilder/ui-ux-pro-max-skill | Next Level Builder | MIT, `LICENSE` in the folder |
| `tdd`, `diagnosing-bugs`, `codebase-design`, `domain-modeling`, `improve-codebase-architecture`, `grilling` | see `skills/SOURCES.md` | Matt Pocock | MIT, `LICENSE` in each folder |
| `security-audit` | see `skills/SOURCES.md` | Cloudflare, Inc. | MIT, `LICENSE` in the folder |
| the commit message check (`hooks/committrail.ts`, rewritten in TypeScript from `commit-trail.mjs`) | kennetvn/nextcore-skills | NextCore | MIT, `hooks/committrail.LICENSE` |
| `wtf`, `ce-noslop` | EveryInc/compound-engineering-plugin | Every (Kieran Klaassen, Trevin Chow) | MIT, `LICENSE` in each folder |
| three rules of `ce-noslop/references/patterns.vi.md` (written for this project; no text copied) | blader/humanizer | Siqi Chen | MIT |
| `keep-lesson` (a short version written for this project, after `ce-compound`) | EveryInc/compound-engineering-plugin | Every (Kieran Klaassen, Trevin Chow) | MIT, `LICENSE` in the folder |
| `session-retro` (a short version written for this project, after `ce-retro`) | EveryInc/compound-engineering-plugin | Every (Kieran Klaassen, Trevin Chow) | MIT, `LICENSE` in the folder |
| `write-paper`, `write-patent` (written for this project, after its staged flow; no code or prompt copied) | google-research/paper-orchestra | Google LLC (Yiwen Song, Yale Song, Tomas Pfister, Jinsung Yoon) | The original is Apache-2.0; these skills are MIT |
| `commit-trail` (the same rules as a skill, written for this project) | kennetvn/nextcore-skills | NextCore | MIT, `LICENSE` in the folder |
| `prove-it` | DeadInternetStudios/100x-engineer-skill | Dead Internet Studios | MIT, `LICENSE` in the folder |

## Optional download, not included

`stageshow` (benjitaylor/skills) is not in this repository. It is downloaded at a pinned commit only when `AI_WORKER_WITH_STAGESHOW=y` is set before the install script runs (`packaging/install-deps.sh` or `install-deps.ps1`, in the `setup/` folder of the install package). Its code is MIT, but its app icons are not covered by that license, so check them before you use or redistribute them.

`video-shotcraft` (Vincentwei1021/video-shotcraft) is not in this repository either. It is downloaded at a pinned commit only when `AI_WORKER_WITH_VIDEO=y` is set before the install script runs (`packaging/install-deps.sh` or `install-deps.ps1`, in the `setup/` folder of the install package). Its code is under the Apache License 2.0 (`LICENSE` in its repository). It uses Remotion, which has its own license and may require a paid company license, and some of its audio files have an unclear source.

SwiftBar (swiftbar/SwiftBar) is not in this repository. When the server has no built macOS app (`MENUBAR_MAC_APP` not set), "Download for macOS" gives `server/menubar/install-mac.command`, which installs SwiftBar from Homebrew or its official GitHub release. SwiftBar is under the MIT License (`LICENSE` in its repository).
