#!/usr/bin/env bash

set -euo pipefail

# shellcheck disable=SC1091
. "$(dirname -- "${BASH_SOURCE[0]}")/fixture.sh"
test_setup "$@"
template='home/.chezmoiscripts/run_onchange_before_13-install-ubuntu-snaps.sh.tmpl'

test_stub_command snap - <<'STUB'
[[ "$1" == list && "$2" == discord ]]
STUB

test_stub_command dpkg-query - <<'STUB'
if [[ "${*: -1}" == obsidian && "${LEGACY_OBSIDIAN:-}" == installed ]]; then
  printf installed
else
  exit 1
fi
STUB

test_stub_command sudo true

for profile in "${test_profiles[@]}"; do
  test_reset_calls
  installer="$(test_render_template "${template}" "${profile}")"
  test_run_script "${installer}"
  test_assert_called 'sudo snap install obsidian --channel=latest/stable --classic'
  test_assert_not_called 'sudo snap install discord'
  if [[ "${profile}" == company ]]; then
    test_assert_called 'sudo snap install drawio --channel=latest/stable'
    test_assert_called 'sudo snap install rider --channel=latest/stable --classic'
  else
    test_assert_not_called 'sudo snap install drawio'
    test_assert_not_called 'sudo snap install rider'
  fi
done

test_reset_calls
LEGACY_OBSIDIAN=installed test_run_script "${installer}" >"${test_root}/legacy.out" 2>&1
test_assert_file_contains 'obsidian is installed as a .deb' "${test_root}/legacy.out"
test_assert_not_called 'sudo snap install obsidian'

printf 'Ubuntu Snap installer tests passed\n'
