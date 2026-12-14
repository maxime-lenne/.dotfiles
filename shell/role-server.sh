# shellcheck shell=bash
# shell/role-server.sh — loaded by shell/index.sh when MACHINE_ROLE is
# "server" (the Mac mini).
#
# Kept small. It exists so index.sh can source
# "role-$MACHINE_ROLE.sh" without a conditional, and so there is an obvious
# home for the first headless-only need that shows up (colima helpers,
# remote administration shortcuts). Do not delete it for being empty.

# Prompt emoji (2026-12-14), read by the baboriginal theme so a glance
# says which account a terminal belongs to: 🔥 for the admin account, 🦾
# for the service accounts (studio, studio-apple-runner, set up with
# --shell-only), which don't own Homebrew — same test as .zshrc's compfix.
# A value already exported (e.g. in ~/.zshenv) wins.
if [ -z "${PROMPT_EMOJI:-}" ]; then
  if [ -d /opt/homebrew ] && [ ! -O /opt/homebrew ]; then
    PROMPT_EMOJI="🦾"
  else
    PROMPT_EMOJI="🔥"
  fi
fi
