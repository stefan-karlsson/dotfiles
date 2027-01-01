#!/usr/bin/env bash

set -euo pipefail

# shellcheck source=fixture.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/fixture.sh"
test_setup "$@"
installer="$(test_render_template 'home/.chezmoiscripts/run_onchange_before_12-install-ubuntu-deb-artifacts.sh.tmpl')"
grep -Fq 'k9s_linux_amd64.deb' "$installer"
grep -Fq 'f597c9a94fbf76b299f468c407dfd9bb873942054197adac36f03fa9d791930a' "$installer"
grep -Fq 'docker-desktop-amd64.deb' "$installer"
grep -Fq 'fb26576409a815f89f5e3ecb2fcb9988dbd371dc989870b7582c74af6ef5e06c' "$installer"
grep -Fq '|/var/lib/chezmoi/docker-desktop-stable|||' "$installer"
grep -Fq 'manifest expects package' "$installer"
grep -Fq 'devtoys_linux_x64.deb' "$installer"
grep -Fq '|/var/lib/chezmoi/devtoys-stable|||devtoys|default|' "$installer"
grep -Fq 'installed outside this managed setup' "$installer"
grep -Fq 'publishes no checksum or signature' "$installer"
grep -Fq 'resolves to an unmanaged command' "$installer"
# Staged artifacts must stay traversable by the _apt account apt drops to.
grep -Fq 'chmod 0755 "${temporary_dir}"' "$installer"
# Every artifact is fetched through the shared verification interface.
grep -Fq -- '--sha256 "${expected_sha256}"' "$installer"

# GitLab's CLI belongs to the company laptop, carries the checksum from its own
# release, and must not be adopted from the Snap that also publishes it.
grep -Fq 'glab_1.141.0_linux_amd64.deb|c9891fa7d9a5c8a68dfc5e2434f0dac48351ac2b7bfd4b00a4d7a5538bae5ed9|/var/lib/chezmoi/glab-stable|glab||glab|company' "$installer"

# The CLI half of DevToys is installed on every laptop, as the application is.
grep -Fq 'devtoys.cli_linux_x64.deb' "$installer"
grep -Fq '|devtoys.cli|default|' "$installer"

# Compass is installed on every laptop, and MongoDB signs it rather than
# publishing a checksum: its signature is checked against MongoDB's own key, which
# is admitted only on the pinned fingerprint.
grep -Fq 'mongodb-compass_1.55.0_amd64.deb' "$installer"
grep -Fq '|mongodb-compass|default|' "$installer"
grep -Fq 'mongodb-compass_1.55.0_amd64.deb.sig|https://pgp.mongodb.com/compass.asc|AB1B92FFBE0D3740425DAD16A8130EC3F9F5F923' "$installer"
grep -Fq -- '--signature-url "${signature_url}"' "$installer"
grep -Fq -- '--fingerprint "${signature_key_fingerprint}"' "$installer"
grep -Fq -- 'fetch_artifact_text --url "${signature_key_url}"' "$installer"
for replaced in obsidian drawio discord slack; do
  ! grep -Fq "${replaced}-stable|" "$installer"
done
