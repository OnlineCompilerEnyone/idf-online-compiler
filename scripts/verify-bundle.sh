#!/usr/bin/env bash
# Self-test for scripts/collect-artifacts.sh against a synthetic ESP-IDF build tree.
#
# Covers:
#   A) esptool v5 (merge-bin accepted) -> merged-0x0.bin, OTA layout with ota_data_initial.bin
#   B) esptool v4 (merge-bin rejected, merge_bin accepted)
#   C) no esptool -> bundle still succeeds, skip reason printed, no merged image
#   D) missing flasher_args.json -> non-zero exit
#
# Works on Linux and on Windows git-bash (cygwin).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

WORK_DIR="$(mktemp -d)"
if command -v cygpath >/dev/null 2>&1; then
  WORK_DIR="$(cygpath -m "${WORK_DIR}")"
fi
trap 'rm -rf "${WORK_DIR}"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}
assert_file() { [[ -f "$1" ]] || fail "$2"; }

make_project() {
  local dir="$1"
  mkdir -p "${dir}/build/bootloader" "${dir}/build/partition_table"
  printf 'CONFIG_IDF_TARGET="esp32s3"\n' > "${dir}/sdkconfig"
  printf 'fake-bootloader' > "${dir}/build/bootloader/bootloader.bin"
  printf 'fake-partitions' > "${dir}/build/partition_table/partition-table.bin"
  printf 'fake-otadata' > "${dir}/build/ota_data_initial.bin"
  printf 'fake-app' > "${dir}/build/firmware.bin"
  printf 'fake-elf' > "${dir}/build/firmware.elf"
  cat > "${dir}/build/flasher_args.json" <<'EOF'
{
    "write_flash_args" : [ "--flash-mode", "dio", "--flash-size", "8MB", "--flash-freq", "80m" ],
    "flash_settings" : { "flash_mode": "dio", "flash_size": "8MB", "flash_freq": "80m" },
    "flash_files" : {
        "0x10000" : "firmware.bin",
        "0x0" : "bootloader/bootloader.bin",
        "0xd000" : "ota_data_initial.bin",
        "0x8000" : "partition_table/partition-table.bin"
    },
    "app" : { "offset" : "0x10000", "file" : "firmware.bin", "encrypted" : "false" },
    "extra_esptool_args" : { "after": "hard-reset", "before": "default-reset", "stub": true, "chip": "esp32s3" }
}
EOF
}

# Fake esptool: rejects the subcommand named in $REJECT, records the one it ran,
# and writes the -o output.
make_esptool() {
  local path="$1" reject="$2"
  cat > "${path}" <<SH
#!/usr/bin/env bash
for arg in "\$@"; do
  if [[ "\${arg}" == "${reject}" ]]; then echo "unknown command ${reject}" >&2; exit 2; fi
done
out=""; previous=""
for arg in "\$@"; do
  if [[ "\${previous}" == "-o" ]]; then out="\${arg}"; fi
  case "\${arg}" in merge-bin|merge_bin) echo "\${arg}" > "\$(dirname "\$0")/last-subcommand.txt" ;; esac
  previous="\${arg}"
done
echo "\$*" > "\$(dirname "\$0")/last-args.txt"
[[ -n "\${out}" ]] && printf 'merged' > "\${out}"
exit 0
SH
  chmod +x "${path}"
}

run_collector() {
  local project="$1" bundle="$2" log="$3" esptool="$4"
  ESPTOOL="${esptool}" PATH="/usr/bin:/bin" \
    PYTHON_BIN="$(command -v python3 || command -v python)" \
    bash "${REPO_ROOT}/scripts/collect-artifacts.sh" "${project}" "${bundle}" >"${log}" 2>&1
}

PROJECT_DIR="${WORK_DIR}/project"
make_project "${PROJECT_DIR}"

# A) esptool v5
TOOL_A="${WORK_DIR}/tool-a"; mkdir -p "${TOOL_A}"
make_esptool "${TOOL_A}/esptool" merge_bin
BUNDLE_A="${WORK_DIR}/bundle-a"
run_collector "${PROJECT_DIR}" "${BUNDLE_A}" "${WORK_DIR}/a.log" "${TOOL_A}/esptool" \
  || { cat "${WORK_DIR}/a.log"; fail "case A: collector failed"; }

for file in merged-0x0.bin bootloader/bootloader.bin partition_table/partition-table.bin \
  ota_data_initial.bin firmware.bin firmware.elf flash_args.txt flasher_args.json sdkconfig BUILD-INFO.txt; do
  assert_file "${BUNDLE_A}/${file}" "case A: ${file} missing"
done
grep -q 'merge-bin' "${TOOL_A}/last-subcommand.txt" || fail "case A: merge-bin not used"
grep -q -- '--flash-size 8MB' "${TOOL_A}/last-args.txt" || fail "case A: flash size not passed to merge-bin"
grep -q -- '0x0 bootloader/bootloader.bin 0x8000 partition_table/partition-table.bin 0xd000 ota_data_initial.bin 0x10000 firmware.bin' \
  "${TOOL_A}/last-args.txt" || fail "case A: segments not sorted by offset"
grep -q -- '--chip esp32s3 .*write_flash 0x0 merged-0x0.bin' "${BUNDLE_A}/flash_args.txt" \
  || fail "case A: merged flash command missing"
grep -q '0xd000 ota_data_initial.bin' "${BUNDLE_A}/flash_args.txt" \
  || fail "case A: otadata segment missing from flash_args.txt"

# B) esptool v4
TOOL_B="${WORK_DIR}/tool-b"; mkdir -p "${TOOL_B}"
make_esptool "${TOOL_B}/esptool.py" merge-bin
BUNDLE_B="${WORK_DIR}/bundle-b"
run_collector "${PROJECT_DIR}" "${BUNDLE_B}" "${WORK_DIR}/b.log" "${TOOL_B}/esptool.py" \
  || { cat "${WORK_DIR}/b.log"; fail "case B: collector failed"; }
assert_file "${BUNDLE_B}/merged-0x0.bin" "case B: merged image not produced via merge_bin fallback"
grep -q 'merge_bin' "${TOOL_B}/last-subcommand.txt" || fail "case B: did not fall back to merge_bin"
grep -q -- '--flash_size 8MB' "${TOOL_B}/last-args.txt" || fail "case B: v4 option names not used"

# C) no esptool
BUNDLE_C="${WORK_DIR}/bundle-c"
run_collector "${PROJECT_DIR}" "${BUNDLE_C}" "${WORK_DIR}/c.log" "${WORK_DIR}/missing-esptool" \
  || { cat "${WORK_DIR}/c.log"; fail "case C: collector failed"; }
[[ ! -f "${BUNDLE_C}/merged-0x0.bin" ]] || fail "case C: merged image should not exist"
grep -q 'merged image skipped' "${WORK_DIR}/c.log" || fail "case C: no skip reason printed"
assert_file "${BUNDLE_C}/flash_args.txt" "case C: flash_args.txt missing"
grep -q 'write_flash --flash_mode dio' "${BUNDLE_C}/flash_args.txt" || fail "case C: segmented command missing"

# D) missing flasher_args.json
EMPTY="${WORK_DIR}/empty"; mkdir -p "${EMPTY}/build"
if run_collector "${EMPTY}" "${WORK_DIR}/bundle-d" "${WORK_DIR}/d.log" ""; then
  fail "case D: collector should fail without flasher_args.json"
fi

echo "OK: collect-artifacts.sh verified (esptool v5/v4, OTA layout, skip reasons, missing build)"
