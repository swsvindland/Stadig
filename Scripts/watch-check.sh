#!/bin/zsh
# Tries Stadig Lift's watch app on a real watch and takes it off again. Scripts/build.sh android-watch-check runs it, for the
# SDK and the JDK that Scripts/android.sh finds:
#   android-watch-check            the evening before: makes the app, and says what to do on the watch on the day
#   android-watch-check <address>  with the watch: the IP address and port on its page "Wireless debugging". About ten minutes
# In an address's place it takes what `adb devices` calls a watch on a cable, or this checkout's own Wear emulator
# (Scripts/android.sh android_serial wear), to go through the whole of it with nobody's watch.
#
# It pairs, installs the sample, logs twenty sets by taps on Just right, measures the memory, goes on to the last set, starts the
# app cold three times, asks the person three things only they can see, and prints one table with no name, serial or address in it.
# Every call names the watch it was given. The app comes off at the end, also when something fails or the check is stopped,
# and one that was there before is left alone. Nothing else on the watch is changed, and nothing of it is kept here but a crash
# of the app's own.
set -u
HERE=${0:A:h}
cd $HERE/..
[[ -d ${ANDROID_HOME:-} && -n ${JAVA_HOME:-} ]] || {
  print -u2 "Run it as Scripts/build.sh android-watch-check, which finds the Android SDK and the JDK (android-doctor says what's missing)."
  exit 1
}

PKG=dev.svindland.stadig.lift
ACTIVITY=$PKG/.wear.WearActivity
OUT=Android/build/watch-check # git ignores it
APK=$OUT/stadig-lift.apk
adb=$ANDROID_HOME/platform-tools/adb

# What passes: twice what the emulator had on 2026-12-11 (agent-docs/verification.md), after this many sets.
SETS=20
MOST_MEMORY=82590 # KB of PSS
LONGEST_START=326 # ms, the middle one of three

# Where a person takes the app off, in Wear OS 7's words.
TAKE_OFF="Settings, Apps & notifications, App info, Stadig Lift, Uninstall"

say() { print -r -- "$*" }
fail() { print -ru2 -- "$*"; exit 1 }
# A question to the person. With nobody there to answer, the answer is empty.
ask() { print -rn -- "$1 "; REPLY=""; read -r REPLY || print; return 0 }

# within <seconds> <command...>: ends a command that takes longer. adb can wait for ever for a watch that's gone off the Wi-Fi.
within() { perl -e 'alarm shift; exec @ARGV or exit 127' "$@" }
# on_watch <seconds> <adb's arguments...>: adb on the watch it was given and on no other, with adb's own exit status. adb would eat the
# person's answers, so it gets none.
on_watch() { local limit=$1; shift; within $limit $adb -s $WATCH "$@" </dev/null | tr -d '\r'; return $pipestatus[1] }
state() { on_watch 10 get-state 2>/dev/null }
prop() { on_watch 10 shell getprop $1 2>/dev/null }

# --- The app

# Built as it would ship, for both of a watch's ABIs, and signed with the key every debug build has. The signature's fourth kind is left
# out: with it adb may start the app before all of it has come over.
make_app() {
  local unsigned=Android/lift/wear/build/outputs/apk/release/wear-release-unsigned.apk
  local keystore=${ANDROID_USER_HOME:-$HOME/.android}/debug.keystore words
  local -a signers=($ANDROID_HOME/build-tools/*/apksigner(Nn))
  (( ${#signers} )) || fail "No apksigner in $ANDROID_HOME/build-tools (Scripts/build.sh android-doctor says how)."
  [[ -f $keystore ]] || fail "No debug key at $keystore: run Scripts/build.sh android-build once to make it."
  say "Making the app. The first time takes about 17 minutes, and after that a few."
  $HERE/android.sh android_gradle -q :lift:wear:assembleRelease || fail "The app couldn't be built."
  mkdir -p $OUT
  words=$($signers[-1] sign --v4-signing-enabled false --ks $keystore --ks-pass pass:android --out $APK.new $unsigned 2>&1) \
    || { print -ru2 -- $words; fail "The app couldn't be signed." }
  mv $APK.new $APK
}

made() { date -r $APK '+%A %d %B at %H:%M' }

before_the_day() {
  make_app
  cat <<EOF

The app is ready: $APK, $(( $(wc -c <$APK) / 1000000 )) MB.

On the day, with the watch and this Mac on the same Wi-Fi (not a guest network: those often keep devices apart), and the watch
charged, unlocked, and on a wrist or its charger. On the watch:

  1. Settings, System, About, Versions: tap "Build number" seven times, until it says that you're a developer.
  2. Settings, Developer options: turn on "ADB debugging", then "Wireless debugging", and allow it on this network.
  3. Open "Wireless debugging". It shows an IP address and a port, such as 192.168.1.20:41234. Then here:

     Scripts/build.sh android-watch-check <that address, with its port>

It says what to do from there. To see it all beforehand, on this checkout's own Wear emulator:

     Scripts/build.sh android-watch-check \$(Scripts/android.sh android_serial wear)
EOF
}

# --- Reaching the watch

nothing_there() {
  cat >&2 <<EOF
Nothing answers at $WATCH, so nothing was done. Look at these, then run it again:

  - Is it the address on the page "Wireless debugging" itself? The one under "Pair new device" has another port, and the port is a
    new one each time Wireless debugging is turned on.
  - Are the watch and this Mac on the same Wi-Fi? A guest or office network often keeps devices apart. A phone's hotspot for both does.
  - Is the watch awake and on Wi-Fi? With its phone near it may turn Wi-Fi off: put it on its charger, or turn Bluetooth off on the phone.
  - Has macOS asked whether the terminal may find devices on the local network? It has to be allowed: System Settings, Privacy &
    Security, Local Network.
EOF
  exit 1
}

pair() {
  local where code words
  cat <<EOF

The watch doesn't know this Mac yet. On the watch, on the same page, tap "Pair new device". It shows a code and an address with a port
of its own. Leave that open until this says it's paired.
EOF
  ask "The address it shows there, with its port:"
  where=${REPLY// /}
  [[ $where == <-> ]] && where=${WATCH%:*}:$where
  ask "The code:"
  code=${REPLY// /}
  [[ $where == *:<-> && $code == <-> ]] || { say "That isn't an address with a port and a code of digits."; return 1 }
  words=$(within 30 $adb pair $where $code </dev/null 2>&1)
  [[ $words == *"Successfully paired"* ]] && { say "Paired."; return 0 }
  say "That didn't work. Close \"Pair new device\" on the watch and tap it again: the code and the port are new ones each time."
  return 1
}

CONNECTED=no # over the Wi-Fi, from the moment the watch knows this Mac
connect() {
  local try
  if [[ $(state) == device ]]; then
    [[ $WATCH == *:<-> ]] && CONNECTED=yes
    return
  fi
  [[ $WATCH == *:<-> ]] || fail "adb doesn't see $WATCH, so nothing was done. \`adb devices\` lists what it sees."
  within 10 nc -z ${WATCH%:*} ${WATCH##*:} >/dev/null 2>&1 || nothing_there
  for try in {1..4}; do
    within 20 $adb connect $WATCH </dev/null >/dev/null 2>&1
    [[ $(state) == device ]] && { CONNECTED=yes; return }
    (( try < 4 )) || break
    pair && CONNECTED=yes
  done
  fail "The watch doesn't let this Mac in, so nothing was done. Turn Wireless debugging off and on, and run this again with the new address."
}

# Whether it's a watch that can run the app and hasn't got it. Nothing is changed before this.
look_it_over() {
  local mine there
  if [[ $WATCH == emulator-* ]]; then
    mine=Stadig_Wear_$(print -r -- $PWD | shasum | cut -c1-6)
    [[ $(on_watch 10 emu avd name | head -1) == $mine ]] || fail "$WATCH isn't this checkout's Wear emulator, $mine, so nothing was done."
  fi
  MODEL="$(prop ro.product.manufacturer) $(prop ro.product.model)"
  API=$(prop ro.build.version.sdk)
  ABIS=$(prop ro.product.cpu.abilist)
  [[ $(prop ro.build.characteristics) == *watch* ]] || fail "What answers at $WATCH isn't a watch ($MODEL), so nothing was done to it."
  [[ $API == <-> ]] || fail "The watch stopped answering. Nothing was done to it."
  (( API >= 31 )) || fail "This watch has Android $(prop ro.build.version.release), and the app needs 12 or later (Wear OS 4). Nothing was done to it."
  SIZE=$(on_watch 10 shell wm size | sed -n 's/.*: //p' | tail -1)
  WIDTH=${SIZE%x*} HEIGHT=${SIZE#*x}
  there=$(on_watch 10 shell pm path $PKG | sed -n 's/^package://p' | head -1)
  if [[ -n $there ]]; then
    [[ $(on_watch 60 shell sha256sum $there | cut -d' ' -f1) == $(shasum -a 256 $APK | cut -d' ' -f1) ]] \
      || fail "Stadig Lift is on this watch already, and it isn't the one from this check, so nothing was done to it.
If it can go: on the watch, $TAKE_OFF. Then run this again."
    say "Stadig Lift is still there from a check that was cut off. This one takes it away at the end."
  fi
}

# --- On the watch

INSTALLED=no # from the moment it may be there
install_app() {
  local began=$SECONDS words
  INSTALLED=yes
  words=$(on_watch 900 install -r "$@" $APK 2>&1)
  [[ $words == *Success* ]] || { print -r -- $words | head -3 >&2; return 1 }
  TOOK=$(( SECONDS - began ))
  ABI=$(on_watch 20 shell dumpsys package $PKG | sed -n 's/.*primaryCpuAbi=//p' | head -1)
}

# Whether the watch answers, called again and with the person's help if it doesn't: it can doze off, or leave the Wi-Fi. adb goes on
# believing in one that's gone for a good while, so it's asked for something.
reach() {
  local try
  for try in 1 2 3; do
    on_watch 10 shell true 2>/dev/null && return
    if [[ $CONNECTED == yes ]]; then
      within 10 $adb disconnect $WATCH </dev/null >/dev/null 2>&1
      within 20 $adb connect $WATCH </dev/null >/dev/null 2>&1
      on_watch 10 shell true 2>/dev/null && return
    fi
    (( try < 3 )) && ask "The watch doesn't answer. Wake it and see that it's still on the Wi-Fi. Then press Return here:"
  done
  return 1
}

lost() { fail "The watch can't be reached any more." }

wake() { on_watch 10 shell input keyevent KEYCODE_WAKEUP }
# As its icon does it, so an app that's running comes back as it was.
START="am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n $ACTIVITY"
open_app() { wake; on_watch 60 shell $START }

# What of the app is on the screen: whether it's in front, the sets done and planned (0 0 when the line is out of sight), where to
# tap Just right (0 0 when it's out of sight or cut by the edge), and whether a set and "Session complete" show. Of another app's screen
# it says nothing but that it's another's.
READ_SCREEN='
import re, sys
package, width, height = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
front, count, total, x, y, a_set, complete = "no", 0, 0, 0, 0, "no", "no"
for node in re.findall(r"<node [^>]*>", sys.stdin.buffer.read().decode("utf-8", "replace")):
    value = lambda key: (re.search(" " + key + "=\"([^\"]*)\"", node) or ["", ""])[1]
    if value("package") != package:
        continue
    front, text = "yes", value("text")
    if done := re.fullmatch(r"(\d+) of (\d+) sets? done", text):
        count, total = map(int, done.groups())
    if re.fullmatch(r"(set|warm-up|fast) \d+ of \d+", text, re.I):
        a_set = "yes"
    if text == "Session complete":
        complete = "yes"
    if value("content-desc").startswith("Just right:"):
        left, top, right, bottom = map(int, re.findall(r"-?\d+", value("bounds")))
        across, down = (left + right) // 2, (top + bottom) // 2
        inside = ((across - width / 2) / (width / 2)) ** 2 + ((down - height / 2) / (height / 2)) ** 2 < 0.85
        if inside and bottom - top >= height // 12:
            x, y = across, down
print(front, count, total, x, y, a_set, complete)
'
look() {
  local seen
  wake 2>/dev/null || reach || lost
  seen=$(on_watch 40 exec-out uiautomator dump /dev/tty 2>/dev/null | python3 -I -c $READ_SCREEN $PKG $WIDTH $HEIGHT 2>/dev/null)
  local -a parts=(${=seen})
  FRONT=$parts[1] X=$parts[4] Y=$parts[5] A_SET=$parts[6] COMPLETE=$parts[7]
  (( parts[3] )) && COUNT=$parts[2] TOTAL=$parts[3]
  LINE=$parts[3]
  [[ $FRONT == yes ]] || reach || lost
}

# touch_app <times> <input's arguments...>: a tap or a swipe, each only while the app is in front, so that a call that comes in
# meanwhile isn't answered or turned down.
touch_app() {
  local times=$1; shift
  on_watch 30 shell "for i in \$(seq $times); do
    case \"\$(dumpsys window | grep mCurrentFocus)\" in *$PKG/*) input $* ;; esac; sleep 0.7
  done"
}
# From one height of the screen to another, in hundredths.
swipe() { touch_app 1 swipe $(( WIDTH / 2 )) $(( HEIGHT * $1 / 100 )) $(( WIDTH / 2 )) $(( HEIGHT * $2 / 100 )) 300 }

# log_sets <count>: taps Just right until that many sets are done, from wherever the page stands. The line that counts them is at its
# foot. Returns 1 when it gets no further, as with a text so large that the line and the button never show at once.
log_sets() {
  local stuck=0 before left
  while look; (( ! TOTAL || COUNT < ($1 < TOTAL ? $1 : TOTAL) )); do
    (( ++stuck <= 12 )) || return 1
    if [[ $FRONT != yes ]]; then open_app >/dev/null; sleep 1
    elif (( ! LINE )); then swipe 70 30
    elif (( ! X )); then swipe 42 58
    else
      left=$(( ($1 < TOTAL ? $1 : TOTAL) - COUNT ))
      touch_app $(( left < 5 ? left : 5 )) tap $X $Y
      [[ ${before:-} == $COUNT ]] || stuck=0
      before=$COUNT
    fi
  done
}

# As log_sets, but where it gets no further the person taps.
log_sets_somehow() {
  log_sets $1 && return
  say "The taps don't get there by themselves."
  ask "On the watch, tap Just right until the line at the foot says \"$1 of …\" or \"Session complete\". Then press Return here:"
  local try
  COUNT=0
  for try in {1..5}; do look; (( LINE )) && break; swipe 70 30; done
  BY_HAND=" (by hand)"
  (( COUNT >= $1 ))
}

ROWS=() TROUBLE=()
row() { ROWS+=("| $1 | $2 | ${3:-} |") }
thousands() { print -r -- $1 | rev | sed 's/.../&,/g; s/,$//' | rev }

# Everything that's measured, with the app as installed. The rows say which half of it that was.
measure() {
  local memory pss heap words try began since crashes=""
  local -a starts sorted
  COUNT=0 TOTAL=0 BY_HAND=""
  since=$(on_watch 10 shell date '+%m-%d_%H:%M:%S.000')
  open_app >/dev/null
  for try in {1..10}; do
    look; [[ $A_SET == yes ]] && break
    (( try == 5 )) && ask "The app isn't on the screen yet. Unlock the watch and wake it, then press Return here:" && open_app >/dev/null
    sleep 2
  done
  if [[ $A_SET != yes ]]; then
    row "$ABI: the first set" "never showed" "shows"; TROUBLE+=("the first set never showed")
  else
    say "It runs. Logging $SETS sets by taps on Just right. Don't touch the watch."
    log_sets_somehow $SETS || TROUBLE+=("only $COUNT of $SETS sets were logged")
    row "$ABI: sets by Just right" "$COUNT of $TOTAL$BY_HAND" "$SETS"
    memory=$(on_watch 40 shell dumpsys meminfo $PKG)
    pss=$(print -r -- $memory | awk '/TOTAL PSS:/ { print $3; exit }')
    heap=$(print -r -- $memory | awk '/^ *Native Heap +[0-9]/ { print $3; exit }')
    row "$ABI: memory after them" "$(thousands ${pss:-?}) KB, $(thousands ${heap:-?}) KB of it native" "$(thousands $MOST_MEMORY) KB at most"
    if [[ $pss != <-> ]]; then TROUBLE+=("its memory couldn't be read")
    elif (( pss > MOST_MEMORY )); then TROUBLE+=("it takes too much memory"); fi
    if (( COUNT >= SETS )); then
      say "On to the last set."
      log_sets_somehow $TOTAL
      for try in {1..4}; do [[ $COMPLETE == yes ]] && break; swipe 42 58; look; done
      row "$ABI: the last set" "$COUNT of $TOTAL, $([[ $COMPLETE == yes ]] && print 'then "Session complete"' || print 'and no "Session complete"')" '"Session complete"'
      [[ $COMPLETE == yes ]] || TROUBLE+=("the session never said it's complete")
    fi
  fi

  say "Starting it cold three times."
  for try in 1 2 3; do
    reach || lost
    on_watch 10 shell am force-stop $PKG
    sleep 3
    began=$SECONDS
    words=$(open_app)
    [[ $words == *"LaunchState: COLD"* ]] && starts+=($(print -r -- $words | sed -n 's/^TotalTime: //p'))
  done
  for try in {1..8}; do look; [[ $A_SET == yes ]] && break; done
  row "$ABI: cold starts" "${(j:, :)starts:-none} ms" "$LONGEST_START ms, the middle one"
  sorted=(${(on)starts})
  if (( ${#sorted} < 3 )); then TROUBLE+=("it started cold ${#sorted} times out of three")
  elif (( sorted[2] > LONGEST_START )); then TROUBLE+=("it starts too slowly"); fi
  row "$ABI: a set to see after one" "within $(( SECONDS - began + 1 )) s, looked at every few" ""

  if ! words=$(on_watch 20 logcat -b crash -d -T "${since/_/ }" 2>&1); then
    crashes="couldn't be read"; TROUBLE+=("whether it crashed couldn't be read")
  elif [[ $words == *(Process: |\>\>\> )$PKG* ]]; then
    print -r -- $words | grep -A40 "Process: $PKG\|>>> $PKG" >$OUT/crash-$ABI.txt
    crashes=yes; TROUBLE+=("it crashed: $OUT/crash-$ABI.txt has where")
  fi
  row "$ABI: crashes" ${crashes:-none} "none"
}

# What no program sees. An answer goes into the table as it's typed.
ask_the_person() {
  local question
  say "
Now you, with the watch. The app is open on its first set. Answer in a few words, and Return after each."
  for question in "Is any word or button cut by the edge of the screen? Scroll with a finger too." \
    "Turn the crown. Does the page follow it?" "Tap Easy, Just right and Missed with a finger. Are they easy to hit?" "Did you see anything else?"; do
    ask "  $question"
    row $question "${${REPLY//|//}:-not answered}" ""
  done
}

# Takes the app off and says how it went. It runs at the end, however the end came.
OVER=no WHOLE=no
finish() {
  [[ $OVER == no ]] || return
  OVER=yes
  # One Ctrl-C has brought it here. Another would leave the app on somebody's watch.
  trap '' INT
  if [[ $INSTALLED == yes ]]; then
    say "
Taking the app off the watch."
    reach
    on_watch 60 uninstall $PKG >/dev/null 2>&1
    if [[ $(on_watch 10 shell "pm path $PKG || echo gone") == gone ]]; then say "It's off."
    else
      print -u2 "THE APP IS STILL ON THE WATCH. On the watch: $TAKE_OFF. Or run this again: it takes away what it left."
      TROUBLE+=("it couldn't be taken off the watch")
    fi
  fi
  [[ $CONNECTED == yes ]] && within 10 $adb disconnect $WATCH </dev/null >/dev/null 2>&1
  if (( ${#ROWS} )); then
    [[ $WHOLE == yes ]] || TROUBLE+=("the check ended before it was through")
    say "
To paste into agent-docs/verification.md:
"
    print -rl -- "| $(date +%Y-%m-%d) | Here | To pass |" "|---|---|---|" $ROWS
    say "
$( (( ${#TROUBLE} )) && print -r -- "It doesn't pass: ${(j:; :)TROUBLE}." || print "It passes, as far as a program can tell.")"
  fi
  [[ $CONNECTED == yes ]] && say "
Last, on the watch: Settings, Developer options, Wireless debugging. If this Mac is among the paired devices, tap it and forget it. Then
turn Wireless debugging and ADB debugging off again."
}

case $# in
  0) before_the_day; exit ;;
  1) WATCH=$1 ;;
  *) print -u2 "Usage: Scripts/build.sh android-watch-check [<address>]"; exit 2 ;;
esac
[[ $WATCH == <->.<->.<->.<-> ]] && fail "The port is missing. The page \"Wireless debugging\" shows it after the address: $WATCH:41234, say."
for tool in perl python3 nc shasum; do command -v $tool >/dev/null || fail "This needs $tool."; done
[[ -f $APK ]] || { say "The app isn't made yet: that's for the evening before."; make_app }
trap 'exit 130' INT
trap 'exit 143' TERM HUP
trap finish EXIT

connect
look_it_over
say "This is a watch, $MODEL, and it can run the app. The app was made on $(made).
Unlock it and leave it on the wrist or on its charger. Turn on Do Not Disturb, so that nothing comes in between."
ask "Then press Return here, and leave the watch alone until this asks for you:"
say "Installing $(( $(wc -c <$APK) / 1000000 )) MB over Wi-Fi: a minute or two, or more. If the watch asks about it, allow it."
began=$SECONDS
install_app || fail "The app couldn't be installed."
row "The watch" "$MODEL, Android $(prop ro.build.version.release) (API $API), $SIZE at $(on_watch 10 shell wm density | sed -n 's/.*: //p' | tail -1) dpi" "API 31"
row "What it can run" ${ABIS//,/, } ""
row "The install" "$(( $(wc -c <$APK) / 1000000 )) MB in $TOOK s" ""
measure
MINUTES=$(( (SECONDS - began) / 60 + 1 ))

ask_the_person

# No emulator here has the 32-bit half, and a watch that has both can show it.
if [[ $ABI != armeabi-v7a && ,$ABIS, == *,armeabi-v7a,* ]]; then
  ask "
This watch can also run the app's 32-bit half, which no emulator on this Mac can. Try that as well? It takes about $MINUTES minutes. [y/n]"
  if [[ $REPLY == [yY]* ]]; then
    if install_app --abi armeabi-v7a; then measure
    else row "armeabi-v7a: the install" "failed" ""; TROUBLE+=("the 32-bit half couldn't be installed"); fi
  fi
fi

WHOLE=yes
finish
(( ${#TROUBLE} == 0 ))
