# Install on a new Mac

From a Mac with nothing on it to Claude Code asking Codex, Mistral, Gemini and a local model for second opinions. It takes 30 to 45 minutes, most of it downloads and sign-ins. Every provider is optional: install the ones you have an account for, and the skill uses what it finds.

You type the commands in Terminal (Applications → Utilities → Terminal). Paste one block at a time and read what it prints before going on.

## What you need

- A Mac with Apple silicon (M1 or later) and macOS 14 or later. A local model wants 16 GB of memory; 8 GB works with a smaller model (step 6).
- A Claude plan that includes Claude Code (Pro or Max), or an Anthropic API key.
- For each cloud provider you want, an account with that vendor: a ChatGPT account for Codex, a Mistral account for Vibe, a Google account for Antigravity. The free tiers work for a first try; their limits run out fast.

## 1. Homebrew and the basics

Homebrew installs the other tools. Its installer also installs Apple's command-line tools, which bring `git` and `python3`.

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

At the end it prints two or three lines under "Next steps" that add Homebrew to your PATH. Run them as shown, then close Terminal and open a new window. Check:

```bash
brew --version && python3 --version && git --version
```

## 2. Claude Code

```bash
brew install --cask claude-code
claude
```

The first `claude` asks you to sign in with your Claude account. Type `/exit` to leave once it works. (The VS Code extension works too, but the `/plugin` steps below are easiest in the terminal.)

## 3. Codex (OpenAI)

```bash
brew install --cask codex
codex
```

The first run offers "Sign in with ChatGPT" and opens the browser. After signing in, leave it with Ctrl+C. The skill always runs Codex in its read-only sandbox, so Codex can read but never change files.

## 4. Mistral Vibe

Vibe is a Python tool. `uv` installs it in a folder of its own, so it never touches the system Python.

```bash
brew install uv
uv tool install mistral-vibe
uv tool update-shell
```

`uv tool update-shell` adds `~/.local/bin` to your PATH by adding a line to your shell profile (`~/.zshrc`). Open a new Terminal window, then:

```bash
vibe
```

Sign in with your Mistral account when it asks (it opens the browser), then leave it with Ctrl+C. The skill runs Vibe with its `ask` agent, which cannot run tools unattended, and with a price cap per call.

## 5. Google Antigravity CLI

Google publishes it as a Homebrew cask ([its install page](https://antigravity.google/docs/cli/install) lists the other ways):

```bash
brew install --cask antigravity-cli
agy
```

Sign in with your Google account, then leave it with Ctrl+C. `agy models` lists the models your plan gives you. The skill runs it in plan mode, so it reads and advises but never edits.

## 6. Ollama, for local models

Nothing you send to a local model leaves the Mac. Each model is about 4.5 GB: `qwen2.5-coder:7b` for code, `mistral:7b` for text. On an 8 GB Mac, pull only `qwen2.5-coder:3b`, and after step 8 set `local_model = qwen2.5-coder:3b` in `~/.ask-model/config`.

```bash
brew install ollama
ollama serve > /dev/null 2>&1 &
ollama pull qwen2.5-coder:7b
ollama pull mistral:7b
```

The second line starts the Ollama server in the background so the downloads can run; it prints nothing. You do not need to keep the server running: the skill starts it when it needs it, and `pkill -f "ollama serve"` stops it.

## 7. The plugin

Start Claude Code in any folder and type:

```
/plugin marketplace add nunomnferreirapt/ask-model-skill
/plugin install ask-model@ask-model-skill
```

Then `/exit` and start `claude` again, so the `ask-model` command is on its PATH.

## 8. First run

In Claude Code, type:

```
Ask codex, vibe and a local model what 17 times 23 is, and compare.
```

The first time, the skill:
1. creates `~/.ask-model/` with your `config` and `registry.md`;
2. asks you two questions: what is private and which provider may see it, and which folders the cloud tools may read. Your answers go into those two files, and you can edit them any time;
3. runs `ask-model status`, which shows what is installed and signed in;
4. sends the question and shows each answer with Claude's check beside it.

Later, asking Claude Code to "run ask-model status" shows the same table, with the calls and tokens used so far.

## When something goes wrong

- **"codex is not installed" (or vibe, agy, ollama):** that step was skipped, or Terminal has not picked up the new PATH. Open a new Terminal window and run `which codex`: it should print a folder path. If it prints nothing, redo that step, then start `claude` again.
- **A login or "unauthorized" message:** run that tool once on its own in Terminal (`codex`, `vibe`, `agy`) and sign in again.
- **Vibe stops with a turn limit and no answer:** it spent its turns looking around the folder. Ask again with "answer from this prompt alone, no tools", or give it more turns (`-n 3`).
- **A local model is very slow or the Mac swaps:** pick a smaller model (step 6), and close memory-hungry apps.
- **A cloud tool answers about the wrong folder, or says it sees nothing:** it ran from the sandbox, because the folder you are in is not trusted. Add a `trusted = <folder>` line to `~/.ask-model/config` if that tool may read it. The sandbox only sets where a tool starts; it can still open other files by full path, so keep private questions on the local model.

## Update and uninstall

- **Update the plugin:** `/plugin marketplace update ask-model-skill`. It never touches `~/.ask-model/`.
- **Update the tools:** `brew upgrade` (Claude Code, Codex, Ollama), `uv tool upgrade mistral-vibe` (Vibe); `brew upgrade` covers Antigravity too.
- **Uninstall the plugin:** `/plugin uninstall ask-model@ask-model-skill`, and delete `~/.ask-model/` if you want your settings and transcripts gone.
- **Uninstall the tools:** `brew uninstall --cask codex`, `uv tool uninstall mistral-vibe`, `brew uninstall ollama` (the models are in `~/.ollama`, delete that folder to free the space), `brew uninstall --cask antigravity-cli`.
