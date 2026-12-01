# ask-model-skill

A Claude Code plugin that asks other models for a second opinion without leaving the session. Claude picks the provider, writes a prompt that stands on its own, sends it to Codex (OpenAI), Mistral Vibe, Google Antigravity (Gemini and others) or a local Ollama model, and brings the answer back with its own check beside it. Every call is read only and has a time limit, and Claude never puts material your data rules keep from a vendor into a prompt to that vendor.

## Why this exists

Claude is the model I work with every day, and it is generous: ask it for a plan and it tends to come back with one more step, one more tool, one more layer. That makes it easy to end up deep in a rabbit hole. I wanted a second pair of eyes from a different vendor, trained differently, to ask the plain question: what is actually needed here? Mistral plays that role for me on the bigger plans. It reads the plan and says what it would cut. When the two disagree, I decide, and the disagreement shows me where each model leans. Claude still does the work; the second model keeps it down to earth.

## What it does

```mermaid
flowchart TB
    U(["You: ask mistral to review this plan"]):::human
    subgraph RUN["One call"]
        S0["`**Claude skill:** reads your registry and data rules`"]:::sys
        S1["`**Claude skill:** picks the provider, says why`"]:::sys
        S2["`**Claude skill:** privacy gate, says what leaves the Mac`"]:::sys
        S3["`**Claude skill:** writes a prompt that stands alone`"]:::sys
        R["ask-model runs the CLI read only, with no window and no questions"]:::sys
        S0 --> S1 --> S2 --> S3 --> R
    end
    U --> S0
    R --> P["codex · vibe · agy · local"]:::sys
    P --> A["The reply word for word, Claude's check, the transcript path"]:::out
    A -. "new lessons go to your registry" .-> S0

    classDef sys fill:#1f3a5f,stroke:#7aa2d8,color:#ffffff
    classDef human fill:#6b4514,stroke:#e0a95a,color:#ffffff
    classDef out fill:#1e4d3a,stroke:#6fcf97,color:#ffffff
    style RUN fill:transparent,stroke:#7f8c9a,stroke-dasharray:4 3
```

1. **Read state.** Your registry (`~/.ask-model/registry.md`): your data rules, the providers, a routing table of who is good at what, and what past runs taught. On first use the skill asks two questions and fills in the data rules.
2. **Pick and say why.** You name a provider, or Claude picks from the routing table and says why in one line: "Mistral, because a different vendor's read of the plan is the point."
3. **Privacy gate.** Before anything is sent, Claude says what leaves the Mac and to which vendor, and checks it against your data rules. Secrets and `.env` files never go in a prompt.
4. **A prompt that stands alone.** The other model sees none of your conversation, so the prompt carries the goal, the code or text, the constraints and the output format.
5. **Run.** The `ask-model` command runs the provider's CLI with no window and no questions, guards on.
6. **Check.** You get the reply word for word, Claude's two- or three-line check (does it meet the spec, what this provider tends to get wrong), the seconds and tokens, and the path of a transcript kept on your Mac.

## The guards

The guards live in the runner script, not in the prompt, so no prompt can switch them off:

| provider | how it runs |
|---|---|
| codex | `codex exec --sandbox read-only --ephemeral`: reads, never writes, keeps no session |
| vibe | the `ask` agent (no unattended tool calls), a turn cap and a price cap per call |
| agy | `--mode plan`: reads and advises, never edits |
| local | Ollama on `localhost`; nothing leaves the Mac |

Every call has a wall-clock limit. No auto-approve flag appears anywhere. The cloud CLIs look first at the folder they run in, so the runner starts them in an empty sandbox folder unless you are in a folder you listed as trusted. The sandbox sets where they start, not what they can open: Codex and Antigravity can still read other files on the Mac by full path, and what they read goes to that vendor. When a question sits near files that must not leave the Mac, send it to `local`. The prompt itself is passed on the command line, so another user account on the same Mac could see it in the process list while a call runs.

## What it runs, sends and fetches

- **Runs:** one shell script, `skills/ask-model/scripts/ask.sh`, through the `ask-model` command. It runs the CLIs you installed yourself (`codex`, `vibe`, `agy`) and talks to Ollama on `localhost`. When a local call needs Ollama and it is not running, the script starts it, and it keeps running until you stop it (`pkill -f "ollama serve"`). It uses `python3`, `perl` and `curl` from the Mac. It installs nothing, and nothing in it runs unless you call it: no scheduled job, no hooks, no MCP server.
- **Sends:** the prompt, to the provider you or Claude named: OpenAI through Codex, Mistral through Vibe, Google through Antigravity, each under your own account. A local call sends nothing off the Mac. Nothing is sent to me.
- **Fetches:** nothing. The script downloads no code and no data.
- **Writes:** in `~/.ask-model/` (or the folder `ASK_MODEL_HOME` names; see "Your files" below), plus `~/.ollama/serve.log` when it starts Ollama. Each vendor's CLI keeps its own sign-in and history in its own folder (`~/.codex`, `~/.vibe`, `~/.gemini`).

[PRIVACY.md](PRIVACY.md) has the same in full.

## Install

The full walk-through, from a new Mac to the first answer, is [docs/install-on-a-new-mac.md](docs/install-on-a-new-mac.md). In short:

1. Install the CLIs you have accounts for and sign in to each once: `brew install --cask codex`, `uv tool install mistral-vibe`, `brew install --cask antigravity-cli`, `brew install ollama`.
2. In Claude Code:

```
/plugin marketplace add nunomnferreirapt/ask-model-skill
/plugin install ask-model@ask-model-skill
```

3. Restart Claude Code and ask: "ask codex and a local model what 17 times 23 is, and compare."

Requirements: macOS, Claude Code with plugins, `python3`, `perl` and `curl` (all on a Mac once Apple's command-line tools are in), and at least one of the four providers.

## Usage

Talk to Claude Code as usual: "ask mistral for a second opinion on this plan", "have codex review this function at high effort", "send this to a local model", "compare codex and gemini on this prompt", "which model should I use for this?". Claude can also run the command directly:

```
ask-model ask <codex|vibe|agy|local> "<prompt or @file>" [-m model] [-e low|medium|high|xhigh|max] [-n turns] [-t seconds]
ask-model compare "<prompt or @file>" codex vibe agy local:mistral:7b
ask-model status          # what is installed and signed in, the models, the calls and tokens so far
ask-model models [provider]
ask-model keep <transcript>
```

## Three things to try

1. "Ask mistral to review this plan: is every step needed, and what would you cut?"
2. "Have codex review the function I just wrote, at high effort, and tell me whether you agree with its review."
3. "Compare codex, vibe and a local model on this prompt: write a Python function that parses an ISO 8601 date without any library."

If a call fails, [the install guide](docs/install-on-a-new-mac.md#when-something-goes-wrong) lists the usual causes.

## Your files

Everything that is yours lives in `~/.ask-model/` (or wherever `ASK_MODEL_HOME` points), created on first use and never overwritten by an update:

- `config`: trusted folders, the sandbox, the default local model, Vibe's price cap, how long transcripts are kept.
- `registry.md`: your data rules, the providers, the routing table, field notes, and your own dated observations. The skill reads it before every call and adds a line when a run teaches it something.
- `available.md`: what `ask-model status` found.
- `usage.log`: one line per call (date, provider, model, effort, seconds, tokens, the first 60 characters of the prompt).
- `transcripts/`: the full prompt and reply of every call, deleted after 30 days unless you move one to `transcripts/kept/` with `ask-model keep`. A transcript holds everything you sent, so it is as private as the prompt was.

## Repository layout

```
.claude-plugin/        plugin.json (the plugin) and marketplace.json (this repo as its marketplace)
skills/ask-model/
  SKILL.md             the steps Claude follows
  scripts/ask.sh       the runner
  templates/           config and registry.md, copied to ~/.ask-model/ on first use
bin/ask-model          the command, on Claude Code's PATH while the plugin is enabled
docs/                  the install guide for a new Mac
tests/                 pytest with stand-in CLIs: no network, no accounts
```

To run the tests: `uv sync && uv run pytest`.

## License

MIT, see `LICENSE`.

Built by [Nuno Ferreira](https://www.linkedin.com/in/nunomnferreira).
