from __future__ import annotations

from conftest import calls, run

DANGEROUS = ["--auto-approve", "--dangerously-skip-permissions", "--dangerously-bypass-approvals-and-sandbox", "--full-auto", "--yolo"]


def test_init_creates_state_and_never_overwrites(env):
    r = run(env, "init")
    assert r.returncode == 0, r.stderr
    config = env["home"] / "config"
    assert config.exists() and (env["home"] / "registry.md").exists()
    config.write_text("local_model = mine\n")
    run(env, "init")
    assert config.read_text() == "local_model = mine\n"


def test_codex_runs_read_only_from_the_sandbox(env):
    r = run(env, "ask", "codex", "what is 17 times 23?", "-e", "high")
    assert r.returncode == 0, r.stderr
    assert "codex says 391" in r.stdout
    (c,) = calls(env)
    a = c["argv"]
    assert a[:2] == ["exec", "--sandbox"] and a[2] == "read-only"
    assert "--ephemeral" in a and 'model_reasoning_effort="high"' in a
    assert not set(a) & set(DANGEROUS)
    assert c["cwd"] == str(env["home"] / "sandbox"), "an untrusted folder must not be the working folder"
    assert "not listed as trusted" in r.stderr
    assert "stub-codex-model" in r.stderr and "6400" in r.stderr


def test_trusted_folder_is_used_and_prefix_is_not_enough(env):
    run(env, "init")
    trusted = env["tmp"] / "code"
    lookalike = env["tmp"] / "code-private"
    (trusted / "app").mkdir(parents=True)
    lookalike.mkdir()
    with open(env["home"] / "config", "a") as f:
        f.write(f"trusted = {trusted}  # my code\n")
    run(env, "ask", "codex", "hi", cwd=trusted / "app")
    run(env, "ask", "codex", "hi", cwd=lookalike)
    inside, outside = calls(env)
    assert inside["cwd"] == str(trusted / "app")
    assert outside["cwd"] == str(env["home"] / "sandbox")


def test_vibe_uses_the_ask_agent_and_the_price_cap(env):
    run(env, "init")
    with open(env["home"] / "config", "a") as f:
        f.write("vibe_max_price = 0.10\n")
    r = run(env, "ask", "vibe", "hi", "-n", "2", "-t", "120")
    assert r.returncode == 0, r.stderr
    assert "vibe says 391" in r.stdout
    a = calls(env)[0]["argv"]
    assert a[a.index("--agent") + 1] == "ask"
    assert a[a.index("--max-price") + 1] == "0.10"
    assert a[a.index("--max-turns") + 1] == "2"
    assert a[a.index("--time-limit") + 1] == "120"
    assert not set(a) & set(DANGEROUS)
    assert "stub-mistral" in r.stderr and "8000" in r.stderr


def test_agy_runs_in_plan_mode(env):
    r = run(env, "ask", "agy", "hi", "-m", "some-model")
    assert r.returncode == 0, r.stderr
    assert r.stdout.strip() == "agy says 391"
    a = calls(env)[0]["argv"]
    assert a[a.index("--mode") + 1] == "plan"
    assert a[a.index("--model") + 1] == "some-model"
    assert not set(a) & set(DANGEROUS)


def test_local_sends_the_prompt_and_counts_tokens(env, ollama):
    prompt = env["tmp"] / "prompt.md"
    prompt.write_text('A "quoted" prompt\nover two lines')
    r = run(env, "ask", "local", f"@{prompt}", "-m", "mistral:7b")
    assert r.returncode == 0, r.stderr
    assert "local says 391" in r.stdout
    assert ollama == [{"model": "mistral:7b", "prompt": 'A "quoted" prompt\nover two lines', "stream": False}]
    assert "tokens 42" in r.stderr


def test_every_call_is_logged_and_transcribed(env):
    run(env, "ask", "codex", "first line\nsecond line")
    line = (env["home"] / "usage.log").read_text().strip()
    assert line.split("|")[1:3] == ["codex", "stub-codex-model"]
    assert line.endswith("first line second line")
    (t,) = (env["home"] / "transcripts").glob("*-codex.md")
    text = t.read_text()
    assert "## Prompt sent" in text and "second line" in text and "codex says 391" in text
    r = run(env, "keep", t.name)
    assert r.returncode == 0, r.stderr
    assert (env["home"] / "transcripts" / "kept" / t.name).exists()


def test_compare_gives_one_section_per_provider(env):
    r = run(env, "compare", "hi", "codex", "agy:some-model")
    assert r.returncode == 0, r.stderr
    assert "## codex" in r.stdout and "## agy:some-model" in r.stdout
    assert [c["tool"] for c in calls(env)] == ["codex", "agy"]


def test_bad_input_is_refused_before_any_call(env):
    for args in (["ask", "codex", "hi", "-t", "0"], ["ask", "codex", "hi", "-e", "huge"],
                 ["ask", "codex", "hi", "-n", "x"], ["ask", "gpt", "hi"], ["ask", "codex", "@/no/such/file"]):
        r = run(env, *args)
        assert r.returncode != 0, args
    assert calls(env) == []


def test_a_failing_tool_reports_its_error(env):
    stub = env["tmp"] / "stubs" / "agy"
    stub.write_text("#!/bin/sh\necho 'please sign in first' >&2\nexit 1\n")
    r = run(env, "ask", "agy", "hi")
    assert r.returncode == 1
    assert "please sign in first" in r.stderr
    assert "failed (exit 1)" in next((env["home"] / "transcripts").glob("*-agy.md")).read_text()
