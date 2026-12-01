# Privacy

ask-model is a set of files that run on your Mac. It has no server and no account, and I collect nothing: no usage data and no prompts. GitHub shows me anonymous clone and visit counts, as it does for any public repo, and nothing that identifies you.

## What leaves your Mac, and to whom

Only the prompts you send to a cloud provider, through that provider's own command-line tool, signed in with your own account:

| provider | tool | the prompt goes to | their terms apply |
|---|---|---|---|
| codex | OpenAI Codex CLI | OpenAI | your ChatGPT or OpenAI account |
| vibe | Mistral Vibe | Mistral AI | your Mistral account |
| agy | Google Antigravity CLI | Google | your Google account |
| local | Ollama | nobody: it runs on your Mac | |

Each cloud tool can also read files in the folder it runs in, and other files by full path, and send what it reads to its vendor. The plugin starts them in an empty folder unless you listed the current folder as trusted, but that is a starting point, not a wall. Before each call, the skill tells Claude to say what will be sent and to which vendor, and to check it against the data rules you wrote. That is an instruction Claude follows, not a lock in the code.

What each vendor does with your prompts (retention, training) is set by your plan and settings with that vendor, not by this plugin.

## What stays on your Mac

What the plugin writes is in `~/.ask-model/` (or the folder `ASK_MODEL_HOME` names), readable by your user account only:

- `config` and `registry.md`: your settings, your data rules and your notes.
- `usage.log`: one line per call, with the first 60 characters of the prompt.
- `transcripts/`: the full prompt and reply of every call, deleted after 30 days unless you keep one.
- `available.md`: what is installed and signed in, written by `ask-model status`. `sandbox/`: the empty folder the cloud tools start in.

Delete the folder and all of it is gone. Two things sit outside it: `~/.ollama/serve.log`, written when the plugin starts Ollama, and each vendor tool's own sign-in and history in its own folder (`~/.codex`, `~/.vibe`, `~/.gemini`).

## Contact

Questions or a privacy concern: open an issue at https://github.com/nunomnferreirapt/ask-model-skill/issues.
