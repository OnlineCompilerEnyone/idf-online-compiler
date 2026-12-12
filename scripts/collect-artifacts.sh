#!/usr/bin/env bash
# Collect ESP-IDF build outputs into a flat bundle directory.
#
# Usage: bash scripts/collect-artifacts.sh <project-dir> <bundle-dir>
#
# Reads <project-dir>/build/flasher_args.json (written by `idf.py build`) and produces:
#   <bundle-dir>/<every file listed in flash_files, same relative path>
#     e.g. bootloader/bootloader.bin, partition_table/partition-table.bin,
#          ota_data_initial.bin, <app>.bin
#   <bundle-dir>/<app>.elf, <app>.map        (when present)
#   <bundle-dir>/merged-0x0.bin              (single flashable image, when esptool works)
#   <bundle-dir>/flash_args.txt              (ready to paste esptool commands)
#   <bundle-dir>/flasher_args.json, sdkconfig
#   <bundle-dir>/BUILD-INFO.txt
#
# Environment variables:
#   ESPTOOL      explicit esptool command (auto-discovered otherwise:
#                esptool, esptool.py, then `python -m esptool`)
#   PYTHON_BIN   python interpreter to use (default: python3, then python)
#
# esptool compatibility: v5 (`merge-bin`, `--flash-mode`) and v4 (`merge_bin`,
# `--flash_mode`) are both supported.
set -euo pipefail

PROJECT_DIR="${1:?usage: collect-artifacts.sh <project-dir> <bundle-dir>}"
BUNDLE_DIR="${2:?usage: collect-artifacts.sh <project-dir> <bundle-dir>}"
BUILD_DIR="${PROJECT_DIR}/build"
FLASHER_JSON="${BUILD_DIR}/flasher_args.json"

note() { printf '%s\n' "$*"; }
warn() { printf 'Warning: %s\n' "$*" >&2; }

if [[ ! -f "${FLASHER_JSON}" ]]; then
  printf 'ESP-IDF flasher_args.json not found: %s (did idf.py build succeed?)\n' "${FLASHER_JSON}" >&2
  exit 1
fi

PYTHON_BIN="${PYTHON_BIN:-}"
if [[ -z "${PYTHON_BIN}" ]]; then
  for candidate in python3 python; do
    if command -v "${candidate}" >/dev/null 2>&1; then
      PYTHON_BIN="${candidate}"
      break
    fi
  done
fi
if [[ -z "${PYTHON_BIN}" ]]; then
  echo "python3 is required to parse flasher_args.json" >&2
  exit 1
fi

# Parse flasher_args.json into shell-friendly lines:
#   chip <chip>
#   setting <flash_mode> <flash_size> <flash_freq>
#   app <relative path of app bin>
#   file <offset> <relative path>      (sorted by offset)
PARSED="$("${PYTHON_BIN}" - "${FLASHER_JSON}" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
extra = data.get('extra_esptool_args', {})
settings = data.get('flash_settings', {})
print('chip', extra.get('chip', 'esp32'))
print('setting', settings.get('flash_mode', 'keep'), settings.get('flash_size', 'keep'),
      settings.get('flash_freq', 'keep'))
app = data.get('app', {}).get('file', '')
if app:
    print('app', app)
files = data.get('flash_files', {})
for offset in sorted(files, key=lambda o: int(o, 0)):
    path = files[offset]
    if ' ' in path or path.startswith('/') or '..' in path.split('/'):
        sys.exit(f'unsupported flash file path: {path}')
    print('file', offset, path)
PY
)"

CHIP=""
FLASH_MODE="keep"
FLASH_SIZE="keep"
FLASH_FREQ="keep"
APP_BIN=""
OFFSETS=()
FILES=()
while read -r kind a b c; do
  case "${kind}" in
    chip) CHIP="${a}" ;;
    setting) FLASH_MODE="${a}"; FLASH_SIZE="${b}"; FLASH_FREQ="${c}" ;;
    app) APP_BIN="${a}" ;;
    file) OFFSETS+=("${a}"); FILES+=("${b}") ;;
  esac
done <<<"${PARSED}"

if [[ "${#FILES[@]}" -eq 0 ]]; then
  echo "flasher_args.json lists no flash files" >&2
  exit 1
fi

rm -rf "${BUNDLE_DIR}"
mkdir -p "${BUNDLE_DIR}"

note "Collecting ESP-IDF images (chip: ${CHIP})"
for index in "${!FILES[@]}"; do
  rel="${FILES[${index}]}"
  if [[ ! -f "${BUILD_DIR}/${rel}" ]]; then
    echo "flash file missing: ${BUILD_DIR}/${rel}" >&2
    exit 1
  fi
  mkdir -p "${BUNDLE_DIR}/$(dirname "${rel}")"
  cp "${BUILD_DIR}/${rel}" "${BUNDLE_DIR}/${rel}"
  note "  + ${OFFSETS[${index}]} ${rel}"
done

if [[ -n "${APP_BIN}" ]]; then
  app_base="${APP_BIN%.bin}"
  for extra in "${app_base}.elf" "${app_base}.map"; do
    if [[ -f "${BUILD_DIR}/${extra}" ]]; then
      cp "${BUILD_DIR}/${extra}" "${BUNDLE_DIR}/$(basename "${extra}")"
      note "  + $(basename "${extra}")"
    fi
  done
fi
cp "${FLASHER_JSON}" "${BUNDLE_DIR}/flasher_args.json"
if [[ -f "${PROJECT_DIR}/sdkconfig" ]]; then
  cp "${PROJECT_DIR}/sdkconfig" "${BUNDLE_DIR}/sdkconfig"
fi

# ---------------------------------------------------------------------------
# esptool resolution
# ---------------------------------------------------------------------------
ESPTOOL_CMD=()
resolve_esptool() {
  if [[ -n "${ESPTOOL:-}" ]]; then
    read -r -a ESPTOOL_CMD <<<"${ESPTOOL}"
    return 0
  fi
  local name
  for name in esptool esptool.py; do
    if command -v "${name}" >/dev/null 2>&1; then
      ESPTOOL_CMD=("${name}")
      return 0
    fi
  done
  if "${PYTHON_BIN}" -c 'import esptool' >/dev/null 2>&1; then
    ESPTOOL_CMD=("${PYTHON_BIN}" -m esptool)
  fi
}

segment_args() {
  local index
  for index in "${!FILES[@]}"; do
    printf '%s %s ' "${OFFSETS[${index}]}" "${FILES[${index}]}"
  done
}

create_merged_image() {
  local merged="merged-0x0.bin" error_log="${BUNDLE_DIR}/.esptool-merge.log" reason=""
  local segments=()
  read -r -a segments <<<"$(segment_args)"

  if [[ "${#ESPTOOL_CMD[@]}" -eq 0 ]]; then
    warn "merged image skipped: esptool not found (set ESPTOOL to override)"
    return 0
  fi

  local variant
  for variant in v5 v4; do
    rm -f "${BUNDLE_DIR}/${merged}"
    local args=()
    if [[ "${variant}" == v5 ]]; then
      args=(--chip "${CHIP}" merge-bin -o "${merged}"
        --flash-mode "${FLASH_MODE}" --flash-size "${FLASH_SIZE}" --flash-freq "${FLASH_FREQ}")
    else
      args=(--chip "${CHIP}" merge_bin -o "${merged}"
        --flash_mode "${FLASH_MODE}" --flash_size "${FLASH_SIZE}" --flash_freq "${FLASH_FREQ}")
    fi
    if (
      cd "${BUNDLE_DIR}"
      "${ESPTOOL_CMD[@]}" "${args[@]}" "${segments[@]}"
    ) >"${error_log}" 2>&1; then
      rm -f "${error_log}"
      note "  + ${merged} (esptool ${variant} syntax)"
      return 0
    fi
  done

  reason="$(tail -n 2 "${error_log}" 2>/dev/null | tr '\n' ' ' || true)"
  rm -f "${error_log}" "${BUNDLE_DIR}/${merged}"
  warn "merged image skipped: esptool could not merge images (${reason:-unknown error})"
  return 0
}

resolve_esptool
create_merged_image

{
  echo "# chip: ${CHIP}    flash: mode=${FLASH_MODE} size=${FLASH_SIZE} freq=${FLASH_FREQ}"
  echo "# 烧录端口请替换 -p 后面的参数（Windows 例如 COM5，Linux/macOS 例如 /dev/ttyUSB0）"
  echo "# esptool v4 把子命令写成 write_flash / erase_flash、参数写成 --flash_mode；v5 两种写法都接受"
  if [[ -f "${BUNDLE_DIR}/merged-0x0.bin" ]]; then
    echo
    echo "# 方式一（推荐）：单文件镜像，从 0x0 开始写入（含 bootloader/分区表/应用等全部分段）"
    echo "esptool.py --chip ${CHIP} -p COM_PORT -b 460800 write_flash 0x0 merged-0x0.bin"
    echo
    echo "# 方式二：分段镜像，与 idf.py flash 的布局一致"
  else
    echo
    echo "# 分段镜像，与 idf.py flash 的布局一致"
  fi
  echo "esptool.py --chip ${CHIP} -p COM_PORT -b 460800 --before default_reset --after hard_reset write_flash --flash_mode ${FLASH_MODE} --flash_size ${FLASH_SIZE} --flash_freq ${FLASH_FREQ} $(segment_args)" | sed 's/ *$//'
  echo
  echo "# 需要先擦除整片 flash：esptool.py --chip ${CHIP} -p COM_PORT erase_flash"
} > "${BUNDLE_DIR}/flash_args.txt"

{
  echo "ESP-IDF build bundle"
  echo "generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  echo "chip: ${CHIP}"
  echo "app: ${APP_BIN:-unknown}"
  echo
  echo "Flash layout:"
  for index in "${!FILES[@]}"; do
    printf '    %-10s %s\n' "${OFFSETS[${index}]}" "${FILES[${index}]}"
  done
  echo
  echo "Contents:"
  (
    cd "${BUNDLE_DIR}"
    find . -type f ! -name BUILD-INFO.txt | sort | while read -r file; do
      printf '    %-40s %10s bytes\n' "${file#./}" "$(wc -c < "${file}")"
    done
  )
  echo
  echo "See flash_args.txt for ready-to-use flashing commands."
  echo "The zip is password protected; use the password shown on the compile web page."
} > "${BUNDLE_DIR}/BUILD-INFO.txt"

echo
echo "Bundle ready: ${BUNDLE_DIR}"
