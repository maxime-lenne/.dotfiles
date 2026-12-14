# .dotfiles

## Requirements

### Git and GitHub SSH Setup

Before using these dotfiles project, make sure you have:

1. **Git installed** (without Homebrew, MacOS):

   [git installation](https://git-scm.com/install/mac)
   
   ```bash
   # Xcode Command Line Tools
   # Apple ships a binary package of Git with Xcode Command Line Tools. You can install this via:
   xcode-select --install
   ```

2. ** Generate GitHub SSH key**:
   ```bash
   # Generate SSH key
   ssh-keygen -f ~/.ssh/github -t ed25519 -C "your_email@example.com"

   # Copy the SSH key to your clipboard
   pbcopy < ~/.ssh/github.pub  
   ```

 3. Open your ~/.ssh/config file, and add :
   
   ```bash
   Host github.com
     AddKeysToAgent yes
     UseKeychain yes
     IdentityFile ~/.ssh/github
   ```

   ```bash
   # Start the ssh-agent in the background
   eval "$(ssh-agent -s)"
   ```

 4. Add SSH key to agent
   
   ```bash
   ssh-add --apple-use-keychain ~/.ssh/github
   ```

 5. Add SSH key to your GitHub account:
   
   1. Go to GitHub → Settings → SSH and GPG keys
   2. Click "New SSH key"
   3. Paste your key and save

   Test your connection:
   ```bash
   ssh -T git@github.com
   ```

## Installation

To install dotfiles:

```bash
git clone git@github.com:maxime-lenne/.dotfiles.git
cd .dotfiles
chmod 755 install-deps.sh
chmod 755 configure_dotfiles.sh
./install-deps.sh
./configure_dotfiles.sh
```

`configure_dotfiles.sh` also points git at this repo's own hooks — see
below.

### Service accounts on the Mac mini (`--shell-only`)

The Mac mini's non-admin accounts (`studio`, `studio-apple-runner`) only
need the shell habits: zsh, oh-my-zsh, the `baboriginal` theme, aliases
and plugins. Do **not** run `install-deps.sh` there without `--shell-only`: Homebrew is shared
and owned by the admin account, and the script reinstalls it, then
`sudo chown`s `/opt/homebrew` and `/usr/local` to whoever runs it. Do not
run plain `configure_dotfiles.sh` either: its `.gitconfig` (identity,
`gpgsign`, `gpg.program`) would override the account's own signed-commit
setup, and `.env.local` holds secrets those accounts don't use.

```bash
cd ~/Documents_Non_iCloud/workspace_devops
git clone https://github.com/maxime-lenne/.dotfiles.git
cd .dotfiles
./install-deps.sh --shell-only    # checks zsh/git/curl, installs oh-my-zsh, no sudo
cat ~/.zshrc                      # keep anything account-specific first
./configure_dotfiles.sh --shell-only
```

`configure_dotfiles.sh` installs oh-my-zsh when `~/.oh-my-zsh` is
missing (no sudo, login shell untouched). `--shell-only` then links `.zshrc`, `.bashrc` and `.bash_profile` (backing up
what is there) and enables the repo's hooks, nothing else. The theme and
plugins come from `custom/`, the role resolves to `server` from the
hostname, and GitHub Actions jobs are unaffected: the runner starts bash
with `--noprofile --norc`. The Nerd Font only matters on the machine you
connect from.

## Migrating a machine set up before 2026-09-15

On a machine already configured under the old layout — nine shell dotfiles
in `$HOME`, with `.aliases`, `.exports`, `.functions` and `.bash_prompt`
among them — the migration is just running `configure_dotfiles.sh` again.
It is idempotent. Two things are worth knowing first.

**The dotfiles in `$HOME` are symlinks into this checkout**, so the moment
you check out a branch or pull, every shell opened *afterwards* reads the
new files. Nothing already open changes: a running shell loaded its
configuration once and will not reload it. That open shell is your way
back, so keep one until you have verified the result.

**Nothing breaks if you never run the script.** The new `.zshrc` and
`.bashrc` arrive through symlinks that already exist and reference nothing
that moved; the four obsolete links simply dangle. Running it is cleanup,
not a prerequisite.

```bash
cd ~/Documents_non_icloud/workspace_devops/.dotfiles
git checkout master && git pull
./configure_dotfiles.sh
```

What it does on such a machine:

- Removes `~/.aliases`, `~/.exports`, `~/.functions` and `~/.bash_prompt` —
  but **only** where they are symlinks pointing inside this repo. A real
  file, or a symlink into a second checkout or an unmounted volume, is
  reported and left alone.
- Re-links `.bashrc`, `.bash_profile`, `.zshrc`, `.gitconfig` and
  `.gitignore_global`, backing up anything already in place to
  `<name>.backup.<timestamp>`. Re-running never clobbers an earlier backup,
  and a link already pointing at the right file is left as it is.
- Leaves `~/.env.local` and the `.env` behind it alone when they are already
  correct — that file is the only copy of a machine's secrets.

Then open a **new** terminal — not the one you ran it from — and check:

```bash
echo "$PATH" | tr ':' '\n' | head -3  # ./bin, ./node_modules/.bin, asdf shims
type extract                           # a function, in zsh as well as bash
echo "$MACHINE_ROLE"                   # workstation, or server on the Mac mini
bash -lc 'command -v ruby'             # the asdf shim, not /usr/bin/ruby
```

`type extract` is the one that matters most: `.functions` was never sourced
by zsh before this layout, so a zsh that knows `extract` is the proof the
migration took.

If something is wrong, the shell you started from is still open and still
working. The way back:

```bash
cd ~/Documents_non_icloud/workspace_devops/.dotfiles && git checkout <previous-commit> && ./configure_dotfiles.sh
```

## Shell configuration (`shell/`)

`$HOME` only ever gets three shell files symlinked in: `.zshrc`, `.bashrc`,
and a `.bash_profile` that does nothing but source `.bashrc` (bash does not
read `.bashrc` in a login shell, and both Terminal.app and `ssh` start one;
zsh has no such split, so `.zshrc` needs no stub). Everything the two
shells share lives under `shell/`, loaded through a single file:

| File | Responsibility |
|---|---|
| `shell/index.sh` | Resolve `$DOTFILES`, detect the role, source fragments in order, load `~/.env.local` last |
| `shell/path.sh` | `path_prepend` / `path_append`, and the whole head of `PATH` |
| `shell/exports.sh` | Environment variables shared by both shells |
| `shell/aliases.sh` | Role-independent aliases |
| `shell/functions.sh` | Role-independent functions |
| `shell/role-workstation.sh` | GUI aliases, Docker Desktop / Antigravity `PATH`, kubeconfig |
| `shell/role-server.sh` | Headless placeholder |
| `shell/bash-prompt.sh` | `PS1` (bash only, sourced by `.bashrc`, never by the loader) |
| `.zshrc` | oh-my-zsh, `unalias rm`, `setopt`, zsh completions |
| `.bashrc` | The real bash file: loader, prompt, bash completions |
| `.bash_profile` | Two-line stub reaching `.bashrc` |

`shell/index.sh` loads fragments in a fixed order — `path` → `exports` →
`aliases` → `functions` → `role-$MACHINE_ROLE` → `~/.env.local` — and every
file in that chain (plus `shell/index.sh` itself) has to run under bash 3.2
**and** zsh, so no arrays, no `[[ ]]`, no bashisms or zshisms. Add a new
fragment to `shell/`, source it from `shell/index.sh`, once — not in an rc
file, which would only reach one shell.

## Environment variables & secrets (`shell/exports.sh`, `~/.env.local`)

Application environment variables are split in two, along a single line:
**is it a secret?**

| | Where | Versioned |
|---|---|---|
| Plain config (ports, feature flags, paths) | `shell/exports.sh` | yes |
| Secrets (tokens, API keys, passwords) | `.env` | **never** |

`shell/exports.sh` is one of the fragments `shell/index.sh` sources for
both shells. `shell/index.sh`'s **last** step loads `~/.env.local` when
that file is readable — after every other fragment, including the role
one — so a secret always wins over a value declared above it.

`.env` follows the same symlink layout as every other dotfile here — it
lives at the root of the repo and `configure_dotfiles.sh` links it to
`~/.env.local`, the file `shell/index.sh` sources last — with one
deliberate exception: **it is the only dotfile in this repo that is never
committed.** A single `.gitignore` rule is what stands between it and a
public push, so never `git add -f .env`. It is a plain shell fragment of
`export KEY="value"` lines, mode `600`.

`.env.example` is the versioned template. It documents every key the setup
expects, with empty values, and is the only `.env*` file this repo tracks.
`configure_dotfiles.sh` seeds `.env` from it on a machine that has none,
never overwrites an existing `.env`, and backs up a pre-existing
`~/.env.local` before linking rather than clobbering it.

Adding a variable:

1. Not a secret → add it to the "Application environment" section of
   `shell/exports.sh`, done.
2. A secret → declare the key (empty) in `.env.example`, then fill the value
   in `.env` on each machine.

**GUI apps do not see any of this.** These are shell exports: they reach
terminals, scripts, and CLI-launched processes. A macOS app started from the
Dock inherits its environment from `launchd`, so Claude Desktop and friends
read their own config files instead — `AIRMAIL_MCP_PORT` in
`shell/exports.sh` reaches an Airmail MCP server started from a shell, not
the one Claude Desktop spawns.

## Git hooks (`hooks/`)

`hooks/pre-commit` runs `shellcheck` over the shell scripts in a commit
before it lands. The scripts here are the only thing standing between a
machine rebuild and the drift documented in the
[audits](#system-inventories--audits), and every defect found in
`install-deps.sh` on 2026-08-28 — unquoted expansions, a typo'd
function name, a package name Homebrew had removed — is the kind
shellcheck catches for free.

How it behaves:

- It lints the **staged** content, not the working tree, so a
  partially-staged file is judged on what actually goes into the commit.
- It picks up `*.sh` plus any extensionless file whose staged content
  starts with a shell shebang.
- Severity is `info` by default — that tier includes SC2086
  (unquoted expansion), the class of bug that was actually present.
  Override per commit with `SHELLCHECK_SEVERITY=warning git commit`.
- No shellcheck installed? It says so and lets the commit through
  rather than blocking work on a machine that hasn't been set up.
- Bypass a single commit with `git commit --no-verify`.

`core.hooksPath` lives in `.git/config`, which isn't versioned, so a
fresh clone needs `./configure_dotfiles.sh` (or
`git config core.hooksPath hooks`) once before the hook does anything.

## Claude Code hooks (`.claude/hooks/`)

Not to be confused with `hooks/` above: that one holds the **git** hook
(`core.hooksPath`), this one holds hooks that run inside a Claude Code
session, wired in `.claude/settings.json`. Two of them:

- **`shellcheck-on-write.sh`** (PostToolUse) lints a shell file the
  moment it's written, instead of waiting for the commit. Same
  `-S info` severity as the git hook, so the two agree; skips
  `custom/plugins/` (vendored) and the rc files (no shebang, and
  shellcheck reads zsh as sh and floods).
- **`no-plaintext-secrets.sh`** (PreToolUse) refuses a write that would
  put a literal credential into one of the tracked shell config files.
  These are published to a public repo *and* symlinked into `$HOME`, so
  a token pasted into `shell/exports.sh` leaks on the next push and
  rewriting history doesn't un-leak it. A reference (`"$MY_KEY"`, `$(...)`)
  is allowed — that's the pattern to use, with the value in the
  unversioned `~/.env.local` (see above). It also guards `.env.example`,
  the one place a real value is likeliest to be pasted by mistake.

Both read the hook payload on stdin, need `jq` (macOS ships it at
`/usr/bin/jq`), and fail open: if a dependency is missing they exit
quietly rather than breaking the session.

## Shared script helpers (`dotfiles-lib.sh`)

`clean-mac.sh` and `install-deps.sh` both need to know the machine's
role (`--server` / `--workstation`, see below) and both use the same
colored-output / yes-no-prompt pattern. That overlap lives in
`dotfiles-lib.sh`, sourced by both scripts — not meant to be run on
its own. It provides `detect_machine_role`, the color variables, and
the output/prompt helpers (`section`, `explain`, `warn`, `skipped`,
`ask`).

## Machines & environments

These dotfiles run on machines that don't all play the same role, so the
right amount of tooling isn't the same everywhere:

- **MacBook Pro — dev workstation.** Full dev environment: IDEs
  (JetBrains, Cursor...), Docker Desktop, design/communication apps,
  every language toolchain. Disk usage is expected to be higher here;
  `clean-mac.sh` stays conservative (caches only, no forced removal).
- **Mac mini — local/remote server.** No longer a dev box: it runs
  services headless (local and remotely accessible), not IDEs. It
  should carry the minimum footprint needed to run things: no GUI
  apps, no Docker Desktop (prefer `colima` + the `docker` CLI — same
  daemon, no GUI overhead), no IDEs, no legacy version managers left
  over from when it was still a dev machine. Local models are served by
  vLLM (`uv tool`, Metal backend via `vllm-metal`) rather than
  Ollama.app; browsers are limited to Brave and Chrome (2026-11-07). `clean-mac.sh` detects
  this machine (by hostname) and switches to more assertive
  recommendations — see below.
- **Linux servers (Raspberry Pi, Scaleway VPS, Docker containers).**
  Out of scope for `clean-mac.sh` (macOS-only: Homebrew, `~/Library`,
  Docker Desktop, JetBrains, Xcode). These environments should stay
  minimal by construction rather than be cleaned up after the fact:
  install only the runtime actually needed (e.g. `uv` or a plain
  Python/Node binary), skip version managers entirely when the
  environment only ever runs one version, and prefer slim/distroless
  base images for containers so there's no accumulated cache to clean
  in the first place.

## Package managers

Primary, used everywhere: **asdf** (Ruby and other language versions),
**uv** (Python — versions, venvs, packages), **bun** (JS/TS runtime and
package manager). This combo is intentional: fast, low overhead, and
each one replaces a whole category of older tools instead of stacking
on top of them.

Legacy tools that predated this setup — **all removed on 2026-08-28**,
from the MacBook Pro and the Mac mini alike, and no longer installed by
`install-deps.sh` on either role:

- **pyenv** → replaced by `uv` (`uv python install`, `uv venv`). uv
  reads the same `.python-version` files pyenv did, so per-project pins
  kept working as-is.
- **nvm** → replaced by `asdf` (nodejs plugin). Node lives in
  `~/.asdf`, resolved through the shims on `PATH`; `.nvmrc` files need
  converting to `.tool-versions`.
- **rvm** → replaced by `asdf` (ruby plugin). `ruby` no longer resolves
  to the macOS system 2.6.10.
- **npm** / **pnpm** / **yarn** → kept only for projects whose lockfile
  requires them; `bun` is the default otherwise.

`clean-mac.sh` still has the section that detects leftover `~/.pyenv`,
`~/.nvm`, `~/.rvm` installs and offers to remove them completely (not
just their cache) — keep it for machines that haven't been through this
yet, and as a guard against an installer silently putting one back.

## Disk cleanup (`clean-mac.sh`)

`clean-mac.sh` frees up disk space taken by caches, logs and temporary
files from the dev tools installed via `install-deps.sh`. It goes
section by section, explains what it's about to remove and why it's
safe, shows the current size, and asks for confirmation before doing
anything. Nothing is deleted without an explicit yes. macOS only — see
[Machines & environments](#machines--environments) for Linux servers.

It detects which machine it's running on (by hostname — `mac-mini`
matches the **server** role, anything else is treated as
**workstation**) and adapts its tone accordingly: on the Mac mini it
pushes harder for full removal of legacy tools since nothing there
should still depend on them; on the MacBook Pro it stays more
cautious since it's still an active dev environment. Override the
detection with `--server` / `--workstation` (or the `MACHINE_ROLE`
env var) if it gets it wrong.

What it can clean, section by section:

- **Homebrew**: old formula/cask versions and download cache (`brew cleanup`), orphaned dependencies (`brew autoremove`).
- **Docker Desktop**: stopped containers, unused networks and dangling images (`docker system prune`), optionally *all* unused images and volumes (more aggressive, can delete data from unmounted volumes), and the build cache (`docker builder prune`).
- **JetBrains** (WebStorm, PyCharm, DataGrip, RubyMine, Toolbox...): the IDEs' indexing cache (`~/Library/Caches/JetBrains`, rebuilt automatically on next open) and logs (`~/Library/Logs/JetBrains`). Toolbox's old IDE version archives are only reported (size + where to configure retention), never deleted automatically.
- **Ollama**: downloaded models, asked one by one by name and size (deleting one means re-pulling it later), plus its logs.
- **vLLM**: models in the Hugging Face cache (`~/.cache/huggingface/hub`, shared with transformers/mlx-lm), asked one by one by name and size.
- **uv**: the Python package cache (`uv cache clean`).
- **bun**: the package cache (`~/.bun/install/cache`).
- **Legacy version managers** (`pyenv`, `nvm`, `rvm`): detects leftover installs and offers to remove each one *completely* (not just its cache), since they're superseded by asdf/uv/bun — see [Package managers](#package-managers).
- **Bonus**: npm cache, pnpm store (`pnpm store prune`), pip cache, and Xcode DerivedData.

At the end it prints a summary of the estimated space freed and the
free disk space before/after.

Usage:

```bash
./clean-mac.sh                # interactive, asks before each cleanup
./clean-mac.sh --dry-run      # shows what would be done, deletes nothing
./clean-mac.sh -y             # auto-confirms every prompt
./clean-mac.sh --server       # force the Mac mini / server recommendations
./clean-mac.sh --workstation  # force the MacBook Pro / dev recommendations
```

## System inventories & audits

Point-in-time inventories of everything installed on each machine,
plus a cleanup audit with findings and recommendations, live in
`docs/` rather than here — they're snapshots of one machine's state,
not usage documentation for this repo:

- [`docs/audit-mac-mini.md`](docs/audit-mac-mini.md) — the server:
  what to strip back to a headless footprint.
- [`docs/audit-macbook-pro.md`](docs/audit-macbook-pro.md) — the
  workstation: a large footprint is expected, so the findings are
  about drift and hygiene (manual installs, tools installed twice,
  declared stack vs. actual stack, disk pressure).
