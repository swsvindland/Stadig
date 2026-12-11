#!/bin/zsh
# Usage: Scripts/android.sh <function> [args]   (Scripts/build.sh android-* calls it)
#   android_doctor        check the Android toolchain and print the command for each piece missing
#   android_swift         print the path of the Swift 6.4.3 toolchain's swift
#   android_triple <abi>  print the Swift triple for an ABI (arm64-v8a, x86_64 or armeabi-v7a)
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
# The folder the Homebrew cask android-commandlinetools fills; Android Studio's own SDK works too
# when ANDROID_HOME names it.
ANDROID_HOME=${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}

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

# The newest NDK of the pinned major under the SDK, unless ANDROID_NDK_HOME says where it is.
ndk_home() {
  [[ -n ${ANDROID_NDK_HOME:-} ]] && { print $ANDROID_NDK_HOME; return }
  local dirs=($ANDROID_HOME/ndk/$ANDROID_NDK_MAJOR.*(N/On))
  print ${dirs[1]:-$ANDROID_HOME/ndk/$ANDROID_NDK_MAJOR}
}

# A JDK 17 or newer: JAVA_HOME, Android Studio's bundled one, or Homebrew's openjdk@17. The macOS
# /usr/bin/java is a stub that has no runtime, so it never counts.
java_home() {
  local home
  for home in ${JAVA_HOME:-} "/Applications/Android Studio.app/Contents/jbr/Contents/Home" /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home /usr/lib/jvm/*(N/On); do
    [[ -n $home && -x $home/bin/java ]] || continue
    local major
    major=$("$home/bin/java" -version 2>&1 | sed -n '1s/.*version "\([0-9]*\).*/\1/p')
    (( ${major:-0} >= 17 )) && { print -r -- $home; return }
  done
  return 1
}

android_doctor() {
  local missing=() swift_bin version home ndk tool revision name package bin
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
    missing+=("Android NDK r$ANDROID_NDK_MAJOR is missing at $ndk${revision:+ (found $revision)}: sdkmanager --sdk_root=$ANDROID_HOME \"ndk;$ANDROID_NDK_MAJOR.0.0\" (sdkmanager --list shows the exact $ANDROID_NDK_MAJOR.x version)")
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
      missing+=("$name is missing from $ANDROID_HOME: brew install --cask android-commandlinetools (then sdkmanager --sdk_root=$ANDROID_HOME \"cmdline-tools;latest\" if it isn't at $ANDROID_HOME/cmdline-tools/latest)")
    else
      missing+=("$name is missing from $ANDROID_HOME: sdkmanager --sdk_root=$ANDROID_HOME \"$package\"")
    fi
  done

  if ! home=$(java_home); then
    missing+=("no JDK 17 or newer was found (JAVA_HOME, Android Studio's, or Homebrew's openjdk@17): brew install openjdk@17")
  fi

  if (( ${#missing} == 0 )); then
    print "Android toolchain ready"
    return 0
  fi
  print "Android toolchain is missing ${#missing} thing(s):"
  printf '  - %s\n' $missing
  return 1
}

(( $# )) || { print -u2 "Usage: Scripts/android.sh <function> [args] (see the top of the file)"; exit 2 }
case $1 in
  android_doctor|android_swift|android_triple|android_serial) "$@" ;;
  *) print -u2 "Unknown function '$1' (see the top of Scripts/android.sh)"; exit 2 ;;
esac
