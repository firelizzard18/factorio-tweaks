#!/bin/bash

NAME=$(jq <info.json -r .name)
VERSION=${VERSION:-$(jq <info.json -r .version)}

rm "${NAME}"*.zip 2> /dev/null || true

git archive \
    --format=zip --prefix "${NAME}_${VERSION}/" \
    -o "${NAME}_${VERSION}.zip" \
    HEAD \
    ':!factorio-api' \
    ':!.luals' \
    ':!*.md' \
    ':!*.sh'