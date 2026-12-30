#!/bin/bash
# Runs FPC 3.2.4 for iOS with the units of one variant (no fpc.cfg, everything explicit).
#   scripts/fpc-ios.sh device|sim <fpc options...>
# Adds: -n -Tios -Paarch64 -WP<min> -FD<assembler wrapper> -XR<sdk> and -Fu for the RTL, the packages the engine
# uses (Android list + univint for LazFileUtils on Darwin + pasjpeg for screenshots; not all packages: e.g. fv has its own 'Dialogs' unit that would hide the
# LCL shim) and LazUtils. Override the package list with KAM_FPC_PACKAGES="pkg1 pkg2 ...".
set -euo pipefail
TC="${KAM_TOOLCHAIN:-$HOME/kam-toolchain}"
V="${1:?usage: fpc-ios.sh device|sim <options>}"; shift
case "$V" in device) SDK="$TC/ios/sdk/iPhoneOS.sdk" ;; sim) SDK="$TC/ios/sdk/iPhoneSimulator.sdk" ;; *) echo "variant must be device or sim"; exit 1 ;; esac
PP="$TC/fpc/bin/ppca64"
U="$TC/ios/$V/lib/fpc/$("$PP" -iV)/units/aarch64-ios"
[ -d "$U/rtl" ] || { echo "iOS units for '$V' missing: run scripts/setup-ios-toolchain.sh $V"; exit 1; }
FU=(-Fu"$U/rtl")
PKGS="${KAM_FPC_PACKAGES:-rtl-objpas rtl-generics rtl-extra fcl-image fcl-base fcl-json fcl-xml fcl-process paszlib hash regexpr fcl-net rtl-unicode pthreads fcl-registry univint pasjpeg}"
for p in $PKGS; do FU+=(-Fu"$U/$p"); done
[ -d "$TC/ios/$V/lazutils" ] && FU+=(-Fu"$TC/ios/$V/lazutils")
exec "$PP" -n -Tios -Paarch64 -WP"${KAM_IOS_MIN:-26.0}" -FD"$TC/ios/bin-$V" -XR"$SDK" "${FU[@]}" "$@"
