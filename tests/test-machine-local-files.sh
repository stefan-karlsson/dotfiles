#!/usr/bin/env bash

set -euo pipefail

# shellcheck source=fixture.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/fixture.sh"
test_setup "$@"

# Machine-local settings live in files chezmoi does not manage, so an apply
# never removes what a machine added on its own.

# SSH reads ~/.ssh/config.d/ before the managed hosts. Include only applies to
# every host when it comes before the first Host block.
for profile in default private; do
  ssh_config="$(HOME="${test_root}/home-${profile}" test_render_template 'home/private_dot_ssh/private_config.tmpl' "${profile}")"
  first_keyword="$(grep -vE '^\s*($|#)' "${ssh_config}" | head -n 1)"
  [[ "${first_keyword}" == 'Include config.d/*' ]]
done

# Pinned host keys go to known_hosts2; known_hosts is left to SSH.
test_source_file 'home/private_dot_ssh/private_known_hosts2' >/dev/null
[[ ! -e "${test_source_root}/home/private_dot_ssh/private_known_hosts" ]]

# ~/.zshrc.local is sourced, and before the plugin that must load last.
zshrc="$(test_source_file 'home/dot_zshrc.tmpl')"
local_line="$(grep -n 'source "$HOME/.zshrc.local"' "$zshrc" | cut -d: -f1)"
last_line="$(grep -n 'must remain the final plugin' "$zshrc" | cut -d: -f1)"
[[ -n "$local_line" && -n "$last_line" && "$local_line" -lt "$last_line" ]]

# Codex keeps the model chosen on the machine.
! grep -Eq 'set \$config "model" ' "$(test_source_file 'home/dot_codex/modify_config.toml')"

printf 'Machine-local file checks passed\n'
