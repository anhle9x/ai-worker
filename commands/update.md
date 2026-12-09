---
description: "Check for and install a new version of the plugin from the team server. Kiểm tra và cài bản mới của plugin từ máy chủ của nhóm."
disable-model-invocation: true
---

The AI Worker plugin answers `/ai-worker:update` (and `/update` on Claude Code before 2.1.318) itself, without asking the model. This file only makes the command show in the list before a session has started.

If you are reading this, the plugin's hook did not answer. Do not try to do the command's work yourself. Tell the person, in their language, to quit the Claude app completely and open it again, then type `/ai-worker:update` once more.
