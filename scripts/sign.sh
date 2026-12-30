#!/bin/sh
# Copies each built program and signs the copy.
# Usage: sign.sh <build folder> <signed folder> <program>...
# --options runtime stops other programs loading code into it. Never add --preserve-metadata: Swift's debug builds
# carry a permission (get-task-allow) that would let any program take over a trusted caller.
set -eu
from=$1
to=$2
shift 2
/bin/mkdir -p "$to"
for name in "$@"; do
  /usr/bin/install -m 755 "$from/$name" "$to/$name"
  /usr/bin/codesign --force --sign - --options runtime --identifier "local.holdfast.$name" "$to/$name" 2>/dev/null
done
