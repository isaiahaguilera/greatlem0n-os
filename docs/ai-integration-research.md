# Research: How Bluefin (Dakota) Builds AI Into Its Image

**Status:** research only (2026-12-15, at the maintainer's request). Nothing
here is decided or built. The ideas at the end are proposals for the
maintainer to pick from later. **Parked (maintainer, 2026-12-15):** keep them
as ideas until the "make it official" cleanup is done; pick them up after
that, not before.

**Sources (checked 2026-12-15):** `projectbluefin/dakota` (f0908bd),
`projectbluefin/common` (8003e1c), `projectbluefin/chairlift` (a08a07a),
`ublue-os/homebrew-tap`, and the issues and commits named below. Dakota itself
ships almost no AI files: nearly all of it lives in `common` (the shared layer
Dakota pulls in through `elements/bluefin/common.bst`) and in ChairLift
(Bluefin's settings app). This area moves fast, so re-check before building on
it.

Bluefin uses AI in two separate ways:

1. **On the computer**, for the person using it (section 1).
2. **To build the image**, as a team of AI agents working on the repos
   (section 2).

## 1. AI on the computer

### Nothing is installed by default

The Homebrew lists that install at first boot (`bluefin-report`, `chairlift`,
`system-cli`) contain no AI tools. Everything below is opt-in, installed by the
user's own Homebrew, with no `sudo` anywhere. A test
(`tests/test_ai_tools_brewfile.bats`) fails the build if the AI list ever gains
a `sudo`.

### The AI tools bundle

`common/system_files/shared/usr/share/ublue-os/homebrew/ai-tools.Brewfile`, one
of several optional bundles a user installs from ChairLift's Applications page
(before 2026-12-06 it was `ujust install-ai-tools`). Today it holds:

- **Terminal coding agents:** Claude Code, Codex, GitHub Copilot CLI,
  Antigravity CLI, OpenCode, Crush, Qwen Code, Kimi Code, Mistral Vibe, Goose
  CLI.
- **General command-line tools:** `llm` (talk to any model from the shell) and
  `llmfit` (works out which models fit the machine).
- **Local model runner:** `llmman` (pulls models from Hugging Face or any
  container registry and serves them with llama.cpp, vLLM or MLX). It replaced
  RamaLama in September 2026 (common #1204).
- **Diagnostics for agents:** `linux-mcp-server` (below).
- **Desktop apps:** Goose, LM Studio, OpenCode Desktop, Antigravity, and Jan
  (a chat app, from Flathub).

The same test checks the list in both directions: the required tools are
there, and retired ones (RamaLama) are gone.

### Agent Mode (ChairLift's Agents page)

Built in September to November 2026 (chairlift #252 and its sub-issues). One
switch:

- installs `llmman` with Homebrew;
- runs it as a **systemd user service on `127.0.0.1:17434`** only (no network
  listener, no firewall change), with its web shell and prompt history off;
- recommends a model that fits the machine's memory, from five current model
  families, using the real file sizes;
- lets other apps find it through `OLLAMA_HOST`.

Turning it off keeps the software and the downloaded models. Nothing on the
page needs root.

### Troubleshooting with Goose ("Ask Bluefin")

- Goose Desktop runs on Agent Mode's local model, with **`linux-mcp-server`**:
  an MCP server from Red Hat's Lightspeed project that gives the agent tools to
  read logs, services and network state. Bluefin runs it with
  `--toolset FIXED`, `--no-search-for-ssh-key` and `--verify-host-keys`, so it
  only gets a fixed set of tools and doesn't go looking for SSH keys or other
  machines. It can also search Bluefin's documentation online.
- A preset ships at `/usr/share/ublue-os/goose/config.yaml` (common #1321).
  ChairLift writes its own Goose profile on each launch and never changes the
  user's own Goose settings.
- Two keyboard shortcuts open Goose: `Ctrl+Alt+Backspace` and
  `Super+Shift+Return` (the Copilot key on some keyboards). They're in
  `common/system_files/bluefin/etc/dconf/db/distro.d/02-bluefin-keybindings`
  and do nothing if Goose isn't installed.

### Notes for AI agents, built into the image

Since November 2026 (common #1575), every Bluefin image has
**`/usr/share/ublue-os/agent/`**: read-only notes for an AI agent running on
the finished machine.

- `AGENTS.md` tells the agent what it's on, that `/usr` is read-only, where the
  logs are, and to gather evidence and report a problem instead of trying to
  change the system.
- `SKILL.md` is a short table: "for this task, read this file". It points to
  eight topic files (bootc updates and rollback, Homebrew, image identity,
  Bazaar, and others).
- The topic files are copied from the repo's own docs by a script, and a check
  fails the build if the copies fall out of step.
- `context.d/` is an empty folder where images built on top of Bluefin add
  their own notes.
- The agent learns which image it's on from
  `/usr/share/ublue-os/image-info.json`.

### Smaller things

Bazaar's featured apps include Claude Desktop, ChatGPT, Proton Lumo and Cursor.

## 2. AI used to build the image

- **Instructions for agents in each repo.** Every repo has an `AGENTS.md`
  with a table that sends the agent to one topic file per kind of task
  (Dakota: `.agents/skills/`; common: `docs/skills/`). One of their rules:
  docs describe how things work now, without dated logs; history stays in git.
- **"The Hive".** A group of AI agents picks up issues a maintainer has marked
  `triage/accepted` and opens pull requests. The agents run on several models,
  some of them local. Each PR is put on hold until a human reviews it. Labels
  and `/lgtm` and `/approve` comments control the flow, and `needs-human` keeps
  agents away from an issue. Humans decide design, security and merges.
- **People write their own PR descriptions.** Dakota's PR template says "Write
  this in your own words. One paragraph. No AI."

## What greatlem0n-os has today

- **Claude Desktop:** an RPM in the image (`build/13-claude-desktop.sh`). It
  stays an RPM.
- **Claude Code:** a personal install in `~/.local/bin`, not in the image. Its
  GitHub plugin gets the token from the dotfiles' fish `claude` function.
- **Codex:** a personal Homebrew cask.
- **Repo instructions:** `AGENTS.md` and `CLAUDE.md`, plus Claude's memory
  notes (mirrored into `AGENTS.md`).
- **Not on the PC:** no local models, no MCP diagnostics, and no notes for
  agents in the image. zest has no image-identity file:
  `/usr/lib/os-release` says Fedora Silverblue, and `bootc status` shows the
  image.
- **The PC's hardware:** a Ryzen 7 5700U with Radeon integrated graphics
  (no separate GPU), 30 GiB RAM, and no monitor. Small local models (about
  3 to 8 billion parameters) would run, but slowly.

## Ideas for us (proposals, nothing decided)

These are ordered by how well I think they fit.

1. **Notes for agents, built into zest.** A small
   `/usr/share/greatlem0n-os/agent/AGENTS.md` that tells any AI agent on the PC
   what it's on: a zest bootc image with a read-only `/usr`; where the
   quadlets, backups and logs are; the `zest` commands; and the safety rules
   (don't read root-only secrets; report problems instead of changing the
   system). Add a small image-info file next to it.
   - **Cost:** low.
   - **Fits with:** the "AI-assisted management" idea in the migration plan,
     and the `AGENTS.md` rewrite queued for "make it official".
2. **Split the repo's `AGENTS.md` into topic files** when it's rewritten at
   "make it official", the way Dakota and common do: a short main file plus a
   "for this task, read this file" table.
   - **Cost:** no extra work, since the rewrite is already queued.
   - **Choice for then:** whether history stays dated in the docs (as now) or
     moves to git and the plan docs only (Dakota's rule).
3. **Scheduled health checks by an agent** (already in the plan's open
   questions): a timer runs Claude Code without a person present, reads the
   journal, SMART, backups and updates, and sends a short report.
   - **Linked ideas:** idea 1 gives it its notes, and `linux-mcp-server` could
     be its read-only toolbox.
   - **Questions first:** where the API key or login lives (a secret), and
     what it costs.
4. **Try `linux-mcp-server` with Claude Code** as a personal Homebrew install,
   not in the image. It's mainly useful for a read-only mode, because Claude
   Code can already run shell commands.
5. **Not recommended for now:**
   - **An AI tools bundle:** it goes against the decision to delete
     `custom/brew` and keep personal tools as personal installs.
   - **Local models (Agent Mode style):** slow on this hardware, and the
     maintainer already uses Claude. Revisit only for privacy or offline use.

**TL;DR:** Bluefin's AI is all opt-in.

- **On the computer:** a Homebrew bundle of AI tools; a one-switch local model
  service (llmman, local-only); a Goose troubleshooting assistant with
  read-only diagnostic tools; and notes for AI agents built into the image.
- **For building the image:** a team of AI agents opens pull requests, and
  humans review and merge them.
- **Best fit for us:** ship our own agent notes in zest, and split
  `AGENTS.md` into topic files during the queued rewrite. Scheduled agent
  health checks could follow.
- **Skip for now:** an AI tools bundle and local models.
- **Nothing is decided.**
