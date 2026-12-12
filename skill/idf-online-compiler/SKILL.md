---
name: idf-online-compiler
description: 通过 GitHub Actions 云端编译 ESP-IDF 工程（官方 espressif/idf 镜像 + idf.py build）并取回固件，本地不用装 ESP-IDF。默认 Base64 模式（main/main.c，可选 sdkconfig.defaults 与 idf_component.yml）；多文件工程用 project_url 源码包，没有直链时用 litterbox。产物含 merged-0x0.bin 与 flash_args.txt，可直接用 esptool 烧录。
---

# ESP-IDF 在线编译 Skill

调用 https://github.com/OnlineCompilerEnyone/idf-online-compiler.git 仓库的 `ESP-IDF Compile` 工作流（`.github/workflows/idf-compile.yml`），在云端用官方 `espressif/idf` Docker 镜像执行 `idf.py set-target` + `idf.py build`，下载加密后的固件产物。

本 Skill 是通用的，可在任意目录下执行，所有 `gh` 命令都通过 `-R` 指定该仓库。

## 模式选择

| 模式 | 工作流输入 | 何时使用 |
| --- | --- | --- |
| **Base64（默认、推荐）** | `encoded_main` + `main_file`，可选 `encoded_sdkconfig`、`encoded_manifest` | 单源文件工程：`main/main.c`（或 `main.cpp`）+ 可选 `sdkconfig.defaults` + 可选 `main/idf_component.yml`。两个 `CMakeLists.txt` 由工作流生成 |
| 源码包 | `project_url` | 多文件工程（多个源文件、`components/`、自定义分区表等），且有可直链下载的 HTTP/HTTPS 链接 |

规则：

- 单源文件能表达的工程一律用 Base64 模式。
- `project_url` 非空时优先生效，且下载/校验失败**不会回退**到 Base64。
- 不要在链接里放置凭据（`project_url` 对能查看运行信息的人可见）。

## 前置条件

- 二选一：已安装并登录 `gh`（`gh auth status`，或设置了 `GH_TOKEN`），或使用 GitHub token + 下文的 curl 方式（token 见「Token 配置」）。账号/token 对 `OnlineCompilerEnyone/idf-online-compiler` 有触发 `workflow_dispatch` 的权限。
- 需要 `base64`、`unzip`（支持密码）；Windows 上改用「Windows（PowerShell 等价实现）」一节，无需这些命令。
- 下文统一使用 `REPO=OnlineCompilerEnyone/idf-online-compiler`；若用户使用了自己的 fork，替换该变量即可。

## Token 配置（先检查，不要每次向用户索要）

操作前先检查与本文件**同级目录**下是否存在 `github_action_token.env`（即 `skill/idf-online-compiler/github_action_token.env`，模板见 `github_action_token.env.example`）：

```bash
SKILL_DIR="<本 SKILL.md 所在目录>"
if [ -f "$SKILL_DIR/github_action_token.env" ]; then
  set -a; . "$SKILL_DIR/github_action_token.env"; set +a   # 导出 GH_TOKEN
fi
[ -n "${GH_TOKEN:-}" ] || echo "未找到 GH_TOKEN"
```

- 文件内容为一行 `GH_TOKEN=<token>`；加载后 `gh` 和下文 curl 命令都直接使用 `GH_TOKEN`。
- 文件存在且 `GH_TOKEN` 非空时，直接使用，不再询问用户。
- 文件不存在或为空时，才请用户提供 token（或让用户创建该文件）；也可使用已有的 `GH_TOKEN` 环境变量 / `gh auth login` 登录态。
- 该文件含密钥：已被 `.gitignore` 忽略，不要提交、打印、回显或写入日志/回复。

## 通用输入

| 输入 | 必填 | 说明 |
| --- | --- | --- |
| `request_id` | 是 | 唯一标识，建议 `$(date +%s)-$RANDOM`，仅用字母数字和 `-` |
| `artifact_password` | 是 | 产物 zip 的密码，自行生成随机串并告知用户 |
| `target` | 否 | 芯片：`esp32` `esp32s2` `esp32s3` `esp32c2` `esp32c3` `esp32c5` `esp32c6` `esp32c61` `esp32h2` `esp32p4`。Base64 模式默认 `esp32`；源码包模式留空则沿用工程 `sdkconfig` 中的 `CONFIG_IDF_TARGET` |
| `idf_version` | 否 | `espressif/idf` 镜像 tag，如 `v6.0.2`（默认）、`v5.4.1`、`v5.4`、`release-v5.5`、`latest` |

## Base64 模式（推荐）

1. 准备文件：

   - `main/main.c`：实现 `void app_main(void)`；用 C++ 时文件名为 `main.cpp`，入口写 `extern "C" void app_main(void)`，并传 `main_file=main.cpp`。
   - `sdkconfig.defaults`（可选）：每行一个 `CONFIG_xxx=值`，例如 `CONFIG_ESPTOOLPY_FLASHSIZE_4MB=y`。
   - `main/idf_component.yml`（可选）：只能写 ESP Component Registry 依赖，例如：

     ```yaml
     dependencies:
       espressif/led_strip: "^3"
     ```

   组件版本要与 IDF 版本匹配（例如 `led_strip` 2.x 在 IDF 6.0 下编不过，要用 `^3`）。

2. 触发工作流：

   ```bash
   REPO=OnlineCompilerEnyone/idf-online-compiler
   REQ="$(date +%s)-$RANDOM"
   PASS="$(openssl rand -hex 8)"

   gh workflow run idf-compile.yml -R "$REPO" \
     -f request_id="$REQ" \
     -f artifact_password="$PASS" \
     -f target=esp32s3 \
     -f main_file=main.c \
     -f encoded_main="$(base64 -w0 main/main.c)"
   # 可选：-f encoded_sdkconfig="$(base64 -w0 sdkconfig.defaults)" \
   #       -f encoded_manifest="$(base64 -w0 main/idf_component.yml)" \
   #       -f idf_version=v5.4.1
   ```

   macOS 的 `base64` 没有 `-w0`，改用 `base64 -i <file> | tr -d '\n'`。

3. 等待并取回产物（见下文「等待与下载」）。

## 源码包模式（需要用户提供中转链接）

用户提供链接后（例如对象存储/文件中转站的直链）：

```bash
gh workflow run idf-compile.yml -R "$REPO" \
  -f request_id="$REQ" \
  -f artifact_password="$PASS" \
  -f target=esp32s3 \
  -f project_url="https://example.com/project.zip"
```

源码包要求：

- 仅支持 ZIP 或 tar.gz；链接必须可**直接下载**（不是网页预览页），无需登录。
- 压缩包根目录必须有 `CMakeLists.txt`（含 `project(...)`）；如果只有一个顶层文件夹（如 GitHub 的 Download ZIP），会自动展开。
- 下载 ≤ 50 MiB，解压后 ≤ 200 MiB，条目 ≤ 10000；不允许符号链接、硬链接、特殊文件、绝对路径和 `..`。
- 工作流允许 `http://` 与 `https://`，但 HTTP 不加密，优先用 HTTPS。
- 打包前清理 `build/`、`managed_components/`、`.git/` 等无关内容（`build/` 在云端也会被删除）。

### 自建中转链接：推荐 litterbox

需要自己提供直链时，**推荐 litterbox**（`litterbox.catbox.moe`，Catbox 的临时托管：匿名、最长 72 小时、返回可直接下载的直链）。不要用 storage.to——它的 CDN 会拦 runner 的 urllib，报 `Project download failed (HTTP 403)`。

## 等待与下载

```bash
# 找到刚触发的 run（run-name 含 request_id）
sleep 5
RUN_ID="$(gh run list -R "$REPO" --workflow idf-compile.yml --limit 20 \
  --json databaseId,displayTitle -q ".[] | select(.displayTitle | contains(\"$REQ\")) | .databaseId" | head -n1)"

# 等待结束（需拉取约 5 GB 的 IDF 镜像，通常 4–8 分钟；工作流超时 30 分钟）
gh run watch "$RUN_ID" -R "$REPO" --exit-status

# 成功：下载并解压
gh run download "$RUN_ID" -R "$REPO" -n "firmware-$REQ" -D out
unzip -P "$PASS" "out/firmware-$REQ-password.zip" -d firmware
```

失败时查看日志尾部：

```bash
gh run view "$RUN_ID" -R "$REPO" --log-failed | tail -n 80
```

根据错误修改代码或配置后用新的 `request_id` 重试。产物只保留 1 天。

## 使用 curl + Token（无需安装 gh）

用户只需提供一个有 GitHub 权限的 token：经典 PAT 勾选 `workflow` + `public_repo`，或对目标仓库授予 `Actions: Read and write` 的 Fine-grained PAT。需要 `curl`、`jq`、`base64`、`unzip`。token 优先按上文「Token 配置」从 `github_action_token.env` 读取；不要打印 token 或写进日志、回复。

```bash
# GH_TOKEN 已按「Token 配置」加载；否则手动设置：export GH_TOKEN="<用户提供的 token>"
REPO=OnlineCompilerEnyone/idf-online-compiler
API="https://api.github.com/repos/$REPO"
H=(-H "Authorization: Bearer $GH_TOKEN" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28")
REQ="$(date +%s)-$RANDOM"
PASS="$(openssl rand -hex 8)"

# 1) 触发（成功返回 HTTP 204）。Base64 模式：
jq -n --arg req "$REQ" --arg pass "$PASS" \
  --arg main "$(base64 -w0 main/main.c)" \
  '{ref:"main", inputs:{request_id:$req, artifact_password:$pass, target:"esp32s3", main_file:"main.c", encoded_main:$main}}' \
| curl -sS -o /dev/null -w '%{http_code}\n' -X POST "${H[@]}" -d @- "$API/actions/workflows/idf-compile.yml/dispatches"

# 源码包模式（仅用户提供了中转链接时）：
# jq -n --arg req "$REQ" --arg pass "$PASS" --arg url "https://example.com/project.zip" \
#   '{ref:"main", inputs:{request_id:$req, artifact_password:$pass, project_url:$url}}' \
# | curl -sS -o /dev/null -w '%{http_code}\n' -X POST "${H[@]}" -d @- "$API/actions/workflows/idf-compile.yml/dispatches"

# 2) 按 request_id 找到 run（run-name 含 request_id，可能要等几秒）
RUN_ID=""
for i in $(seq 1 12); do
  RUN_ID="$(curl -sS "${H[@]}" "$API/actions/workflows/idf-compile.yml/runs?event=workflow_dispatch&per_page=30" \
    | jq -r --arg req "$REQ" '.workflow_runs[] | select(.display_title | contains($req)) | .id' | head -n1)"
  [ -n "$RUN_ID" ] && break; sleep 5
done
echo "run: $RUN_ID  https://github.com/$REPO/actions/runs/$RUN_ID"

# 3) 轮询直到完成（通常 4–8 分钟，工作流超时 30 分钟）
while :; do
  R="$(curl -sS "${H[@]}" "$API/actions/runs/$RUN_ID")"
  STATUS="$(jq -r .status <<<"$R")"; CONCLUSION="$(jq -r .conclusion <<<"$R")"
  echo "$STATUS $CONCLUSION"
  [ "$STATUS" = completed ] && break; sleep 10
done

# 4a) 成功：下载 artifact（-L 跟随重定向）并解压（外层 artifact zip 无密码，内层固件 zip 需要 $PASS）
if [ "$CONCLUSION" = success ]; then
  ART_URL="$(curl -sS "${H[@]}" "$API/actions/runs/$RUN_ID/artifacts" \
    | jq -r --arg n "firmware-$REQ" '.artifacts[] | select(.name==$n) | .archive_download_url')"
  curl -sS -L "${H[@]}" -o artifact.zip "$ART_URL"
  unzip -o artifact.zip -d out
  unzip -P "$PASS" "out/firmware-$REQ-password.zip" -d firmware
else
  # 4b) 失败：取失败 job 的日志尾部
  JOB_ID="$(curl -sS "${H[@]}" "$API/actions/runs/$RUN_ID/jobs" | jq -r '.jobs[] | select(.conclusion=="failure") | .id' | head -n1)"
  curl -sS -L "${H[@]}" "$API/actions/jobs/$JOB_ID/logs" | tail -n 80
fi
```

说明：

- 触发返回 `401/403/404` 多为 token 权限不足或仓库不可访问；`422` 多为输入非法（如 `ref` 分支不存在，或缺少必填输入）。
- `ref` 默认 `main`，使用 fork 时按其默认分支调整。
- macOS 的 `base64` 没有 `-w0`，改用 `base64 -i <file> | tr -d '\n'`。

## Windows（PowerShell 等价实现）

Windows 上没有 bash 时，用系统自带的 Windows PowerShell 5.1 即可，不必安装 `gh`、`jq`、`base64`、`openssl`（pwsh 7 同样适用）。只有解压带密码的产物需要 7-Zip（`winget install 7zip.7zip`），因为 `Expand-Archive` 不支持密码。

先按「Token 配置」加载 token（Windows 写法）：

```powershell
$SkillDir = '<本 SKILL.md 所在目录>'
$envFile  = Join-Path $SkillDir 'github_action_token.env'
if (Test-Path $envFile) {
  ((Get-Content -LiteralPath $envFile) -match '^\s*GH_TOKEN=') |
    ForEach-Object { $env:GH_TOKEN = ($_ -replace '^\s*GH_TOKEN=', '').Trim() }
}
if (-not $env:GH_TOKEN) { throw '未找到 GH_TOKEN' }
```

变量与请求头：

```powershell
$Repo = 'OnlineCompilerEnyone/idf-online-compiler'
$Api  = "https://api.github.com/repos/$Repo"
$H = @{
  Authorization          = "Bearer $env:GH_TOKEN"
  Accept                 = 'application/vnd.github+json'
  'X-GitHub-Api-Version' = '2022-11-28'
}
$Req  = '{0}-{1}' -f [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(), (Get-Random -Minimum 1000 -Maximum 99999)
$Pass = -join (1..32 | ForEach-Object { '0123456789abcdef'[(Get-Random -Maximum 16)] })
```

Base64 模式触发（`ToBase64String` 等价于 `base64 -w0`，单行无换行）：

```powershell
$main = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path 'main/main.c')))
$body = @{
  ref    = 'main'
  inputs = @{
    request_id        = $Req
    artifact_password = $Pass
    target            = 'esp32s3'
    main_file         = 'main.c'
    encoded_main      = $main
  }
} | ConvertTo-Json -Depth 5 -Compress
Invoke-RestMethod -Method Post -Headers $H -ContentType 'application/json' -Body $body `
  -Uri "$Api/actions/workflows/idf-compile.yml/dispatches"
```

源码包模式把 `inputs` 换成 `@{ request_id = $Req; artifact_password = $Pass; project_url = 'https://example.com/project.zip' }`。

按 `request_id` 找 run（`run-name` 固定为 `ESP-IDF compile • <request_id>`）：

```powershell
$RunId = $null
for ($i = 0; $i -lt 12 -and -not $RunId; $i++) {
  $runs  = Invoke-RestMethod -Headers $H -Uri "$Api/actions/workflows/idf-compile.yml/runs?event=workflow_dispatch&per_page=30"
  $RunId = ($runs.workflow_runs | Where-Object { $_.display_title -like "*$Req*" } | Select-Object -First 1).id
  if (-not $RunId) { Start-Sleep -Seconds 5 }
}
if (-not $RunId) { throw "没有找到 request_id=$Req 的 run" }
"run $RunId  https://github.com/$Repo/actions/runs/$RunId"
```

轮询并取回产物（外层 artifact zip 无密码，内层固件 zip 需要 `$Pass`）：

```powershell
do {
  Start-Sleep -Seconds 10
  $run = Invoke-RestMethod -Headers $H -Uri "$Api/actions/runs/$RunId"
  "$($run.status) $($run.conclusion)"
} while ($run.status -ne 'completed')

if ($run.conclusion -eq 'success') {
  $arts = Invoke-RestMethod -Headers $H -Uri "$Api/actions/runs/$RunId/artifacts"
  $url  = ($arts.artifacts | Where-Object { $_.name -eq "firmware-$Req" }).archive_download_url
  Invoke-WebRequest -Headers $H -Uri $url -OutFile 'artifact.zip' -UseBasicParsing
  Expand-Archive -LiteralPath 'artifact.zip' -DestinationPath 'out' -Force
  & "$env:ProgramFiles\7-Zip\7z.exe" x "out\firmware-$Req-password.zip" "-p$Pass" '-ofirmware' -y
} else {
  $jobs  = Invoke-RestMethod -Headers $H -Uri "$Api/actions/runs/$RunId/jobs"
  $jobId = ($jobs.jobs | Where-Object { $_.conclusion -eq 'failure' } | Select-Object -First 1).id
  $log   = Invoke-WebRequest -Headers $H -Uri "$Api/actions/jobs/$jobId/logs" -UseBasicParsing
  ($log.Content -split "`n") | Select-Object -Last 80
}
```

- `Invoke-RestMethod` 遇 4xx/5xx 直接抛异常，状态码取 `$_.Exception.Response.StatusCode.value__`；触发成功返回 204 且响应体为空，不抛异常即为成功。
- `archive_download_url` 会 302 到签名地址，`Invoke-WebRequest` 自动跟随；换主机时 .NET 会丢弃 `Authorization`，签名 URL 本就不需要它。
- 7-Zip 默认装在 `$env:ProgramFiles\7-Zip\7z.exe`；自定义安装目录时改该路径即可。
- 装 `gh` 亦可（`winget install GitHub.cli`），但本节命令不依赖它。

## 产物说明

```
firmware/
├── bootloader/bootloader.bin
├── partition_table/partition-table.bin
├── ota_data_initial.bin          （分区表含 otadata 时）
├── firmware.bin                  （应用；源码包模式下为 <project名>.bin）
├── firmware.elf, firmware.map
├── merged-0x0.bin                （单文件镜像，刷 0x0）
├── flash_args.txt                （现成的 esptool 命令）
├── flasher_args.json, sdkconfig
├── build.log
└── BUILD-INFO.txt
```

把 `flash_args.txt` 中的命令交给用户，`COM_PORT` 换成实际串口，优先刷 `merged-0x0.bin`：

```bash
esptool.py --chip esp32s3 -p /dev/ttyUSB0 -b 460800 write_flash 0x0 merged-0x0.bin
```

## 限制（会被工作流直接拒绝）

- `target` 必须是上表中的芯片；`idf_version` 必须是存在的 `espressif/idf` 镜像 tag。
- `main_file` 只能是 `main.c` 或 `main.cpp`。
- `idf_component.yml` 禁止 `git`、`path`、`override_path`、`registry_url`、`service_url` 和任何 `http(s)://` 地址。
- 源码包根目录必须有带 `project(...)` 的 `CMakeLists.txt`。
- 不要在工程或输入中放任何密钥；`artifact_password` 对能看到该 run 的人可见。

## 排错速查

| 现象 | 处理 |
| --- | --- |
| `Missing Base64 project inputs` | `encoded_main` 为空；确认文件存在且已编码 |
| `无法拉取 espressif/idf:xxx` | `idf_version` 不是存在的镜像 tag |
| set-target 报芯片不支持 | 该 IDF 版本不支持此芯片，换更新的 `idf_version` |
| `undefined reference to app_main` | C++ 入口缺 `extern "C"`，或 `main_file` 与实际语言不符 |
| 组件编译报 undeclared / implicit declaration | 组件版本与 IDF 版本不匹配，升级组件主版本 |
| `Project download failed` | 中转链接失效/需要登录/不是直链 |
| 工程包根目录缺 `CMakeLists.txt` | 重新打包，保证工程根在压缩包根 |
| `unzip` 提示密码错误 | 使用触发时的 `PASS` |
| 找不到 run | 稍等几秒重试，并确认 `REQ` 一致 |
