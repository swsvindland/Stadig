#!/bin/zsh
# Usage: Scripts/build.sh <command> [app]
#   lint           swift-format lint, strict (what CI runs)
#   format         swift-format every Swift file in place
#   test           swift test in every package (or name one: Scripts/build.sh test LiftEngine)
#   ios            Stadig Lift for iPhone/iPad with its widgets and Watch app
#   watch          Stadig Lift's Watch app and its complications (generic watchOS simulator)
#   macro          Stadig Macro for iPhone/iPad with its widgets
#   macro-watch    Stadig Macro's Watch app and its complications (generic watchOS simulator)
#   mac <app>      the app for the Mac, signed to run on this Mac (see mac_build below)
#   vision <app>   the app for Apple Vision Pro (generic visionOS simulator)
#   unit <app> [device]  an app's unit and integration tests (its default test plan); device is
#                  iphone (the default), ipad, vision or mac
#   ui <app> [device]    an app's UI tests, end to end (its UI test plan), on the same devices
#                  ONLY=AppUITests runs just that class of a unit or ui run (or
#                  ONLY=AppUITests/testName; separate several with commas)
#   android-doctor [build|phone]  check the Android toolchain and print the command for each piece missing
#   android-packages [Package...]  build the shared packages and their tests for Android (every ABI)
#   android-test [Package...]  run those packages' tests on an Android emulator (booted headless, left running),
#                  under two time zones, and check each count against the Mac's (ANDROID_TEST_ABI: arm64-v8a, x86_64)
#   android-build  build the Android modules with Gradle and run their tests and Android Lint (no device)
#   android-lint   Android Lint and the Kotlin formatter's check
#   android-connected [lift|macro|module...]  the device tests (:sharing, :alerts, :health, :swift and :lift:app are lift's, :macro:swift and
#                  :macro:app macro's; both by default, or the modules named) on this checkout's phone emulator, booted if needed and left running
#   android-gradle <task>...  any Gradle tasks in Android/, with the JDK and SDK the other android-* commands use
#                  (android-gradle :lift:app:signingReport; android-gradle ktlintFormat fixes Kotlin's formatting)
#   android-shot <name> [launch arg...]  a screenshot of an app's debug build on the phone emulator, into SHOT_DIR
#                  (APP=lift, the default, or macro; FONT_SCALE, NIGHT=yes|no, LOCALE and SCROLL set the conditions,
#                  SIZE=phone|side|side-small|fold|tablet|tablet-upright|chromebook the window, and WAIT=<seconds>, 3 by
#                  default, when the shot is taken;
#                  install first with android-gradle :lift:app:installDebug or :macro:app:installDebug)
#   android-catalogs [--remove]  put the packaged foods and the supplements' labels (645 MB) where Stadig Macro's debug build on the
#                  phone emulator finds them, without Google Play; --remove takes them off again
#   android-family  both apps' debug builds together on the phone emulator, which has neither afterwards: whether each reads
#                  the other's shared files, and nobody else does
#   android-start-times  how fast Stadig Lift's release build starts on the phone emulator, with and without Stadig Macro, how
#                  long it reads Stadig Macro for, and its memory (STARTS=<n> cold starts each, 10; both apps are gone afterwards)
#   android-size   build Stadig Lift's release bundles and print, per ABI, the phone and Wear download sizes and
#                  the Swift's share (bundletool; slow the first time, not in CI)
#   android-watch-check [<address>]  Stadig Lift's watch app on a real watch in ten minutes, and off it again: without an
#                  address it makes the app and says what to do on the day
#   android-bridge-test [args]  the Swift tests of the bridge the Android apps call (Android/bridge), on this Mac: a run
#                  for each app's core, or one run with the arguments given (--filter LiftCoreTests)
#   android-setup  link the Swift SDK for Android to the NDK, once the NDK is installed; safe to rerun
#                  (android-* commands are Scripts/android.sh's functions; its header lists them)
#   all            lint, every package's tests, and every Apple app build above (no android-* command)
#   simulator [device]   print this checkout's test simulator's UDID (creating it if needed):
#                  iphone (the default), ipad or vision
#   products [mac] print where this checkout's simulator (or Mac) builds land (the .app files)
#   prune          delete the simulators, DerivedData, logs and results of checkouts that are gone
#                  (worktrees since removed), and their Android emulators, AVDs and /tmp/system-android
#                  folders; DRY_RUN=1 lists them and deletes nothing
# <app> is lift or macro. Builds print only errors and warnings, into a DerivedData folder of
# this checkout's own (/tmp/system-dd-<checkout>; DERIVED_DATA overrides it). Simulator work runs on
# this checkout's own simulators ("Stadig Tests <checkout>", "Stadig iPad <checkout>" and "Stadig
# Vision <checkout>", created when missing), so sessions in other checkouts and worktrees never
# collide with them. SIMULATOR=<udid> uses another.
# STRICT=1 (as CI sets it) treats every warning as an error. SANITIZE=thread or address runs the
# package tests under that sanitizer. OPTIMIZED=1 compiles Debug as a release is, keeping DEBUG and
# @testable, for the benchmarks' numbers (docs/testing.md); it rebuilds, so run it after, not between.
set -u
cd "${0:A:h}/.."
WHAT=${1:-all}
# Short and stable per checkout, so two checkouts never share build products or a simulator.
CHECKOUT=$(print -r -- $PWD | shasum | cut -c1-6)
DD=${DERIVED_DATA:-/tmp/system-dd-$CHECKOUT}
STRICT=${STRICT:-0}
STATUS=0
PACKAGES=(Packages/*/Package.swift(:h:t))
SWIFT_SOURCES=(Apps Packages Scripts Android/bridge)

lint() {
  print "== swift-format lint"
  xcrun swift-format lint --strict --recursive --parallel $SWIFT_SOURCES || STATUS=1
}

format() {
  xcrun swift-format format --in-place --recursive --parallel $SWIFT_SOURCES || STATUS=1
}

run_tests() {
  local pkg flags=()
  (( STRICT )) && flags=(-Xswiftc -warnings-as-errors)
  [[ -n ${SANITIZE:-} ]] && flags+=(--sanitize=$SANITIZE)
  for pkg in ${@:-$PACKAGES}; do
    print "== $pkg"
    # pipefail keeps swift test's status through the filter, so a failing package fails the run.
    (cd Packages/$pkg && set -o pipefail && swift test $flags 2>&1 \
      | grep -E "error:|warning:|recorded an issue|Test run with|Executed .* tests") || STATUS=1
  done
}

# A simulator of our own: the newest "Pro" iPhone, the newest 13-inch iPad Pro or the Vision Pro, on
# the newest runtime that has one.
test_simulator() {
  if [[ -n ${SIMULATOR:-} ]]; then print $SIMULATOR; return; fi
  local device=${1:-iphone} name platform family pattern udid runtime type
  case $device in
    iphone) name="Stadig Tests $CHECKOUT" platform=iOS family=iPhone pattern='Pro$' ;;
    ipad) name="Stadig iPad $CHECKOUT" platform=iOS family=iPad pattern='^iPad Pro 13-inch' ;;
    vision) name="Stadig Vision $CHECKOUT" platform=xrOS family='Apple Vision' pattern='Vision Pro' ;;
    *) print -u2 "Unknown device '$device': choose iphone, ipad or vision"; exit 2 ;;
  esac
  udid=$(xcrun simctl list devices available -j | jq -r --arg n $name '[.devices[][] | select(.name == $n)][0].udid // empty')
  if [[ -z $udid ]]; then
    read -r runtime type < <(xcrun simctl list runtimes available -j | jq -r --arg p $platform --arg f $family --arg r $pattern '
      [.runtimes[] | select(.platform == $p) | {id: .identifier, types: [.supportedDeviceTypes[] | select(.productFamily == $f)]}]
      | reverse | map(select(any(.types[]; .name | test($r)))) | first
      | "\(.id) \([.types[] | select(.name | test($r))][0].identifier)"')
    udid=$(xcrun simctl create $name $type $runtime)
  fi
  print $udid
}

xcode() {
  local action=$1 project=$2 scheme=$3 dest=$4 log=$DD-$3-$1.log failed=0
  shift 4
  # Simulator builds sign to run locally, which needs no account, and hosted tests need the signature.
  local flags=()
  (( STRICT )) && flags+=(SWIFT_TREAT_WARNINGS_AS_ERRORS=YES GCC_TREAT_WARNINGS_AS_ERRORS=YES)
  (( ${OPTIMIZED:-0} )) && flags+=(SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=wholemodule)
  print "== $scheme $action $*"
  mkdir -p $DD-results
  xcodebuild $action -project $project -scheme $scheme -destination $dest -derivedDataPath $DD \
    -resultBundlePath $DD-results/$scheme-$action-$(date +%s).xcresult "$@" $flags > $log 2>&1 || failed=1
  grep -E "^/.*(error|warning):" $log | sort -u
  grep -E "Test run with|Executed [0-9]+ tests|\*\* (BUILD|TEST)" $log
  if (( failed )); then
    STATUS=1
    print "   full log: $log"
  fi
}

# The project and scheme of an app; exits the script for an unknown one.
APP_PROJECT= APP_SCHEME=
use_app() {
  case ${1:-} in
    lift) APP_PROJECT=Apps/LiftTrack/LiftTrack.xcodeproj APP_SCHEME=LiftTrack ;;
    macro) APP_PROJECT=Apps/MacroTrack/MacroTrack.xcodeproj APP_SCHEME=MacroTrack ;;
    *) print -u2 "Unknown app '${1:-}': choose lift or macro"; exit 2 ;;
  esac
}

# The Mac build signs to run on this Mac alone (ad hoc), which needs no developer account, so it keeps
# only the entitlements that need no provisioning profile: the sandbox and its file, network and
# microphone access. iCloud, push and the App Group need the team's profile: without them the app keeps
# its data on this Mac (Settings says "This device only") and shares through a folder of its own.
# Archives and Xcode's own Mac builds sign with the team and the full entitlements.
MAC_SIGNING=()
mac_signing() {
  local app=$1 local_entitlements=$DD-$1-local-macOS.entitlements key
  cp Apps/$app/Config/$app-macOS.entitlements $local_entitlements
  for key in com.apple.developer.aps-environment com.apple.developer.icloud-container-identifiers \
    com.apple.developer.icloud-services com.apple.security.application-groups; do
    # Escaped dots: plutil reads a bare dot as a key path.
    plutil -remove ${key//./\\.} $local_entitlements > /dev/null 2>&1
  done
  MAC_SIGNING=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER=
    CODE_SIGN_ENTITLEMENTS=$local_entitlements)
}

# Where an app's tests run: a simulator of this checkout's, or this Mac.
destination() {
  case ${1:-iphone} in
    mac) print 'platform=macOS,arch=arm64' ;;
    *) print "id=$(test_simulator $1)" ;;
  esac
}

app_tests() {
  local kind=$1 device=${3:-iphone}
  use_app ${2:-}
  local plan=$APP_SCHEME target=${APP_SCHEME}Tests name only=()
  [[ $kind == ui ]] && plan=${APP_SCHEME}UI target=${APP_SCHEME}UITests
  for name in ${(s:,:)${ONLY:-}}; do only+=(-only-testing:$target/$name); done
  MAC_SIGNING=()
  [[ $device == mac ]] && mac_signing ${APP_PROJECT:h:t}
  xcode test $APP_PROJECT $APP_SCHEME "$(destination $device)" -testPlan $plan $MAC_SIGNING $only
  # xcodebuild calls a filter that matches nothing a success, which would read as the tests having passed.
  if [[ -n ${ONLY:-} ]] && ! grep -qE "(Executed|Test run with) [1-9][0-9]* test" $DD-$APP_SCHEME-test.log; then
    print -u2 "ONLY=$ONLY matched no tests in $target"
    STATUS=1
  fi
}

build_app() {
  use_app $1
  xcode build $APP_PROJECT $APP_SCHEME "id=$(test_simulator)"
}

build_mac() {
  use_app ${1:-}
  mac_signing ${APP_PROJECT:h:t}
  xcode build $APP_PROJECT $APP_SCHEME 'platform=macOS,arch=arm64' $MAC_SIGNING
}

build_vision() {
  use_app ${1:-}
  xcode build $APP_PROJECT $APP_SCHEME 'generic/platform=visionOS Simulator'
}

build_watch() {
  xcode build Apps/LiftTrack/LiftTrack.xcodeproj LiftTrackWatch 'generic/platform=watchOS Simulator'
}

build_macro_watch() {
  xcode build Apps/MacroTrack/MacroTrack.xcodeproj MacroTrackWatch 'generic/platform=watchOS Simulator'
}

# Removing a worktree leaves its simulators (this script's and store-screenshots.sh's, all named
# "Stadig … <checkout>") and its /tmp/system-dd-<checkout> folders behind, a few gigabytes each, and
# its Android work leaves emulators, AVDs and /tmp/system-android-<checkout> (Scripts/android.sh's
# android_prune deletes those: it knows where the SDK and its tools are). Only this repository's
# worktrees count as checkouts, the main one included: a clone elsewhere on this Mac would lose its
# simulators and builds, which come back the next time it runs.
prune() {
  local dry=${DRY_RUN:-0} live=() found=0 dir devices line udid state name file match
  print "== prune$( (( dry )) && print ' (dry run: nothing is deleted)')"
  for dir in ${(f)"$(git worktree list --porcelain | sed -n 's/^worktree //p')"}; do
    # Hashed as CHECKOUT is, from the path cd leaves: :A resolves a symlink such as /tmp.
    [[ -d $dir ]] && live+=($(print -r -- ${dir:A} | shasum | cut -c1-6))
  done
  # This checkout missing from the list means git failed or the hashes don't match CHECKOUT's, and
  # going on would delete every checkout's simulators, this one's too.
  if (( ! ${live[(Ie)$CHECKOUT]} )); then
    print -u2 "   this checkout ($CHECKOUT) isn't among git's worktrees: deleting nothing"
    STATUS=1
    return
  fi
  devices=$(xcrun simctl list devices -j) || STATUS=1
  # Read whole before deleting any, so nothing in the loop can take the list's input.
  for line in ${(f)"$(print -r -- $devices | jq -r '.devices[][]?
      | select(.name | test("^Stadig .+ [0-9a-f]{6}$")) | [.udid, .state, .name] | @tsv')"}; do
    IFS=$'\t' read -r udid state name <<< $line
    (( ${live[(Ie)${name[-6,-1]}]} )) && continue
    print "   simulator $name ($udid)"
    found=1
    (( dry )) && continue
    [[ $state == Booted ]] && xcrun simctl shutdown $udid
    xcrun simctl delete $udid || STATUS=1
  done
  for file in /tmp/system-dd-*(N); do
    [[ ${file:t} =~ '^system-dd-([0-9a-f]{6})(-|$)' ]] || continue
    (( ${live[(Ie)$match[1]]} )) && continue
    print "   $file"
    found=1
    (( dry )) || rm -rf $file || STATUS=1
  done
  local android
  android=$(Scripts/android.sh android_prune $live) || STATUS=1
  [[ -n $android ]] && { print -r -- $android; found=1 }
  (( found )) || print "   nothing left behind"
}

case $WHAT in
  lint) lint ;;
  format) format ;;
  test) shift; run_tests $@ ;;
  ios) build_app lift ;;
  watch) build_watch ;;
  macro) build_app macro ;;
  macro-watch) build_macro_watch ;;
  mac) build_mac ${2:-} ;;
  vision) build_vision ${2:-} ;;
  unit|ui) app_tests $WHAT ${2:-} ${3:-} ;;
  all)
    lint; run_tests
    build_app lift; build_watch; build_app macro; build_macro_watch
    for app in lift macro; do build_mac $app; build_vision $app; done
    ;;
  simulator) test_simulator ${2:-} ;;
  products) [[ ${2:-} == mac ]] && print $DD/Build/Products/Debug || print $DD/Build/Products/Debug-iphonesimulator ;;
  prune) prune ;;
  android-*) shift; exec Scripts/android.sh android_${${WHAT#android-}//-/_} $@ ;;
  *) print -u2 "Unknown command '$WHAT' (see the top of Scripts/build.sh)"; exit 2 ;;
esac
exit $STATUS
