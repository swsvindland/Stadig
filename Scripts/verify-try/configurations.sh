#!/bin/zsh
# Resolves the build's configurations one at a time, each with nothing in the cache but the plugins, and with the verification file as it's
# committed. Gradle fetches the descriptions of versions that lose as well, but only those it hasn't got, so which it asks for depends on
# what was resolved before: alone, a configuration asks for all it ever can.
#   configurations.sh <out.json> <which part> <of how many>
setopt pipefail
cd ${0:A:h}/../..
out=${1:A} part=$2 parts=$3
work=$(mktemp -d)
export GRADLE_USER_HOME=$work/home
gradle() { Scripts/build.sh android-gradle --no-daemon --init-script $PWD/Scripts/verify-try/configurations.init.gradle.kts "$@" }
library=$GRADLE_USER_HOME/caches/modules-2

# What the plugins themselves ask for has to be in the file before anything else can be asked.
for try in {1..5}; do
  gradle -q -PverifyList help > $work/list.log 2>&1 && break
  grep -q 'failed verification' $work/list.log && (( try < 5 )) || { tail -60 $work/list.log; exit 1 }
  print "The plugins: something has no checksum"
  python3 Scripts/verify-try/verify.py failed $work/list.log $GRADLE_USER_HOME $out
  python3 Scripts/verify-try/verify.py into Android/gradle/verification-metadata.xml $out
done
# The first of those that ask the same.
all=("${(@f)$(awk '$1 == "VERIFY" && !seen[$4]++ { print $2, $3 }' $work/list.log)}")
print "$(grep -c '^VERIFY' $work/list.log) configurations, ${#all} of them different"
rsync -a --delete $library/ $work/base/

failed=0
for (( i = part; i <= ${#all}; i += parts )); do
  project=${all[i]% *} name=${all[i]#* }
  rsync -a --delete $work/base/ $library/
  gradle -q ${project%:}:verifyConfiguration -PverifyName=$name > $work/one.log 2>&1; code=$?
  if (( code == 0 )); then print "$project $name"
  elif grep -q 'failed verification' $work/one.log; then
    print "$project $name: something has no checksum"; python3 Scripts/verify-try/verify.py failed $work/one.log $GRADLE_USER_HOME $out
  else print "$project $name: NOT LOOKED AT"; grep -A6 'went wrong' $work/one.log | head -12; (( failed++ )); fi
done
[[ -f $out ]] || print '{"new": [], "changed": []}' > $out
print "$failed not looked at"
