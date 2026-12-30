# Shared by the ios/scripts/*.sh (sourced, not executed): paths and the bundle identifier.
#   HERE = <repo>/ios/scripts, PROJ = <repo>/ios (build/, vendor/, logs/ are written there, git-ignored),
#   REPO = the engine repository. Symlinks are resolved, so the scripts also work through a link to ios/.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PROJ="$(cd "$HERE/.." && pwd -P)"
REPO="$(cd "$PROJ/.." && pwd -P)"
TC="${KAM_TOOLCHAIN:-$HOME/kam-toolchain}"

# Value of a setting from ios/Local.xcconfig (your own team / bundle id, git-ignored); empty when not set
local_setting() {
  [ -f "$PROJ/Local.xcconfig" ] || return 0
  sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*([^[:space:]\/;]+).*/\1/p" "$PROJ/Local.xcconfig" | tail -1
}
BUNDLE_ID="${KAM_BUNDLE_ID:-$(local_setting KAM_BUNDLE_ID)}"
BUNDLE_ID="${BUNDLE_ID:-cz.kamremake.ios}"
