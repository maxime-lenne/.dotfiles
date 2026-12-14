#!/bin/bash

# Options:
#   --server       minimal setup: the target package-manager stack
#                  (asdf, uv, bun) installed without prompts, and no GUI
#                  apps. For headless machines (e.g. the Mac mini server).
#   --shell-only   prerequisites of `configure_dotfiles.sh --shell-only`
#                  only, then exit: no Homebrew install, no sudo, nothing
#                  system-wide. For the Mac mini's non-admin service
#                  accounts (studio, studio-apple-runner), which use the
#                  admin's Homebrew and must not chown it (2026-12-14).
#   --workstation  full setup: same package-manager stack, but asked
#                  section by section, plus IDEs, GUI and App Store apps.
#                  For dev machines (e.g. the MacBook Pro).
#
# The legacy managers (nvm, pyenv, rvm) are NOT installed by either role:
# they were removed from both machines on 2026-08-28 and asdf/uv/bun
# fully replace them. See README "Package managers".
#
# Auto-detected from hostname if neither flag is passed (a "mac-mini"
# hostname maps to --server, anything else to --workstation).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/dotfiles-lib.sh"

detect_machine_role "$@"

# --shell-only: check what `configure_dotfiles.sh --shell-only` and the
# shell config need, install only what a non-admin account can install for
# itself, and stop before the Homebrew/sudo steps below. Those reinstall
# Homebrew and `sudo chown -R` /opt/homebrew and /usr/local to whoever runs
# the script — on a service account that either fails (no sudo) or takes
# Homebrew away from the admin account.
for arg in "$@"; do
  if [ "$arg" = "--shell-only" ]; then
    echo "Shell-only prerequisites (no Homebrew install, no sudo)."
    missing=0
    # Shipped by macOS (git via the Command Line Tools, which an admin
    # installs once for the whole machine).
    for cmd in zsh git curl; do
      if command -v "$cmd" >/dev/null 2>&1; then
        echo "  ok  $cmd"
      else
        echo "  !!  $cmd missing — ask an admin (xcode-select --install for git)"
        missing=1
      fi
    done
    # Optional: the shell config only uses these when present.
    if [ -x /opt/homebrew/bin/brew ]; then
      echo "  ok  Homebrew (shared, owned by $(stat -f %Su /opt/homebrew 2>/dev/null || echo "?"))"
    else
      echo "  --  Homebrew not found: brew-based completions and tools are skipped"
    fi
    # oh-my-zsh is per-user and needs no sudo; configure_dotfiles.sh
    # installs it too, this just lets the check run on its own.
    if [ -d "$HOME/.oh-my-zsh" ]; then
      echo "  ok  oh-my-zsh"
    else
      echo "Installing oh-my-zsh into $HOME/.oh-my-zsh"
      RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
        "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" \
        || { echo "  !!  oh-my-zsh install failed"; missing=1; }
    fi
    if [ "$missing" -eq 0 ]; then
      echo "Done. Next: ./configure_dotfiles.sh --shell-only"
    fi
    exit "$missing"
  fi
done

# Function to ask user if they want to install a section
ask_to_install() {
  local section_name=$1
  ask "Do you want to install $section_name?"
}

# Installs a package, or upgrades it if it's already there.
# Usage: install_or_upgrade [--cask] <package> [<package>...]
#
# Names are matched *exactly* against `brew list`. The previous version
# grepped, so "jpeg" matched the installed "jpeg-turbo" and the script
# decided jpeg was already there. Tap-qualified names (derailed/k9s/k9s)
# are compared on their last component, which is how brew lists them.
#
# A failing brew command is reported and skipped rather than silently
# swallowed — some steps below depend on third-party taps that may not
# be present.
function install_or_upgrade {
  local cask_flag=""
  if [[ "$1" == "--cask" ]]; then
    cask_flag="--cask"
    shift
  fi

  local installed package
  if [[ -n "$cask_flag" ]]; then
    installed="$(brew list --cask 2>/dev/null)"
  else
    installed="$(brew list --formula 2>/dev/null)"
  fi

  for package in "$@"; do
    if grep -qxF -- "${package##*/}" <<< "$installed"; then
      brew upgrade $cask_flag "$package" || echo "  ! brew upgrade ${cask_flag:+$cask_flag }$package failed — skipping"
    else
      brew install $cask_flag "$package" || echo "  ! brew install ${cask_flag:+$cask_flag }$package failed — skipping"
    fi
  done
}

echo "Welcome to the dotfiles installation script!"
echo "This script will guide you through installing various development tools and applications."
echo "You can choose which sections to install."
echo ""
echo "Machine role: $MACHINE_ROLE (override with --server / --workstation)"
echo ""

# Install homebrew
echo "Installing Homebrew..."
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

sudo chown -R "$(whoami):admin" /opt/homebrew

echo "------------------------------"
echo "Installing Xcode Command Line Tools."
xcode-select --install
sudo xcodebuild -license accept

echo "------------------------------"
echo "Installing basic libraries..."
sudo chown -R "$USER:admin" /usr/local
# openssl@3 explicitly: "openssl" is an alias for it, and openssl@1.1
# was dropped on 2026-08-28 (EOL upstream, ruby-build builds against
# openssl@3 fine, `brew uses --installed openssl@1.1` returns nothing).
install_or_upgrade "openssl@3"
install_or_upgrade "libxml2"
install_or_upgrade "libxslt"
install_or_upgrade "libiconv"
install_or_upgrade "libksba"
install_or_upgrade "zlib"
# libyaml: psych (donc Ruby, donc bundler) se compile contre elle.
install_or_upgrade "libyaml"
install_or_upgrade "coreutils"
install_or_upgrade "automake"
install_or_upgrade "pkgconf"

echo "------------------------------"
echo "fonts and terminal customization"

# fonts
install_or_upgrade "--cask" "font-hack-nerd-font"

sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
git clone https://github.com/zsh-users/zsh-autosuggestions "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-autosuggestions"
# (colorls is installed in the Ruby section below — running `gem` here
# would hit the macOS system Ruby, which asdf replaces.)

echo "------------------------------"
echo "image and media tools"

#image optim
install_or_upgrade "ghostscript"
install_or_upgrade "imagemagick"
install_or_upgrade gifsicle jhead jpegoptim jpeg optipng pngcrush pngquant advancecomp agg
install_or_upgrade "ffmpeg"
# poppler: utilitaires PDF en ligne de commande (pdftotext, pdfimages),
# ce que pandoc et les scripts de conversion appellent.
install_or_upgrade "poppler"


echo "------------------------------"
echo "Installing package managers: asdf, uv, bun (target stack), Java, Elixir"

# --- Target stack: asdf, uv, bun ---
# Server role: minimal, non-interactive, target stack only, no legacy managers.
if [ "$MACHINE_ROLE" = "server" ]; then
  echo "Server role: installing the target package managers (asdf, uv, bun) without prompting."
  install_or_upgrade "asdf"
  install_or_upgrade "uv"
  curl -fsSL https://bun.sh/install | bash
else
  if ask_to_install "asdf (Ruby, Node... version manager)"; then
    install_or_upgrade "asdf"
  fi

  if ask_to_install "uv (Python version/package manager)"; then
    install_or_upgrade "uv"
  fi

  if ask_to_install "bun (JS/TS runtime and package manager)"; then
    curl -fsSL https://bun.sh/install | bash
  fi
fi

if ask_to_install "Java (Temurin JDK)"; then
  # The `java` cask was removed from Homebrew; temurin is the successor.
  install_or_upgrade "--cask" "temurin"
fi

# --- Node.js, via asdf's nodejs plugin (target stack) ---
if ask_to_install "Node.js (via asdf)"; then
  asdf plugin add nodejs 2>/dev/null
  asdf install nodejs latest
  asdf set nodejs latest --home
fi

# pnpm/yarn are kept as an opt-in: some projects' lockfiles still
# require them. nvm is not offered — asdf's nodejs plugin replaces it.
if [ "$MACHINE_ROLE" = "workstation" ]; then
  if ask_to_install "pnpm and yarn (only for projects whose lockfile requires them — bun is the default)"; then
    install_or_upgrade "pnpm"
    install_or_upgrade "yarn"
  fi
else
  echo "Server role: skipping pnpm/yarn (bun is the default JS package manager)."
fi

# --- Python, via uv (target stack) ---
if ask_to_install "Python (via uv)"; then
  uv python install 3.13
fi

# --- Ruby and Rails, via asdf's ruby plugin (target stack) ---
if ask_to_install "Ruby and Rails (via asdf)"; then
  asdf plugin add ruby 2>/dev/null
  asdf install ruby latest
  asdf set ruby latest --home
  gem install bundler pry
  gem install rails
  gem install jekyll
  gem install colorls
fi

# Elixir : poste de dev uniquement. Retiré du Mac mini le 2026-11-07,
# aucun service qu'il héberge ne tourne sur la BEAM.
if [ "$MACHINE_ROLE" = "workstation" ]; then
  if ask_to_install "Elixir"; then
    install_or_upgrade "elixir"
    mix local.hex
    mix archive.install https://github.com/phoenixframework/archives/raw/master/phx_new.ez
  fi
else
  echo "Server role: skipping Elixir (no BEAM service on the server)."
fi

if ask_to_install "PHP Composer"; then
  install_or_upgrade "composer"
fi

if ask_to_install "Go"; then
  install_or_upgrade "go"
fi


echo "------------------------------"
echo "Installing developer tools: Git and bash completion."

if ask_to_install "Git and GitHub CLI"; then
  install_or_upgrade "git"
  install_or_upgrade "hub"
  install_or_upgrade "gh"
  install_or_upgrade "git-lfs"
  install_or_upgrade "git-filter-repo"
fi

if ask_to_install "Git tools (lolcommits, gitmoji)"; then
  gem install lolcommits
  gem install lolcommits-slack
  npm i -g gitmoji-cli
fi

if ask_to_install "bash-completion"; then
  install_or_upgrade "bash-completion"
fi

# hooks/pre-commit lints this repo's shell scripts with it; without it
# the hook prints a note and lets the commit through.
if ask_to_install "shellcheck (shell linter, used by the repo's pre-commit hook)"; then
  install_or_upgrade "shellcheck"
fi

if ask_to_install "ngrok"; then
  install_or_upgrade "ngrok"
fi


echo "------------------------------"
echo "Installing devops tools: HashiCorp vault, Docker, Kubernetes..."

if ask_to_install "HashiCorp tools (Vault)"; then
  brew tap hashicorp/tap
  install_or_upgrade "hashicorp/tap/vault"
fi

if ask_to_install "Ansible and Terraform (plus Docker Desktop on a workstation)"; then
  # Docker Desktop : poste de dev uniquement. Retiré du Mac mini le
  # 2026-11-10 (il était vide : ni conteneur, ni volume, ni image) au
  # profit de colima, ci-dessous.
  if [ "$MACHINE_ROLE" = "workstation" ]; then
    install_or_upgrade "--cask" "docker-desktop"
  fi
  install_or_upgrade "ansible"
  brew tap hashicorp/tap
  install_or_upgrade "hashicorp/tap/terraform"
fi

if ask_to_install "colima and the docker CLI (Docker Desktop alternative — same daemon, no GUI, preferred on the Mac mini server)"; then
  install_or_upgrade "colima"
  install_or_upgrade "docker"
  # Ce que Docker Desktop fournissait en plus du démon : les plugins
  # `docker compose` / `docker buildx` et un credsStore. Sans eux, un
  # ~/.docker/config.json hérité de Desktop ("credsStore": "desktop")
  # casse `docker pull`/`login`. Il faut aussi, dans ce fichier :
  #   "credsStore": "osxkeychain",
  #   "cliPluginsExtraDirs": ["/opt/homebrew/lib/docker/cli-plugins"]
  install_or_upgrade "docker-compose"
  install_or_upgrade "docker-buildx"
  install_or_upgrade "docker-credential-helper"
fi

if ask_to_install "Kubernetes tools (kubectl, helm, k9s, kind, kubeseal)"; then
  install_or_upgrade "kubernetes-cli"
  install_or_upgrade "helm"
  install_or_upgrade "derailed/k9s/k9s"
  install_or_upgrade "kind"
  install_or_upgrade "kubeseal"
fi

echo "------------------------------"
echo "Installing clouds client: Heroku, Scaleway..."


if ask_to_install "Heroku CLI"; then
  install_or_upgrade "heroku/brew/heroku"
  install_or_upgrade "hivemind"
fi

if ask_to_install "Scaleway CLI"; then
  install_or_upgrade "scw"
fi

if ask_to_install "Cloudflare Tunnel (cloudflared)"; then
  install_or_upgrade "cloudflared"
fi

if ask_to_install "GCP CLI"; then
  install_or_upgrade "--cask" "gcloud-cli"
fi

if ask_to_install "Azure CLI"; then
  install_or_upgrade "azure-cli"
fi

if ask_to_install "Supabase CLI"; then
  # Formule de tap : invisible dans `brew list --installed-on-request`
  # comme dans `brew info --json` (voir l'item 22 de l'audit), donc à
  # vérifier avec `brew list --versions supabase` et pas autrement.
  brew tap supabase/tap 2>/dev/null
  install_or_upgrade "supabase/tap/supabase"
fi

if ask_to_install "asciinema and asciicast2gif tools"; then
  # cast and gif from terminal
  install_or_upgrade "asciinema"
  npm i -g asciicast2gif
fi

if ask_to_install "iOS device tooling (libimobiledevice, ideviceinstaller)"; then
  # Dialogue avec un iPhone branché en USB depuis le terminal : lister
  # les apps, installer un .ipa, lire les logs. Complète Xcode plutôt
  # que de le doubler.
  install_or_upgrade "libimobiledevice"
  install_or_upgrade "ideviceinstaller"
fi

if ask_to_install "Misc CLI tools (macmon, summarize, swiftformat, swiftlint, xcodegen, sentry-wizard, pandoc, terraformer)"; then
  install_or_upgrade "macmon"
  install_or_upgrade "summarize"
  install_or_upgrade "swiftformat"
  install_or_upgrade "swiftlint"
  install_or_upgrade "xcodegen"
  install_or_upgrade "sentry-wizard"
  install_or_upgrade "pandoc"
  install_or_upgrade "terraformer"
fi

if ask_to_install "Local network services (dnsmasq, nginx)"; then
  install_or_upgrade "dnsmasq"
  install_or_upgrade "nginx"
fi

if ask_to_install "databases and datastores"; then
  echo "------------------------------"
  echo "Installing database/datastore: MySQL, PostgreSQL, MongoDB, Redis, Elasticsearch"

  if ask_to_install "MySQL"; then
    install_or_upgrade "mysql"
  fi

  if ask_to_install "PostgreSQL"; then
    # Explicit major: "postgresql" is only an alias for the current one,
    # so the version installed would silently change over time.
    install_or_upgrade "postgresql@18"
  fi

  if ask_to_install "MongoDB"; then
    brew tap mongodb/brew
    # 5.0 reached end of life in October 2024.
    install_or_upgrade "mongodb-community"
  fi

  if ask_to_install "Redis"; then
    install_or_upgrade "redis"
    install_or_upgrade "--cask" "medis"
  fi

  if ask_to_install "Elasticsearch"; then
    brew tap elastic/tap
    install_or_upgrade "elastic/tap/elasticsearch-full"
    install_or_upgrade "elastic/tap/apm-server-full"
  fi
  if ask_to_install "MQTTX"; then
    install_or_upgrade "--cask" "mqttx"
  fi

  # mqttx-cli is not in homebrew/core — it needs its upstream tap, which
  # isn't set up here. install_or_upgrade reports the failure and moves on.
  if ask_to_install "mqttx-cli"; then
    install_or_upgrade "mqttx-cli"
  fi
fi



# API blueprint
# #https://github.com/apiaryio/api-blueprint-sublime-plugin
# Drafter command line tool
# brew install --HEAD \
#   https://raw.github.com/apiaryio/drafter/master/tools/homebrew/drafter.rb

# https://github.com/jamiew/git-friendly
# the `push` command which copies the github compare URL to my clipboard is heaven
#sudo bash < <( curl https://raw.github.com/jamiew/git-friendly/master/install.sh)

# https://github.com/isaacs/nave
# needs npm, obviously.
# TODO: I think i'd rather curl down the nave.sh, symlink it into /bin and use that for initial node install.
#npm install -g nave


if ask_to_install "developer applications"; then
  echo "------------------------------"
  echo "Installing Developer apps: Ghostty, IDEs, Postman..."

  if ask_to_install "fuse-t (FUSE for macOS, no kernel extension)"; then
    # Ce que réclament les outils qui montent un système de fichiers en
    # espace utilisateur (sshfs, montages cloud). fuse-t passe par NFS
    # plutôt que par une extension noyau, d'où l'absence d'autorisation
    # de sécurité à accorder au démarrage, contrairement à macfuse.
    brew tap macos-fuse-t/cask 2>/dev/null
    install_or_upgrade "--cask" "fuse-t"
  fi

  if ask_to_install "Ghostty terminal"; then
    #install_or_upgrade "--cask" "wezterm"
    install_or_upgrade "--cask" "ghostty"
  fi

  if ask_to_install "GPG Suite"; then
    install_or_upgrade "--cask" "gpg-suite"
  fi

  if ask_to_install "sublime text editor"; then
    install_or_upgrade "--cask" "sublime-text"
  fi

  if ask_to_install "VS code"; then
    install_or_upgrade "--cask" "visual-studio-code"
  fi

  if ask_to_install "Zed editor"; then
    install_or_upgrade "--cask" "zed"
  fi

  if ask_to_install "JetBrains IDEs (WebStorm, PhpStorm)"; then
    install_or_upgrade "--cask" "jetbrains-toolbox"
  fi

  if ask_to_install "Postman"; then
    install_or_upgrade "--cask" "postman"
  fi

  if ask_to_install "GitHub Desktop"; then
    install_or_upgrade "--cask" "github"
  fi
fi

if ask_to_install "AI applications"; then
  echo "------------------------------"
  echo "Installing AI apps: Ollama or vLLM, Claude, Codex..."

  # Runtimes de modèles locaux en GUI et éditeurs IA : poste de dev
  # uniquement. Le Mac mini les a perdus le 2026-11-07 — il sert ses
  # modèles via vLLM (ci-dessous) au lieu d'Ollama.app/LM Studio, et
  # n'héberge plus d'IDE.
  if [ "$MACHINE_ROLE" = "workstation" ]; then
    install_or_upgrade "--cask" "ollama-app"
    install_or_upgrade "--cask" "lm-studio"
    install_or_upgrade "--cask" "cursor"
    install_or_upgrade "--cask" "antigravity"
  else
    if ask_to_install "vLLM (headless OpenAI-compatible model server, Metal backend)"; then
      # Remplace ollama-app sur le Mac mini depuis le 2026-11-07 : un
      # serveur OpenAI-compatible sans app de barre de menus. Absent de
      # Homebrew, et vllm ne publie que des wheels Linux : sur macOS, uv
      # le compile depuis le sdist (backend CPU, plusieurs minutes).
      # vllm-metal y branche le backend MLX/Metal ; il n'existe qu'en
      # wheel cp312 macOS arm64, d'où le Python épinglé. Les modèles
      # atterrissent dans le cache Hugging Face (~/.cache/huggingface).
      uv tool install --python 3.12 --with vllm-metal vllm || echo "  ! uv tool install vllm failed — skipping"
    fi
  fi
  # Since late 2026 this cask ships the Codex-based ChatGPT.app
  # (com.openai.codex); the former app lives on separately as
  # "ChatGPT Classic" (com.openai.chat) and is not installed here.
  install_or_upgrade "--cask" "chatgpt"
  install_or_upgrade "--cask" "claude"
  install_or_upgrade "aider"
  install_or_upgrade "--cask" "claude-code"
  install_or_upgrade "--cask" "codex"
  install_or_upgrade "--cask" "codexbar"
  install_or_upgrade "portaudio"
  install_or_upgrade "--cask" "copilot-cli"
  # Formules de tap, mêmes réserves d'inventaire que supabase ci-dessus.
  brew tap anomalyco/tap 2>/dev/null
  install_or_upgrade "anomalyco/tap/opencode"
  install_or_upgrade "llmfit"

  if ask_to_install "OpenHands and specify-cli (via uv tool)"; then
    uv tool install openhands
    uv tool install openhands-acp
    uv tool install specify-cli
  fi
fi


if ask_to_install "miscellaneous applications"; then
  echo "------------------------------"
  echo "Installing Misc apps: browsers, communication tools, productivity apps..."

  if ask_to_install "Web browsers (Brave, Chrome, plus Arc/Firefox/Edge on a workstation)"; then
    # Brave est le navigateur par défaut de toutes les machines depuis le
    # 2026-11-10. macOS ne laisse pas un script choisir le navigateur par
    # défaut sans confirmation : Brave pose la question lui-même, via
    # Réglages > Bureau et Dock > Navigateur web par défaut au besoin.
    install_or_upgrade "--cask" "brave-browser"
    install_or_upgrade "--cask" "google-chrome"
    # Serveur : Brave + Chrome seulement (décidé le 2026-11-07), de quoi
    # ouvrir une interface d'admin web ; Arc, Firefox et Edge ont été
    # désinstallés du Mac mini le même jour.
    if [ "$MACHINE_ROLE" = "workstation" ]; then
      install_or_upgrade "--cask" "arc"
      install_or_upgrade "--cask" "firefox"
      install_or_upgrade "--cask" "microsoft-edge"
    fi
  fi

  if ask_to_install "Communication tools (Slack, Gitter, Discord)"; then
    install_or_upgrade "--cask" "slack"
    # install_or_upgrade "--cask" "gitter"
    install_or_upgrade "--cask" "discord"
    install_or_upgrade "--cask" "telegram"
    # Visio : poste de dev uniquement, retirées du Mac mini le 2026-11-07
    # (pas d'appel passé depuis un serveur headless).
    if [ "$MACHINE_ROLE" = "workstation" ]; then
      install_or_upgrade "--cask" "zoom"
      install_or_upgrade "--cask" "microsoft-teams"
    fi
  fi

  if ask_to_install "Design tools (Figma)"; then
    install_or_upgrade "--cask" "figma"
  fi

  if ask_to_install "Note-taking and productivity apps (Typora, Notion, Miro)"; then
    install_or_upgrade "--cask" "typora"
    install_or_upgrade "--cask" "notion"
    # Miro : poste de dev uniquement depuis le 2026-11-07.
    if [ "$MACHINE_ROLE" = "workstation" ]; then
      install_or_upgrade "--cask" "miro"
    fi
    install_or_upgrade "--cask" "google-drive"
    install_or_upgrade "--cask" "superwhisper"
    # install_or_upgrade "asana"
    # Todo add slab
  fi

  if ask_to_install "Calendar client (Notion calendar)"; then
    install_or_upgrade "--cask" "notion-calendar"
  fi

  if ask_to_install "Productivity tools (Raycast, timing)"; then
    # install_or_upgrade "--cask" "alfred"
    install_or_upgrade "--cask" "raycast"
    install_or_upgrade "--cask" "timing"
  fi


  # Pilotent du matériel physique : les installer sur une machine qui
  # n'a pas le périphérique correspondant n'a aucun intérêt, d'où le
  # prompt séparé — et le serveur, qui n'a ni clavier/souris Logitech ni
  # lumières à piloter, ne les propose plus depuis le 2026-11-07.
  # logi-options+ pose aussi un service en arrière-plan
  # (LogiPluginService) et son cask passe par un installeur : il
  # demandera un mot de passe administrateur.
  if [ "$MACHINE_ROLE" = "workstation" ]; then
    if ask_to_install "Hardware vendor utilities (Nanoleaf, Logi Options+)"; then
      install_or_upgrade "--cask" "nanoleaf"
      install_or_upgrade "--cask" "logi-options+"
    fi
  fi

  if ask_to_install "Cloudflare WARP (client VPN)"; then
    # Cask à base de .pkg : demande un mot de passe administrateur, et
    # une adoption par-dessus une install manuelle existante peut exiger
    # de se reconnecter.
    install_or_upgrade "--cask" "cloudflare-warp"
  fi

  if ask_to_install "Other personal setup"; then
    if ask_to_install "Music (Spotify)"; then
      install_or_upgrade "--cask" "spotify"
    fi

    if ask_to_install "VLC media player"; then
      install_or_upgrade "--cask" "vlc"
    fi

    if ask_to_install "Raspberry Pi Imager"; then
      install_or_upgrade "--cask" "raspberry-pi-imager"
    fi

    # goplaces is not in homebrew/cask — it ships from a third-party tap
    # that isn't set up here (it is on the Mac mini). The step reports the
    # failure rather than aborting.
    if ask_to_install "Goplaces"; then
      install_or_upgrade "--cask" "goplaces"
    fi

    if ask_to_install "Stats (menu bar system monitor)"; then
      install_or_upgrade "--cask" "stats"
    fi
  fi
fi

if [ "$MACHINE_ROLE" = "workstation" ]; then
  if ask_to_install "Mac App Store applications (mas CLI + Airmail, Office, Keynote/Numbers/Pages, WhatsApp...)"; then
    echo "Note: mas can only install/update apps tied to the Apple ID already signed in via the App Store app — sign in there first if 'mas install' fails with an account error."

    install_or_upgrade "mas"

    # Synced against `mas list` on the MacBook Pro, 2026-08-31. Six
    # entries were dropped because the apps are not installed on either
    # machine any more (Enchanted, Messenger, MindNode 2, MindNode
    # Classic, Speedtest, TypingLand): re-declaring them meant a rebuild
    # would silently reinstall apps that had been deliberately removed,
    # which is the same trap as the orphaned casks in audit item 5.
    #
    # Regenerate this list rather than editing it by hand:
    #   mas list | awk '{id=$1; $1=""; sub(/ \(.*\)$/,""); sub(/^ /,""); printf "    mas install %-12s # %s\n", id, $0}' | sort -k4
    mas install 918858936    # Airmail
    mas install 6738511300   # Microsoft Copilot
    mas install 640199958    # Apple Developer
    mas install 6636493997   # ExcalidrawZ
    mas install 409183694    # Keynote
    mas install 462058435    # Microsoft Excel
    mas install 784801555    # Microsoft OneNote
    mas install 985367838    # Microsoft Outlook
    mas install 462062816    # Microsoft PowerPoint
    mas install 462054704    # Microsoft Word
    mas install 6446116532   # MindNode Next (replaces MindNode 2/Classic)
    mas install 409203825    # Numbers
    mas install 823766827    # OneDrive
    mas install 409201541    # Pages
    mas install 899247664    # TestFlight
    mas install 310633997    # WhatsApp
    # Xcode is ~10 GB and pulls its own toolchain — left last on purpose
    # so the rest of the section is done before it starts downloading.
    mas install 497799835    # Xcode
  fi
else
  echo "Server role: skipping Mac App Store applications (personal/productivity apps, not needed on a headless server)."
fi


# Clean up
if ask_to_install "cleanup of outdated packages"; then
  echo "------------------------------"
  echo "Cleaning up outdated versions from the Homebrew cellar."
  brew cleanup
fi

echo "------------------------------"
echo "Installation complete!"
echo "You may want to restart your terminal to apply all changes."
