#!/bin/bash
# dmg.sh – creates dist/KaM-Remake-<rev>-arm64.dmg with "KaM Remake.app" for another Mac.
#
# Usage:  scripts/dmg.sh            (build + bundle + dmg)
#         scripts/dmg.sh nobuild    (only packs the existing dist/KaM Remake.app)
#
# No Apple Developer account: the app is ad-hoc signed only. On the other Mac Gatekeeper will block the
# first start – see "Read me first.txt" inside the dmg. The dmg contains NO game data.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/KaM Remake.app"

if [ "${1:-}" = "nobuild" ]; then
  [ -d "$APP" ] || { echo "ERROR: $APP not found – run scripts/bundle.sh"; exit 1; }
else
  "$ROOT/scripts/bundle.sh"
fi

REV="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
DMG="$ROOT/dist/KaM-Remake-r$REV-arm64.dmg"
STAGE="$(mktemp -d)/KaM Remake"
mkdir -p "$STAGE"

ditto "$APP" "$STAGE/KaM Remake.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<'EOF'
KaM Remake pro macOS (Apple Silicon, macOS 27)
==============================================

1) Přetáhni "KaM Remake.app" do složky Applications.

2) Aplikace není podepsaná Apple Developer účtem, macOS ji při prvním spuštění zablokuje.
   Odblokování (jednou):
     a) Spusť aplikaci, objeví se hláška, dej "Hotovo".
     b) Nastavení systému → Soukromí a zabezpečení → dole "KaM Remake byla zablokována" → "Přesto otevřít".
   Nebo v Terminálu:
     xattr -dr com.apple.quarantine "/Applications/KaM Remake.app"

3) Herní data nejsou součástí aplikace. Zkopíruj si složku "KaM Remake" s daty
   (data, Campaigns, Maps, MapsMP, Music, ...) z prvního Macu (AirDrop / USB / síť),
   kamkoliv kde můžeš zapisovat (např. ~/Games/KaM Remake). Při prvním spuštění ji vyber v okně.

4) Multiplayer po LAN: oba Macy na stejné Wi-Fi. Při prvním otevření Multiplayeru macOS
   požádá o přístup k místní síti – povol. Pokud je zapnutý firewall, povol příchozí spojení.
   Jeden hráč dá "Vytvořit server" (Create server), druhý ho uvidí v seznamu LAN serverů.
EOF

rm -f "$DMG"
hdiutil create -quiet -volname "KaM Remake" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
rm -rf "$(dirname "$STAGE")"
codesign --force --sign - "$DMG"
hdiutil verify -quiet "$DMG" && echo "== dmg verify OK"
ls -lh "$DMG"
echo "== Done: $DMG"
