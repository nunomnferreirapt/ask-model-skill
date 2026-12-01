---
name: ask-model
description: Send a prompt to another model from inside Claude Code and bring the answer back with Claude's own check. Codex (OpenAI), Mistral Vibe, Google Antigravity (Gemini and others) and local Ollama models, each in a read-only headless mode. Use when the user asks for a second opinion from another vendor, says "ask codex", "ask gemini", "ask mistral" or "ask a local model", wants to compare models on one prompt, wants private or bulk work kept on a local model, or asks which model to use for a task.
---

# ask-model

One runner, four providers, and a registry that says who is good at what. Claude Code stays the conductor: it picks the provider, writes a prompt that stands alone, runs the call, and checks the answer before presenting it.

Two places matter:
- **The plugin's files** (this file, the runner in `${CLAUDE_SKILL_DIR}/scripts/ask.sh`, the templates) are read only; an update replaces them.
- **The user's state** lives in `~/.ask-model/` (or `$ASK_MODEL_HOME`): `config` (trusted folders, local model, Vibe price cap), `registry.md` (data rules, providers, routing, observations), `available.md` (written by `ask-model status`), `usage.log` (one line per call), `transcripts/` (full prompt and reply per call, deleted after 30 days unless moved to `transcripts/kept/` with `ask-model keep <file>`). The first call creates the folder from the templates and never overwrites it.

The command is `ask-model`, on the PATH while the plugin is enabled. If it is not found, call `${CLAUDE_SKILL_DIR}/scripts/ask.sh` the same way.

## STEP 0: Read state

Read `~/.ask-model/registry.md` and `~/.ask-model/available.md`. If either is missing, or `available.md` is older than seven days, run `ask-model status` first and read its output. Never answer "which models do I have" from memory: the list comes from these files.

## STEP 1: Data rules (first use only)

If the "Your data rules" section of `registry.md` says `setup: not done`, ask the user in one message:
- which folders or kinds of material are private (an employer's code, personal documents, anything under an NDA), and which providers each may go to (local keeps everything on the Mac; codex, vibe and agy send it to OpenAI, Mistral and Google);
- which folders the cloud CLIs may read when started inside them (these become `trusted = ...` lines in `~/.ask-model/config`; with none, every cloud call runs from an empty sandbox folder).

Write the answers as the table in that section, replace `setup: not done` with `setup: done <date>`, and add the trusted lines to `config`. Show the user the two changes in three lines.

## STEP 2: Pick the provider and say why

If the user named a provider or model, use it. Otherwise pick from the routing table in `registry.md` and state the choice in one line with the reason, for example: "Codex at high effort, because a different vendor's review is the point." Offer `compare` when the task is itself about learning which model is good at what.

## STEP 3: Privacy gate

Before sending anything, tell the user in one line what will leave the Mac and to which vendor, and check it against "Your data rules". Material the rules keep from a provider is never sent to it; offer `local` instead. Never put secrets, `.env` contents, tokens or keys in a prompt, and never attach a file without reading it first. Codex and Antigravity read the folder they run in: the runner starts them from the sandbox unless the current folder is trusted in `config`, and it says so on stderr. The sandbox is a starting point, not a wall: they can still open files elsewhere by full path. When the question sits near material the rules keep from that vendor, use `local`.

## STEP 4: Write a prompt that stands alone

The other model sees none of this conversation. Put in the prompt: the goal, the code or text itself, the constraints (library, style, what to do with missing data), and the output format wanted. For a 7B local model, also name the library or say "standard library only", and ask for the shortest correct answer. For Vibe, when no files are needed, open with "Answer from this prompt alone, no tools." Anything with quotes, newlines or more than a few lines goes into a file in the scratchpad directory and is passed as `@path`.

## STEP 5: Run

```
ask-model ask <codex|vibe|agy|local> "<prompt or @file>" [-m model] [-e low|medium|high|xhigh|max] [-n turns] [-t seconds]
ask-model compare "<prompt or @file>" codex vibe local:mistral:7b
```

Run it from the folder the question is about when that folder is trusted. A failure prints the tool's own message on stderr: report it as it is, and do not retry blindly. A first call to a cloud CLI that was never signed in fails with a login message; tell the user to run that CLI once in a terminal to sign in (see the plugin's install guide).

## STEP 6: Check and present

Give the user the transcript path the runner prints, quote the reply word for word with the provider and model, then add your own check in two or three lines: does it meet the spec, what the provider's known failure modes in `registry.md` say to look at, and the seconds and tokens. The check is part of the answer; a relayed reply without it is not finished.

## STEP 7: Record what changed

The usage log is automatic. When a run shows something new about a provider (a model name, a limit hit, a failure mode, a strength), add one dated line at the top of "Your observations" in `registry.md`. When a tool or model changes, fix the table it lives in and write the date.

## Quota

Each cloud call costs 6k to 8k tokens before the prompt, out of the user's plan with that vendor. Batch small questions into one call, send trivial ones to `local`, and use `ask-model status` for the running totals.
