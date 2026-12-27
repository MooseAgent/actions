#!/usr/bin/env bash
# From commit to image tags: every script on tests/app, with local registry and stand-in for gh.
# Needs Docker, skopeo, jq.
set -Eeuo pipefail
exec 3>&1
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
registry=$(docker run -d -p 127.0.0.1::5000 registry:3)
trap 'docker rm -f "$registry" >/dev/null; rm -rf "$work"' EXIT
trap 'cat "$work/log" >&3' ERR
port=$(docker port "$registry" 5000/tcp)

export PATH="$root/tests/stand-in:$root/setup-scripts:$PATH"
export IMAGE="localhost:${port##*:}/app" RELEASES="$work/releases.json" CACHE="$work/cache"
export GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=owner/app
# Local registry has no TLS.
export HOME=$work
mkdir -p "$work/.config/containers"
printf '[[registry]]\nlocation = "%s"\ninsecure = true\n' "${IMAGE%/*}" >"$work/.config/containers/registries.conf"
echo '[]' >"$RELEASES"
cp -r "$root/tests/app" "$work/app"
cd "$work/app"
git init -q

is() { # what, found, expected
  [ "$2" = "$3" ] || { printf 'FAIL  %s\n  found     %s\n  expected  %s\n' "$1" "$2" "$3"; exit 1; }
  echo "ok    $1"
}
digest() { docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "$IMAGE:$1" 2>/dev/null || echo none; }
commit() { # time. Message differs in every run of this test: Docker has no old result.
  export GIT_COMMITTER_DATE=$1 GIT_AUTHOR_DATE=$1 CREATED_AT=$1
  git add . && git -c user.name=test -c user.email=test@example.org commit -q --allow-empty -m "$(date +%s%N)"
  GITHUB_SHA=$(git rev-parse HEAD)
  export GITHUB_SHA
}
publish() {
  build-container-image release
  mkdir "$work/$1"
  cd "$work/$1"
  export-container-image container-image-amd64
  cp -r container-image-amd64 container-image-arm64 # stands for second platform
  push-container-image "$1"
  create-github-release "$1" container-image-*/*-linux-*
  update-container-image-tags
  cd "$work/app"
}
edit() { # jq filter: change on Releases page
  jq --arg one "v$one" --arg two "v${two-}" "$1" "$RELEASES" >"$work/new"
  mv "$work/new" "$RELEASES"
  update-container-image-tags
}
# shellcheck disable=SC2016 # $one, $two belong to jq
mark() { edit "map(if .tag_name == \$$1 then .prerelease = $2 else . end)" >"$work/log" 2>&1; }

commit 2026-12-26T23:30:00-05:00
one=$(print-version)
is "version has day in UTC" "$one" "0.4.14-20261227-${GITHUB_SHA:0:7}"

publish "$one" >"$work/log" 2>&1
is "binary reports its version" "$(docker run --rm app | cut -d, -f1,2)" "app $one, lto on"
is "published image is tested image" \
  "$(docker buildx imagetools inspect --raw "$IMAGE:$one" | jq -r '.manifests[0].digest')" \
  "$(docker image inspect --format '{{.Id}}' app)"
is "sha-<commit> is same image" "$(digest "sha-$GITHUB_SHA")" "$(digest "$one")"
is "latest is newest version" "$(digest latest)" "$(digest "$one")"
is "no full release, no stable" "$(digest stable)" none

commit 2026-12-27T10:00:00Z
two=$(print-version)
publish "$two" >"$work/log" 2>&1
is "latest moves with next version" "$(digest latest)" "$(digest "$two")"
mark one false
is "full release: stable" "$(digest stable)" "$(digest "$one")"
is "full release: 0.4" "$(digest 0.4)" "$(digest "$one")"
mark two false
is "newer release of same number" "$(digest 0.4.14)" "$(digest "$two")"
mark two true
is "pre-release again: back to one before" "$(digest 0.4.14)" "$(digest "$one")"
mark one true
is "no full release left: tag stays" "$(digest 0.4.14)" "$(digest "$one")"

before=$(digest "$two")
commit 2026-12-27T10:30:00Z
build-container-image release >"$work/log" 2>&1
(cd "$work/$two" && export-container-image container-image-amd64 && push-container-image "$two") >"$work/log" 2>&1
is "released image never changes" "$(digest "$two")" "$before"

if edit '. + [{tag_name: "v9.9.9-20261227-abcdef0", created_at: "2026-12-27T11:00:00Z", prerelease: false, draft: false}]' \
  >"$work/log" 2>&1; then echo "FAIL  release without image went through"; exit 1; fi
is "release without image fails" "$(cat "$work/log")" \
  "No image exists for 9.9.9-20261227-abcdef0, so no tag was changed."
is "and changes no tag" "$(digest latest)" "$(digest "$two")"

export-build-cache >"$work/log" 2>&1
is "dependencies are exported" "$(cat "$CACHE/compiled")" "$(print-version)"
build-container-image check >"$work/log" 2>&1
is "check build starts from them" "$(docker run --rm app)" "app $(print-version), lto off, started from $(print-version)"
build-container-image release >"$work/log" 2>&1
is "release build too" "$(docker run --rm app)" "app $(print-version), lto on, started from $(print-version)"
