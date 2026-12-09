#!/bin/bash
# Builds Aulas and installs it, with its widgets, in ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

team="${DEVELOPMENT_TEAM:-}"
if [ -z "$team" ]; then
  # The team ID is the certificate's organizational unit.
  team=$(security find-certificate -c "Apple Development" -p 2>/dev/null |
    openssl x509 -noout -subject -nameopt multiline 2>/dev/null |
    sed -n 's/^ *organizationalUnitName *= *//p' || true)
fi
if [ -z "$team" ]; then
  echo "No Apple Development certificate found." >&2
  echo "Add your Apple ID in Xcode > Settings > Accounts, then create one under Manage Certificates." >&2
  exit 1
fi

build=$(mktemp -d)
built="$build/Build/Products/Release/Aulas.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# Forget the build copy, or macOS may list the widgets twice.
trap '"$lsregister" -u "$built" >/dev/null 2>&1 || true; rm -rf "$build"' EXIT

echo "Building…"
# A new build number makes macOS reload the widget list.
xcodebuild -project Aulas.xcodeproj -scheme Aulas -configuration Release -quiet \
  -destination 'platform=macOS' -derivedDataPath "$build" \
  DEVELOPMENT_TEAM="$team" CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M)" build

osascript -e 'quit app id "dev.aulas.Aulas"' >/dev/null 2>&1 || true
sleep 1
mkdir -p ~/Applications
rm -rf ~/Applications/Aulas.app
ditto "$built" ~/Applications/Aulas.app
"$lsregister" -f ~/Applications/Aulas.app
open ~/Applications/Aulas.app
echo "Installed in ~/Applications/Aulas.app"
