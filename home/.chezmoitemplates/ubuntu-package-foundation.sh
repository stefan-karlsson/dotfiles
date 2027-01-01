{{- /* Shared Ubuntu package-source policy. Keep this file source-only: it is rendered into standalone scripts. */ -}}
{{- $profile_data := get . "profile" | default (dict) -}}
{{- $profile_name := get $profile_data "name" | default "default" -}}
profile_name={{ $profile_name | quote }}
case "${profile_name}" in
  default|private|company) ;;
  *) fail "invalid persisted bootstrap profile: ${profile_name}" ;;
esac

# shellcheck disable=SC2034
repository_names=(
{{- range .packages.ubuntu.repositories }}
  {{ .name | quote }}
{{- end }}
)

declare -A repository_labels=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .label | quote }}
{{- end }}
)
declare -A repository_profiles=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ get . "profile" | default "" | quote }}
{{- end }}
)
declare -A repository_uris=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .repository_uri | quote }}
{{- end }}
)
declare -A repository_key_urls=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .key_url | quote }}
{{- end }}
)
declare -A repository_key_files=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .key_file | quote }}
{{- end }}
)
declare -A repository_key_installs=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .key_install | quote }}
{{- end }}
)
declare -A repository_key_modes=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .key_mode | default "" | quote }}
{{- end }}
)
declare -A repository_key_fingerprints=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ join " " .key_fingerprints | quote }}
{{- end }}
)
declare -A repository_source_files=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .source_file | quote }}
{{- end }}
)
declare -A repository_legacy_source_files=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ join " " .legacy_source_files | quote }}
{{- end }}
)
declare -A repository_superseded_uris=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ join " " (get . "superseded_uris" | default (list)) | quote }}
{{- end }}
)
declare -A repository_shared_packages=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ get . "shared_packages" | default false | quote }}
{{- end }}
)
declare -A repository_source_formats=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .source_format | quote }}
{{- end }}
)
declare -A repository_source_architectures=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .source_architectures | default .source_architecture | default "" | quote }}
{{- end }}
)
declare -A repository_source_suites=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .source_suite | default "stable" | quote }}
{{- end }}
)
declare -A repository_components=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .components | default "main" | quote }}
{{- end }}
)
declare -A repository_marker_files=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .marker_file | quote }}
{{- end }}
)
declare -A repository_package_names=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ join " " .package_names | quote }}
{{- end }}
)
declare -A repository_command_bindings=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ join " " .command_bindings | quote }}
{{- end }}
)
declare -A command_display_names=(
{{- range .packages.ubuntu.repositories }}
  {{- range .command_labels }}
  [{{ index (splitList ":" .) 0 }}]={{ index (splitList ":" .) 1 | quote }}
  {{- end }}
{{- end }}
)
declare -A repository_adopt_existing=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .adopt_existing | quote }}
{{- end }}
)
declare -A repository_auxiliary_key_urls=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .auxiliary_key_url | default "" | quote }}
{{- end }}
)
declare -A repository_auxiliary_key_files=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .auxiliary_key_file | default "" | quote }}
{{- end }}
)
declare -A repository_auxiliary_policy_urls=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .auxiliary_policy_url | default "" | quote }}
{{- end }}
)
declare -A repository_auxiliary_policy_files=(
{{- range .packages.ubuntu.repositories }}
  [{{ .name }}]={{ .auxiliary_policy_file | default "" | quote }}
{{- end }}
)

repository_enabled() {
  local repository_name="$1"
  local required_profile="${repository_profiles[$repository_name]}"
  [[ -z "${required_profile}" || "${required_profile}" == "${profile_name}" ]]
}

# The state dpkg records for a package, as one of its own status words, and
# not-installed for a package dpkg has never heard of.
package_status() {
  local status

  status="$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null || true)"
  printf '%s\n' "${status:-not-installed}"
}

package_installed() {
  [[ "$(package_status "$1")" == "installed" ]]
}

# dpkg leaves a package whose installation it began but could not finish with its
# files already on disk, so the package's commands resolve while the package
# itself is not installed. A bootstrap interrupted by a failing maintainer script
# lands here, and apt refuses to install anything else until dpkg finishes.
package_install_interrupted() {
  case "$(package_status "$1")" in
    unpacked | half-configured | half-installed | triggers-awaited | triggers-pending)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

# Finishes an unfinished dpkg run. A rerun resumes it, and half-installed packages
# are this setup's own rather than foreign ones.
resume_interrupted_repository_packages() {
  local repository_name
  local package_name
  local package_names=()
  local interrupted_packages=()

  for repository_name in "${repository_names[@]}"; do
    repository_enabled "${repository_name}" || continue
    read -r -a package_names <<< "${repository_package_names[$repository_name]}"
    for package_name in "${package_names[@]}"; do
      package_install_interrupted "${package_name}" &&
        interrupted_packages+=("${package_name}")
    done
  done
  (( ${#interrupted_packages[@]} > 0 )) || return 0

  printf 'Completing the interrupted installation of %s\n' "${interrupted_packages[*]}"
  sudo env DEBIAN_FRONTEND=noninteractive dpkg --configure --pending ||
    fail "dpkg could not finish installing ${interrupted_packages[*]}; resolve the package error above, then rerun chezmoi apply"
  for package_name in "${interrupted_packages[@]}"; do
    package_installed "${package_name}" ||
      fail "${package_name} is still $(package_status "${package_name}") after dpkg finished the interrupted run"
  done
}

installed_package_available_from_repository() {
  local package_name="$1"
  local repository_name="$2"
  local installed_version
  local candidate_version

  installed_version="$(dpkg-query -W -f='${Version}' "$package_name" 2>/dev/null || true)"
  [[ -n "${installed_version}" ]] || return 1

  # An older package is valid when the official repository can upgrade it;
  # requiring the exact installed version breaks normal apt updates.
  while IFS= read -r candidate_version; do
    dpkg --compare-versions "${candidate_version}" ge "${installed_version}" &&
      return 0
  done < <(
    apt-cache madison "${package_name}" 2>/dev/null | awk -F '|' \
      -v repository_uri="${repository_uris[$repository_name]%/}" '
        {
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2)
          if (index($3, repository_uri)) print $2
        }
      '
  )
  return 1
}

command_owned_by_package() {
  local command_name="$1"
  local package_name="$2"
  local command_path
  local package_owner

  command_path="$(command -v "${command_name}" 2>/dev/null)" || return 1
  command_path="$(readlink -f "${command_path}")"
  package_owner="$(dpkg-query -S "${command_path}" 2>/dev/null || true)"
  package_owner="${package_owner%%:*}"
  [[ "${package_owner}" == "${package_name}" ]]
}

# True when a running process's command line names one of this package's own
# executable files, the way an open Chrome, VS Code or DBeaver window does.
package_has_running_process() {
  local package_name="$1"
  local binary_path

  while IFS= read -r binary_path; do
    [[ -f "${binary_path}" && -x "${binary_path}" ]] || continue
    pgrep -f -- "${binary_path}" >/dev/null 2>&1 && return 0
  done < <(dpkg -L "${package_name}" 2>/dev/null)
  return 1
}

# The apt source this repository is configured to have. The URI is a parameter so
# that a caller can render the same source for a branch this repository has since
# moved off, which is the only field such a branch changes.
repository_source() {
  local repository_name="$1"
  local source_format="${3:-${repository_source_formats[$repository_name]}}"
  local key_file="${repository_key_files[$repository_name]}"
  local repository_uri="${2:-${repository_uris[$repository_name]}}"

  case "${source_format}" in
    deb822)
cat <<EOF
Types: deb
URIs: ${repository_uri}
Suites: ${repository_source_suites[$repository_name]}
Components: ${repository_components[$repository_name]}
Architectures: ${repository_source_architectures[$repository_name]}
Signed-By: ${key_file}
EOF
      ;;
    deb)
      if [[ "${repository_source_suites[$repository_name]}" != "/" && -n "${repository_components[$repository_name]}" ]]; then
        printf 'deb [arch=%s signed-by=%s] %s %s %s\n' \
          "${repository_source_architectures[$repository_name]}" \
          "${key_file}" \
          "${repository_uri}" \
          "${repository_source_suites[$repository_name]}" \
          "${repository_components[$repository_name]}"
      else
        printf 'deb [arch=%s signed-by=%s] %s %s\n' \
          "${repository_source_architectures[$repository_name]}" \
          "${key_file}" \
          "${repository_uri}" \
          "${repository_source_suites[$repository_name]}"
      fi
      ;;
    *)
      printf 'error: unsupported source format for %s\n' "${repository_name}" >&2
      return 1
      ;;
  esac
}

repository_source_has_expected_content() {
  local repository_name="$1"
  local allow_commented="${2:-false}"
  local source_file="${repository_source_files[$repository_name]}"
  local expected_source
  local existing_source

  [[ -f "${source_file}" ]] || return 1
  expected_source="$(repository_source "${repository_name}")"
  existing_source="$(cat "${source_file}")"
  [[ "${existing_source}" == "${expected_source}" ]] ||
    [[ "${allow_commented}" == "true" && "${existing_source}" == "# ${expected_source}" ]]
}

repository_source_matches() {
  repository_source_has_expected_content "$1"
}

repository_existing_source_file() {
  local repository_name="$1"
  local source_file="${repository_source_files[$repository_name]}"
  local legacy_file="${source_file%.sources}.list"

  if [[ ! -e "${source_file}" && "${source_file}" == *.sources && -f "${legacy_file}" &&
    " ${repository_legacy_source_files[$repository_name]} " == *" ${legacy_file} "* ]]; then
    printf '%s\n' "${legacy_file}"
  else
    printf '%s\n' "${source_file}"
  fi
}

repository_source_is_compatible() {
  local repository_name="$1"
  local repository_uri="${2:-${repository_uris[$repository_name]}}"
  local source_file
  local source_format="${repository_source_formats[$repository_name]}"
  local expected_source
  local existing_source
  local source_without_comments
  local expected_architectures
  local actual_architectures
  local architecture
  local normalized_source

  source_file="$(repository_existing_source_file "${repository_name}")"
  [[ -f "${source_file}" ]] || return 1
  if [[ "${source_file}" != "${repository_source_files[$repository_name]}" ]]; then
    source_format=deb
  fi
  expected_source="$(repository_source "${repository_name}" "${repository_uri}" "${source_format}")"
  existing_source="$(cat "${source_file}")"
  # A repeated field is dropped along with the comments. Edge's own generator
  # writes Architectures twice, and apt reads that stanza as a single field.
  source_without_comments="$(
    sed '/^[[:space:]]*#/d;/^[[:space:]]*X-[^:]*:[[:space:]]*/d;/^[[:space:]]*$/d' "${source_file}" |
      awk '!seen[$0]++'
  )"
  if [[ "${existing_source}" == "${expected_source}" ||
    "${existing_source}" == "# ${expected_source}" ||
    "${source_without_comments}" == "${expected_source}" ]]; then
    return 0
  fi
  [[ "${source_format}" == "deb822" ]] || return 1

  # apt modernize-sources adds a trailing slash and drops the arch option.
  source_without_comments="$(awk -v uri="${repository_uri}" '
    uri !~ /\/$/ && $0 == "URIs: " uri "/" { print "URIs: " uri; next }
    { print }
  ' <<<"${source_without_comments}")"
  expected_architectures="${repository_source_architectures[$repository_name]}"
  actual_architectures="$(awk -F: '$1 == "Architectures" { sub(/^[[:space:]]*/, "", $2); print $2 }' <<<"${source_without_comments}")"
  if [[ -z "${actual_architectures}" ]]; then
    [[ "${source_without_comments}" == "$(sed '/^Architectures:/d' <<<"${expected_source}")" ]]
    return
  fi
  for architecture in ${actual_architectures}; do
    [[ " ${expected_architectures} " == *" ${architecture} "* ]] || return 1
  done
  normalized_source="$(awk -v expected="${expected_architectures}" '
    /^Architectures:[[:space:]]*/ { print "Architectures: " expected; next }
    { print }
  ' <<<"${source_without_comments}")"
  [[ "${normalized_source}" == "${expected_source}" ]]
}

# A repository pinned to one branch of a vendor's channel names its superseded
# branches. A source file carrying one of them is this repository's own.
repository_source_is_superseded() {
  local repository_name="$1"
  local superseded_uri
  local superseded_uris=()

  read -r -a superseded_uris <<< "${repository_superseded_uris[$repository_name]}"
  for superseded_uri in "${superseded_uris[@]}"; do
    [[ -n "${superseded_uri}" ]] || continue
    repository_source_is_compatible "${repository_name}" "${superseded_uri}" && return 0
  done
  return 1
}

repository_source_is_managed() {
  repository_source_is_compatible "$1" || repository_source_is_superseded "$1"
}

# The channels that may supply a repository's package. A package only one
# enrolled channel carries has to come from that channel. A package more than one
# carries is taken from whichever version apt ranks highest; every candidate comes
# from a channel this source state enrolled and pinned a key for, and the builds
# are of the same upstream release.
installed_package_available_from_managed_repository() {
  local package_name="$1"
  local repository_name="$2"
  local candidate_repository

  if [[ "${repository_shared_packages[$repository_name]}" != "true" ]]; then
    installed_package_available_from_repository "${package_name}" "${repository_name}"
    return
  fi

  for candidate_repository in "${repository_names[@]}"; do
    repository_enabled "${candidate_repository}" || continue
    installed_package_available_from_repository "${package_name}" "${candidate_repository}" &&
      return 0
  done
  return 1
}

remove_legacy_repository_sources() {
  local repository_name="$1"
  local source_file="${repository_source_files[$repository_name]}"
  local legacy_source_file
  local legacy_source_files=()

  read -r -a legacy_source_files <<< "${repository_legacy_source_files[$repository_name]}"
  for legacy_source_file in "${legacy_source_files[@]}"; do
    [[ -n "${legacy_source_file}" && "${legacy_source_file}" != "${source_file}" ]] || continue
    if [[ -e "${legacy_source_file}" ]]; then
      printf 'Removing legacy apt file %s\n' "${legacy_source_file}"
      sudo rm -f "${legacy_source_file}"
    fi
  done
}

repository_key_is_valid() {
  local repository_name="$1"
  local key_file="${repository_key_files[$repository_name]}"
  local fingerprints
  local expected_fingerprint
  local expected_fingerprints=()

  [[ -s "${key_file}" ]] || return 1
  # A renewed key can keep the same fingerprint as the expired copy.
  fingerprints="$(gpg --batch --quiet --show-keys --with-colons "${key_file}" 2>/dev/null |
    awk -F: '
      $1 == "pub" { primary_expired = ($2 == "e"); key_expired = primary_expired }
      $1 == "sub" { key_expired = primary_expired || ($2 == "e") }
      $1 == "fpr" && !key_expired { print $10 }
    ')" || return 1
  read -r -a expected_fingerprints <<< "${repository_key_fingerprints[$repository_name]}"
  for expected_fingerprint in "${expected_fingerprints[@]}"; do
    grep -Fqx "${expected_fingerprint}" <<<"${fingerprints}" && return 0
  done
  return 1
}

repository_auxiliary_key_is_valid() {
  local repository_name="$1"
  local key_file="${repository_auxiliary_key_files[$repository_name]}"
  local fingerprints
  local expected_fingerprint
  local expected_fingerprints=()

  [[ -z "${key_file}" ]] && return 0
  [[ -s "${key_file}" ]] || return 1
  fingerprints="$(gpg --batch --quiet --show-keys --with-colons "${key_file}" 2>/dev/null | awk -F: '$1 == "fpr" { print $10 }')" || return 1
  read -r -a expected_fingerprints <<< "${repository_key_fingerprints[$repository_name]}"
  for expected_fingerprint in "${expected_fingerprints[@]}"; do
    grep -Fqx "${expected_fingerprint}" <<<"${fingerprints}" && return 0
  done
  return 1
}

repository_has_installed_package() {
  local repository_name="$1"
  local package_name
  local package_names=()

  read -r -a package_names <<< "${repository_package_names[$repository_name]}"
  for package_name in "${package_names[@]}"; do
    package_installed "${package_name}" && return 0
  done
  return 1
}

repository_has_installed_command() {
  local repository_name="$1"
  local command_binding
  local command_name
  local command_bindings=()

  read -r -a command_bindings <<< "${repository_command_bindings[$repository_name]}"
  for command_binding in "${command_bindings[@]}"; do
    command_name="${command_binding%%:*}"
    command -v "${command_name}" >/dev/null 2>&1 && return 0
  done
  return 1
}

fail_on_unmanaged_repository() {
  local repository_name="$1"
  local marker_file="${repository_marker_files[$repository_name]}"
  local label="${repository_labels[$repository_name]}"
  local package_name
  local package_names=()
  local command_binding
  local command_bindings=()
  local command_name
  local command_package
  local command_path

  read -r -a package_names <<< "${repository_package_names[$repository_name]}"
  read -r -a command_bindings <<< "${repository_command_bindings[$repository_name]}"

  if repository_has_installed_package "${repository_name}" && [[ ! -e "${marker_file}" && "${repository_adopt_existing[$repository_name]}" != "true" ]]; then
    printf 'error: %s is installed outside this managed setup; migrate it before continuing\n' "${label}" >&2
    return 1
  fi

  if repository_has_installed_package "${repository_name}" && [[ ! -e "${marker_file}" && "${repository_adopt_existing[$repository_name]}" == "true" ]]; then
    [[ -f "$(repository_existing_source_file "${repository_name}")" ]] || {
      printf 'error: %s is installed without its official apt repository; migrate it before continuing\n' "${label}" >&2
      return 1
    }
    repository_source_is_managed "${repository_name}" || {
      printf 'error: %s is installed with a conflicting apt repository; migrate it before continuing\n' "${label}" >&2
      return 1
    }
    printf 'Adopting the existing official %s apt installation\n' "${label}"
  fi

  # A repository still enrolled on a superseded branch carries that branch's
  # version until this apply replaces it, so the version it left behind is not
  # the foreign installation this check is looking for.
  if ! repository_source_is_superseded "${repository_name}"; then
    for package_name in "${package_names[@]}"; do
      if package_installed "${package_name}" && ! installed_package_available_from_managed_repository "${package_name}" "${repository_name}"; then
        printf 'error: installed %s is unavailable from the official stable repository\n' "${package_name}" >&2
        return 1
      fi
    done
  fi

  if repository_has_installed_command "${repository_name}"; then
    for command_binding in "${command_bindings[@]}"; do
      command_name="${command_binding%%:*}"
      command_package="${command_binding#*:}"
      if command -v "${command_name}" >/dev/null 2>&1; then
        command_path="$(command -v "${command_name}")"
        if ! package_installed "${command_package}"; then
          printf 'error: %s resolves to %s while the managed %s package is %s\n' \
            "${command_name}" "${command_path}" "${command_package}" \
            "$(package_status "${command_package}")" >&2
          return 1
        fi
        if ! command_owned_by_package "${command_name}" "${command_package}"; then
          printf 'error: %s resolves to %s, which is not owned by the managed package\n' \
            "${command_name}" "${command_path}" >&2
          return 1
        fi
      fi
    done
  fi
}

install_repository_key() {
  local repository_name="$1"
  local key_file="${repository_key_files[$repository_name]}"
  local key_url="${repository_key_urls[$repository_name]}"

  repository_key_is_valid "${repository_name}" && return 0
  printf 'Configuring the %s signing key\n' "${repository_labels[$repository_name]}"
  sudo install -d -m 0755 "$(dirname "${key_file}")"
  case "${repository_key_installs[$repository_name]}" in
    dearmor_tee)
      curl -fsSL "${key_url}" | gpg --dearmor | sudo tee "${key_file}" >/dev/null
      ;;
    dearmor_output)
      curl -fsSL "${key_url}" | sudo gpg --batch --yes --dearmor --output "${key_file}"
      ;;
    raw_tee)
      curl -fsSL "${key_url}" | sudo tee "${key_file}" >/dev/null
      ;;
    *)
      printf 'error: unsupported key installation for %s\n' "${repository_name}" >&2
      return 1
      ;;
  esac
  if [[ -n "${repository_key_modes[$repository_name]}" ]]; then
    sudo chmod "${repository_key_modes[$repository_name]}" "${key_file}"
  fi
}

install_repository_auxiliary_files() {
  local repository_name="$1"
  local auxiliary_key_url="${repository_auxiliary_key_urls[$repository_name]}"
  local auxiliary_key_file="${repository_auxiliary_key_files[$repository_name]}"
  local auxiliary_policy_url="${repository_auxiliary_policy_urls[$repository_name]}"
  local auxiliary_policy_file="${repository_auxiliary_policy_files[$repository_name]}"

  if [[ -n "${auxiliary_policy_file}" && ! -s "${auxiliary_policy_file}" ]]; then
    printf 'Configuring the %s package policy\n' "${repository_labels[$repository_name]}"
    sudo install -d -m 0755 "$(dirname "${auxiliary_policy_file}")"
    curl -fsSL "${auxiliary_policy_url}" | sudo tee "${auxiliary_policy_file}" >/dev/null
  fi
  if [[ -n "${auxiliary_key_file}" ]] && ! repository_auxiliary_key_is_valid "${repository_name}"; then
    sudo install -d -m 0755 "$(dirname "${auxiliary_key_file}")"
    curl -fsSL "${auxiliary_key_url}" | sudo gpg --batch --yes --dearmor --output "${auxiliary_key_file}"
  fi
}

configure_repository() {
  local repository_name="$1"
  local source_file="${repository_source_files[$repository_name]}"
  local marker_file="${repository_marker_files[$repository_name]}"
  local expected_source
  local existing_source=""
  local existing_source_file

  expected_source="$(repository_source "${repository_name}")"
  existing_source_file="$(repository_existing_source_file "${repository_name}")"
  if [[ -e "${source_file}" ]]; then
    existing_source="$(cat "${source_file}")"
  fi
  if [[ -e "${existing_source_file}" ]]; then
    if ! repository_source_is_compatible "${repository_name}"; then
      repository_source_is_superseded "${repository_name}" || {
        printf 'error: %s is not the expected official apt repository\n' "${existing_source_file}" >&2
        return 1
      }
      printf 'Moving %s onto the pinned %s channel\n' \
        "${repository_labels[$repository_name]}" "${repository_uris[$repository_name]}"
    fi
  fi

  install_repository_key "${repository_name}"
  install_repository_auxiliary_files "${repository_name}"
  if [[ "${existing_source}" != "${expected_source}" ]]; then
    sudo install -d -m 0755 "$(dirname "${source_file}")"
    sudo tee "${source_file}" >/dev/null <<<"${expected_source}"
  fi
  remove_legacy_repository_sources "${repository_name}"
  if [[ ! -e "${marker_file}" ]]; then
    sudo install -d -m 0755 "$(dirname "${marker_file}")"
    sudo touch "${marker_file}"
  fi
}

# Removes the apt source of a channel the active profile does not enable, so a
# laptop that enrolled it under another profile stops reading it. A channel whose
# package is installed keeps its source: applying a profile never leaves another
# profile's installed package without the channel it came from. The keyring stays
# behind, and apt reads a keyring only through a source that names it.
remove_disabled_repository_source() {
  local repository_name="$1"
  local source_file="${repository_source_files[$repository_name]}"
  local marker_file="${repository_marker_files[$repository_name]}"

  repository_has_installed_package "${repository_name}" && return 0
  remove_legacy_repository_sources "${repository_name}"
  [[ -e "${source_file}" || -e "${marker_file}" ]] || return 0

  printf 'Removing the %s apt source, which this profile does not enable\n' \
    "${repository_labels[$repository_name]}"
  sudo rm -f "${source_file}" "${marker_file}"
}

# Removes what a repository's superseded branch left installed, once the pinned
# branch is enrolled and apt has read it. apt neither downgrades a package nor
# removes it on its own, and a vendor's instructions for changing branch are to
# uninstall before installing. The package is purged here and the install that
# follows brings the pinned branch's version in. Called after apt-get update, with
# the pinned branch's version as the comparison.
remove_superseded_repository_packages() {
  local repository_name
  local package_name
  local package_names=()
  local superseded_packages=()

  for repository_name in "${repository_names[@]}"; do
    repository_enabled "${repository_name}" || continue
    [[ -n "${repository_superseded_uris[$repository_name]}" ]] || continue
    read -r -a package_names <<< "${repository_package_names[$repository_name]}"
    for package_name in "${package_names[@]}"; do
      package_installed "${package_name}" || continue
      installed_package_available_from_repository "${package_name}" "${repository_name}" && continue
      superseded_packages+=("${package_name}")
    done
  done
  (( ${#superseded_packages[@]} > 0 )) || return 0

  printf 'Replacing %s from a superseded channel\n' "${superseded_packages[*]}"
  sudo env DEBIAN_FRONTEND=noninteractive apt-get purge --yes "${superseded_packages[@]}" ||
    fail "could not remove ${superseded_packages[*]} from the superseded channel"
}

verify_repository() {
  local repository_name="$1"
  local package_name
  local command_binding
  local command_name
  local expected_package
  local package_names=()
  local command_bindings=()

  [[ -f "${repository_marker_files[$repository_name]}" ]] || {
    printf 'error: %s is not managed by chezmoi\n' "${repository_labels[$repository_name]}" >&2
    return 1
  }
  repository_source_matches "${repository_name}" || {
    printf 'error: %s is not the managed official apt repository\n' "${repository_source_files[$repository_name]}" >&2
    return 1
  }
  read -r -a package_names <<< "${repository_package_names[$repository_name]}"
  read -r -a command_bindings <<< "${repository_command_bindings[$repository_name]}"
  for package_name in "${package_names[@]}"; do
    package_installed "${package_name}" || {
      printf 'error: the managed %s package is not installed\n' "${package_name}" >&2
      return 1
    }
    installed_package_available_from_repository "${package_name}" "${repository_name}" || {
      printf 'error: the installed %s version is unavailable from the official stable repository\n' "${package_name}" >&2
      return 1
    }
  done
  for command_binding in "${command_bindings[@]}"; do
    command_name="${command_binding%%:*}"
    expected_package="${command_binding#*:}"
    command_owned_by_package "${command_name}" "${expected_package}" || {
      printf 'error: the %s command is not owned by the managed package\n' "${command_display_names[$command_name]:-${command_name}}" >&2
      return 1
    }
  done
}
