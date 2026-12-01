# ask-model registry

Your copy. The skill reads it before every call and adds a dated line under "Your observations" when a run teaches it something. `ask-model status` writes the mechanical facts (versions, logins, model lists) to `available.md` beside it; this file holds the judgement. Plugin updates never touch it.

The starting content below was tested in November 2026. Models and plans change often: when `ask-model models` shows something different, fix the table here and write the date.

## Your data rules

setup: not done

The skill fills this section in on first use by asking you two questions, and checks every prompt against it before anything leaves your Mac. Edit it whenever you like. Example of a filled-in section:

| what | may go to | never to |
|---|---|---|
| public code, open-source repos, generic questions | any provider | |
| my employer's code (`~/work`) | local | codex, vibe, agy |
| personal documents, health, money | local, and only when I name the file | codex, vibe, agy |
| secrets, `.env` files, tokens, keys | nobody | everyone |

## Providers

| provider | tool | sign-in | what it reaches | overhead per call |
|---|---|---|---|---|
| codex | OpenAI Codex CLI (`brew install --cask codex`) | ChatGPT account; the free plan worked for the default model | OpenAI's frontier models, efforts low to max | about 6k tokens before your prompt |
| vibe | Mistral Vibe (`uv tool install mistral-vibe`) | Mistral account, signed in through the browser | Mistral's models; Large on a paid plan, Medium on the free one | about 8k tokens |
| agy | Google Antigravity CLI (`brew install --cask antigravity-cli`) | Google account; the model list depends on the plan | Gemini Flash at three efforts, and on some plans Claude and GPT-OSS models | about 7.5k tokens |
| local | Ollama (`brew install ollama`) | none | whatever you pulled; a 7B to 8B model fits a 16 GB Mac | none, and free |

Overhead is each agent's own system prompt: a one-word question still costs 6k to 8k tokens on the cloud CLIs. Batch small questions into one call and send trivial ones to local.

## Routing: which one for what

| task | first choice | why | fallback |
|---|---|---|---|
| second opinion on a plan Claude wrote: is all of it needed? | vibe | a different vendor; blunt about what to cut, says when it cannot check | codex at high effort |
| review of code Claude wrote | codex, effort high | a different vendor; short, tight answers | agy with a Gemini model at high effort |
| implement a well-specified function or script | codex | correct and minimal in our tests | vibe (correct, more verbose) |
| explore options, draft generously, want alternatives | vibe | gives alternatives unasked | agy |
| a long document in, questions out | agy (Gemini Flash) | cheap on quota, long context | vibe |
| bulk or repetitive text work (summaries, classification, drills) | local | free, private, fast enough when the spec is in the prompt | agy at low effort |
| anything private | what "Your data rules" allows, usually local | nothing leaves the Mac | none |
| the same prompt to several vendors, to learn who is good at what | `ask-model compare` | one section per provider, with seconds and tokens | |
| a quick factual one-liner during a session | local | no quota cost | |

## How to call each one well

- The other model has none of the conversation. Every prompt must stand alone: the goal, the code or text, the constraints, the output you want. Long or quoted prompts go in a file, passed as `@path`.
- **codex:** `ask-model ask codex "<prompt>" -e high`. Read-only sandbox, ephemeral session. It reads the folder it runs in, so start it in a trusted folder when the question is about that code. A review that reads files costs four to five times a plain question.
- **vibe:** `ask-model ask vibe "<prompt>" -n 2`. The `ask` agent blocks unattended tool calls. Larger Mistral models like to look around the folder first, so one turn is often not enough: give it two, and open prompts that need no files with "Answer from this prompt alone, no tools." The first call after a while pauses a few seconds on the keychain. Never `--auto-approve`.
- **agy:** `ask-model ask agy "<prompt>" -m <model> -e high`. Plan mode, so it reads and advises but never edits. Never `--dangerously-skip-permissions`.
- **local:** `ask-model ask local "<prompt>" -m mistral:7b`. Starts the Ollama server if needed. The first call after a cold start loads the model, 10 to 20 s.
- **compare:** `ask-model compare @prompt.md codex vibe local:mistral:7b`. Runs one after the other, one section each.

## Field notes (November 2026)

- A 7B local model needs a test or a stronger reviewer behind it; never let it be both author and reviewer. Name the library or say "standard library only", and check any API it names: one invented a library call that does not exist.
- The frontier CLIs differed in restraint more than in correctness: Codex shortest, Antigravity most careful with edge cases, Vibe most generous.
- Missing-data handling is where answers diverge (one returned 0.0 where two returned None). Say what you want in the prompt.
- Long inputs: keep to one document per call, around 16 KB, and give a longer time limit (`-t 600`); very large prompts with several documents tend to time out. Wrap long batches in `caffeinate -i` so the Mac does not sleep mid-call.
- As a reviewer, ask for a fixed format (for example one line per point: AGREE, WARN or DISAGREE, with the reason) and tell it to say "cannot check" when the prompt does not give it the facts. Give it its blind view first, and your own view only in a second round. Check every claim it states as fact.
- Vibe can search the web when its search tools are allowed in `~/.vibe/config.toml`, and a search prompt costs many times a no-tools call. Give it an explicit search cap and several more turns than searches, or it can spend every turn searching and return nothing.

## Your observations (newest first)

One dated line when a run teaches something new: a model name, a limit hit, a failure mode, a strength.
