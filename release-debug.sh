#!/bin/bash

NAME=$(jq <info.json -r .name)

rm -f "${NAME}"*.tar.xz

git ls-files --cached --others --exclude-standard \
    -- . \
    ':!factorio-api' \
    ':!.luals' \
    ':!*.md' \
    ':!release.sh' \
    ':!release-debug.sh' \
    | tar --transform "s,^,${NAME}/," -cJf "${NAME}.tar.xz" -T -

# ssh host 'cat /path/to/lean-train-logistics.tar.xz' | tar -xJf - -C ~/.factorio/mods
