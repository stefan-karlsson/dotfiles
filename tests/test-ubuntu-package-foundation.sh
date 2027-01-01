#!/usr/bin/env bash

# SC1090: the foundation's path is decided at run time by the fixture.
# SC2034/SC2154: the foundation reads and writes its records as globals in the
# caller's scope, so this test assigns them from outside the module.
# shellcheck disable=SC1090,SC2034,SC2154
set -euo pipefail

# shellcheck source=fixture.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/fixture.sh"
test_setup "$@"
foundation_source="$(test_render_template 'home/.chezmoitemplates/ubuntu-package-foundation.sh')"
# Every script that includes the package foundation includes the shell foundation
# ahead of it, so the module's own diagnostics are available here too.
shell_foundation_source="$(test_render_template 'home/.chezmoitemplates/shell-foundation.sh')"
curl_log="${test_root}/curl.log"

source "$shell_foundation_source"
source "$foundation_source"

repository_uris[chrome]='https://dl.google.com/linux/chrome/deb/'
dpkg-query() {
  if [[ "$1" == "-W" && "$2" == '-f=${Version}' && "$3" == "google-chrome-stable" ]]; then
    printf '150.0.7871.114-1\n'
  else
    return 1
  fi
}
apt-cache() {
  [[ "$1" == "madison" && "$2" == "google-chrome-stable" ]] || return 1
  printf 'google-chrome-stable | 150.0.7871.114-1 | https://dl.google.com/linux/chrome/deb stable/main amd64 Packages\n'
}
installed_package_available_from_repository google-chrome-stable chrome

apt-cache() {
  [[ "$1" == "madison" && "$2" == "google-chrome-stable" ]] || return 1
  printf 'google-chrome-stable | 150.0.7871.124-1 | https://dl.google.com/linux/chrome/deb stable/main amd64 Packages\n'
}
if ! installed_package_available_from_repository google-chrome-stable chrome; then
  printf 'error: an installed older package was rejected despite an official upgrade candidate\n' >&2
  exit 1
fi

apt-cache() {
  [[ "$1" == "madison" && "$2" == "google-chrome-stable" ]] || return 1
  printf 'google-chrome-stable | 150.0.7871.113-1 | https://dl.google.com/linux/chrome/deb stable/main amd64 Packages\n'
}
if installed_package_available_from_repository google-chrome-stable chrome; then
  printf 'error: an installed package newer than the official candidate was accepted\n' >&2
  exit 1
fi

repository_labels[onepassword]="1Password Stable"
repository_uris[onepassword]="https://example.invalid/1password"
repository_key_urls[onepassword]="https://example.invalid/key.asc"
repository_key_files[onepassword]="$test_root/keyrings/1password.gpg"
repository_key_installs[onepassword]="dearmor_output"
repository_key_modes[onepassword]=""
repository_key_fingerprints[onepassword]="fixture-fingerprint"
repository_source_files[onepassword]="$test_root/sources/1password.list"
repository_marker_files[onepassword]="$test_root/markers/1password-stable"
repository_auxiliary_key_urls[onepassword]="https://example.invalid/key.asc"
repository_auxiliary_key_files[onepassword]="$test_root/debsig/1password.gpg"
repository_auxiliary_policy_urls[onepassword]="https://example.invalid/1password.pol"
repository_auxiliary_policy_files[onepassword]="$test_root/debsig/1password.pol"
repository_package_names[onepassword]="1password 1password-cli"
repository_command_bindings[onepassword]=""

sudo() {
  "$@"
}

legacy_source="$test_root/sources/1password.sources"
mkdir -p "$(dirname "$legacy_source")"
printf 'duplicate repository source\n' > "$legacy_source"
repository_legacy_source_files[onepassword]="$legacy_source"
remove_legacy_repository_sources onepassword
[[ ! -e "$legacy_source" ]]

metadata_source="$test_root/sources/google-chrome.sources"
repository_source_files[chrome]="$metadata_source"
repository_source_formats[chrome]='deb822'
repository_source_architectures[chrome]='amd64'
repository_uris[chrome]='https://dl.google.com/linux/chrome-stable/deb/'
repository_key_files[chrome]='/usr/share/keyrings/google-chrome.gpg'
printf '%s\n' \
  '### THIS FILE IS AUTOMATICALLY CONFIGURED ###' \
  'X-Repolib-Name: Google Chrome' \
  'Types: deb' \
  'URIs: https://dl.google.com/linux/chrome-stable/deb/' \
  'Suites: stable' \
  'Components: main' \
  'Architectures: amd64' \
  'Signed-By: /usr/share/keyrings/google-chrome.gpg' \
  > "$metadata_source"
repository_source_is_compatible chrome

vscode_metadata_source="$test_root/sources/vscode.sources"
repository_source_files[vscode]="$vscode_metadata_source"
printf '%s\n' \
  '### THIS FILE IS AUTOMATICALLY CONFIGURED ###' \
  'X-Repolib-Name: Visual Studio Code' \
  'Types: deb' \
  'URIs: https://packages.microsoft.com/repos/code' \
  'Suites: stable' \
  'Components: main' \
  'Architectures: amd64' \
  'Signed-By: /usr/share/keyrings/microsoft.gpg' \
  > "$vscode_metadata_source"
repository_source_is_compatible vscode || {
  printf 'error: an official narrower VS Code architecture list was rejected\n' >&2
  exit 1
}

repository_source_files[spotify]="$test_root/sources/spotify.sources"
repository_source_formats[spotify]='deb822'
repository_source_architectures[spotify]='amd64'
repository_components[spotify]='non-free'
repository_uris[spotify]='https://repository.spotify.com'
repository_key_files[spotify]='/etc/apt/keyrings/spotify-archive-keyring.gpg'
printf '%s\n' \
  'Types: deb' \
  'URIs: https://repository.spotify.com' \
  'Suites: stable' \
  'Components: non-free' \
  'Architectures: amd64' \
  'Signed-By: /etc/apt/keyrings/spotify-archive-keyring.gpg' \
  > "${repository_source_files[spotify]}"
repository_source_is_compatible spotify

curl() {
  printf '%s\n' "$1" >> "$curl_log"
  printf 'valid-key\n'
}

gpg() {
  local output_file=""

  if [[ " $* " == *" --show-keys "* ]]; then
    case "$(cat "${@: -1}")" in
      valid-key) printf 'pub:-:\n' ;;
      expired-key) printf 'pub:e:\n' ;;
      *) return 1 ;;
    esac
    printf 'fpr:::::::::fixture-fingerprint:\n'
    return 0
  fi

  while [[ $# -gt 0 ]]; do
    if [[ "$1" == "--output" ]]; then
      output_file="$2"
      shift 2
    else
      shift
    fi
  done

  if [[ -n "$output_file" ]]; then
    cat > "$output_file"
  else
    cat
  fi
}

configure_repository onepassword
[[ -s "${repository_key_files[onepassword]}" ]]
[[ -s "${repository_auxiliary_key_files[onepassword]}" ]]
[[ -s "${repository_auxiliary_policy_files[onepassword]}" ]]
[[ -f "${repository_marker_files[onepassword]}" ]]
repository_source_matches onepassword

curl_count_before="$(wc -l < "$curl_log")"
configure_repository onepassword
curl_count_after="$(wc -l < "$curl_log")"
[[ "$curl_count_before" == "$curl_count_after" ]]

printf 'expired-key\n' > "${repository_key_files[onepassword]}"
configure_repository onepassword
[[ "$(cat "${repository_key_files[onepassword]}")" == 'valid-key' ]]

printf 'corrupt-key\n' > "${repository_key_files[onepassword]}"
configure_repository onepassword
curl_count_after_repair="$(wc -l < "$curl_log")"
[[ "$curl_count_after_repair" -gt "$curl_count_after" ]]

expected_source="$(repository_source onepassword)"
printf '# %s\n' "$expected_source" > "${repository_source_files[onepassword]}"
configure_repository onepassword
[[ "$(cat "${repository_source_files[onepassword]}")" == "$expected_source" ]]

github_source="$test_root/sources/github-cli.sources"
github_legacy_source="$test_root/sources/github-cli.list"
repository_source_files[github_cli]="$github_source"
repository_legacy_source_files[github_cli]="$github_legacy_source"
repository_key_files[github_cli]="$test_root/keyrings/githubcli.gpg"
repository_marker_files[github_cli]="$test_root/markers/github-cli-stable"
repository_source github_cli '' deb > "$github_legacy_source"
repository_source_is_compatible github_cli
configure_repository github_cli
[[ ! -e "$github_legacy_source" ]]
repository_source_matches github_cli

repository_source github_cli "${repository_uris[github_cli]}/" |
  sed '/^Architectures:/d' > "$github_source"
repository_source_is_compatible github_cli
configure_repository github_cli
repository_source_matches github_cli

kubernetes_source="$test_root/sources/kubernetes.sources"
repository_source_files[kubernetes]="$kubernetes_source"
printf '%s\n' \
  'Types: deb' \
  'URIs: https://pkgs.k8s.io/core:/stable:/v1.36/deb/' \
  'Suites: /' \
  "Components: " \
  'Signed-By: /etc/apt/keyrings/kubernetes-apt-keyring.gpg' \
  > "$kubernetes_source"
repository_source_is_compatible kubernetes

dpkg-query() {
  if [[ "$1" == "-W" && "$*" == *'${db:Status-Status}'* ]]; then
    printf 'installed\n'
  elif [[ "$1" == "-W" && "$*" == *'${Version}'* ]]; then
    printf '8.12.26\n'
  else
    return 1
  fi
}

apt-cache() {
  printf '1password | 8.12.26 | %s stable/main amd64 Packages\n' "${repository_uris[onepassword]}"
}

repository_adopt_existing[onepassword]=true
rm -f "${repository_marker_files[onepassword]}"
fail_on_unmanaged_repository onepassword

printf 'conflicting source\n' > "${repository_source_files[onepassword]}"
if fail_on_unmanaged_repository onepassword > "$test_root/conflict.out" 2>&1; then
  printf 'error: conflicting repository was accepted\n' >&2
  exit 1
fi
grep -Fq 'conflicting apt repository' "$test_root/conflict.out"

# A bootstrap interrupted while dpkg configured 1Password leaves the package
# unpacked, which a rerun has to finish rather than read as a foreign install.
onepassword_status=half-configured
dpkg_configure_calls=0
dpkg-query() {
  if [[ "$1" == "-W" && "$*" == *'${db:Status-Status}'* ]]; then
    if [[ "${*: -1}" == "1password" ]]; then
      printf '%s\n' "$onepassword_status"
    else
      printf 'installed\n'
    fi
  elif [[ "$1" == "-W" && "$*" == *'${Version}'* ]]; then
    printf '8.12.26\n'
  else
    return 1
  fi
}
env() {
  while [[ "${1:-}" == *=* ]]; do
    shift
  done
  "$@"
}
dpkg() {
  [[ "$*" == "--configure --pending" ]] || return 1
  dpkg_configure_calls=$((dpkg_configure_calls + 1))
  onepassword_status=installed
}

package_install_interrupted 1password
resume_interrupted_repository_packages
(( dpkg_configure_calls == 1 ))
package_installed 1password

onepassword_status=half-configured
dpkg() {
  return 1
}
if (resume_interrupted_repository_packages) > "$test_root/interrupted.out" 2>&1; then
  printf 'error: a dpkg run that could not be finished was accepted\n' >&2
  exit 1
fi
grep -Fq 'dpkg could not finish installing 1password' "$test_root/interrupted.out"

# FortiClient is pinned to one branch of Fortinet's channel. A laptop enrolled on
# the branch it was moved off still carries that branch's source file and its
# package, and neither is the foreign installation the preflight looks for.
profile_name=company
forticlient_source="$test_root/sources/repo.fortinet.com.sources"
forticlient_legacy_source="$test_root/sources/repo.fortinet.com.list"
repository_source_files[forticlient]="$forticlient_source"
repository_legacy_source_files[forticlient]="$forticlient_legacy_source"
repository_marker_files[forticlient]="$test_root/markers/forticlient-stable"
repository_key_files[forticlient]="$test_root/keyrings/repo.fortinet.com.gpg"
repository_key_fingerprints[forticlient]='fixture-fingerprint'
mkdir -p "$(dirname "$forticlient_source")" "$(dirname "${repository_marker_files[forticlient]}")"
touch "${repository_marker_files[forticlient]}"
repository_source forticlient 'https://repo.fortinet.com/repo/forticlient/8.0/ubuntu/' deb > "$forticlient_legacy_source"

repository_source_is_superseded forticlient
if repository_source_is_compatible forticlient; then
  printf 'error: a superseded branch was read as the pinned one\n' >&2
  exit 1
fi
repository_source_is_managed forticlient

repository_source forticlient https://packages.example.invalid/forticlient > "$forticlient_source"
if repository_source_is_superseded forticlient; then
  printf 'error: an unrelated apt source was read as a superseded branch\n' >&2
  exit 1
fi
rm "$forticlient_source"

dpkg-query() {
  # Only FortiClient is installed here, so the other repositories that record a
  # superseded channel stay out of the assertions below.
  [[ "${*: -1}" == "forticlient" ]] || return 1
  if [[ "$1" == "-W" && "$*" == *'${db:Status-Status}'* ]]; then
    printf 'installed\n'
  elif [[ "$1" == "-W" && "$*" == *'${Version}'* ]]; then
    printf '%s\n' "${forticlient_installed_version:-8.0.0.0055}"
  else
    return 1
  fi
}
apt-cache() {
  printf 'forticlient | 7.4.9.1939 | %s stable/non-free amd64 Packages\n' \
    "${repository_uris[forticlient]}"
}
dpkg() {
  [[ "$1" == "--compare-versions" ]] || return 1
  command dpkg "$@"
}

fail_on_unmanaged_repository forticlient

configure_repository forticlient
[[ ! -e "$forticlient_legacy_source" ]]
[[ "$(cat "$forticlient_source")" == "$(repository_source forticlient)" ]]

# Once the pinned branch is enrolled, a version it does not carry is a foreign
# installation again, so the tolerance above lasts exactly as long as the move.
if fail_on_unmanaged_repository forticlient > "$test_root/forticlient.out" 2>&1; then
  printf 'error: an unavailable version was accepted after the branch move\n' >&2
  exit 1
fi
grep -Fq 'installed forticlient is unavailable' "$test_root/forticlient.out"

apt_get_log="$test_root/apt-get.log"
: > "$apt_get_log"
apt-get() {
  printf '%s\n' "$*" >> "$apt_get_log"
}
remove_superseded_repository_packages
grep -Fqx 'purge --yes forticlient' "$apt_get_log"

# The pinned branch's own version is left alone, so a later apply is not a
# reinstall of what is already there.
forticlient_installed_version=7.4.9.1939
: > "$apt_get_log"
remove_superseded_repository_packages
[[ ! -s "$apt_get_log" ]]

# An older client can upgrade in place without a purge.
forticlient_installed_version=7.2.14.1042
repository_source forticlient 'https://repo.fortinet.com/repo/forticlient/7.2/ubuntu/' > "$forticlient_source"
repository_source_is_superseded forticlient
fail_on_unmanaged_repository forticlient
configure_repository forticlient
remove_superseded_repository_packages
[[ ! -s "$apt_get_log" ]]

# Edge's postinstall script rewrites its own source file on every upgrade, so the
# file it writes — a repeated Architectures field and all — is the one this
# repository has to read as its own.
edge_source="$test_root/sources/microsoft-edge.sources"
repository_source_files[microsoft_edge]="$edge_source"
printf '%s\n' \
  '### THIS FILE IS AUTOMATICALLY CONFIGURED ###' \
  '# Changes to this file will not be preserved.' \
  'X-Repolib-Name: Microsoft Edge' \
  'Types: deb' \
  'URIs: https://packages.microsoft.com/repos/edge-stable' \
  'Suites: stable' \
  'Components: main' \
  'Architectures: amd64' \
  'Architectures: amd64' \
  'Signed-By: /usr/share/keyrings/microsoft-edge.gpg' \
  > "$edge_source"
repository_source_is_compatible microsoft_edge || {
  printf 'error: the source file Edge writes for itself was rejected\n' >&2
  exit 1
}

# The channel this repository enrolled before that is its own too, so a laptop
# that has not upgraded Edge since is moved rather than turned away.
repository_source microsoft_edge "${repository_superseded_uris[microsoft_edge]}" > "$edge_source"
repository_source_is_superseded microsoft_edge

# kubectl is carried by Microsoft's Ubuntu channel as well as by the Kubernetes
# channel that owns it. Both are enrolled and key-pinned here, so the build apt
# ranked highest is not an installation this setup does not own.
repository_marker_files[kubernetes]="$test_root/markers/kubernetes-stable"
mkdir -p "$(dirname "${repository_marker_files[kubernetes]}")"
touch "${repository_marker_files[kubernetes]}"
# What is under test is the availability check; whether a kubectl command exists
# on the machine running the test is not part of it.
repository_command_bindings[kubernetes]=''
dpkg-query() {
  if [[ "$1" == "-W" && "$*" == *'${db:Status-Status}'* ]]; then
    printf 'installed\n'
  elif [[ "$1" == "-W" && "$*" == *'${Version}'* ]]; then
    printf '1.36.3-ubuntu26.04u2\n'
  else
    return 1
  fi
}
apt-cache() {
  printf 'kubectl | 1.36.3-1.1 | %s  Packages\n' "${repository_uris[kubernetes]}"
  printf 'kubectl | 1.36.3-ubuntu26.04u2 | %s resolute/main amd64 Packages\n' \
    "${repository_uris[microsoft_prod]}"
}
fail_on_unmanaged_repository kubernetes

# Only a package declared as shared may arrive that way, so the check still holds
# every other repository to the channel it owns.
repository_shared_packages[kubernetes]=false
if fail_on_unmanaged_repository kubernetes > "$test_root/kubernetes.out" 2>&1; then
  printf 'error: a package from another channel was accepted without being shared\n' >&2
  exit 1
fi
grep -Fq 'installed kubectl is unavailable' "$test_root/kubernetes.out"

# A channel that is not enrolled under this profile does not vouch for anything.
repository_shared_packages[kubernetes]=true
profile_name=default
if fail_on_unmanaged_repository kubernetes > "$test_root/kubernetes-default.out" 2>&1; then
  printf 'error: a channel outside the active profile was accepted as a source\n' >&2
  exit 1
fi
grep -Fq 'installed kubectl is unavailable' "$test_root/kubernetes-default.out"

# A channel the active profile does not enable is one the laptop stops reading:
# its source file goes, and so does the marker that recorded it as managed.
profile_name=company
spotify_source="$test_root/sources/spotify-disabled.sources"
spotify_marker="$test_root/markers/spotify-stable"
repository_source_files[spotify]="$spotify_source"
repository_marker_files[spotify]="$spotify_marker"
repository_labels[spotify]="Spotify Stable"
repository_package_names[spotify]="spotify-client"
mkdir -p "$(dirname "$spotify_source")" "$(dirname "$spotify_marker")"
touch "$spotify_source" "$spotify_marker"

dpkg-query() {
  return 1
}
if repository_enabled spotify; then
  printf 'error: a private channel was read as enabled under the company profile\n' >&2
  exit 1
fi
remove_disabled_repository_source spotify
[[ ! -e "$spotify_source" && ! -e "$spotify_marker" ]]

# The package another profile installed keeps its channel, so an apply never
# leaves an installed package without the source it came from.
touch "$spotify_source" "$spotify_marker"
dpkg-query() {
  [[ "$1" == "-W" && "$*" == *'${db:Status-Status}'* ]] || return 1
  printf 'installed\n'
}
remove_disabled_repository_source spotify
[[ -e "$spotify_source" && -e "$spotify_marker" ]]
