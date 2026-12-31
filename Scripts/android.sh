#!/bin/zsh
# Usage: Scripts/android.sh <function> [args]   (Scripts/build.sh android-* calls it)
#   android_doctor [build|phone]  check the Android toolchain and print the command for each piece missing
#                         (build: only what building needs; phone: and the emulator and the phone's image)
#   android_swift         print the path of the Swift 6.4.3 toolchain's swift
#   android_triple <abi>  print the Swift triple for an ABI (arm64-v8a, x86_64 or armeabi-v7a)
#   android_packages [Package...]  build the shared packages and their tests for every ABI's triple
#   android_setup         link the Swift SDK for Android to the NDK (the one function that changes the SDK)
#   android_serial phone|wear   print this checkout's emulator serial, booting it (headless) if needed; it stays
#                         running for the next call: stop it with `adb -s <serial> emu kill`
#                         (ANDROID_AVD_LEVEL=min: the phone at API 31, its own AVD and port)
#   android_test [Package...]    run the packages' tests on that emulator under two time zones, and check
#                         the count against the Mac's (ANDROID_TEST_ABI picks the ABI: arm64-v8a, or x86_64 on CI)
#   android_build         build the Android app modules with Gradle and run their JVM tests: the allowed-groups
#                         check, a debug build, build-logic's tests, the modules' unit tests and Android Lint
#   android_lint          Android Lint and the Kotlin formatter's check (the formatter's fix: android_gradle ktlintFormat)
#   android_gradle <task>...  any Gradle tasks, with the JDK and SDK found here (gradle_run, its other name, too):
#                         android_gradle :lift:app:signingReport, or ktlintFormat
#   android_connected [lift|macro|module...]  boot this checkout's phone emulator and run each module's device tests; fails a run that ran none
#                         (default :sharing :alerts :health :swift :macro:swift :lift:app :macro:app) with Gradle's connectedDebugAndroidTest on it
#   android_connected_counts [module...]  the device tests each module's last connected run ran, and each that failed by its name
#                         with the first line of why and the line it stopped at; fails when one failed, or a module ran none
#   android_shot <name> [launch arg...]  launch an app's debug build (APP=lift, the default, or macro) on the phone
#                         emulator with the arguments (and -inMemoryStore) and save a screenshot as $SHOT_DIR/<name>.png;
#                         FONT_SCALE, NIGHT=yes|no, LOCALE (a language tag) and SCROLL (swipes up before the shot) set the
#                         conditions, and what they changed is put back after; WAIT=<seconds> (3) is how long the app gets
#                         to show its page
#   android_catalogs [--remove]  put the packaged foods and the supplements' labels where Stadig Macro's debug build looks, on that
#                         emulator: 645 MB, from Apps/MacroTrack/Catalogs of this checkout or the main one, checked against
#                         catalog-manifest.json (or CATALOGS=<folder>, with a manifest of its own). --remove takes them off again
#   android_family [gradle-arg...]  both apps' debug builds together on that emulator: whether they read each other's shared files,
#                         and nobody else does. Both are removed from it before and after
#   android_start_times [gradle-arg...]  Stadig Lift's release build on that emulator: how long a cold start takes, with and without
#                         Stadig Macro, how long it reads Stadig Macro for, and its memory. Both are removed from it before and after
#   android_size          build Stadig Lift's release bundles (phone and Wear) and print, per ABI, what one device
#                         downloads and the Swift's share of it (bundletool, from Google's GitHub release, pinned)
#   android_watch_check [<address>]  Stadig Lift's watch app on a real watch, start to finish (Scripts/watch-check.sh, which says how)
#   android_bridge_test [args]  the bridge's Swift tests (Android/bridge) on this machine, a run for each app's core;
#                         with args, one run with them given to swift test
#   android_bridge_build LiftCore|MacroCore <abi> debug|release|optimized <jni-folder> [<java-folder>]  one app's core for
#                         Android, and what an app packs with it (the :swift and :macro:swift Gradle modules call this;
#                         with OPTIMIZED=1 a debug build asks for `optimized`, to measure with)
#   android_swiftkit_sources <folder>  swiftkit-core's Java sources from the pinned swift-java (for :swiftkit-core)
#   android_sqlite_update  download the pinned SQLite amalgamation (android-versions.env), check its size and SHA3-256,
#                         and put its sqlite3.c and sqlite3.h into SystemRecords' CSQLite target, printing their SHA-256
#   android_sqlite_check  compare those two files, as they are in this checkout, with the SHA-256 in android-versions.env,
#                         and fail on any other file beside them
#   android_prune <live checkout id>...  delete gone checkouts' emulators, AVDs and /tmp folders (Scripts/build.sh
#                         prune calls it; DRY_RUN=1 lists them)
# Runs one function, so Gradle and shells can call it. Every pinned version, URL and checksum is in
# android-versions.env. The Swift 6.4.3 toolchain is used by its path and never made the default
# `swift`: Apple builds stay on Xcode's, and a second toolchain in PATH would change them silently.
# SWIFT_ANDROID_TOOLCHAIN (a toolchain folder or its swift), ANDROID_HOME, ANDROID_NDK_HOME and
# JAVA_HOME override where each piece is looked for. On Linux the toolchain is the swift on PATH.
set -u
HERE=${0:A:h}
cd $HERE/..
source $HERE/android-versions.env

OS=$(uname -s)
TOOLCHAIN_DIR=$HOME/Library/Developer/Toolchains/swift-$SWIFT_ANDROID_VERSION-RELEASE.xctoolchain
# The SDK: the variables Android's own tools read, then Android Studio's default folder, then the one
# the Homebrew cask android-commandlinetools fills.
ANDROID_HOME=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
if [[ -z $ANDROID_HOME ]]; then
  for ANDROID_HOME in $HOME/Library/Android/sdk $HOME/Android/Sdk /opt/homebrew/share/android-commandlinetools; do
    [[ -d $ANDROID_HOME ]] && break
  done
fi

android_swift() {
  local given=${SWIFT_ANDROID_TOOLCHAIN:-}
  if [[ -n $given ]]; then
    [[ -d $given ]] && print $given/usr/bin/swift || print $given
  elif [[ $OS == Linux ]]; then
    command -v swift
  else
    print $TOOLCHAIN_DIR/usr/bin/swift
  fi
}

android_triple() {
  case ${1:-} in
    arm64-v8a) print aarch64-unknown-linux-android$ANDROID_MIN_API ;;
    x86_64) print x86_64-unknown-linux-android$ANDROID_MIN_API ;;
    armeabi-v7a) print armv7-unknown-linux-android$ANDROID_MIN_API ;;
    *) print -u2 "Unknown ABI '${1:-}': choose one of $ANDROID_ABIS"; return 2 ;;
  esac
}

# The screens a shot or a test puts the phone emulator on with `wm size` and `wm density`, in pixels and dpi. The AVD this
# checkout makes is a 320 by 640 dp rectangle, smaller than any phone people carry, so a shot of "the phone" says SIZE=phone.
# That one and the fold are the Pixel 9's and the Pixel 9 Pro Fold's inner screen, read once from the device definitions
# Android Studio's sdklib.jar carries (com/android/sdklib/devices/nexus.xml; `avdmanager list device -c` names them pixel_9
# and pixel_9_pro_fold): x-dimension by y-dimension, and pixel-density (420dpi, 390dpi). Nothing else in the repo says them.
# What comes out is not always what is asked: Android's WindowManager holds a forced size to three times the display's longer
# side, each axis on its own, and this AVD's screen is 320 by 640 px (config.ini), so 1920 px is the most either side gets.
# The Pixel 9's 1080x2424 comes out 1080x1920, a 411 by 731 dp screen (the Pixel 9's own is 411 by 923, so this is the
# shorter, harder case for height); the fold's 2076x2152 comes out 1920x1920, 788 by 788 dp.
# The rest are made to come out as they are, each in the density that gives it its size in dp: a phone on its side 914 by 411,
# the smallest one 640 by 360, a tablet 1280 by 800 and the same upright, and a Chromebook's window 1600 by 900.
PHONE_SIZE=1080x2424
PHONE_DENSITY=420
FOLDABLE_SIZE=2076x2152
FOLDABLE_DENSITY=390
SIDE_SIZE=1920x864
SIDE_DENSITY=336
SIDE_SMALL_SIZE=1280x720
SIDE_SMALL_DENSITY=320
TABLET_SIZE=1920x1200
TABLET_UPRIGHT_SIZE=1200x1920
TABLET_DENSITY=240
CHROMEBOOK_SIZE=1920x1080
CHROMEBOOK_DENSITY=192

# This checkout's id, as Scripts/build.sh computes CHECKOUT.
checkout_id() { print -r -- $PWD | shasum | cut -c1-6 }

# The ABI the emulator and the tests run on. arm64-v8a is this Mac's own; CI on Linux says x86_64.
test_abi() { print ${ANDROID_TEST_ABI:-arm64-v8a} }

# The emulator image for a role at the test ABI. The pinned ids are arm64-v8a; x86_64 is the same id
# with the ABI swapped (installed on the CI runner, not here). ANDROID_AVD_LEVEL=min asks for the phone image
# at the app's minimum API level (AVD_IMAGE_MIN) instead of the current one, to prove nothing needs a newer one.
# At x86_64 the current phone image is AVD_IMAGE_X86_CURRENT (the env file says why).
avd_image() {
  local image=$AVD_IMAGE
  [[ $(test_abi) == x86_64 && -n ${AVD_IMAGE_X86_CURRENT:-} ]] && image=$AVD_IMAGE_X86_CURRENT
  [[ ${ANDROID_AVD_LEVEL:-current} == min ]] && image=$AVD_IMAGE_MIN
  [[ ${1:-phone} == wear ]] && image=$WEAR_AVD_IMAGE
  print ${image/arm64-v8a/$(test_abi)}
}

# The libraries every Android phone has, so a NEEDED entry with one of these names needs no copy: Bionic (libc,
# libm, libdl), the log, libandroid and zlib. The current binaries (the four packages' tests, the probe and
# the bridge) need only these.
SYSTEM_LIBRARIES=(libc.so libm.so libdl.so liblog.so libandroid.so libz.so)

# Prints "<console port>" for a role. Each checkout gets an even port from 5560 to 5680 picked by its
# id (61 slots), so worktrees running side by side rarely meet; wear sits one port above the phone's
# pair (console + adb port), so a checkout's two emulators don't share one, and the minimum-level phone sits
# two above that, so it can run beside the current one. A busy port that isn't this checkout's own emulator
# fails loudly in android_serial.
emulator_port() {
  local port=$(( 5560 + 2 * (16#$(checkout_id) % 61) ))
  [[ ${1:-phone} == wear ]] && port=$(( port + 2 ))
  # +4 can pass the emulator's ceiling (5682) for a high slot, so it wraps back into the even range
  # 5554-5682 (65 ports, a span of 130): the wrapped port is 4 from this checkout's phone port and 2 from
  # its wear port, never equal to either.
  [[ ${1:-phone} == phone && ${ANDROID_AVD_LEVEL:-current} == min ]] && port=$(( 5554 + (port + 4 - 5554) % 130 ))
  print $port
}

# Sets one line of an AVD's config.ini, whether it had it or not. The emulator reads it as it starts cold, as ours always do: none saves a
# snapshot (-no-snapshot-save). Arguments: the AVD's name, the key, the value.
avd_set() {
  local config=$ANDROID_AVD_HOME/$1.avd/config.ini
  { grep -v "^${2//./\\.} *=" $config; print -r -- "$2=$3"; } >$config.new && mv $config.new $config
}

# Prints this checkout's emulator serial for phone or wear, creating its AVD and booting it headless in
# the background if needed, and returns once sys.boot_completed is 1. The emulator is left running for
# the next call to reuse: stop it with `adb -s <serial> emu kill`. Every adb call names the serial.
# Everything but the serial goes to stderr, so $(android_serial phone) is safe.
android_serial() {
  local role=${1:-phone}
  [[ $role == phone || $role == wear ]] || { print -u2 "Usage: android_serial phone|wear"; return 2 }
  local ck=$(checkout_id) image=$(avd_image $role) port=$(emulator_port $role)
  local name=Stadig_Android_$ck  # avdmanager takes no spaces
  [[ $role == phone && ${ANDROID_AVD_LEVEL:-current} == min ]] && name=Stadig_AndroidMin_$ck
  [[ $role == wear ]] && name=Stadig_Wear_$ck
  # The watch gets a round Wear device profile: without one the AVD is a 320x640 rectangle.
  local device=""
  [[ $role == wear ]] && device=wearos_large_round
  local serial=emulator-$port adb=$ANDROID_HOME/platform-tools/adb
  local log=/tmp/system-android-$ck/emulator-$role.log
  [[ -d $ANDROID_HOME/${image//;//} ]] || { print -u2 "The emulator image $image isn't installed (Scripts/build.sh android-doctor says how)"; return 1 }
  [[ -n ${JAVA_HOME:-} ]] || { print -u2 "No JDK for avdmanager (Scripts/build.sh android-doctor says how)"; return 1 }
  mkdir -p ${log:h}
  $adb start-server >&2 || return 1

  local state=$($adb -s $serial get-state 2>/dev/null)
  if [[ $state != device ]]; then
    # An AVD from another image (say the ABI changed), or a watch's made without its round profile, is recreated,
    # never reused.
    if $ANDROID_HOME/emulator/emulator -list-avds | grep -qx -- $name; then
      local config=$ANDROID_AVD_HOME/$name.avd/config.ini
      grep -q "^image.sysdir.1 *= *${image//;//}/" $config 2>/dev/null \
        && { [[ -z $device ]] || grep -q "^hw.device.name *= *$device\$" $config 2>/dev/null; } \
        || $ANDROID_HOME/cmdline-tools/latest/bin/avdmanager delete avd -n $name >&2
    fi
    if ! $ANDROID_HOME/emulator/emulator -list-avds | grep -qx -- $name; then
      print -u2 "== creating AVD $name ($image)"
      print no | $ANDROID_HOME/cmdline-tools/latest/bin/avdmanager create avd -n $name -k $image ${device:+-d} ${device:+$device} >&2 || return 1
      # ANDROID_AVD_RAM (megabytes) overrides the image's default RAM: on CI the x86_64 Android 17 image's init
      # was killed by the guest's own out-of-memory killer at boot, and the emulator rebooted in a loop.
      [[ -z ${ANDROID_AVD_RAM:-} ]] || avd_set $name hw.ramSize $ANDROID_AVD_RAM
      $ANDROID_HOME/emulator/emulator -list-avds | grep -qx -- $name \
        || { print -u2 "avdmanager made no AVD $name in $ANDROID_AVD_HOME:"; ls -la $ANDROID_AVD_HOME >&2; return 1 }
    fi
    if $adb -s $serial get-state >/dev/null 2>&1; then :; else
      # avdmanager gives an AVD with no device keys of its own for Back and Home, and Android then draws no navigation bar. Every phone people
      # carry has one, and what's at the foot of a page has to keep clear of it. An AVD that was made before this gets it too.
      [[ $role != phone ]] || avd_set $name hw.mainKeys no
      print -u2 "== booting $name on $serial (log: $log)"
      # On Linux CI there's no GPU: software rendering (swiftshader; swangle and guest rendering crash-looped
      # SurfaceFlinger on API 37's image too, see AVD_IMAGE_X86_CURRENT). -show-kernel puts the guest kernel's log in
      # the emulator's log, which CI keeps when a boot fails: it is what showed init killed for memory and the
      # emulator rebooting in a loop, and SurfaceFlinger's crashes. A CI runner's AVD is new each
      # run, so it has no snapshot to read, and -no-snapshot-save keeps it from writing one. The Mac's emulator uses
      # the host GPU.
      local -a flags=(-no-window -no-audio -no-snapshot-save -no-boot-anim)
      [[ $OS == Linux ]] && flags+=(-gpu swiftshader_indirect -show-kernel)
      # A new emulator boots in this zone (CI uses a daylight-saving one); a running emulator keeps its own.
      [[ -n ${ANDROID_EMULATOR_TIMEZONE:-} ]] && flags+=(-timezone $ANDROID_EMULATOR_TIMEZONE)
      # In a session of its own: Ctrl-C goes to all of the terminal's group, and the emulator would shut down with the command that booted it.
      nohup python3 -c 'import os, sys; os.setsid(); os.execv(sys.argv[1], sys.argv[1:])' \
        $ANDROID_HOME/emulator/emulator -avd $name -port $port $flags >$log 2>&1 </dev/null &!
    fi
  fi

  # A different AVD already on this port means another checkout hashed next to this one.
  local running=""
  local tries=0
  while (( tries++ < 60 )) && [[ -z $running ]]; do
    running=$($adb -s $serial emu avd name 2>/dev/null | head -1 | tr -d '\r')
    [[ -n $running ]] || sleep 2
  done
  if [[ -z $running ]]; then
    print -u2 "$serial is not answering (see $log)"
    tail -40 $log >&2
    return 1
  elif [[ $running != $name ]]; then
    print -u2 "$serial is running '$running', not '$name'"
    return 1
  fi
  # Bounded, so a hung boot fails the run with the emulator's own words instead of waiting for the job's
  # timeout (wait-for-device has none). A cold x86_64 boot on CI takes a few minutes.
  local limit=${ANDROID_BOOT_TIMEOUT:-600}
  tries=0
  until [[ $($adb -s $serial shell getprop sys.boot_completed 2>/dev/null | tr -d '\r') == 1 ]]; do
    (( tries++ * 2 < limit )) || {
      print -u2 "$name didn't finish booting in $limit seconds. adb says:"
      $adb devices -l >&2
      print -u2 "get-state: $($adb -s $serial get-state 2>&1)  boot_completed: '$($adb -s $serial shell getprop sys.boot_completed 2>&1)'"
      print -u2 "the end of $log:"
      tail -40 $log >&2
      return 1
    }
    sleep 2
  done
  # An emulator that was already running may be of another ABI than the tests are built for (an arm64 one left
  # from a local run, say): the runners would fail to load with "exec format error", far from the cause.
  local abi=$($adb -s $serial shell getprop ro.product.cpu.abi 2>/dev/null | tr -d '\r')
  if [[ $abi != $(test_abi) ]]; then
    print -u2 "$serial ($name) runs $abi, but ANDROID_TEST_ABI is $(test_abi): stop it with $adb -s $serial emu kill, or set ANDROID_TEST_ABI=$abi"
    return 1
  fi
  # What CI's log shows for the minimum level: the API the tests really ran on. And which navigation bar was at the pages' foot, since an
  # image comes with its own: 48 dp of three buttons (mode 0) or 24 dp to swipe from (2).
  print -u2 "== $name: API $($adb -s $serial shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r')," \
    "navigation mode $($adb -s $serial shell settings get secure navigation_mode 2>/dev/null | tr -d '\r')"
  print $serial
}

# Builds one package, and its tests, for one ABI's triple with the Swift SDK for Android. Each package
# and triple gets its own scratch folder, so the Mac's .build is never touched. No --static-swift-stdlib
# (the Swift Android guide's flag for executables): the SDK ships the Testing module only for the
# shared stdlib, so --build-tests can't import it with the static one.
swift_package_build() {
  local pkg=$1 abi=$2 swift_bin=$(android_swift) triple
  triple=$(android_triple $abi) || return 2
  [[ -x $swift_bin ]] || { print -u2 "No Swift $SWIFT_ANDROID_VERSION toolchain (Scripts/build.sh android-doctor says how)"; return 1 }
  print "== $pkg ($triple)"
  $swift_bin build --package-path Packages/$pkg --scratch-path /tmp/system-android-$(checkout_id)/$pkg/$triple \
    --swift-sdk $SWIFT_ANDROID_SDK_ID --triple $triple --build-tests \
    -Xswiftc -warnings-as-errors
}

# Builds each package, and its tests, for every ABI's triple.
android_packages() {
  local pkg abi failed=0
  local -a pkgs=($@)
  (( ${#pkgs} )) || pkgs=(SystemCore SystemRecords ExerciseLibrary LiftEngine NutritionEngine FoodDatabase FoodLogging MealPlanner)
  for pkg in $pkgs; do
    for abi in ${=ANDROID_ABIS//,/ }; do
      swift_package_build $pkg $abi || failed=1
    done
  done
  return $failed
}

# Where the Swift SDK for Android keeps its shared libraries (Swift runtime, Foundation, Testing) for a triple.
sdk_libdir() {
  print $(sdk_bundle)/swift-android/swift-resources/usr/lib/swift-${1%%-*}/android
}

# The NDK's llvm-readelf, which lists a binary's NEEDED libraries.
ndk_readelf() {
  local dirs=($(ndk_home)/toolchains/llvm/prebuilt/*/bin/llvm-readelf(N))
  print $dirs[1]
}

# Copies a binary's shared libraries, and theirs in turn, into a folder: each NEEDED entry is looked up
# beside the file, in the Swift SDK's libraries (the Swift runtime, Foundation, Testing, ICU) and in the
# NDK's (libc++_shared); anything none of them has must be one of Android's own system libraries
# (SYSTEM_LIBRARIES), and anything else fails: a library missing from an APK or a test push would otherwise
# only show as a crash on the phone. Reading the list from the binaries means a package that starts using
# another library of ours needs no change here; one that needs another system library adds it to the list.
# Arguments: <triple> <folder> <file>...
stage_libraries() {
  local triple=$1 stage=$2; shift 2
  # The NDK keeps libc++_shared in a folder named for the ABI: arm-linux-androideabi for armv7, not
  # arm-linux-android, so a wrong name would leave it out of the app without a word.
  local libdir=$(sdk_libdir $triple) readelf=$(ndk_readelf) ndkabi=${triple%%-*}-linux-android
  [[ $ndkabi == armv7-* ]] && ndkabi=arm-linux-androideabi
  local -a queue=($@) seen=()
  local file need found dir
  [[ -x $readelf ]] || { print -u2 "No llvm-readelf in the NDK at $(ndk_home)"; return 1 }
  while (( ${#queue} )); do
    file=$queue[1]; queue=(${queue[2,-1]})
    for need in $($readelf -d $file | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
      (( ${seen[(Ie)$need]} )) && continue
      found=""
      for dir in ${file:h} $libdir $(ndk_home)/toolchains/llvm/prebuilt/*/sysroot/usr/lib/$ndkabi(N); do
        [[ -f $dir/$need ]] && { found=$dir/$need; break }
      done
      seen+=($need)
      if [[ -z $found ]]; then
        (( ${SYSTEM_LIBRARIES[(Ie)$need]} )) && continue
        print -u2 "${file:t} needs $need, which is in none of ${file:h}, $libdir or the NDK's, and isn't one of Android's own (${(j:, :)SYSTEM_LIBRARIES}): it would be missing on the phone"
        return 1
      fi
      cp -f $found $stage/ || return 1
      queue+=($found)
    done
  done
  print -u2 "   libraries: ${(j: :)${(o)seen}}"
}

# Builds Scripts/android-probe, a one-file program that prints Foundation's current zone and the hour of a
# fixed instant in it, and pushes it with its libraries to the emulator. Arguments: <serial>
android_probe_push() {
  local serial=$1 ck=$(checkout_id) triple=$(android_triple $(test_abi)) adb=$ANDROID_HOME/platform-tools/adb
  local root=/tmp/system-android-$ck out stage=/tmp/system-android-$ck/stage/probe
  print "== probe ($triple)"
  $(android_swift) build --package-path Scripts/android-probe --scratch-path $root/probe/$triple \
    --swift-sdk $SWIFT_ANDROID_SDK_ID --triple $triple -Xswiftc -warnings-as-errors || return 1
  out=$root/probe/$triple/out/Products/Debug-android-${triple%%-*}
  rm -rf $stage; mkdir -p $stage; cp -f $out/probe $stage/ || return 1
  stage_libraries $triple $stage $out/probe || return 1
  $adb -s $serial shell "rm -rf /data/local/tmp/stadig-$ck/probe && mkdir -p /data/local/tmp/stadig-$ck/probe" || return 1
  $adb -s $serial push $stage/. /data/local/tmp/stadig-$ck/probe >/dev/null
}

# Prints a zone id with the names of UTC made one: Foundation says "GMT" for a phone set to UTC, where Android
# says "UTC" or "Etc/UTC", and they are the same zone. Argument: <zone id>
zone_name() {
  case $1 in
    UTC|Etc/UTC|GMT|Etc/GMT|Etc/UCT|UCT|Zulu|Etc/Zulu) print UTC ;;
    *) print -r -- $1 ;;
  esac
}

# Fails, naming the zone, unless swift-foundation on the emulator sees the zone TZ names: the probe's hour
# for the fixed instant is UTC's 10 and Los Angeles's 3. Without this a Foundation that ignored TZ would
# run the second pass as a copy of the first. Arguments: <serial> <zone>
#
# Two more passes use the phone's own zone (persist.sys.timezone). `phone` proves what the apps rely on: with TZ set
# from the phone's zone, as DeviceZone does, Foundation agrees with the device's own `date`, so it fails on any
# difference. `unset` proves only whether Foundation follows the phone with no TZ at all, which the apps don't rely on:
# it differs before Swift 6.5, which is expected to read the phone's zone itself (unverified), so a difference fails
# it only from 6.5 on. A probe that printed nothing fails either pass.
android_probe_zone() {
  local serial=$1 tz=$2 ck=$(checkout_id) adb=$ANDROID_HOME/platform-tools/adb want got prop hour
  if [[ $tz == phone || $tz == unset ]]; then
    local run="cd /data/local/tmp/stadig-$ck/probe && LD_LIBRARY_PATH=. ./probe"
    prop=$($adb -s $serial shell getprop persist.sys.timezone | tr -d '\r')
    [[ -n $prop ]] || { print -u2 "The phone has no persist.sys.timezone"; return 1 }
    if [[ $tz == phone ]]; then
      hour=$($adb -s $serial shell "TZ=$prop date -d @1781000000 +%H" | tr -d '\r')
      want="zone=$prop hour=$(( 10#$hour ))"
      got=$($adb -s $serial shell "TZ=$prop; export TZ; $run" 2>&1 | tr -d '\r')
      print "   probe under the phone's zone (TZ=$prop): $got"
      local got_zone=${${got#zone=}%% hour=*} got_rest=${got##* hour=}
      [[ $(zone_name $got_zone) == $(zone_name $prop) && $got_rest == $(( 10#$hour )) ]] || { print -u2 "Foundation doesn't follow TZ=$prop (the phone's zone): the probe printed '$got', wanted '$want'"; return 1 }
      return 0
    fi
    hour=$($adb -s $serial shell "date -d @1781000000 +%H" | tr -d '\r')
    want="zone=$prop hour=$(( 10#$hour ))"
    got=$($adb -s $serial shell "unset TZ; $run" 2>&1 | tr -d '\r')
    [[ -n $got ]] || { print -u2 "The probe printed nothing without TZ"; return 1 }
    local got_zone=${${got#zone=}%% hour=*} got_rest=${got##* hour=}
    if [[ $(zone_name $got_zone) == $(zone_name $prop) && $got_rest == $(( 10#$hour )) ]]; then
      print "   probe without TZ: matches"
      return 0
    fi
    local msg="differs: Foundation says ${${got#zone=}/ hour=/ }, the phone $prop $(( 10#$hour ))"
    autoload -Uz is-at-least
    if is-at-least 6.5 $SWIFT_ANDROID_VERSION; then
      print "   probe without TZ: $msg"
      print -u2 "Foundation doesn't follow the phone's zone without TZ, which Swift 6.5 should"
      return 1
    fi
    print "   probe without TZ: $msg (expected before Swift 6.5, which is expected to read the phone's zone itself, unverified: the apps set TZ, DeviceZone)"
    return 0
  fi
  case $tz in
    UTC) want="hour=10" ;;
    America/Los_Angeles) want="hour=3" ;;
    *) print -u2 "No expected hour for $tz"; return 2 ;;
  esac
  got=$($adb -s $serial shell "cd /data/local/tmp/stadig-$ck/probe && TZ=$tz LD_LIBRARY_PATH=. ./probe" 2>&1 | tr -d '\r')
  print "   probe under TZ=$tz: $got"
  case $tz in
    UTC) [[ $got == zone=(UTC|GMT)\ $want ]] ;;
    *) [[ $got == "zone=$tz $want" ]] ;;
  esac || { print -u2 "Foundation doesn't follow TZ=$tz on the emulator: the probe printed '$got', wanted $want"; return 1 }
}

# Runs packages' tests on the emulator, once under each time zone, and compares the number of tests
# with the Mac's. On the device the shared Swift runtime is pushed beside the test runner and found
# with LD_LIBRARY_PATH (docs/android.md says why it isn't static).
#
# Time zones: TZ=UTC and TZ=America/Los_Angeles on the adb shell command line. Bionic honours TZ
# (checked below against `date` on every run), and so does swift-foundation (android_probe_zone runs
# Scripts/android-probe before every pass and fails if the zone or the hour is wrong). This is a Play
# image: there is no `adb root`, so the phone's own zone isn't ours to set, and with TZ nothing needs restoring.
# Once per run, before the packages, two passes use the phone's own zone: with TZ set from it (as the apps do) and
# with TZ unset. A new emulator boots in $ANDROID_EMULATOR_TIMEZONE when that's set; a running one keeps its zone.
android_test() {
  local pkg serial failed=0 adb=$ANDROID_HOME/platform-tools/adb
  local -a pkgs=($@)
  (( ${#pkgs} )) || pkgs=(SystemCore SystemRecords ExerciseLibrary LiftEngine NutritionEngine FoodDatabase FoodLogging MealPlanner)
  serial=$(android_serial phone) || return 1
  print "== emulator $serial (stop it with: $adb -s $serial emu kill)"
  local utc=$($adb -s $serial shell "TZ=UTC date -d @1781000000 +%H:%Z" | tr -d '\r')
  local la=$($adb -s $serial shell "TZ=America/Los_Angeles date -d @1781000000 +%H:%Z" | tr -d '\r')
  [[ $utc == 10:UTC && $la == 03:PDT ]] || { print -u2 "TZ doesn't change the phone's zone (UTC gave '$utc', Los Angeles '$la')"; return 1 }
  android_probe_push $serial || return 1
  android_probe_zone $serial phone || return 1
  android_probe_zone $serial unset || return 1
  for pkg in $pkgs; do
    android_test_one $pkg $serial || failed=1
  done
  return $failed
}

android_test_one() {
  local pkg=$1 serial=$2 ck=$(checkout_id) abi=$(test_abi) adb=$ANDROID_HOME/platform-tools/adb
  local triple=$(android_triple $abi) root=/tmp/system-android-$(checkout_id)
  local dest=/data/local/tmp/stadig-$ck/$pkg runner="${1}Tests-test-runner" out stage expected got tz output rc

  # The Mac's count first, on Xcode's swift in a scratch folder of its own (the Mac's .build is left alone).
  # On Linux the host swift is the one on PATH.
  local host_swift=/usr/bin/swift; [[ $OS == Linux ]] && host_swift=swift
  mkdir -p $root
  expected=$($host_swift test list --package-path Packages/$pkg --scratch-path $root/host/$pkg 2>$root/host-$pkg.log | grep -c '^[A-Za-z0-9_]*Tests\.')
  (( expected > 0 )) || { print -u2 "$pkg: the host's swift test list found no tests (see $root/host-$pkg.log)"; return 1 }

  swift_package_build $pkg $abi || return 1
  out=$root/$pkg/$triple/out/Products/Debug-android-${triple%%-*}
  [[ -x $out/$runner ]] || { print -u2 "$pkg: no $runner in $out"; return 1 }

  # Stage the runner, the tests' library, every resource bundle (Bundle.module looks beside the
  # executable) and the shared libraries, then push the lot.
  stage=$root/stage/$pkg; rm -rf $stage; mkdir -p $stage
  cp -f $out/$runner $out/${pkg}Tests.so $stage/ || return 1
  local -a bundles=($out/*.bundle(N))
  if (( ${#bundles} )); then cp -R $bundles $stage/ || return 1; fi
  stage_libraries $triple $stage $out/$runner $out/${pkg}Tests.so || return 1
  $adb -s $serial shell "rm -rf $dest && mkdir -p $dest" || return 1
  $adb -s $serial push $stage/. $dest >/dev/null || return 1
  # Android has no /tmp, and Foundation's temporary directory reads TMPDIR: the tests get a folder of their own.
  $adb -s $serial shell "mkdir -p $dest/tmp" || return 1

  for tz in UTC America/Los_Angeles; do
    print "== $pkg under TZ=$tz"
    android_probe_zone $serial $tz || return 1
    output=$($adb -s $serial shell "cd $dest && TZ=$tz TMPDIR=$dest/tmp LD_LIBRARY_PATH=. ./$runner --testing-library swift-testing" 2>&1)
    rc=$?
    # A pass is one line per suite; on a failure show every issue, which the tail would cut off.
    if (( rc == 0 )); then
      print -r -- $output | tail -3
    else
      # The issues of a failing test; when there are none (a crash, a library that wouldn't load) the
      # filter would print nothing, so show the end of the output instead.
      print -r -- $output | grep -E '✘|↳|Expectation' || print -r -- $output | tail -40
    fi
    (( rc == 0 )) || { print -u2 "$pkg: the tests failed under TZ=$tz"; return 1 }
    got=$(print -r -- $output | sed -n 's/.*Test run with \([0-9]*\) test.*/\1/p' | tail -1)
    if [[ $got != $expected ]]; then
      print -u2 "$pkg: Android ran ${got:-no} tests, the host lists $expected"
      return 1
    fi
    print "$pkg: $got tests under TZ=$tz, as the host lists"
  done
}

# Fetches the SQLite amalgamation pinned in android-versions.env and puts sqlite3.c and sqlite3.h where
# SystemRecords' CSQLite target compiles them, unedited. The zip's size and SHA3-256 are checked before anything is
# unpacked, and a mismatch deletes it. It is unpacked into a fresh folder, only the two files are copied out, and
# nothing in the archive runs. To move to a new version: take the URL, size and SHA3-256 from sqlite.org/download.html,
# put them in the env file (with SQLITE_VERSION, and the version check in SQLiteTests), run this, and put the two sums it
# prints in the env file for android_sqlite_check.
android_sqlite_update() {
  local work zip=sqlite-amalgamation.zip dest=Packages/SystemRecords/Sources/CSQLite size sum src
  work=$(mktemp -d "${TMPDIR:-/tmp}/stadig-sqlite.XXXXXX") || return 1
  curl -fsSL --retry 3 --retry-all-errors -o $work/$zip $SQLITE_AMALGAMATION_URL || { rm -rf $work; print -u2 "Couldn't download $SQLITE_AMALGAMATION_URL"; return 1 }
  size=$(wc -c <$work/$zip | tr -d ' ')
  sum=$(python3 -I -c 'import hashlib,sys;print(hashlib.sha3_256(open(sys.argv[1],"rb").read()).hexdigest())' $work/$zip)
  if [[ $size != $SQLITE_AMALGAMATION_SIZE || $sum != $SQLITE_AMALGAMATION_SHA3 ]]; then
    print -u2 "The SQLite download is $size bytes with SHA3-256 $sum; android-versions.env pins $SQLITE_AMALGAMATION_SIZE and $SQLITE_AMALGAMATION_SHA3"
    rm -rf $work
    return 1
  fi
  mkdir $work/unpacked && unzip -q $work/$zip -d $work/unpacked || { rm -rf $work; return 1 }
  src=$work/unpacked/sqlite-amalgamation-${SQLITE_AMALGAMATION_URL:t:r:s/sqlite-amalgamation-/}
  [[ -f $src/sqlite3.c && -f $src/sqlite3.h ]] || { print -u2 "No sqlite3.c and sqlite3.h in $src"; rm -rf $work; return 1 }
  mkdir -p $dest/include && cp -f $src/sqlite3.c $dest/sqlite3.c && cp -f $src/sqlite3.h $dest/include/sqlite3.h || { rm -rf $work; return 1 }
  rm -rf $work
  print "SQLite $SQLITE_VERSION: $dest/sqlite3.c and $dest/include/sqlite3.h ($size bytes, SHA3-256 checked)"
  print "For Scripts/android-versions.env:"
  print "SQLITE_C_SHA256=$(sqlite_source_sum $dest/sqlite3.c)"
  print "SQLITE_H_SHA256=$(sqlite_source_sum $dest/include/sqlite3.h)"
}

sqlite_source_sum() { shasum -a 256 $1 | cut -d' ' -f1 }

# Compares the SQLite source in this checkout with the SHA-256 pinned in android-versions.env. Nobody reviews those two
# files (.gitattributes keeps them out of diffs), so this is what sees a change to them. CI runs it before it compiles them.
android_sqlite_check() {
  local dest=Packages/SystemRecords/Sources/CSQLite file pinned sum differs=0
  for file pinned in sqlite3.c $SQLITE_C_SHA256 include/sqlite3.h $SQLITE_H_SHA256; do
    sum=$(sqlite_source_sum $dest/$file)
    [[ $sum == $pinned ]] && continue
    print -u2 "$dest/$file isn't SQLite $SQLITE_VERSION's: its SHA-256 is ${sum:-missing}, and android-versions.env pins $pinned"
    differs=1
  done
  (( differs )) && print -u2 "Scripts/build.sh android-sqlite-update puts back the pinned version's files"
  # SwiftPM compiles every C file in the folder, so one added beside SQLite's two would ship too.
  for file in $dest/**/*(DN^/); do
    [[ $file == $dest/sqlite3.c || $file == $dest/include/sqlite3.h ]] && continue
    print -u2 "$file isn't one of SQLite's two files: take it out"
    differs=1
  done
  (( differs )) && return 1
  print "SQLite $SQLITE_VERSION: sqlite3.c and sqlite3.h are the pinned ones, with nothing beside them"
}

# The major version of the JDK at JAVA_HOME (0 when there's none).
java_major() {
  local major=$("$JAVA_HOME/bin/java" -version 2>&1 | sed -n '1s/.*version "\([0-9]*\).*/\1/p')
  print ${major:-0}
}

# Runs Gradle in Android/ with the JDK and SDK found above, and the wrapper's own pinned distribution.
# Nothing else is downloaded: dependencies come from Google Maven and Maven Central only.
gradle_run() {
  [[ -n ${JAVA_HOME:-} ]] || { print -u2 "No JDK for Gradle (Scripts/build.sh android-doctor says how)"; return 1 }
  [[ -d $ANDROID_HOME ]] || { print -u2 "No Android SDK (Scripts/build.sh android-doctor says how)"; return 1 }
  # JDK 23+ warns, on every Gradle daemon start, that code in Gradle's dependencies uses sun.misc.Unsafe; the
  # flag that silences it doesn't exist before 23, so org.gradle.jvmargs (gradle.properties) can't carry it.
  local jvmargs=$(sed -n 's/^org.gradle.jvmargs=//p' Android/gradle.properties)
  (( $(java_major) >= 23 )) && jvmargs+=" --sun-misc-unsafe-memory-access=allow"
  (cd Android && ./gradlew --warning-mode fail -Dorg.gradle.jvmargs="$jvmargs" "$@")
}

# The checks that decide whether Android code is fine, none needing a device: only what Google, Kotlin
# and the Swift project publish may ship; the debug build; build-logic's tests and the modules' own; Lint.
android_build() {
  gradle_run checkAllowedGroups buildLogicTest assembleDebug testDebugUnitTest lint
}

# Android Lint (warnings are errors) and the Kotlin formatter's check.
android_lint() {
  gradle_run lint ktlintCheck
}

# The folder a module's path stands for: :lift:app is Android/lift/app. What both apps do with the platform is in Android/platform, which
# settings.gradle.kts leaves out of the path (:alerts, :health).
android_module_dir() {
  local dir=Android/${${1#:}//:/\/}
  [[ -f $dir/build.gradle.kts ]] || dir=Android/platform/${${1#:}//:/\/}
  print -r -- $dir
}

# The device tests each module's last connected run ran, from its results XML: every TEST-*.xml at any depth under
# Android/<module path>/build/outputs/androidTest-results/connected/ (AGP nests them by variant and device), summing
# each <testsuite>'s tests minus its skipped. Prints ":swift: 12 device tests" for each module. Returns 1 when a
# module has no results file or ran none, naming the module and saying its test APK may not have installed, and when
# the results have a failure or a crash in them: Gradle has passed a run with 0 tests, and one whose process crashed too, so a
# green Gradle run alone proves nothing. A crash is a suite of its own there, "android-test", which is no test of ours. Each
# test that failed is named (android_connected_failed). Arguments: module paths, as android_connected takes them.
android_connected_counts() {
  local module dir file suite ran skipped failures errors total failed crashed rc=0
  local -a files
  (( $# )) || set -- :sharing :alerts :health :swift :macro:swift :lift:app :macro:app
  for module in "$@"; do
    dir=$(android_module_dir $module)/build/outputs/androidTest-results/connected
    files=("${(@f)$(find $dir -name 'TEST-*.xml' 2>/dev/null)}")
    files=(${files:#})
    if (( ! ${#files} )); then
      print -u2 "$module left no device-test results in $dir: it didn't build, or its test APK didn't install."
      rc=1; continue
    fi
    total=0 failed=0 crashed=
    for file in $files; do
      # <testsuite ...> only: the <testsuites> wrapper above them repeats their sum.
      while IFS= read -r suite; do
        [[ $suite == *' name="android-test"'* ]] && { crashed=1; continue }
        ran=${${suite##* tests=\"}%%\"*}
        skipped=${${suite##* skipped=\"}%%\"*}
        total=$(( total + ran - skipped ))
        failures=${${suite##* failures=\"}%%\"*}
        errors=${${suite##* errors=\"}%%\"*}
        failed=$(( failed + failures + errors ))
      done < <(grep -o '<testsuite [^>]*>' $file)
    done
    if (( failed > 0 )) || [[ -n $crashed ]]; then
      print -u2 "$module: $failed of the $total device tests it ran failed${crashed:+, and its process crashed}: see $dir"
      android_connected_failed $module $files >&2
      rc=1
    elif (( total > 0 )); then
      print "$module: $total device tests"
    else
      print -u2 "$module ran no device tests: its test APK may not have installed, and Gradle passes such a run."
      rc=1
    fi
  done
  return $rc
}

# A line for each test that failed in these results: the module, the class, the test, the first line of why, up to 200 characters, and
# where: the innermost line of our own in its trace and, when that's a helper's, the test's.
# After a crash, one more: the test the process was in, since none after that ran (they're listed in the order they ran). Gradle says
# only that tests failed, and names them in a report that a CI runner keeps to itself. Python reads them, since what a failure says
# goes over many lines, with entities in it. Only the results are read, never the phone's log. Arguments: a module path, then its
# TEST-*.xml files.
android_connected_failed() {
  python3 -I - "$@" <<'PYTHON'
import re
import sys
import xml.etree.ElementTree as tree

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
module, files = sys.argv[1], sys.argv[2:]
for file in files:
    try:
        cases = list(tree.parse(file).getroot().iter("testcase"))
    except (OSError, tree.ParseError) as problem:
        print(f"  {module} {file} can't be read: {problem}")
        continue
    last = where = None
    for case in cases:
        name = f"{case.get('classname', '').split('.')[-1]}.{case.get('name')}"
        failure = next((part for part in case if part.tag in ("failure", "error")), None)
        if case.get("classname") == "android-test":
            name = f"crashed {where} {last}, and ran nothing more" if last else "crashed before its first test"
        else:
            last, where = name, "after" if failure is None else "in"
        if failure is None:
            continue
        said = (failure.text or failure.get("message") or "").strip() or "no reason given"
        # For the try only: all it says before the trace, on one line.
        why = " / ".join(line.strip() for line in re.split(r"^\s*at ", said, maxsplit=1, flags=re.MULTILINE)[0].splitlines() if line.strip())
        why = why if len(why) <= 9000 else why[:8997] + "..."
        # The hyphen is Kotlin's: a function that takes a Dp is waitForTheKeyboard-wH6b6FI in a trace.
        ours = re.findall(r"^\s*at dev\.svindland\.stadig\.[\w.]*?([\w$]+\.[\w$-]+)\((\w+\.kt:\d+)\)", said, re.MULTILINE)
        at = [line for _, line in ours[:1]] + [line for method, line in ours if method.startswith(name)][:1]
        print(f"  {module} {name}: {why}" + (f" ({' from '.join(dict.fromkeys(at))})" if at else ""))
PYTHON
}

# An emulator that boots on a busy machine can say that its own System UI isn't responding, and that box has the focus until somebody
# answers it: no app gets a keyboard under it, and each test that waits for one runs into its limit. So its Wait is pressed, once, and if
# the box is there again nothing is run. A box about any other app is left: one of ours is what a test has to find.
android_unboxed() { # <serial>
  local adb=$ANDROID_HOME/platform-tools/adb at
  android_boxed $1 || return 0
  print -u2 "== $1 says its System UI isn't responding, as after a boot on a busy machine: pressing Wait"
  at=$($adb -s $1 shell 'uiautomator dump /sdcard/stadig-box.xml >/dev/null && cat /sdcard/stadig-box.xml; rm -f /sdcard/stadig-box.xml' </dev/null 2>/dev/null \
    | python3 -c '
import re, sys
wait = re.search(r"resource-id=\"android:id/aerr_wait\"[^>]*bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", sys.stdin.read())
if wait:
    left, top, right, bottom = map(int, wait.groups())
    print((left + right) // 2, (top + bottom) // 2)')
  [[ -z $at ]] || $adb -s $1 shell input tap $at </dev/null
  sleep 10
  android_boxed $1 || return 0
  print -u2 "$1's System UI still isn't responding, so no test was run: under its box no app gets a keyboard." \
    "Stop the emulator ($adb -s $1 emu kill) and try again when the machine is less busy."
  return 1
}

# The phone with its own screen again, and text at 100%. A run that changed them puts them back at its end, but that's lost if the emulator is
# stopped right after it, and the next one comes up on its side, say, under tests of an upright phone. So a run begins with this as well.
android_as_made() { # <serial>
  $ANDROID_HOME/platform-tools/adb -s $1 shell 'wm size reset && wm density reset && settings put system font_scale 1.0' </dev/null >/dev/null && return
  print -u2 "$1 couldn't be given its own screen and text size back"
  return 1
}

android_boxed() { # <serial>
  [[ $($ANDROID_HOME/platform-tools/adb -s $1 shell 'dumpsys window | grep mCurrentFocus' </dev/null 2>/dev/null) \
    == *"Application Not Responding: com.android.systemui"* ]]
}

# What a process that Android starts for an alarm, a restart or the widget does without: Swift, and WorkManager's start. Only one that
# ran nothing before can tell, so among the others these are skipped, and each runs here in a process of its own. One that's skipped here
# too has found nothing out, so that fails as well. Some half a minute for them all, with the app that connectedDebugAndroidTest puts on
# next and takes off again.
LIFT_ALONE=(
  LiftAlertsReceiverTest#swiftIsNotLoaded
  LiftAlertsReceiverTest#swiftIsNotLoadedAtARestsEnd
  LiftAlertsReceiverTest#swiftIsNotLoadedWhenASessionWasLeft
  LiftAlertsReceiverTest#workManagerIsntStarted
  widget.NextSessionWidgetTest#swiftIsNotLoaded
)

android_connected_alone() { # <serial>
  local test said failed=0 package=dev.svindland.stadig.lift
  ANDROID_SERIAL=$1 gradle_run :lift:app:installDebug :lift:app:installDebugAndroidTest || return 1
  for test in $LIFT_ALONE; do
    said=$($ANDROID_HOME/platform-tools/adb -s $1 shell am instrument -w -r -e class $package.$test \
      $package.test/androidx.test.runner.AndroidJUnitRunner </dev/null 2>&1)
    # Status -3 is a test that's ignored and -4 one whose assumption didn't hold: the last line counts both as passed.
    [[ $said == *"OK (1 test)"* && $said != *"INSTRUMENTATION_STATUS_CODE: -"[34]* ]] && continue
    print -u2 "  :lift:app $test, in a process of its own: $(print -r -- $said | sed -n 's/^INSTRUMENTATION_STATUS: stack=//p' | head -1 | cut -c1-200)"
    failed=$(( failed + 1 ))
  done
  (( ! failed )) || { print -u2 ":lift:app: $failed of the ${#LIFT_ALONE} device tests in a process of their own failed or were skipped"; return 1 }
  print ":lift:app: ${#LIFT_ALONE} device tests, each in a process of its own"
}

# The device tests of the modules named, or of `lift` or `macro`, each app's part of them all, which CI runs in a job of its own
# (without one of these it's both), on this checkout's phone emulator, which is booted if it isn't running and left running.
# ANDROID_SERIAL points Gradle's connected tasks at it alone, so another device or emulator on the machine never runs them. Each
# module's old results are removed first and counted after (android_connected_counts), so a run that ran nothing fails instead of
# passing, and one with failures names them. Some of Stadig Lift's need a process of their own, and run first (android_connected_alone).
# With --continue a module's failures don't keep the next from running: without it, the next runs only if it had begun by then.
android_connected() {
  local serial module code=0
  serial=$(android_serial phone) && android_unboxed $serial && android_as_made $serial || return 1
  local -a modules=() lift=(:sharing :alerts :health :swift :lift:app) macro=(:macro:swift :macro:app)
  (( $# )) || set -- lift macro
  for module in "$@"; do
    case $module in
      lift) modules+=($lift) ;;
      macro) modules+=($macro) ;;
      *) modules+=($module) ;;
    esac
  done
  local -a tasks=() builds=()
  for module in $modules; do
    builds+=("${module}:assembleDebug" "${module}:assembleDebugAndroidTest")
    tasks+=("${module}:connectedDebugAndroidTest")
    rm -rf "$(android_module_dir $module)/build/outputs/androidTest-results/connected"
  done
  # What they install is built first, by itself. Gradle gives the phone two seconds to say which Android it is, and while Swift compiles
  # on the same few cores that isn't enough: the phone is of no known version then, and none of the module's tests run on it.
  gradle_run --continue $builds || code=$?
  android_unboxed $serial || return 1
  (( ! ${modules[(I):lift:app]} )) || android_connected_alone $serial || code=1
  # The foldable's screen, once, here: the tests that fold the phone read it from their instrumentation arguments.
  ANDROID_SERIAL=$serial gradle_run --continue $tasks \
    -Pandroid.testInstrumentationRunnerArguments.foldableSize=$FOLDABLE_SIZE \
    -Pandroid.testInstrumentationRunnerArguments.foldableDensity=$FOLDABLE_DENSITY || code=$?
  android_connected_counts $modules || (( code )) || code=1
  return $code
}

# Any Gradle tasks, run as the commands above run them (the JDK and SDK found here, the wrapper's pinned Gradle), for
# what no command names: Scripts/build.sh android-gradle :lift:app:signingReport (a connected*, install* or uninstall* task is
# pinned to this checkout's phone emulator when ANDROID_SERIAL is unset, as android_connected pins its own). A bare ./gradlew in a shell has
# no JAVA_HOME or ANDROID_HOME, and nothing writes local.properties. Arguments: Gradle's.
android_gradle() {
  # A task that installs, uninstalls or runs on a device goes to every device Gradle can see unless ANDROID_SERIAL names
  # one, which once put a debug build on an emulator that wasn't this checkout's. Match the task's last path segment
  # (:lift:app:installDebug), and boot this checkout's phone emulator only then: lint, assemble and test boot nothing.
  if [[ -z ${ANDROID_SERIAL:-} ]]; then
    local task name
    for task in "$@"; do
      [[ $task == -* ]] && continue
      name=${task##*:}
      if [[ $name == (connected|install|uninstall)* ]]; then
        local serial
        serial=$(android_serial phone) || return 1
        ANDROID_SERIAL=$serial gradle_run "$@"
        return $?
      fi
    done
  fi
  gradle_run "$@"
}

# A screenshot of an app's debug build on this checkout's phone emulator (booted if it isn't running), for looking at a
# screen and for the shots a task's report points at. Run `android_gradle :lift:app:installDebug` (or :macro:app's) first:
# nothing is installed here. Launch arguments are the debug ones (each app's LaunchArguments.kt); -inMemoryStore is always
# added, so the person's own store is never opened or changed. Environment:
#   APP         lift or macro, the app to open (default lift)
#   SHOT_DIR    where the PNG goes (default Android/build/shots, which git ignores)
#   FONT_SCALE  the system font scale (default 1.0)      NIGHT  yes or no (default no)
#   LOCALE      the app's language tag, such as nb-NO (default: the device's)
#   SCROLL      swipes up before the shot, to see the bottom of a long screen (default 0)
#   WAIT        seconds from the launch to the shot (default 3): a store being filled, or a busy Mac, takes longer than that
#   SIZE        phone, side, side-small, fold (or foldable), tablet, tablet-upright or chromebook: the screens at the top of this
#               file (default: the emulator's own, a 320 by 640 dp rectangle)
# The night mode and the app locale the device had are read first and put back afterwards, even when the shot fails. Its screen and its text
# size are its own before and after (android_as_made).
android_shot() {
  local name=${1:-}
  [[ -n $name ]] || { print -u2 "Usage: android_shot <name> [launch arg...]"; return 2 }
  shift
  local serial adb=$ANDROID_HOME/platform-tools/adb pkg screen density
  case ${APP:-lift} in
    lift|macro) pkg=dev.svindland.stadig.${APP:-lift} ;;
    *) print -u2 "APP is lift or macro, not '$APP'"; return 2 ;;
  esac
  # Told before anything on the device is changed, as these two are: a size nobody has, and a wait that sleep would only refuse afterwards.
  case ${SIZE:-} in
    phone) screen=$PHONE_SIZE density=$PHONE_DENSITY ;;
    side) screen=$SIDE_SIZE density=$SIDE_DENSITY ;;
    side-small) screen=$SIDE_SMALL_SIZE density=$SIDE_SMALL_DENSITY ;;
    fold|foldable) screen=$FOLDABLE_SIZE density=$FOLDABLE_DENSITY ;;
    tablet) screen=$TABLET_SIZE density=$TABLET_DENSITY ;;
    tablet-upright) screen=$TABLET_UPRIGHT_SIZE density=$TABLET_DENSITY ;;
    chromebook) screen=$CHROMEBOOK_SIZE density=$CHROMEBOOK_DENSITY ;;
    "") ;;
    *) print -u2 "SIZE is phone, side, side-small, fold, tablet, tablet-upright or chromebook, not '$SIZE'"; return 2 ;;
  esac
  local wait=${WAIT:-3}
  [[ $wait == <-> ]] || { print -u2 "WAIT is a whole number of seconds, not '$wait'"; return 2 }
  serial=$(android_serial phone) || return 1
  local dir=${SHOT_DIR:-Android/build/shots}
  mkdir -p $dir || return 1
  local args=${(j:,:)@}
  args=-inMemoryStore${args:+,$args}

  android_as_made $serial || return 1
  # What the device has now, to put back.
  local was_night was_locale
  was_night=$($adb -s $serial shell cmd uimode night | tr -d '\r' | sed -n 's/.*: *//p' | head -1)
  was_locale=$($adb -s $serial shell cmd locale get-app-locales $pkg 2>/dev/null | tr -d '\r' | sed -n 's/.*are \[\(.*\)\].*/\1/p' | head -1)
  local rc=0
  # Ctrl-C, kill and a terminal that's closed would end the run without what's below under `always`, and the next shot would take this
  # one's size for the device's own.
  setopt localoptions localtraps
  trap 'return 129' HUP
  trap 'return 130' INT
  trap 'return 143' TERM
  {
    if [[ -n $screen ]]; then
      $adb -s $serial shell wm size $screen && $adb -s $serial shell wm density $density || return 1
    fi
    $adb -s $serial shell settings put system font_scale ${FONT_SCALE:-1.0} || return 1
    $adb -s $serial shell cmd uimode night ${NIGHT:-no} >/dev/null || return 1
    [[ -n ${LOCALE:-} ]] && { $adb -s $serial shell cmd locale set-app-locales $pkg --locales $LOCALE || return 1 }
    $adb -s $serial shell am force-stop $pkg
    $adb -s $serial shell am start -W -n $pkg/.MainActivity --esa args $args >/dev/null || return 1
    sleep $wait
    local swipes=${SCROLL:-0} size w h from
    size=$($adb -s $serial shell wm size | tr -d '\r' | sed -n 's/.*: *//p' | tail -1)
    w=${size%x*} h=${size#*x}
    # Where a drag that scrolls the content begins, in the middle, on its way to a tenth from the top. That's above Macro's typing field at
    # every SIZE: a drag on the field is the field's own and leaves the page where it was, and the picture doesn't say so. On a phone on its
    # side the field is half of the way down.
    from=$(( w > h ? h * 2 / 5 : h * 3 / 5 ))
    while (( swipes-- > 0 )); do
      $adb -s $serial shell input swipe $(( w / 2 )) $from $(( w / 2 )) $(( h / 10 )) 300
      sleep 1
    done
    $adb -s $serial exec-out screencap -p > $dir/$name.png || return 1
    print "== $dir/$name.png"
  } always {
    # Not to be stopped by a second Ctrl-C.
    trap '' HUP INT TERM
    android_as_made $serial
    [[ $was_night == (yes|no|auto|custom*) ]] && $adb -s $serial shell cmd uimode night ${was_night%% *} >/dev/null
    if [[ -n ${LOCALE:-} ]]; then
      if [[ -n $was_locale ]]; then
        $adb -s $serial shell cmd locale set-app-locales $pkg --locales $was_locale >/dev/null
      else
        $adb -s $serial shell cmd locale set-app-locales $pkg --locales "" >/dev/null
      fi
    fi
  }
}

# The packaged foods and the supplements' labels for Stadig Macro's debug build, which looks for the two files in a folder of its own: Google
# Play brings nothing to an app that Gradle put there. They go from the Mac's files straight into that folder, so the 645 MB are never on the
# emulator twice, nor where other apps can read them. Beside each lies `<name>.put`, which file it was that came from here: by it a second run
# finds it there already, and --remove takes nothing else away. The app is stopped before a file gets its name or loses it, since one that has
# it open would read the old and the new as one. Nothing else of the app's is touched.
android_catalogs() {
  [[ $# == 0 || $* == --remove ]] || { print -u2 "Usage: android_catalogs [--remove]"; return 2 }
  local app=dev.svindland.stadig.macro at=no_backup/catalogs spare=50000000 need=0
  local from manifest name size sum answer free serial
  local -a names=(off.db supplements.db) put
  local -A keys=(off.db off supplements.db dsld) sizes sums
  if (( $# == 0 )); then
    from=${CATALOGS:-}
    if [[ -z $from ]]; then
      # They aren't in git, so a worktree has none of its own.
      for from in $PWD "$(git worktree list --porcelain | sed -n '1s/^worktree //p')"; do
        from+=/Apps/MacroTrack/Catalogs
        [[ -f $from/off.db && -f $from/supplements.db ]] && break
      done
    fi
    manifest=$from/catalog-manifest.json
    [[ -n ${CATALOGS:-} && -f $manifest ]] || manifest=Packages/FoodDatabase/catalog-manifest.json
    for name in $names; do
      [[ -f $from/$name ]] || { print -u2 "There's no $name in $from (Apps/MacroTrack/Catalogs/README.md says where it comes from)"; return 1 }
      read -r size sum <<<"$(python3 -c 'import json, sys; entry = json.load(open(sys.argv[1]))[sys.argv[2]]; print(entry["bytes"], entry["sha256"])' $manifest $keys[$name])"
      if [[ $(wc -c <$from/$name | tr -d ' ') != $size || $(shasum -a 256 $from/$name | cut -d' ' -f1) != $sum ]]; then
        print -u2 "$from/$name isn't the one that $manifest names: nothing was put on the emulator"
        return 1
      fi
      sizes[$name]=$size sums[$name]=$sum
    done
  fi

  serial=$(android_serial phone) || return 1
  local -a a=($ANDROID_HOME/platform-tools/adb -s $serial)
  answer=$($a shell "run-as $app true" 2>&1 | tr -d '\r')
  if [[ -n $answer ]]; then
    print -u2 "$serial has no debug build of Stadig Macro ($answer): Scripts/build.sh android-gradle :macro:app:installDebug"
    return 1
  fi

  if (( $# )); then
    $a shell am force-stop $app
    for name in $names; do
      answer=$(catalog_run $name <<'SH'
cd no_backup/catalogs 2>/dev/null || exit 0
rm -f "$1.part"
if [ -f "$1.put" ]; then
  read -r inode size sum < "$1.put"
  [ "$(stat -c '%i %s' "$1" 2>/dev/null)" = "$inode $size" ] && rm "$1" && echo taken
  rm "$1.put"
fi
[ -e "$1" ] && echo other
SH
)
      case $answer in
        taken) print "== $name is off $serial" ;;
        other) print "== $name on $serial didn't come from here: it stays" ;;
        *) print "== $serial has no $name" ;;
      esac
    done
    return 0
  fi

  for name in $names; do
    answer=$(catalog_run $name <<'SH'
cd no_backup/catalogs 2>/dev/null || exit 0
rm -f "$1.part"
[ -e "$1" ] || exit 0
[ -f "$1.put" ] && read -r inode size sum < "$1.put" && [ "$(stat -c '%i %s' "$1")" = "$inode $size" ] && echo "$sum" || echo other
SH
)
    case $answer in
      $sums[$name]) print "== $name is on $serial already" ;;
      other) print -u2 "$serial has an $name that didn't come from here: it stays, and nothing was put there"; return 1 ;;
      *) put+=($name); (( need += sizes[$name] )) ;;
    esac
  done
  if (( need )); then
    print "== $(( (need + 999999) / 1000000 )) MB to go on $serial (${(j:, :)put}), and $(( spare / 1000000 )) MB more to be left free"
    free=$(( $($a shell df -k /data | tail -1 | awk '{ print $4 }') * 1024 ))
    if (( free < need + spare )); then
      print -u2 "$serial has $(( free / 1000000 )) MB free: nothing was put there"
      return 1
    fi
  fi

  # Ctrl-C, kill and a terminal that's closed would leave half a file there, and the room it takes.
  setopt localoptions localtraps
  trap 'return 129' HUP
  trap 'return 130' INT
  trap 'return 143' TERM
  {
    for name in $put; do
      # Not exec-in, which is done once it has sent the last of a file: the phone may still be writing, and stopping the app would end that.
      $a shell -T "run-as $app sh -c 'mkdir -p $at && cat > $at/$name.part'" <$from/$name || return 1
      $a shell am force-stop $app
      # On the disk before it has its name, as CatalogFile.kt does it: an emulator that's killed now has a whole file by it, or none.
      answer=$(catalog_run $name $sizes[$name] $sums[$name] <<'SH'
cd no_backup/catalogs && [ "$(stat -c %s "$1.part")" = "$2" ] && sync && echo "$(stat -c '%i %s' "$1.part") $3" > "$1.put" && mv "$1.part" "$1" && echo there
SH
)
      [[ $answer == there ]] || { print -u2 "$name didn't get to $serial whole, so it isn't there"; return 1 }
      print "== $name is on $serial"
    done
  } always {
    # Not to be stopped by a second Ctrl-C.
    trap '' HUP INT TERM
    $a shell "run-as $app rm -f $at/off.db.part $at/supplements.db.part"
  }
  print "Stadig Macro finds them as it's opened. Off again: Scripts/build.sh android-catalogs --remove"
  print "(android-connected takes the app off the emulator when it's done, and them with it)"
}

# Runs the script on stdin with these arguments as the app that android_catalogs is about, in the app's folder.
catalog_run() { $a shell "run-as $app sh -s $*" | tr -d '\r' }

# android_family [gradle-arg...]: both apps' debug builds together on this checkout's phone emulator, as on a person's phone: installed in
# either order, signed with another key, ended and removed in the middle of a reading, with files no app should have written, and asked by a
# stranger. Stadig Macro writes no shared files yet, so its own are made here of :sharing's fixtures and put in its folder by run-as, and its
# part of the rest is AsStadigMacro's. Prints a line for each thing it looked at, and fails if one is wrong. Both apps on that emulator are
# removed before and after, with what they held. Arguments: Gradle's.
android_family() {
  local serial adb=$ANDROID_HOME/platform-tools/adb tools
  local lift=dev.svindland.stadig.lift macro=dev.svindland.stadig.macro acts=dev.svindland.stadig.macro.test
  local -a apks=(Android/{lift/app,macro/app}/build/outputs/apk/debug/app-debug.apk
    Android/macro/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk)
  gradle_run :lift:app:assembleDebug :macro:app:assembleDebug :macro:app:assembleDebugAndroidTest "$@" || return 1
  tools=$ANDROID_HOME/build-tools/$(ls $ANDROID_HOME/build-tools | sort -V | tail -1)
  serial=$(android_serial phone) || return 1
  local -a a=($adb -s $serial)
  local api=$($a shell getprop ro.build.version.sdk | tr -d '\r')
  local what="the two apps together" tmp failed=0 pid=0 again=0 installing=0 cleaned=0
  zmodload zsh/datetime && tmp=$(mktemp -d) || return 1
  # `return` would leave only the function that's running, and the rest would go on without the case it was in. At once, too, and not when
  # the command under way has ended: CI gives a run that's cancelled ten seconds.
  # And what's ignored stays so in what the shell starts, from before its first line.
  setopt localoptions localtraps trapsasync posixtraps
  trap 'family_stopped 130' INT
  trap 'family_stopped 143' TERM
  trap 'family_stopped 129' HUP
  # When whatever read these lines has gone, the next one would end the shell where it stands, with both apps on the phone.
  trap '' PIPE
  {
    family_order Lift Macro
    family_order Macro Lift
    family_asked
    family_in_front
    family_odd_files
    family_ended
    family_strangers
    family_settled
    family_serves_without_swift
    family_other_key
  } always {
    (( cleaned )) || family_is "both are off the phone, and it is as it was" family_clean
  }
  local slow=""
  (( again == 0 )) || slow="; readings that took too long and were made again: $again"
  (( failed == 0 )) && print "== the two apps together, API $api: all as it should be$slow" && return 0
  print -u2 "== the two apps together, API $api: $failed wrong$slow"
  return 1
}

# The phone as it was, with neither app on it, by its own word. A phone that's gone can leave adb waiting for ever, so it's given half a
# minute.
family_clean() {
  trap '' INT TERM HUP PIPE
  (( cleaned )) && return
  cleaned=1
  rm -rf $tmp
  {
    # Again: a second signal would end what's in the background, whatever the shell around it does.
    trap '' INT TERM HUP PIPE
    family_fresh
    $a shell wm size reset
    $a shell 'setprop log.tag.SharedFiles ""'
    $a shell rm -f /data/local/tmp/stadig-family.json /sdcard/stadig-family.xml
    # An install that was stopped after its last byte ends on the phone all the same, a little later.
    (( installing )) && sleep 3
    family_gone || { family_fresh; $a shell wm size reset; family_gone }
  } &
  local cleaning=$! n
  for n in {1..150}; do
    kill -0 $cleaning 2>/dev/null || { wait $cleaning && return 0; break }
    sleep 0.2
  done
  family_end $cleaning
  print -u2 "$serial doesn't answer as it should. The apps may still be on it, and its screen at twice its height:"
  print -u2 "  adb -s $serial shell wm size reset"
  return 1
}

# None of it is on the phone, and its screen has its own size. The phone has to say both: one that doesn't answer says nothing at all.
family_gone() {
  local -a on=(${(f)"$($a shell "pm list packages; wm size" 2>/dev/null | tr -d '\r')"})
  [[ -n ${(M)on:#package:*} && -n ${(M)on:#Physical size:*} && -z ${(M)on:#(package:($lift|$macro|$acts)|Override size:*)} ]]
}

# Told to stop, by Ctrl-C, `kill` or a terminal that's closed: what's under way ends, and the command with it.
family_stopped() { # <status>
  trap '' INT TERM HUP PIPE
  print -u2 "== $what: stopped before the end; removing both apps"
  family_end $$
  family_clean
  exit $1
}

# All that a process has started, and what those have: each before its own, or it would go on to its next command. None has anything to put
# back, and what the clean-up started takes no other signal.
family_end() { # <process>
  local its
  local -a started=($(pgrep -P $1))
  [[ $1 == $$ ]] || kill -KILL $1 2>/dev/null
  for its in $started; do family_end $its; done
}

# One line of android_family's: what was looked at, and whether the command after it says so.
family_is() {
  local what=$1; shift
  if "$@"; then print "ok    $what"; else print "WRONG $what"; (( failed++ )); fi
}

# Waits until the command says so, up to that many seconds.
family_within() {
  local end=$(( SECONDS + $1 )); shift
  until "$@"; do (( SECONDS < end )) || return 1; sleep 0.3; done
}

family_fresh() { local app; for app in $lift $macro $acts; do $a uninstall $app >/dev/null 2>&1; done; true }

family_install() { # <apk>...
  local apk
  installing=1
  for apk in "$@"; do $a install -r -t $apk >$tmp/install 2>&1 || { installing=0; cat $tmp/install; return 1 }; done
  installing=0
}

# The fixture at a path, dated now, into $tmp/<name>. In place of it as it should be: `newer`, a schema of the future; `damaged`, cut off in
# the middle; `odd`, an envelope whose payload is none of the app's; `big`, more than either app reads. The height is the profile's.
family_make() { # <name> <path> [as] [height]
  python3 - Android/sharing/src/androidTest/assets/macro/$2 "${3:-}" "${4:-}" >$tmp/$1 <<'PYTHON'
import datetime, json, sys, time
path, kind, height = sys.argv[1:4]
file = json.load(open(path))
now, made = int(time.time() * 1000), file["writtenAt"]
payload = file["payload"]
file["writtenAt"] = now
if isinstance(payload, dict):
    for key in payload:
        if payload[key] == made:
            payload[key] = now
    if payload.get("phase"):
        payload["phase"]["start"] = str(datetime.date.today() - datetime.timedelta(weeks=3))
    if height:
        payload["heightCm"] = int(height)
if kind == "newer":
    file["schemaVersion"] = 99
if kind == "odd":
    file["payload"] = {"heightCm": "tall"}
if kind == "big":
    file["more"] = "x" * (5 << 20)
text = json.dumps(file)
print(text[: len(text) // 2] if kind == "damaged" else text, end="")
PYTHON
}

# Puts a file in an app's folder as the app does: whole, and renamed into place.
family_put() { # <package> <path> <name in $tmp>
  local at=no_backup/shared/$2
  $a push $tmp/$3 /data/local/tmp/stadig-family.json >/dev/null 2>&1 \
    && $a shell "run-as $1 sh -c 'mkdir -p ${at:h} && cat /data/local/tmp/stadig-family.json > $at.new && mv $at.new $at'"
}

family_has() { # <package> <path> <name in $tmp>
  $a exec-out "run-as $1 cat no_backup/shared/$2 2>/dev/null" >$tmp/has && cmp -s $tmp/has $tmp/$3
}

# A file made and put in Macro's folder. Without it what's looked at next could be right for having nothing to look at.
family_gives() { # <name> <path> [as] [height]
  family_make "$@" && family_put $macro $2 $1 && family_has $macro $2 $1 || family_is "Macro has the $2 it's given (${3:-good})" false
}

family_holds() { $a shell "run-as $1 ls no_backup/shared/$2" >/dev/null 2>&1 } # <package> <path>

# By its own words: an app that couldn't be asked lacks nothing.
family_lacks() { [[ $($a shell "run-as $1 ls no_backup/shared/$2 2>&1") == *"No such file"* ]] } # <package> <path>

family_pid() { $a shell pidof $1 | tr -d '\r' }

family_runs() { [[ -n $(family_pid $1) ]] } # <package>

family_open() { $a shell am start -W -n $lift/.MainActivity "$@" >/dev/null 2>&1; pid=$(family_pid $lift) }

family_home() { $a shell input keyevent KEYCODE_HOME; sleep 1 }

# Lift is the process it was when it was last opened, and in front.
family_up() {
  [[ -n $pid && $(family_pid $lift) == $pid ]] && $a shell dumpsys activity activities | grep -q "ResumedActivity.*$lift/"
}

# Lift leaves the front and comes back, and has read Stadig Macro: a summary dated now is the last file it takes but one, so when it's here,
# whatever was put beside it has been looked at too. A reading that takes over five seconds is dropped, and the next is when Lift next comes
# to the front, so on a slow machine it comes up to three times. Only for that, by Lift's own word, and only while it's the process it was:
# a Lift that ended, or didn't read for any other reason, is what this is here to find.
family_comes_back() {
  local n since
  family_make mark apps/macroTrack/summary.json && family_put $macro apps/macroTrack/summary.json mark || return 1
  for n in 1 2 3; do
    since=$($a shell date +%s.%N | tr -d '\r')
    family_home
    family_open
    family_within 8 family_has $lift apps/macroTrack/summary.json mark && return 0
    family_within 5 family_dropped $since && family_up || return 1
    (( n < 3 )) || return 1
    (( again++ ))
    print "      a reading took too long and was dropped, so Lift comes to the front again"
  done
}

# Lift has given up a reading since then, in SharedLink's own words.
family_dropped() { # <when, by the phone's clock>
  [[ $($a shell "logcat -d -T $1 --pid=$pid -s SharedFiles:W" 2>/dev/null) == *"The other app took too long"* ]]
}

# Stadig Macro's part, by AsStadigMacro in Macro's own process. Prints what it answers.
family_act() { # <what to do> <the answer's name>
  $a shell am instrument -w -r -e do $1 $acts/$macro.AsStadigMacro | tr -d '\r' | sed -n "s/^INSTRUMENTATION_RESULT: $2=//p"
}

family_granted() { $a shell dumpsys package $1 | grep -q "$2.permission.READ_SHARED: granted=true" } # <asks> <defines>

# Every word on the screen, or nothing when it couldn't be read. It can't while something on it moves.
family_words() {
  local n words screen=/sdcard/stadig-family.xml
  for n in 1 2 3; do
    words=$($a shell "rm -f $screen; uiautomator dump $screen >/dev/null 2>&1; cat $screen 2>/dev/null" \
      | tr '<' '\n' | sed -n 's/.* text="\([^"][^"]*\)".*/\1/p')
    [[ -n $words ]] && { print -r -- "$words"; return }
    sleep 1
  done
}

# Macro has gone, and Lift stands as it stood, with nothing said of it.
family_unmoved() { local now=$(family_words); family_up && [[ -n $1 && $now == "$1" ]] } # <the words before>

# Neither app is installed again after the other: each asks for a permission only the other defines.
family_order() { # <first> <second>
  local -A apk=(Lift $apks[1] Macro $apks[2])
  print -r -- "-- $1 first, then $2"
  family_fresh
  family_install $apk[$1] || { family_is "$1 installs" false; return }
  if [[ $1 == Lift ]]; then family_open; sleep 3; family_home; fi
  family_install $apk[$2] $apks[3] || { family_is "$2 installs after it" false; return }
  family_is "Lift may read Macro" family_granted $lift $macro
  family_is "Macro may read Lift" family_granted $macro $lift
  family_gives profile core/profile.json "" 168
  family_is "Lift comes to the front and reads" family_comes_back
  family_is "and has Macro's profile as it came" family_has $lift core/profile.json profile
  local came=$(family_act read read)
  family_is "Macro reads Lift's (${came:-nothing})" test "$came" = core/profile.json
}

# What a force stop comes to is Android's to say, and differs by version: written down, not judged.
family_asked() {
  local was=$pid
  print -r -- "-- Macro force-stopped"
  family_home
  family_gives stopped core/profile.json "" 169
  $a shell am force-stop $macro
  family_open
  if family_within 10 family_has $lift core/profile.json stopped; then print "      API $api: it's read all the same"
  else print "      API $api: it isn't read"; fi
  family_is "Lift stays up" eval '[[ $pid == $was ]] && family_up'
}

# The welcome has a line of its own once there's a profile, the last on the page: on a short phone it's a scroll away, so the phone is twice
# its height for this one. The pictures leave the status bar out, whose clock could change meanwhile.
family_in_front() {
  local line="already here" size width bar told shown words took="it never showed"
  print -r -- "-- a file that changes with Lift in front"
  $a shell pm clear $lift >/dev/null; $a shell pm clear $macro >/dev/null
  size=$($a shell wm size | tr -d '\r' | sed -n 's/^Physical.*: *//p'); width=${size%x*}
  $a shell wm size ${width}x$(( ${size#*x} * 2 ))
  family_open; sleep 5
  words=$(family_words)
  family_is "the welcome says nothing of Macro yet" eval '[[ -n $words && $words != *$line* ]]'
  family_gives late core/profile.json "" 170
  bar=$(( ${size#*x} / 16 ))
  local picture="screencap | tail -c +$(( 17 + width * bar * 4 )) | md5sum | cut -c1-32"
  $a shell "n=0; while [ \$n -lt 30 ]; do p=\$($picture); echo \$(date +%s%N) \$p; sleep 0.2; n=\$((n + 1)); done" >$tmp/frames &
  sleep 0.5
  told=$(family_act tell told)
  wait $!
  # When the last change of the page had been drawn, in milliseconds; 0 for a page that never changed.
  shown=$(tr -d '\r' <$tmp/frames | awk '
    { at[NR] = $1; is[NR] = $2 }
    END { n = NR; while (n > 1 && is[n - 1] == is[NR]) n--; print (n > 1 ? substr(at[n], 1, 13) : 0) }')
  family_is "it's read" family_within 5 family_has $lift core/profile.json late
  family_is "the welcome says so" eval '[[ $(family_words) == *$line* ]]'
  (( told > 0 && shown > told )) && took="$(( shown - told )) ms"
  family_is "within two seconds ($took)" eval '(( told > 0 && shown > told && shown - told <= 2000 ))'
  $a shell wm size reset
}

# Section 1's table: what isn't as hoped leaves Lift what it had, and holds up nothing beside it.
family_odd_files() {
  local kind
  print -r -- "-- files that aren't as they should be"
  family_gives good core/profile.json "" 171
  family_gives plan apps/macroTrack/nutrition.json
  family_is "good ones first: Lift reads" family_comes_back
  family_is "and has the profile" family_has $lift core/profile.json good
  family_is "and the plan" family_has $lift apps/macroTrack/nutrition.json plan
  for kind in newer damaged odd big; do
    family_gives bad core/profile.json $kind 172
    family_is "a profile that's $kind: the rest is read" family_comes_back
    family_is "and Lift keeps the profile it had" family_has $lift core/profile.json good
    family_is "and stays up" family_up
  done
  for kind in damaged odd big; do
    family_gives bad apps/macroTrack/nutrition.json $kind
    family_is "a plan that's $kind: the rest is read" family_comes_back
    family_is "and Lift keeps the plan it had" family_has $lift apps/macroTrack/nutrition.json plan
    family_is "and stays up" family_up
  done
  # Only Macro writes it, so there's nothing of Lift's own to keep.
  family_gives newer apps/macroTrack/nutrition.json newer
  family_is "a plan from a newer Macro: the rest is read" family_comes_back
  family_is "and it's held as it came, for a Lift that can read it" family_has $lift apps/macroTrack/nutrition.json newer
  family_is "and Lift stays up" family_up
}

# Stopped as a process, Macro answers nothing, so Lift is in the middle of a call when it's ended: for five seconds, and then it gives up.
family_ended() {
  local its words asked waited
  print -r -- "-- Macro ended while it's read, and removed while Lift is open"
  family_gives good core/profile.json "" 173
  family_is "a good profile first" eval 'family_comes_back && family_has $lift core/profile.json good'
  words=$(family_words)
  family_home
  its=$(family_pid $macro)
  family_gives cut-off core/profile.json "" 174
  family_is "Macro's process is stopped" eval '[[ -n $its ]] && $a shell run-as $macro kill -STOP $its'
  asked=$EPOCHREALTIME
  family_open; sleep 2
  family_is "Lift waits for it" family_has $lift core/profile.json good
  $a shell am force-stop $macro
  waited=$(( EPOCHREALTIME - asked ))
  family_is "it's ended before Lift gives up on it (${waited[1,3]} s at most, of 5)" test $(( waited < 5 )) = 1
  sleep 2
  family_is "and Lift stays up and says nothing of it" family_unmoved "$words"
  family_is "the next time it's read" eval 'family_comes_back && family_has $lift core/profile.json cut-off'
  words=$(family_words)
  $a uninstall $macro >/dev/null; sleep 3
  family_is "it's removed, and Lift stays up and says nothing of it" family_unmoved "$words"
  family_home; family_open; sleep 3
  family_is "and comes back to the front without it" family_up
  family_is "with what it had" family_has $lift core/profile.json cut-off
}

# adb's shell is any other app here, with more rights than most.
family_strangers() {
  local app file said
  print -r -- "-- a stranger asks"
  family_install $apks[2] || { family_is "Macro installs again" false; return }
  for file in core/{profile,life-modes}.json apps/macroTrack/{nutrition,summary,scores}.json; do family_gives any $file; done
  # Set up, so that Lift has written its own.
  family_home; $a shell pm clear $lift >/dev/null
  family_open --esa args -skipOnboarding
  family_is "Lift is set up and has written its summary" family_within 20 family_holds $lift apps/liftTrack/summary.json
  for app file in $macro core/profile.json $macro core/life-modes.json $macro apps/macroTrack/nutrition.json $macro apps/macroTrack/summary.json \
    $macro apps/macroTrack/scores.json $lift core/profile.json $lift core/life-modes.json $lift core/calendar.json \
    $lift apps/liftTrack/summary.json $lift apps/liftTrack/scores.json; do
    # One that isn't there would be refused to anybody. The system's own refusal, for want of the permission, comes before the app's.
    if family_lacks $app $file; then family_make any core/life-modes.json && family_put $app $file any; fi
    said=$($a shell content read --uri content://$app.shared/$file 2>&1)
    family_is "${app:e} $file is refused" eval 'family_holds $app $file && [[ $said == *"Permission Denial"* && $said != *schemaVersion* ]]'
  done
}

family_dates() { $a shell "run-as $lift sh -c 'cd no_backup/shared && find . -type f | sort | while read f; do stat -c \"%n %y\" \$f; done'" }

family_settled() {
  local before n
  print -r -- "-- ten times to the front with nothing edited"
  # Some of its files were made up above, and it writes over those that aren't as it has them.
  for n in 1 2; do family_home; family_open; sleep 3; done
  before=$(family_dates)
  for n in {1..10}; do family_home; family_open; sleep 2; done
  family_is "no file's date has moved ($(print -r -- $before | wc -l | tr -d ' ') files)" eval '[[ -n $before && $before == "$(family_dates)" ]]'
}

# How many of an app's own libraries its process has loaded. ART's compiled code isn't one.
family_libraries() {
  local its=$(family_pid $1)
  [[ -n $its ]] || { print none; return }
  $a shell "run-as $1 cat /proc/$its/maps" | grep ' r-xp ' | grep $1 | grep -vc '/oat/'
}

# A process that was started to serve a file loads no Swift: this app was just opened, and is waiting for its first page.
family_serves_without_swift() {
  print -r -- "-- a process that only serves"
  family_home
  family_gives once core/profile.json "" 175
  $a shell am force-stop $lift; $a shell am force-stop $macro
  local came=$(family_act read read)
  family_is "Macro reads Lift's (${came:-nothing})" \
    test "$came" = "core/profile.json core/life-modes.json core/calendar.json apps/liftTrack/summary.json apps/liftTrack/scores.json"
  local serving=$(family_libraries $lift)
  family_is "Lift has loaded none of its libraries ($serving)" test "$serving" = 0
  # Started by Lift's first reading, which waits for the first screen, or two seconds. Then a moment to serve in.
  $a shell am force-stop $macro
  family_open
  family_within 15 family_runs $macro; sleep 1
  local opened=$(family_libraries $lift)
  family_is "and has them once it's open ($opened)" test ${opened/none/0} -gt 0
  serving=$(family_libraries $macro)
  family_is "Macro, which it has read, has loaded none ($serving)" test "$serving" = 0
  $a shell am start -W -n $macro/.MainActivity >/dev/null; sleep 5
  opened=$(family_libraries $macro)
  family_is "and has them once it's open ($opened)" test ${opened/none/0} -gt 0
  family_home
}

# A debug build beside a release, or anybody's own build. The key is made for this run and goes with its folder.
family_other_key() {
  print -r -- "-- Macro signed with another key"
  local pass=$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid) apk
  $JAVA_HOME/bin/keytool -genkeypair -keystore $tmp/key -storepass $pass -alias other -keyalg EC -dname CN=other -validity 2 >/dev/null 2>&1
  for apk in $apks[2,3]; do
    PASS=$pass $tools/apksigner sign --ks $tmp/key --ks-pass env:PASS --out $tmp/${apk:t} $apk >$tmp/signed 2>&1 \
      || { cat $tmp/signed; family_is "it can be signed again" false; return }
  done
  family_fresh
  family_install $apks[1] $tmp/${apks[2]:t} $tmp/${apks[3]:t} || { family_is "both install" false; return }
  family_is "both install" true
  family_gives theirs core/profile.json "" 176
  # Longer than a reading may take.
  family_open; sleep 8
  family_is "Lift stays up" family_up
  family_is "and has nothing of Macro's" family_lacks $lift core/profile.json
  family_is "Lift has one of its own" eval 'family_put $lift core/profile.json theirs && family_has $lift core/profile.json theirs'
  local came=$(family_act read read)
  family_is "Macro reads nothing of Lift's (${came:-nothing said})" test "$came" = NotThere
}

# Prints the path of Google's bundletool jar at BUNDLETOOL_VERSION, downloading it from its GitHub release the first
# time into Android/build/bundletool (git-ignored), and checks it against BUNDLETOOL_SHA256 before every use. Google
# publishes no checksum for it, so the pin is the SHA-256 GitHub records for the release's asset, which the
# downloaded jar matched. A jar that doesn't match is never kept.
bundletool_jar() {
  local dir=Android/build/bundletool jar sum
  jar=$dir/bundletool-all-$BUNDLETOOL_VERSION.jar
  if [[ ! -f $jar ]]; then
    print -u2 "== downloading bundletool $BUNDLETOOL_VERSION from $BUNDLETOOL_URL"
    mkdir -p $dir && curl -fsSL -o $jar.part $BUNDLETOOL_URL || { rm -f $jar.part; return 1 }
    mv $jar.part $jar
  fi
  sum=$(shasum -a 256 $jar | cut -d' ' -f1)
  if [[ $sum != $BUNDLETOOL_SHA256 ]]; then
    rm -f $jar
    print -u2 "bundletool's jar has SHA-256 $sum, not the pinned $BUNDLETOOL_SHA256: deleted it"
    return 1
  fi
  print -r -- $jar
}

# android_start_times [gradle-arg...]: how Stadig Lift's release build starts on this checkout's phone emulator, as medians of STARTS cold
# starts (10; the first of each isn't one of them): nobody set up, the sample lifter and two years of training, each without Stadig Macro and
# with it installed and closed. "first frame" is `am start -W`'s time, "first screen" Android's "Fully drawn", when there's a page to read.
# The two are taken in turn, and the third row is what Stadig Macro adds, start by start: a busy moment of the machine meets both, where one
# row after the other would only compare two moments. Then how long Lift takes to read Stadig Macro closed and open, and Lift's memory before
# and after a walk through its pages. A release build takes no launch arguments, so the debug build is filled first and the release, signed
# with the same debug key, installed over it. The Mac's load stands beside each. Both apps on that emulator are removed before and after.
# Arguments: Gradle's.
android_start_times() {
  local serial adb=$ANDROID_HOME/platform-tools/adb tools kind app
  local lift=dev.svindland.stadig.lift macro=dev.svindland.stadig.macro acts=dev.svindland.stadig.macro.test
  local starts=${STARTS:-10} host_swift=/usr/bin/swift
  local -A debug=(lift Android/lift/app/build/outputs/apk/debug/app-debug.apk macro Android/macro/app/build/outputs/apk/debug/app-debug.apk)
  local -A release=()
  [[ $starts == <1-> ]] || { print -u2 "STARTS is how many starts to take the median of, not '$starts'"; return 2 }
  [[ $OS == Linux ]] && host_swift=swift
  gradle_run :lift:app:assembleDebug :macro:app:assembleDebug :lift:app:assembleRelease :macro:app:assembleRelease "$@" || return 1
  tools=$ANDROID_HOME/build-tools/$(ls $ANDROID_HOME/build-tools | sort -V | tail -1)
  # The phone before the folder, so that whatever is stopped from there on is cleaned up in one way.
  serial=$(android_serial phone) && android_unboxed $serial || return 1
  local -a a=($adb -s $serial)
  local api=$($a shell getprop ro.build.version.sdk | tr -d '\r')
  local what="the start times" tmp failed=0 unclean=0 pid=0 again=0 installing=0 cleaned=0
  # As android_family's, which has why.
  setopt localoptions localtraps trapsasync posixtraps
  trap 'family_stopped 130' INT
  trap 'family_stopped 143' TERM
  trap 'family_stopped 129' HUP
  trap '' PIPE
  zmodload zsh/datetime && tmp=$(mktemp -d) || return 1
  {
    for app in lift macro; do
      release[$app]=$tmp/$app.apk
      $tools/apksigner sign --ks ${ANDROID_USER_HOME:-$HOME/.android}/debug.keystore --ks-pass pass:android --key-pass pass:android \
        --ks-key-alias androiddebugkey --out $release[$app] Android/$app/app/build/outputs/apk/release/app-release-unsigned.apk || return 1
    done
    # As the store of a phone they were restored to.
    print "== two years of training, on this machine"
    BIG_BACKUP_DIR=$tmp/years $host_swift test --package-path Packages/LiftEngine --filter writesTwoYearsToMeasureWith >$tmp/said 2>&1 \
      && [[ -f $tmp/years/two-years.sqlite ]] || { tail -40 $tmp/said; return 1 }
    print "== Stadig Lift's release build, API $api: medians of $starts cold starts, in milliseconds (least to most)"
    printf '%-46s %-22s %-22s %s\n' "" "first frame" "first screen" load
    for kind in new sample years; do
      start_filled $kind && start_macro && start_pairs "$(start_named $kind)" || (( failed++ ))
    done
    start_filled sample && start_macro && start_readings || (( failed++ ))
    start_memory || (( failed++ ))
  } always {
    (( cleaned )) || family_clean || unclean=1
  }
  (( failed == 0 )) || print -u2 "== $failed of them couldn't be measured"
  return $(( failed || unclean ))
}

start_named() { case $1 in new) print "nobody set up" ;; sample) print "the sample lifter" ;; years) print "two years" ;; esac }

# Lift alone on the phone, released, over what the debug build was given: nothing, the sample lifter's three weeks or two years.
start_filled() { # new|sample|years
  family_fresh
  family_install $debug[lift] || return 1
  case $1 in
    new) ;;
    sample)
      $a shell am start -W -n $lift/.MainActivity --esa args -seedSampleData >/dev/null 2>&1
      family_within 30 family_holds $lift apps/liftTrack/scores.json || return 1 ;;
    years)
      # Opened first, for the folder.
      $a shell am start -W -n $lift/.MainActivity >/dev/null 2>&1
      family_within 30 eval '$a shell "run-as $lift ls no_backup/lift.sqlite" >/dev/null 2>&1' || return 1
      $a shell am force-stop $lift
      $a push $tmp/years/two-years.sqlite /data/local/tmp/stadig-family.json >/dev/null 2>&1 \
        && $a shell "run-as $lift sh -c 'rm -f no_backup/lift.sqlite-wal no_backup/lift.sqlite-shm && cat /data/local/tmp/stadig-family.json > no_backup/lift.sqlite'" \
        || return 1 ;;
  esac
  family_home
  $a shell am force-stop $lift
  family_install $release[lift] || return 1
  [[ $1 == years ]] || return 0
  # The one question they haven't been asked yet, whether their gym has a sauna, is over Today until it's answered.
  $a shell am start -W -n $lift/.MainActivity >/dev/null 2>&1
  start_tap Neither || return 1
  sleep 2
  $a shell am force-stop $lift
}

# Stadig Macro beside it, released, closed, and with files to read.
start_macro() {
  local at
  family_install $debug[macro] || return 1
  for at in core/profile core/life-modes apps/macroTrack/{nutrition,summary,scores}; do
    family_make ${at:t} $at.json && family_put $macro $at.json ${at:t} || return 1
  done
  family_install $release[macro] && $a shell am force-stop $macro
}

# One cold start: the time to the first frame and to the first screen, or nothing when Android didn't say.
start_once() {
  local since frame screen n
  $a shell am force-stop $lift; $a shell am force-stop $macro
  # Nobody is set up at the very first start alone: from the second, what Stadig Macro shared is in the folder already.
  [[ $kind == new ]] && $a shell pm clear $lift >/dev/null
  sleep 1
  since=$($a shell date +%s.%N | tr -d '\r')
  frame=$($a shell am start -W -n $lift/.MainActivity | tr -d '\r' | sed -n 's/^TotalTime: //p')
  for n in {1..40}; do
    # "+1s52ms", or "+947ms".
    screen=$($a shell "logcat -d -T $since -s ActivityTaskManager:I" | tr -d '\r' \
      | sed -n "s/.*Fully drawn $lift\/.*: +\(.*\)ms.*/\1/p" | tail -1)
    [[ -n $screen ]] && break
    sleep 0.25
  done
  [[ -n $frame && -n $screen ]] || return 1
  [[ $screen == *s* ]] && screen=$(( ${screen%s*} * 1000 + ${screen#*s} ))
  print $frame $screen
}

# Stadig Macro on or off for the person of the phone, and whether it is: on a phone that refused, both rows would measure the same thing and
# find no difference. Off, no app finds its provider, which is all Lift goes by: as if it weren't installed.
start_switch() { # with|without
  local how=enable list=-e
  [[ $1 == without ]] && how=disable-user list=-d
  $a shell pm $how --user 0 $macro >/dev/null 2>&1
  $a shell pm list packages $list --user 0 $macro 2>/dev/null | tr -d '\r' | grep -qx "package:$macro"
}

# Without Stadig Macro and with it, one start of each in turn, whichever went last going first.
start_pairs() { # <what>
  local n one which want=tab.today load=$(start_load)
  local -A frames=() screens=() last=()
  local -a more=()
  # So that no other page's time is taken for this one's.
  [[ $kind == new ]] && want=onboarding.next
  for (( n = 0; n <= starts; n++ )); do
    for which in $( (( n % 2 )) && print with without || print without with ); do
      start_switch $which || { print "$1, $which Stadig Macro: the phone didn't switch it"; return 1 }
      one=($(start_once)) || { print "$1: Android didn't say when it was drawn"; return 1 }
      if (( n == 0 )); then
        [[ -n $(start_at $want) ]] || { print "$1, $which Stadig Macro: it opened without $want"; return 1 }
        continue
      fi
      frames[$which]+=" $one[1]" screens[$which]+=" $one[2]" last[$which]=$one[2]
    done
    (( n )) && more+=($(( last[with] - last[without] )))
  done
  printf '%-46s %-22s %s\n' "$1" "$(start_median ${=frames[without]})" "$(start_median ${=screens[without]})"
  printf '%-46s %-22s %-22s %s\n' "$1, with Stadig Macro" "$(start_median ${=frames[with]})" "$(start_median ${=screens[with]})" \
    "$load to $(start_load)"
  printf '%-46s %-22s %s\n' "  which is more, start by start" "" "$(start_median $more)"
}

# The middle one of the numbers, and the least and the most.
start_median() {
  local -a all=($(print -l -- $@ | sort -n))
  local middle=$(( ($#all + 1) / 2 )) half=$(( $#all / 2 + 1 ))
  print "$(( (all[middle] + all[half]) / 2 )) ($all[1] to $all[-1])"
}

start_load() { uptime | sed 's/.*averages*: *//; s/[ ,].*//' }

# How long Lift takes to read Stadig Macro, from asking to Swift's answer, by its own word: closed, and then open with nothing changed.
start_readings() {
  local n one said since load=$(start_load)
  local -a closed=() open=() news=()
  $a shell setprop log.tag.SharedFiles DEBUG
  for (( n = 0; n <= starts; n++ )); do
    $a shell am force-stop $lift; $a shell am force-stop $macro
    sleep 1
    one=($(start_read)) || { print "a closed Stadig Macro wasn't read"; return 1 }
    (( n )) && closed+=($one[1]) news+=($one[2])
  done
  printf '%-46s %-22s %s files new, load %s\n' "Stadig Macro read, closed" "$(start_median $closed)" "${(j:, :)${(@u)news}}" "$load to $(start_load)"
  load=$(start_load) news=()
  for (( n = 0; n <= starts; n++ )); do
    $a shell am start -W -n $macro/.MainActivity >/dev/null 2>&1
    sleep 2
    one=($(start_read)) || { print "an open Stadig Macro wasn't read"; return 1 }
    (( n )) && open+=($one[1]) news+=($one[2])
  done
  printf '%-46s %-22s %s files new, load %s\n' "Stadig Macro read, open, nothing changed" "$(start_median $open)" "${(j:, :)${(@u)news}}" "$load to $(start_load)"
  $a shell 'setprop log.tag.SharedFiles ""'
}

# Lift comes to the front and reads: how many milliseconds, and how many files were new to it.
start_read() {
  local since n said
  since=$($a shell date +%s.%N | tr -d '\r')
  $a shell am start -W -n $lift/.MainActivity >/dev/null 2>&1
  for n in {1..40}; do
    said=$($a shell "logcat -d -T $since -s SharedFiles:D" | tr -d '\r' | sed -n 's/.*Read in \([0-9]*\) ms, \([0-9]*\) of .*/\1 \2/p' | tail -1)
    [[ -n $said ]] && { print $said; return 0 }
    sleep 0.25
  done
  return 1
}

# Lift's memory with the sample lifter: opened, after its four tabs, Settings, a day and a session, and back at Today.
start_memory() {
  local id
  $a shell am force-stop $lift
  # Or the first Start asks, over the page.
  $a shell pm grant $lift android.permission.POST_NOTIFICATIONS 2>/dev/null
  $a shell am start -W -n $lift/.MainActivity >/dev/null 2>&1
  sleep 5
  start_kept "Memory on Today, just opened"
  for id in today.settings BACK tab.plan plan.day BACK tab.progress progress.shape BACK tab.body tab.today today.startSession session.minimize \
    tab.plan tab.progress tab.body tab.today; do
    if [[ $id == BACK ]]; then $a shell input keyevent KEYCODE_BACK; else start_tap $id || { print "$id isn't on the screen"; return 1 }; fi
    sleep 2
  done
  start_kept "Memory on Today, after the walk"
}

start_kept() {
  $a shell dumpsys meminfo $lift | tr -d '\r' | awk -v what="$1" '
    /^ *Native Heap: /{native=$3} /^ *Java Heap: /{java=$3} /^ *Code: /{code=$2} /^ *TOTAL PSS: /{total=$3}
    END{printf "%-46s %.0f MB in all (Java %.0f, native %.0f, code %.0f)\n", what, total/1000, java/1000, native/1000, code/1000}'
}

# Where on the screen what has the id is, which is its test tag, or in a sheet, whose ids Android isn't told, what has the words; nothing
# when it isn't there.
start_at() { # <id or words>
  local screen=/sdcard/stadig-family.xml
  $a shell "rm -f $screen; uiautomator dump $screen >/dev/null 2>&1; cat $screen 2>/dev/null" | python3 -c '
import re, sys
for node in re.findall(r"<node [^>]*>", sys.stdin.read()):
    if any(f"{what}=\"{sys.argv[1]}\"" in node for what in ("resource-id", "text", "content-desc")):
        left, top, right, bottom = map(int, re.search(r"bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node).groups())
        if right > left and bottom > top + 8:
            print((left + right) // 2, (top + bottom) // 2)
            break' $1
}

# Taps it, moving the page up to it if need be.
start_tap() { # <id or words>
  local n at
  for n in {1..8}; do
    at=$(start_at $1)
    [[ -n $at ]] && { $a shell input tap ${=at}; return 0 }
    (( n > 2 )) && $a shell input swipe 160 420 160 220 300
    sleep 1
  done
  return 1
}

# Prints, for Stadig Lift's phone and Wear apps, what Play would send one device of each ABI, and how much of that
# is the Swift. It builds the release app bundles, has bundletool make the APKs Play would make from them (signed
# with the debug key: the release build has no signing of its own yet) and asks it for each ABI's download size,
# smallest and largest (they differ by screen density and language splits). The Swift share is that ABI's set of
# the libraries :swift builds (the bridge, the Swift runtime, Foundation and ICU), as the bundle packs them, zipped at
# -9: near what they add to the download. "Installed" is the same set unpacked, as it sits on the device.
# MB is 1,000,000 bytes. Not in CI: the first release build of the Swift takes about 17 minutes.
android_size() {
  local jar java=$JAVA_HOME/bin/java keystore=${ANDROID_USER_HOME:-$HOME/.android}/debug.keystore
  local work app label aab abi min max zipped unpacked name tool
  local row='%-6s %-12s %15s %15s %19s %16s\n'
  local -a jvm=() swift_dirs names abis
  # Before any build: the bundle's libraries are zipped and unzipped here, and bundletool's jar is checked with shasum.
  for tool in zip unzip shasum; do
    command -v $tool >/dev/null || { print -u2 "android-size needs $tool (macOS ships it; on Linux: apt-get install zip unzip perl)"; return 1 }
  done
  [[ -x $java ]] || { print -u2 "No JDK (Scripts/build.sh android-doctor says how)"; return 1 }
  # bundletool's protobuf calls sun.misc.Unsafe, which JDK 23 and later warn about on every run.
  (( $(java_major) >= 23 )) && jvm=(--sun-misc-unsafe-memory-access=allow)
  jar=$(bundletool_jar) || return 1
  print "== the release bundles (the Swift's first release build takes about 17 minutes)"
  gradle_run -q :lift:app:bundleRelease :lift:wear:bundleRelease || return 1
  # Android's tools make the debug key on the first debug build.
  [[ -f $keystore ]] || { print -u2 "No debug key at $keystore: run Scripts/build.sh android-build once to make it"; return 1 }
  # A folder of its own, so two runs (or two checkouts) never share one, removed when the function returns.
  work=$(mktemp -d "${TMPDIR:-/tmp}/stadig-size.XXXXXX") || return 1
  setopt localtraps
  trap "[[ -n ${(q)work} ]] && rm -rf ${(q)work}" EXIT
  # Ctrl-C and kill don't run the EXIT trap in a function, so they remove it too, and the run still ends non-zero.
  trap "[[ -n ${(q)work} ]] && rm -rf ${(q)work}; return 130" INT
  trap "[[ -n ${(q)work} ]] && rm -rf ${(q)work}; return 143" TERM

  print "\nWhat one device downloads, from bundletool $BUNDLETOOL_VERSION's get-size (MB = 1,000,000 bytes)"
  printf $row app ABI 'download (min)' 'download (max)' 'Swift .so (zip -9)' 'Swift installed'
  for app in app wear; do
    label=phone; [[ $app == wear ]] && label=Wear
    aab=Android/lift/$app/build/outputs/bundle/release/$app-release.aab
    [[ -f $aab ]] || { print -u2 "No bundle at $aab"; return 1 }
    $java $jvm -jar $jar build-apks --bundle=$aab --output=$work/$app.apks --overwrite --ks=$keystore \
      --ks-pass=pass:android --ks-key-alias=androiddebugkey --key-pass=pass:android || return 1
    # The wear app has no x86_64 build (R19); every other ABI the build makes must have a split.
    abis=(${=ANDROID_ABIS//,/ })
    [[ $app == wear ]] && abis=(${abis:#x86_64})
    mkdir -p $work/$app-apks && unzip -q -o $work/$app.apks -d $work/$app-apks || return 1
    size_check_splits $work/$app-apks $abis || return 1
    $java $jvm -jar $jar get-size total --apks=$work/$app.apks --dimensions=ABI >$work/$app.csv || return 1
    unzip -q -o $aab 'base/lib/*' -d $work/$app || return 1
    # The CSV is "ABI,MIN,MAX" and a row per ABI the bundle has.
    while IFS=, read -r abi min max || [[ -n $abi ]]; do
      max=${max%$'\r'}
      [[ $abi == ABI ]] && continue
      # The Swift libraries are the ones :swift built for this ABI, taken from the bundle (stripped, as they ship).
      swift_dirs=(Android/swift/build/generated/jniLibs/buildSwiftRelease*/$abi(N/))
      names=(${swift_dirs[1]:-/nonexistent}/*.so(N:t))
      (( ${#names} )) || { print -u2 "$label: the bundle has an $abi split with no Swift in it, so a device with only $abi couldn't start the app"; return 1 }
      for name in $names; do
        [[ -f $work/$app/base/lib/$abi/$name ]] || { print -u2 "$label: $name isn't in the bundle's $abi libraries"; return 1 }
      done
      zip -q -9 -j $work/$app-$abi.zip $work/$app/base/lib/$abi/${^names} || return 1
      zipped=$(wc -c <$work/$app-$abi.zip)
      unpacked=$(cat $work/$app/base/lib/$abi/${^names} | wc -c)
      printf $row $label $abi "$(megabytes $min)" "$(megabytes $max)" "$(megabytes $zipped)" "$(megabytes $unpacked)"
    done <$work/$app.csv
  done
}

# With the SDK and the JDK found above. In this process's place, so that a Ctrl-C reaches it alone and it can take the app off the watch.
android_watch_check() { exec $HERE/watch-check.sh "$@" }

# size_check_splits <apks-folder> <abi>...: fails, naming each ABI that has no split APK in the folder bundletool's
# .apks unpacked to. bundletool names a split after its ABI with "-" as "_" (splits/base-arm64_v8a.apk).
size_check_splits() {
  local dir=${1:-} abi
  local -a found missing=()
  shift
  (( $# )) || { print -u2 "Usage: size_check_splits <apks-folder> <abi>..."; return 2 }
  for abi in "$@"; do
    found=($dir/**/*-${abi//-/_}.apk(N))
    (( ${#found} )) || missing+=($abi)
  done
  (( ${#missing} == 0 )) || { print -u2 "No split APK for ${(j: and :)missing} in $dir: the bundle has no such ABI, so a device with it couldn't install the app"; return 1 }
}

# Bytes as megabytes (1,000,000 bytes) to one decimal.
megabytes() { printf '%.1f MB' $(( $1 / 1e6 )) }

# The bridge's Swift tests (Android/bridge), on this machine, with the host's swift as the other packages'
# tests are (Xcode's here; on Linux the one on PATH). No JDK is needed: swift-java's plugin carries its own
# JNI headers and looks for JAVA_HOME only to compile Java callbacks, which neither core uses.
# Each core's tests are a process of their own: both change TZ, which belongs to the whole process, and SwiftPM puts
# every test target in one. Arguments go to a single run instead (`--filter LiftCoreTests`), so name one core's tests.
# STRICT=1 makes warnings errors.
android_bridge_test() {
  local host_swift=/usr/bin/swift flags=() core failed=0
  [[ $OS == Linux ]] && host_swift=swift
  (( ${STRICT:-0} )) && flags=(-Xswiftc -warnings-as-errors)
  if (( $# )); then
    $host_swift test --package-path Android/bridge $flags "$@"
    return $?
  fi
  for core in LiftCore MacroCore; do
    print "== $core"
    $host_swift test --package-path Android/bridge $flags --filter ${core}Tests || failed=1
  done
  return $failed
}

# Takes the bridge's scratch folder, and keeps it until this process ends; says so when it has to wait for another
# to finish. Gradle runs modules side by side, and :swift, :macro:swift and :swiftkit-core all send SwiftPM there. SwiftPM
# has a lock of its own in the folder, which held except when two started together on a new checkout, with no folder yet:
# a build and a resolve cloned the same packages at once, and the resolve failed. This one sits beside the folder, so it
# is there first, and deleting the folder doesn't lose it.
bridge_lock() {
  local lock=/tmp/system-android-$(checkout_id)/bridge.lock
  if zmodload zsh/system && mkdir -p ${lock:h} && : >>$lock; then
    # Without a wait first: when it's taken, zsh's own words for that ("resource temporarily unavailable") read as an error.
    zsystem flock -t 0 $lock 2>/dev/null && return 0
    print -u2 "Waiting for another Swift build of this checkout to finish ($lock)"
    zsystem flock $lock && return 0
  fi
  print -u2 "Couldn't lock $lock"
  return 1
}

# Whether a package SwiftPM checked out still has every file of its revision. A folder git can't read has not, whatever is left in it. Git is
# told where the repository is, or it would answer for the one around it.
checkout_whole() { # <checkout>
  local lost
  lost=$(git --git-dir=$1/.git --work-tree=$1 diff --name-only --diff-filter=D HEAD 2>&1) && [[ -z $lost ]]
}

# Whether Android/bridge/.build, this Mac's own build of the bridge, has every package Package.resolved names, at its revision and whole, and
# SwiftPM's record of them.
bridge_has_all() {
  local name revision pins checkouts=Android/bridge/.build/checkouts
  [[ -f Android/bridge/.build/workspace-state.json ]] || return 1
  pins=$(python3 -c 'import json, sys
for pin in json.load(open(sys.argv[1]))["pins"]: print(pin["location"].rstrip("/").split("/")[-1].removesuffix(".git"), pin["state"]["revision"])' \
    Android/bridge/Package.resolved) && [[ -n $pins ]] || return 1
  while read -r name revision; do
    [[ $(git --git-dir=$checkouts/$name/.git rev-parse HEAD 2>/dev/null) == $revision ]] && checkout_whole $checkouts/$name || return 1
  done <<<$pins
}

# Puts back the packages in the bridge's scratch folder when they have lost files, where SwiftPM would only stop at a manifest it can't read.
# macOS empties /tmp at midnight of the files nobody has read for three days, and leaves the folders. They're copied from Android/bridge/.build
# when that has them all, and are otherwise got again as for a first build. SwiftPM's record of what it checked out goes with them: without it,
# it asks each package's server again, however whole they are. What was compiled stays: the build makes again what it misses.
bridge_mended() { # <scratch folder>
  local scratch=$1 checkout store lost=0
  [[ -d $scratch/checkouts ]] || return 0
  [[ -f $scratch/workspace-state.json ]] || lost=1
  for checkout in $scratch/checkouts/*(N/); do checkout_whole $checkout || { lost=1; break }; done
  (( lost )) || return 0
  rm -rf $scratch/checkouts $scratch/repositories $scratch/workspace-state.json || return 1
  if ! bridge_has_all; then
    print -u2 "== $scratch had lost files of the packages the bridge builds with: getting them again, as for a first build"
    return 0
  fi
  print -u2 "== $scratch had lost files of the packages the bridge builds with: copying them from Android/bridge/.build"
  cp -R Android/bridge/.build/{checkouts,repositories,workspace-state.json} $scratch/ || return 1
  # A checkout has its history in the repository beside it, and names that by its whole path.
  for checkout in $scratch/checkouts/*(N/); do
    store=$scratch/repositories/${$(git --git-dir=$checkout/.git config remote.origin.url):t}
    # Replaced, not written over: SwiftPM leaves the file read-only.
    [[ -d $store/objects ]] && rm -f $checkout/.git/objects/info/alternates && print -r -- $store/objects >$checkout/.git/objects/info/alternates \
      && git --git-dir=$checkout/.git config remote.origin.url $store || return 1
  done
}

# Builds one app's core (a library of Android/bridge) for one ABI with the Swift SDK for Android, in debug or release or as a
# release that keeps DEBUG (`optimized`: the speed of what ships, with the seeds a measurement starts from), and copies what
# an app packs into <jni-folder>/<abi>: lib<core>.so and the libraries it needs in turn, found from its NEEDED entries as
# android_test finds a test runner's (swift-java's, the Swift runtime, Foundation and ICU, libc++_shared). With a fifth
# argument, also copies the Java classes jextract generated into that folder.
# The :swift (LiftCore) and :macro:swift (MacroCore) Gradle modules call it, once per ABI. Both cores, every ABI and
# debug and release share one scratch folder, so swift-java's tools for this Mac are built once; `optimized` has its own, or a
# release would be packed from objects built with DEBUG.
# Arguments: LiftCore|MacroCore <abi> debug|release|optimized <jni-folder> [<java-folder>]
android_bridge_build() {
  local core=${1:-} abi=${2:-} config=${3:-} jni=${4:-} java=${5:-} swift_bin=$(android_swift) triple bin
  local scratch=/tmp/system-android-$(checkout_id)/bridge
  local -a defines=()
  [[ ($core == LiftCore || $core == MacroCore) && $config == (debug|release|optimized) && -n $jni ]] \
    || { print -u2 "Usage: android_bridge_build LiftCore|MacroCore <abi> debug|release|optimized <jni-folder> [<java-folder>]"; return 2 }
  [[ $config == optimized ]] && config=release scratch+=-optimized defines=(-Xswiftc -DDEBUG)
  triple=$(android_triple $abi) || return 2
  [[ -x $swift_bin ]] || { print -u2 "No Swift $SWIFT_ANDROID_VERSION toolchain (Scripts/build.sh android-doctor says how)"; return 1 }
  local ndk=$(ndk_home)
  [[ -d $ndk ]] || { print -u2 "No Android NDK at $ndk: install NDK r$ANDROID_NDK_MAJOR first (Scripts/build.sh android-doctor says how)"; return 1 }
  local -a args=(--package-path Android/bridge --scratch-path $scratch --swift-sdk $SWIFT_ANDROID_SDK_ID --triple $triple
    -c $config --product $core -Xswiftc -warnings-as-errors $defines)
  local jextract=$scratch/plugins/outputs/bridge/$core/destination/JExtractSwiftPlugin
  bridge_lock && bridge_mended $scratch || return 1
  print "== $core ($triple, $config${defines:+ with DEBUG})"
  # jextract writes its Java into the plugin's folder and never clears it, so a class Swift no longer has (M1's
  # SetPrompt.java) would survive in it and be copied into the app. Cleared only when a Java folder is asked for:
  # the plugin's next run, in this build, writes it again.
  [[ -n $java ]] && rm -rf $jextract
  # swift-java's build runs `swift frontend -print-static-build-config`, taking swift from PATH. Building with
  # this toolchain sets DEVELOPER_DIR to it, and /usr/bin/swift, which hands over to xcrun, fails there (the
  # toolchain has no xcrun), so the toolchain's own swift goes first on PATH, for this command only. The build looks for
  # an NDK by itself unless told of one: it gets the one stage_libraries and AGP use.
  # Tried once more when it says there's no NDK: Swift Build can lose the one it already found while it runs. The likely
  # cause, not a known one, is a cache the system empties when memory is short, and ANDROID_NDK_HOME doesn't prevent it.
  local log=${scratch:h}/bridge-build.log attempt code
  for attempt in 1 2; do
    PATH=${swift_bin:h}:$PATH ANDROID_NDK_HOME=$ndk $swift_bin build $args 2>&1 | tee $log
    code=$pipestatus[1]  # swift's own: the pipe's is tee's
    (( code == 0 )) && break
    (( attempt == 1 )) && grep -qF "No Android NDK is installed at any of the standard locations" $log || return $code
    print -u2 "The Swift build lost the Android NDK it had found (it is at $ndk): trying once more"
  done
  bin=$(PATH=${swift_bin:h}:$PATH ANDROID_NDK_HOME=$ndk $swift_bin build $args --show-bin-path) || return 1
  rm -rf $jni/$abi && mkdir -p $jni/$abi || return 1
  cp -f $bin/lib$core.so $jni/$abi/ || return 1
  stage_libraries $triple $jni/$abi $bin/lib$core.so || return 1
  if [[ -n $java ]]; then
    local generated=$jextract/src/generated/java
    [[ -d $generated ]] || { print -u2 "jextract wrote no Java at $generated"; return 1 }
    rm -rf $java && mkdir -p $java && cp -R $generated/. $java/ || return 1
  fi
}

# Copies swiftkit-core, the Java classes jextract's code calls (SwiftArena, SwiftError and the rest), out of
# the swift-java checkout the bridge resolves to, into <folder>/java and <folder>/resources, once that
# checkout is SWIFT_JAVA_VERSION's tag. swift-java doesn't publish swiftkit-core to Maven Central, so the
# :swiftkit-core Gradle module compiles it from here: the same revision as the jextract that wrote the Java
# calling it. Arguments: <folder>
android_swiftkit_sources() {
  local out=${1:-} swift_bin=$(android_swift) scratch=/tmp/system-android-$(checkout_id)/bridge checkout tag
  [[ -n $out ]] || { print -u2 "Usage: android_swiftkit_sources <folder>"; return 2 }
  [[ -x $swift_bin ]] || { print -u2 "No Swift $SWIFT_ANDROID_VERSION toolchain (Scripts/build.sh android-doctor says how)"; return 1 }
  bridge_lock && bridge_mended $scratch || return 1
  $swift_bin package resolve --package-path Android/bridge --scratch-path $scratch || return 1
  checkout=$scratch/checkouts/swift-java
  tag=$(git -C $checkout describe --tags --exact-match 2>/dev/null)
  [[ $tag == $SWIFT_JAVA_VERSION ]] || { print -u2 "swift-java resolved to ${tag:-an untagged revision}, not $SWIFT_JAVA_VERSION (Android/bridge/Package.resolved)"; return 1 }
  rm -rf $out && mkdir -p $out || return 1
  cp -R $checkout/SwiftKitCore/src/main/java $checkout/SwiftKitCore/src/main/resources $out/
}

# Deletes what Android work leaves behind for checkouts that are gone: their emulators (stopped first, since an
# AVD in use can't be deleted), their AVDs (Stadig_Android_<checkout>, Stadig_AndroidMin_<checkout> and Stadig_Wear_<checkout>) and their
# /tmp/system-android-<checkout> folders. Scripts/build.sh prune calls it with the ids of the checkouts that are
# still there, this one among them; nothing named for one of those, and nothing not named Stadig_…, is touched.
# DRY_RUN=1 lists and deletes nothing. Prints a line per thing found, and nothing at all when there's none, as on a
# machine without the Android SDK. Arguments: <live checkout id>...
android_prune() {
  local dry=${DRY_RUN:-0} ck=$(checkout_id) adb=$ANDROID_HOME/platform-tools/adb
  local avdmanager=$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager serial name file tries failed=0
  local -a live=($@) names=()
  # Without this checkout among them the list is wrong, and going on would take this checkout's own.
  (( ${live[(Ie)$ck]} )) || { print -u2 "   this checkout ($ck) isn't among the live ones: deleting nothing"; return 1 }
  if [[ -x $adb ]]; then
    for serial in ${(f)"$($adb devices 2>/dev/null | sed -n 's/^\(emulator-[0-9]*\)[[:space:]].*/\1/p')"}; do
      name=$($adb -s $serial emu avd name 2>/dev/null | head -1 | tr -d '\r')
      [[ $name =~ '^Stadig_(Android|AndroidMin|Wear)_([0-9a-f]{6})$' ]] || continue
      (( ${live[(Ie)$match[2]]} )) && continue
      print "   emulator $serial ($name)"
      (( dry )) && continue
      $adb -s $serial emu kill >/dev/null 2>&1 || failed=1
      # It lets go of its AVD a moment after it leaves adb's list.
      tries=0
      while (( tries++ < 30 )) && $adb -s $serial get-state >/dev/null 2>&1; do sleep 1; done
      sleep 2
    done
  fi
  # An AVD is a folder and an .ini beside it; either can be left without the other.
  names=($ANDROID_AVD_HOME/Stadig_*.(avd|ini)(N:t:r))
  for name in ${(u)names}; do
    [[ $name =~ '^Stadig_(Android|AndroidMin|Wear)_([0-9a-f]{6})$' ]] || continue
    (( ${live[(Ie)$match[2]]} )) && continue
    # An emulator adb doesn't list (its server restarted, and it only looks for emulators on low ports) still has
    # the AVD open: deleting it under a running emulator would break that emulator, so it stays, said.
    if ps -Ao args= | grep -qE -- "-avd $name( |\$)"; then
      print "   AVD $name, left: an emulator adb can't reach is running it (stop that process, then prune again)"
      (( dry )) || failed=1
      continue
    fi
    print "   AVD $name"
    (( dry )) && continue
    if [[ -f $ANDROID_AVD_HOME/$name.ini && -x $avdmanager && -n ${JAVA_HOME:-} ]]; then
      $avdmanager delete avd -n $name >/dev/null || failed=1
    else
      # No avdmanager, or half an AVD it wouldn't know: its files are all there is.
      rm -rf $ANDROID_AVD_HOME/$name.avd $ANDROID_AVD_HOME/$name.ini || failed=1
    fi
  done
  for file in /tmp/system-android-*(N); do
    [[ ${file:t} =~ '^system-android-([0-9a-f]{6})$' ]] || continue
    (( ${live[(Ie)$match[1]]} )) && continue
    print "   $file"
    (( dry )) || rm -rf $file || failed=1
  done
  return $failed
}

# Where swiftpm keeps the installed Swift SDK for Android.
sdk_bundle() {
  local root=${SWIFTPM_SDKS_DIR:-$HOME/Library/org.swift.swiftpm/swift-sdks}
  [[ $OS == Linux ]] && root=${SWIFTPM_SDKS_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/swiftpm/swift-sdks}
  print $root/$SWIFT_ANDROID_SDK_ID.artifactbundle
}

# The newest NDK of the pinned major under the SDK, unless ANDROID_NDK_HOME says where it is. Newest by number
# (n), as build-logic's newestRelease compares them: by name, 30.0.9 would beat 30.0.16248370.
ndk_home() {
  [[ -n ${ANDROID_NDK_HOME:-} ]] && { print $ANDROID_NDK_HOME; return }
  local dirs=($ANDROID_HOME/ndk/$ANDROID_NDK_MAJOR.*(N/nOn))
  print ${dirs[1]:-$ANDROID_HOME/ndk/$ANDROID_NDK_MAJOR}
}

# A JDK 17 or newer: JAVA_HOME, Android Studio's bundled one (in /Applications or, when installed
# without admin rights, ~/Applications), or Homebrew's openjdk@17. The macOS
# /usr/bin/java is a stub that has no runtime, so it never counts.
java_home() {
  local home major
  for home in ${JAVA_HOME:-} "/Applications/Android Studio.app/Contents/jbr/Contents/Home" "$HOME/Applications/Android Studio.app/Contents/jbr/Contents/Home" /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home /usr/lib/jvm/*(N/On); do
    [[ -n $home && -x $home/bin/java ]] || continue
    major=$("$home/bin/java" -version 2>&1 | sed -n '1s/.*version "\([0-9]*\).*/\1/p')
    (( ${major:-0} >= 17 )) && { print -r -- $home; return }
  done
  return 1
}

# The SDK's own script makes swift-android/ndk-sysroot out of symlinks into the NDK and links the
# NDK's clang resources into the SDK; without it builds can't find the sysroot. It clears and
# relinks, so running it again is safe. Rerun it after the NDK changes.
android_setup() {
  local ndk=$(ndk_home) bundle=$(sdk_bundle)
  if [[ ! -f $ndk/source.properties ]]; then
    print -u2 "No Android NDK at $ndk: install NDK r$ANDROID_NDK_MAJOR first (Scripts/build.sh android-doctor says how)"
    return 1
  fi
  if [[ ! -x $bundle/swift-android/scripts/setup-android-sdk.sh ]]; then
    print -u2 "The Swift SDK for Android isn't installed at $bundle (Scripts/build.sh android-doctor says how)"
    return 1
  fi
  ANDROID_NDK_HOME=$ndk $bundle/swift-android/scripts/setup-android-sdk.sh
}

# What a build needs (the toolchain, the SDK, the NDK and a JDK) is always checked. The argument says how much
# more: "build" stops there (CI's build job has no emulator), "phone" adds the emulator and the phone's image at
# ANDROID_TEST_ABI, and none also the watch's.
android_doctor() {
  local scope=${1:-all}
  [[ $scope == (all|build|phone) ]] || { print -u2 "Usage: android_doctor [build|phone]"; return 2 }
  local missing=() swift_bin version home ndk tool revision name package bin image
  swift_bin=$(android_swift)

  if [[ ! -x $swift_bin ]]; then
    if [[ $OS == Linux ]]; then
      missing+=("the Swift $SWIFT_ANDROID_VERSION toolchain is not on PATH: install it from swift.org (swiftly install $SWIFT_ANDROID_VERSION)")
    else
      missing+=("the Swift $SWIFT_ANDROID_VERSION toolchain is missing at $TOOLCHAIN_DIR: curl -fLo /tmp/swift-toolchain.pkg $SWIFT_TOOLCHAIN_PKG_URL && pkgutil --check-signature /tmp/swift-toolchain.pkg, then, only if that says it is signed by Swift Open Source (team V9AUD2URP3, the team that signs the toolchain), installer -pkg /tmp/swift-toolchain.pkg -target CurrentUserHomeDirectory")
    fi
  else
    version=$($swift_bin --version 2>&1 | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -1)
    if [[ $version != $SWIFT_ANDROID_VERSION ]]; then
      missing+=("the toolchain at $swift_bin is Swift ${version:-of unknown version}, but the Swift SDK for Android needs $SWIFT_ANDROID_VERSION (Swift ${version:-?} against $SWIFT_ANDROID_VERSION): unset SWIFT_ANDROID_TOOLCHAIN, or point it at the $SWIFT_ANDROID_VERSION toolchain")
    elif ! $swift_bin sdk list 2>/dev/null | grep -qx $SWIFT_ANDROID_SDK_ID; then
      missing+=("the Swift SDK $SWIFT_ANDROID_SDK_ID is not installed: $swift_bin sdk install $SWIFT_ANDROID_SDK_URL --checksum $SWIFT_ANDROID_SDK_CHECKSUM")
    fi
  fi

  ndk=$(ndk_home)
  revision=$(sed -n 's/^Pkg.Revision *= *//p' $ndk/source.properties 2>/dev/null)
  if [[ $revision != $ANDROID_NDK_MAJOR.* ]]; then
    missing+=("Android NDK r$ANDROID_NDK_MAJOR is missing at $ndk${revision:+ (found $revision)}: in Android Studio, Settings > Languages & Frameworks > Android SDK > SDK Tools, tick \"NDK (Side by side)\" $ANDROID_NDK_MAJOR.x (or, with cmdline-tools: sdkmanager \"ndk;$ANDROID_NDK_VERSION\")")
  fi

  local bundle=$(sdk_bundle)
  if [[ -d $bundle ]]; then
    if [[ $revision != $ANDROID_NDK_MAJOR.* ]]; then
      missing+=("cannot check the Swift SDK's link to the NDK until NDK r$ANDROID_NDK_MAJOR is installed")
    elif [[ $(readlink -f $bundle/swift-android/ndk-sysroot/usr/include 2>/dev/null) != ${ndk:A}/* ]]; then
      missing+=("the Swift SDK is not linked to the NDK at $ndk: Scripts/build.sh android-setup (or ANDROID_NDK_HOME=$ndk $bundle/swift-android/scripts/setup-android-sdk.sh)")
    fi
  fi

  local tools=(adb:platform-tools sdkmanager:cmdline-tools avdmanager:cmdline-tools)
  [[ $scope == build ]] || tools+=(emulator:emulator)
  for tool in $tools; do
    name=${tool%%:*} package=${tool##*:}
    case $name in
      sdkmanager|avdmanager) bin=$ANDROID_HOME/cmdline-tools/latest/bin/$name ;;
      adb) bin=$ANDROID_HOME/platform-tools/$name ;;
      *) bin=$ANDROID_HOME/$name/$name ;;
    esac
    [[ -x $bin ]] && continue
    if [[ $package == cmdline-tools ]]; then
      missing+=("$name is missing from $ANDROID_HOME: in Android Studio, Settings > Languages & Frameworks > Android SDK > SDK Tools, tick \"Android SDK Command-line Tools (latest)\" (or without Studio: brew install --cask android-commandlinetools, and ANDROID_HOME=/opt/homebrew/share/android-commandlinetools)")
    else
      missing+=("$name is missing from $ANDROID_HOME: Android Studio > Settings > Languages & Frameworks > Android SDK > SDK Tools, tick \"$package\"")
    fi
  done

  # Images are checked by folder, so this works before cmdline-tools exists.
  local images=()
  [[ $scope == build ]] || images+=($(avd_image phone))
  [[ $scope == all ]] && images+=($(avd_image wear))
  for image in $images; do
    [[ -d $ANDROID_HOME/${image//;//} ]] && continue
    missing+=("the emulator image $image is missing: Android Studio > Settings > Languages & Frameworks > Android SDK > SDK Platforms, tick \"Show Package Details\" and the image with id ${image#system-images;} (or sdkmanager \"$image\")")
  done

  if ! home=$(java_home); then
    missing+=("no JDK 17 or newer was found (JAVA_HOME, Android Studio's, or Homebrew's openjdk@17): brew install openjdk@17, or install Android Studio")
  fi

  if (( ${#missing} == 0 )); then
    print "Android toolchain ready"
  else
    print "Android toolchain is missing ${#missing} thing(s):"
    printf '  - %s\n' $missing
  fi
  # The SDK and JDK the scripts found, as a line to paste: Android's own tools run by hand (adb, apksigner, as
  # agent-docs/verification.md's steps do) need them, and a shell has neither set by default.
  print "The SDK and JDK the scripts use, for running Android's tools by hand:"
  print "  export ANDROID_HOME=${(qq)ANDROID_HOME}${home:+ JAVA_HOME=${(qq)home}}"
  (( ${#missing} == 0 ))
}

# sdkmanager and avdmanager need JAVA_HOME and read ANDROID_HOME; export what was found so the functions
# here, and Gradle and shells that call them, see the same JDK and SDK.
export ANDROID_HOME
# Where avdmanager writes AVDs and the emulator looks for them: named, so the two can't disagree (on a CI runner
# avdmanager made one the emulator then couldn't find).
export ANDROID_AVD_HOME=${ANDROID_AVD_HOME:-$HOME/.android/avd}
[[ -d $ANDROID_HOME ]] && mkdir -p $ANDROID_AVD_HOME
JAVA_HOME=$(java_home) && export JAVA_HOME

(( $# )) || { print -u2 "Usage: Scripts/android.sh <function> [args] (see the top of the file)"; exit 2 }
case $1 in
  android_doctor|android_packages|android_setup|android_swift|android_triple|android_serial|android_probe_zone|android_test|android_build|android_lint|android_gradle|gradle_run|android_connected|android_connected_alone|android_connected_counts|android_shot|android_catalogs|android_family|android_start_times|android_size|android_watch_check|size_check_splits|android_bridge_test|android_bridge_build|android_swiftkit_sources|android_prune|android_sqlite_update|android_sqlite_check) "$@" ;;
  *) print -u2 "Unknown function '$1' (see the top of Scripts/android.sh)"; exit 2 ;;
esac
