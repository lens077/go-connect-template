#!/usr/bin/env bash
# Air invokes this in the module root after the previous process exits.
set -euo pipefail
service=$1
session=$2
root=$PWD
"$root/$session/portcheck" "$AIR_RUN_CONFIG"
unset CONFIG_SOURCE_FILE
export CONFIG_SOURCE=file CONFIG_FILE="$AIR_RUN_CONFIG" SERVICE_NAME="$AIR_RUN_NAME" CONSUL_ENABLED=false DEPLOYMENT_MODE=dev
cd "$root/$service"
exec "$root/$session/server"
