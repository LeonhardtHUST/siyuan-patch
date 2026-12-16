#!/usr/bin/env bash
# Run headless tests in a fresh upstream checkout, without building an image.
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# Update both values when rebasing the patch stack to a new upstream release.
upstream_tag=v3.9.0
upstream_commit=b490d02338e40b2e3b48f92120b0db8f63d99c82

# Leave the checkout available for debugging. On Actions it lives under the
# ephemeral runner's temp directory, not in the repository checkout.
scratch=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/siyuan-patch-tests.XXXXXX")
upstream="$scratch/siyuan"
git -c advice.detachedHead=false clone --depth=1 --branch "$upstream_tag" \
  https://github.com/siyuan-note/siyuan.git "$upstream"
actual_commit=$(git -C "$upstream" rev-parse HEAD)
if [[ "$actual_commit" != "$upstream_commit" ]]; then
  printf 'Unexpected upstream commit for %s: expected %s, got %s\n' \
    "$upstream_tag" "$upstream_commit" "$actual_commit" >&2
  exit 1
fi

# Keep this order identical to release-docker and watch-upstream.
patches=(disable-update default-config mock-vip-user docker-build
  math-renderer-registry content-prefetch startup-slow-loading expand-in-place focus-controls)
for name in "${patches[@]}"; do
  printf 'Applying %s.patch\n' "$name"
  git -C "$upstream" apply "$repo_root/patches/siyuan/$name.patch"
done

cd "$upstream/app"
package_manager=$(node -p 'require("./package.json").packageManager')
if [[ ! "$package_manager" =~ ^pnpm@[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  printf 'Expected an exact pnpm version in upstream package.json, got %s\n' "$package_manager" >&2
  exit 1
fi
# These tests need neither Electron nor dependency install hooks. Use the
# upstream pnpm version and lockfile rather than the runner's default pnpm.
npm exec --yes --package="$package_manager" -- pnpm install --frozen-lockfile --ignore-scripts
node --import tsx --experimental-test-module-mocks --test \
  tests/pdfExportMathAttrs.test.js \
  src/protyle/scroll/contentPrefetch.test.ts \
  src/protyle/scroll/indexRequest.test.ts \
  src/boot/startupError.test.ts \
  src/protyle/wysiwyg/embedFocus.test.ts \
  src/editor/outlineNavigation.test.ts \
  src/util/referenceFold.test.ts \
  src/protyle/util/focusFold.test.ts \
  src/menus/zoomOut.test.ts \
  src/menus/navigationFocus.test.ts \
  src/boot/globalEvent/readonlyKeydown.test.ts \
  src/protyle/util/focusBar.test.ts \
  src/protyle/util/focusEscape.test.ts
