#!/bin/zsh
# Usage: Scripts/android.sh <function> [args]   (Scripts/build.sh android-* calls it)
#   android_doctor        check the Android toolchain and print the command for each piece missing
#   android_swift         print the path of the Swift 6.4.3 toolchain's swift
#   android_triple <abi>  print the Swift triple for an ABI (arm64-v8a, x86_64 or armeabi-v7a)
#   android_packages [Package...]  build the shared packages and their tests for every ABI's triple
#   android_setup         link the Swift SDK for Android to the NDK (the one function that changes the SDK)
#   android_serial phone|wear   print this checkout's emulator serial, booting it if needed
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

# Task 3 gives each checkout its own emulator and prints its serial.
android_serial() {
  print -u2 "android_serial isn't implemented yet"
  return 1
}

# Builds each package, and its tests, for every ABI's triple with the Swift SDK for Android. Each package
# and triple gets its own scratch folder, so the Mac's .build is never touched. No --static-swift-stdlib
# (the Swift Android guide's flag for executables): the SDK ships the Testing module only for the
# shared stdlib, so --build-tests can't import it with the static one.
android_packages() {
  local swift_bin=$(android_swift) checkout pkg abi triple failed=0
  checkout=$(print -r -- $PWD | shasum | cut -c1-6)  # as Scripts/build.sh computes CHECKOUT
  local -a pkgs=($@)
  (( ${#pkgs} )) || pkgs=(SystemCore ExerciseLibrary LiftEngine NutritionEngine)
  [[ -x $swift_bin ]] || { print -u2 "No Swift $SWIFT_ANDROID_VERSION toolchain (Scripts/build.sh android-doctor says how)"; return 1 }
  for pkg in $pkgs; do
    for abi in ${=ANDROID_ABIS//,/ }; do
      triple=$(android_triple $abi) || return 2
      print "== $pkg ($triple)"
      $swift_bin build --package-path Packages/$pkg --scratch-path /tmp/system-android-$checkout/$pkg/$triple \
        --swift-sdk $SWIFT_ANDROID_SDK_ID --triple $triple --build-tests \
        -Xswiftc -warnings-as-errors || failed=1
    done
  done
  return $failed
}

# Where swiftpm keeps the installed Swift SDK for Android.
sdk_bundle() {
  local root=${SWIFTPM_SDKS_DIR:-$HOME/Library/org.swift.swiftpm/swift-sdks}
  [[ $OS == Linux ]] && root=${SWIFTPM_SDKS_DIR:-$HOME/.swiftpm/swift-sdks}
  print $root/$SWIFT_ANDROID_SDK_ID.artifactbundle
}

# The newest NDK of the pinned major under the SDK, unless ANDROID_NDK_HOME says where it is.
ndk_home() {
  [[ -n ${ANDROID_NDK_HOME:-} ]] && { print $ANDROID_NDK_HOME; return }
  local dirs=($ANDROID_HOME/ndk/$ANDROID_NDK_MAJOR.*(N/On))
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

android_doctor() {
  local missing=() swift_bin version home ndk tool revision name package bin image
  swift_bin=$(android_swift)

  if [[ ! -x $swift_bin ]]; then
    if [[ $OS == Linux ]]; then
      missing+=("the Swift $SWIFT_ANDROID_VERSION toolchain is not on PATH: install it from swift.org (swiftly install $SWIFT_ANDROID_VERSION)")
    else
      missing+=("the Swift $SWIFT_ANDROID_VERSION toolchain is missing at $TOOLCHAIN_DIR: curl -fLo /tmp/swift-toolchain.pkg $SWIFT_TOOLCHAIN_PKG_URL && installer -pkg /tmp/swift-toolchain.pkg -target CurrentUserHomeDirectory")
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
    missing+=("Android NDK r$ANDROID_NDK_MAJOR is missing at $ndk${revision:+ (found $revision)}: in Android Studio, Settings > Languages & Frameworks > Android SDK > SDK Tools, tick \"NDK (Side by side)\" $ANDROID_NDK_MAJOR.x (or, with cmdline-tools: sdkmanager \"ndk;$ANDROID_NDK_MAJOR.0.0\"; sdkmanager --list shows the exact version)")
  fi

  local bundle=$(sdk_bundle)
  if [[ -d $bundle ]]; then
    if [[ $revision != $ANDROID_NDK_MAJOR.* ]]; then
      missing+=("cannot check the Swift SDK's link to the NDK until NDK r$ANDROID_NDK_MAJOR is installed")
    elif [[ $(readlink -f $bundle/swift-android/ndk-sysroot/usr/include 2>/dev/null) != ${ndk:A}/* ]]; then
      missing+=("the Swift SDK is not linked to the NDK at $ndk: Scripts/build.sh android-setup (or ANDROID_NDK_HOME=$ndk $bundle/swift-android/scripts/setup-android-sdk.sh)")
    fi
  fi

  for tool in adb:platform-tools emulator:emulator sdkmanager:cmdline-tools avdmanager:cmdline-tools; do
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
  for image in $AVD_IMAGE $WEAR_AVD_IMAGE; do
    [[ -d $ANDROID_HOME/${image//;//} ]] && continue
    missing+=("the emulator image $image is missing: Android Studio > Settings > Languages & Frameworks > Android SDK > SDK Platforms, tick \"Show Package Details\" and the image with id ${image#system-images;} (or sdkmanager \"$image\")")
  done

  if ! home=$(java_home); then
    missing+=("no JDK 17 or newer was found (JAVA_HOME, Android Studio's, or Homebrew's openjdk@17): brew install openjdk@17, or install Android Studio")
  fi

  if (( ${#missing} == 0 )); then
    print "Android toolchain ready"
    return 0
  fi
  print "Android toolchain is missing ${#missing} thing(s):"
  printf '  - %s\n' $missing
  return 1
}

# sdkmanager and avdmanager need JAVA_HOME and read ANDROID_HOME; export what was found so the functions
# here, and Gradle and shells that call them, see the same JDK and SDK.
export ANDROID_HOME
JAVA_HOME=$(java_home) && export JAVA_HOME

(( $# )) || { print -u2 "Usage: Scripts/android.sh <function> [args] (see the top of the file)"; exit 2 }
case $1 in
  android_doctor|android_packages|android_setup|android_swift|android_triple|android_serial) "$@" ;;
  *) print -u2 "Unknown function '$1' (see the top of Scripts/android.sh)"; exit 2 ;;
esac
