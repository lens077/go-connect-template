#!/usr/bin/env bash
set -euo pipefail
version=v1.65.1
name=${1:-}
[[ "$name" =~ ^[a-z][a-z0-9_-]*$ ]] || { echo "air: invalid service name" >&2; exit 2; }
service_dir=$(cd "$(dirname "$0")/../.." && pwd -P)
# Standalone has its own go.mod. Monorepo co layout is <module>/services/<name>.
if [[ -f "$service_dir/go.mod" ]]; then
  root=$service_dir; service=.; lock_name=standalone
  watch='"cmd", "internal", "api", "pkg", "configs", "constants"'
elif [[ -f "$service_dir/../../go.mod" && "$(basename "$(dirname "$service_dir")")" == services ]]; then
  root=$(cd "$service_dir/../.." && pwd -P)
  slug=$(basename "$service_dir")
  [[ "$slug" =~ ^[a-z][a-z0-9_-]*$ ]] || { echo "air: invalid monorepo service directory" >&2; exit 2; }
  service=services/$slug; lock_name=$slug
  watch="\"$service/cmd\", \"$service/internal\", \"$service/configs\", \"$service/pkg\", \"api\", \"pkg\", \"constants\""
else
  echo "air: expected a standalone module or co monorepo service" >&2; exit 2
fi
[[ -d "$service_dir/cmd/server" ]] || { echo "air: no cmd/server for $name" >&2; exit 2; }
config=${AIR_CONFIG:-configs/dev.yml}
[[ "$config" == /* ]] || config="$service_dir/$config"
[[ -f "$config" && -r "$config" ]] || { echo "air: missing readable development configuration" >&2; exit 2; }
export AIR_RUN_CONFIG="$config" AIR_RUN_NAME="$name"
# Air is always a local native process. Keep the ordinary Go caches.
unset GOOS GOARCH
mkdir -p "$root/.air/locks" "$root/.air/run" "$root/.air/tools/$version"
lock="$root/.air/locks/$lock_name"
mkdir "$lock" 2>/dev/null || { echo "air: $name already locked in this checkout; check the existing session before clearing a stale lock" >&2; exit 1; }
session=""; install_lock=""; install_dir=""; air_pid=""
cleanup() {
  if [[ -n "$session" && "$session" == "$root/.air/run/$lock_name."* ]]; then rm -rf -- "$session"; fi
  if [[ -n "$install_dir" && "$install_dir" == "$root/.air/tools/$version/.install."* ]]; then rm -rf -- "$install_dir"; fi
  if [[ -n "$install_lock" ]]; then rmdir "$install_lock" 2>/dev/null || true; fi
  rmdir "$lock" 2>/dev/null || true
}
trap cleanup EXIT
trap 'if [[ -n "$air_pid" ]]; then kill -INT "$air_pid" 2>/dev/null || true; else exit 130; fi' INT
trap 'if [[ -n "$air_pid" ]]; then kill -TERM "$air_pid" 2>/dev/null || true; else exit 143; fi' TERM
session=$(mktemp -d "$root/.air/run/$lock_name.XXXXXX")
rel=${session#"$root/"}
mkdir "$session/tmp"
export TMPDIR="$session/tmp"
cd "$root"
go build -o "$session/portcheck" "./$service/tools/air/portcheck.go"
"$session/portcheck" "$AIR_RUN_CONFIG"
tool="$root/.air/tools/$version/air"
valid_tool() {
  [[ -x "$tool" ]] && go version -m "$tool" | awk -v version="$version" '$1 == "mod" && $2 == "github.com/air-verse/air" && $3 == version {ok=1} END{exit !ok}'
}
if ! valid_tool; then
  candidate_lock="$root/.air/tools/$version/.install-lock"
  mkdir "$candidate_lock" 2>/dev/null || { echo "air: another service is installing $version; retry after it finishes" >&2; exit 1; }
  install_lock="$candidate_lock"
  if ! valid_tool; then
    install_dir=$(mktemp -d "$root/.air/tools/$version/.install.XXXXXX")
    GOBIN="$install_dir" go install "github.com/air-verse/air@$version"
    mv "$install_dir/air" "$tool"
    valid_tool || { echo "air: unable to verify pinned Air binary" >&2; exit 1; }
  fi
  rmdir "$install_lock"; install_lock=""
fi
sed -e "s|__SERVICE__|$service|g" -e "s|__SESSION__|$rel|g" -e "s|__WATCH_DIRS__|$watch|g" "$service_dir/tools/air/air.toml" > "$session/air.toml"
echo "air: $name using $version (local file config); Ctrl+C stops this session"
"$tool" -c "$session/air.toml" &
air_pid=$!
# Bash wait can return after a trap before Air completes graceful shutdown.
set +e
while :; do
  wait "$air_pid"
  status=$?
  if ! kill -0 "$air_pid" 2>/dev/null; then break; fi
done
set -e
air_pid=""
exit "$status"
