#!/usr/bin/env bash
# Build an ESP-IDF project inside the espressif/idf container.
#
# Usage: bash scripts/idf-build.sh <project-dir>
#
# Environment variables:
#   IDF_BUILD_TARGET  chip target (esp32, esp32s3, ...). Empty keeps the target
#                     already configured by the project (sdkconfig / sdkconfig.defaults
#                     CONFIG_IDF_TARGET), falling back to ESP-IDF's default (esp32).
#
# The container entrypoint has already sourced export.sh, so idf.py is on PATH.
set -euo pipefail

PROJECT_DIR="${1:?usage: idf-build.sh <project-dir>}"
TARGET="${IDF_BUILD_TARGET:-}"

if ! command -v idf.py >/dev/null 2>&1; then
  if [[ -n "${IDF_PATH:-}" && -f "${IDF_PATH}/export.sh" ]]; then
    # shellcheck disable=SC1091
    . "${IDF_PATH}/export.sh" >/dev/null
  else
    echo "idf.py not found; run this script inside the espressif/idf image" >&2
    exit 1
  fi
fi

# 容器以 root 运行，工作区目录属于 runner 用户，git 会拒绝读取版本信息
git config --global --add safe.directory '*' >/dev/null 2>&1 || true

cd "${PROJECT_DIR}"
echo "ESP-IDF: $(idf.py --version 2>/dev/null || echo unknown)"

if [[ -n "${TARGET}" ]]; then
  echo "Setting target: ${TARGET}"
  # set-target 会把已有 sdkconfig 备份为 sdkconfig.old，并按 sdkconfig.defaults 重新生成
  idf.py set-target "${TARGET}"
fi

idf.py build
