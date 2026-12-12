# ESP-IDF Online Compiler

在浏览器里贴一份 `main/main.c`（可选 `sdkconfig.defaults`、`main/idf_component.yml`），选好芯片，云端用官方 `espressif/idf` Docker 镜像执行 `idf.py build`，然后下载加密后的固件产物，本地不需要装 ESP-IDF。

本项目由 [Arduino Online Compiler](../arduino-online-compiler) 改造而来：OAuth 登录、双 token 降级、Workflow 派发、状态轮询、产物代理下载、工程包安全解压这些基础设施保持不变，编译侧从 PlatformIO + Arduino 换成了 **ESP-IDF（CMake + idf.py）**。

## 功能

- 在线编辑：`main/main.c` 或 `main/main.cpp`（C/C++ 切换）、`sdkconfig.defaults`、`main/idf_component.yml`；工程的两个 `CMakeLists.txt` 由工作流自动生成，首次进入自带可编译的示例。
- 工程包 URL：完整 ESP-IDF 工程的 zip/tar.gz，由 Actions 下载解压（支持 `components/`、自定义分区表等）。
- 芯片目标下拉框：`esp32`、`esp32s2`、`esp32s3`、`esp32c2`、`esp32c3`、`esp32c5`、`esp32c6`、`esp32c61`、`esp32h2`、`esp32p4`。
- ESP-IDF 版本可选，取值为 `espressif/idf` 镜像 tag（默认 `v6.0.2`）。
- 本地自动保存草稿、压缩包密码、版本与最近一次编译状态，刷新后自动恢复并继续轮询。
- 产物为加密 zip：`firmware-<request_id>-password.zip`，内含分段 bin、`merged-0x0.bin` 和现成的 esptool 命令。
- 编译失败自动拉取失败 job 的日志并抽取错误上下文（识别 GCC、CMake、ninja 错误）。
- 双 token 策略：平台 `GITHUB_SERVICE_TOKEN` 优先，遇到 401/403/429 自动降级到个人 OAuth 授权。
- 中英双语界面。

## 支持范围

| 项目 | 支持情况 |
| --- | --- |
| ESP-IDF 版本 | 任意存在的 `espressif/idf` 镜像 tag：`v6.0.2`、`v5.4.1`、`v5.4`、`release-v5.5`、`latest` 等；默认 `v6.0.2` |
| 芯片目标 | 上述 10 种；所选芯片需要被该 IDF 版本支持（例如 `esp32c5`/`esp32c61` 需要 v5.5+） |
| 网页输入体积上限 | `main.c` ≤ 40KB，`sdkconfig.defaults` ≤ 8KB，`idf_component.yml` ≤ 4KB |
| Actions 工程包体积上限 | 下载 ≤ 50 MiB，解压后 ≤ 200 MiB，最多 10000 个条目 |
| 组件依赖 | 在线编辑模式只允许 ESP Component Registry 依赖；拒绝 `git`、`path`、`override_path`、`registry_url`、`service_url` 和 `http(s)://` |

最小可用 `main/main.c`：

```c
#include <stdio.h>

void app_main(void)
{
    printf("Hello ESP-IDF\n");
}
```

C++ 写法：切换到 `main.cpp`，入口声明为 `extern "C" void app_main(void)`。

## 输入方式

| 方式 | 传给工作流的输入 | 说明 |
| --- | --- | --- |
| 在线编辑 | `encoded_main` + `main_file`，可选 `encoded_sdkconfig`、`encoded_manifest` | Base64 编码；工作流生成根 `CMakeLists.txt`（`project(firmware)`）与 `main/CMakeLists.txt` |
| 工程包 / Actions 手动 | `project_url` | HTTP/HTTPS 链接，工作流用 `scripts/download-project.py` 下载并解压 |
| 两者共用 | `target`、`idf_version`、`request_id`、`artifact_password` | `target` 在线编辑默认 `esp32`；工程包模式留空时沿用工程的 `sdkconfig`/`sdkconfig.defaults` 中的 `CONFIG_IDF_TARGET` |

优先级：`project_url` 非空时忽略在线编辑的文件；下载、解压或校验失败会直接终止，**不会回退**到 Base64 输入。

工程包要求：

- 仅支持 ZIP 或 tar.gz；
- 压缩包**根目录**必须有 `CMakeLists.txt` 且包含 `project(...)`；若压缩包只有一个顶层文件夹（如 GitHub 的 Download ZIP 产生的 `repo-main/`），会自动展开；
- 只接受普通文件和目录，符号链接、硬链接、特殊文件、绝对路径和 `..` 穿越都会被拒绝；
- 工程包里的 `build/` 目录会在编译前删除；`sdkconfig` 保留。

网页提交的 URL 仅允许 `https://`，并拒绝本机/内网地址；Actions 手动填写的链接允许 `http://`。

## 目录结构

```
.
├── frontend/                     Vue 3 + Vite SPA（编辑器、状态轮询、下载）
│   └── src/components/
│       ├── CodeEditor.vue        CodeMirror 6 封装（cpp / ini / yaml）
│       └── CompileForm.vue       表单 + 编译状态机
├── functions/[[path]].ts         Cloudflare Pages Function：OAuth、会话、输入校验、GitHub API 代理
├── scripts/idf-build.sh          在 espressif/idf 容器内执行 set-target + idf.py build
├── scripts/collect-artifacts.sh  按 build/flasher_args.json 收集产物、合并 merged-0x0.bin、生成 flash 命令
├── scripts/verify-bundle.sh      collect-artifacts.sh 自测（伪造 build 目录与 esptool）
├── scripts/download-project.py   工程包下载与安全解压
├── scripts/test-download-project.py  工程包下载/解压 + 工作流 Prepare 步骤单元测试
├── .github/workflows/idf-compile.yml  ESP-IDF 编译工作流
└── skill/idf-online-compiler/SKILL.md  供 AI 代理使用的编译 Skill
```

## 本地开发

```bash
npm install --prefix frontend
npm run typecheck --prefix frontend
npm run dev --prefix frontend         # http://localhost:5173

python3 scripts/test-download-project.py
bash scripts/verify-bundle.sh

# Pages Functions（另开一个终端，需要 wrangler）
cp .dev.vars.example .dev.vars        # 填入 OAuth / 仓库配置
npm run build --prefix frontend
wrangler pages dev frontend/dist --local --port 8787
```

在本机有 Docker 时，可以用与 CI 相同的方式验证一次真实编译：

```bash
docker run --rm -v "$PWD:/work" -w /work -e IDF_BUILD_TARGET=esp32s3 \
  espressif/idf:v6.0.2 bash scripts/idf-build.sh <工程目录>
docker run --rm -v "$PWD:/work" -w /work espressif/idf:v6.0.2 \
  bash scripts/collect-artifacts.sh <工程目录> bundle
```

## 部署到 Cloudflare Pages

1. 新建 Pages 项目并连接本仓库。
2. 构建配置：Build Command `npm install --prefix frontend && npm run build --prefix frontend`，Output `frontend/dist`，Functions `functions`。
3. 在 **Settings → Variables** 配置：

| 变量 | 说明 |
| --- | --- |
| `GITHUB_CLIENT_ID` / `GITHUB_CLIENT_SECRET` | GitHub OAuth App 凭据 |
| `GITHUB_OAUTH_REDIRECT_URI` | 必须与 OAuth App 回调地址一致，例如 `https://<你的域名>/auth/callback` |
| `SESSION_SECRET` | 32+ 字节随机串（会话 cookie 的 HMAC 密钥） |
| `GITHUB_REPO_OWNER` / `GITHUB_REPO_NAME` | 承载 Actions 的仓库 |
| `GITHUB_WORKFLOW_ID` | `idf-compile.yml` |
| `GITHUB_WORKFLOW_REF` | 默认 `main` |
| `FRONTEND_URL` | 授权完成后的跳转地址 |
| `ALLOWED_ORIGINS` | 允许的跨域来源，逗号分隔 |
| `GITHUB_REQUIRE_PRIVATE_REPO` | 访问私有仓库时设为 `true`（会申请 `repo` scope） |
| `GITHUB_SERVICE_TOKEN` | 可选，平台默认 Fine-grained PAT（仅需 `workflow` + `public_repo`） |

## 编译流水线

```
浏览器                      Pages Functions                    GitHub Actions
  │ POST /api/compile {encodedMain, mainFile, encodedSdkconfig?, encodedManifest?, target, idfVersion?, password}
  │                   或 {projectUrl, target?, idfVersion?, password}
  │────────────────────────▶ 校验体积/密码/target/版本/组件清单
  │                          workflow_dispatch ─────────────▶ 建 run（run-name 含 request_id）
  │◀── {requestId, runId}
  │ GET /api/status/...（10s 轮询）
  │ GET /api/artifacts/...  流式回传产物
```

工作流步骤：解码输入或下载工程包 → 防御性校验 → 腾出磁盘 → `docker pull espressif/idf:<版本>` → 恢复 ccache 与组件缓存 → 容器内 `idf.py set-target` + `idf.py build` → 收集产物 → 打包加密 zip → 上传 artifact（保留 1 天）→ 写 Job Summary。

首次编译需要拉取约 5 GB 的镜像，通常 4–8 分钟；工作流超时 30 分钟。

### 产物内容

```
firmware-<request_id>-password.zip
├── bootloader/bootloader.bin
├── partition_table/partition-table.bin
├── ota_data_initial.bin          （分区表含 otadata 时）
├── firmware.bin                  （应用；工程包模式下为 <project名>.bin）
├── firmware.elf / firmware.map
├── merged-0x0.bin                ← 单文件镜像，含全部分段，直刷 0x0
├── flash_args.txt                ← 现成的 esptool 命令
├── flasher_args.json, sdkconfig
├── build.log
└── BUILD-INFO.txt
```

`flash_args.txt` 示例（esp32s3）：

```bash
# 方式一（推荐）
esptool.py --chip esp32s3 -p COM_PORT -b 460800 write_flash 0x0 merged-0x0.bin

# 方式二（分段，与 idf.py flash 一致）
esptool.py --chip esp32s3 -p COM_PORT -b 460800 --before default_reset --after hard_reset write_flash \
  --flash_mode dio --flash_size 4MB --flash_freq 80m \
  0x0 bootloader/bootloader.bin 0x8000 partition_table/partition-table.bin 0xd000 ota_data_initial.bin 0x10000 firmware.bin
```

分段偏移全部取自 `build/flasher_args.json`，所以 bootloader 偏移（esp32/esp32s2 为 `0x1000`，esp32p4 为 `0x2000`，其他为 `0x0`）和自定义分区表都会自动正确。

## 安全说明

- 工作流固定 `permissions: contents: read`，`actions/checkout` 不保留凭据，构建容器中不注入任何 secret。
- 在线编辑模式只能提交一个源文件与配置文件，`CMakeLists.txt` 由工作流生成；组件清单只允许 Registry 依赖。**Registry 组件本身仍可携带 CMake 脚本，在 runner 上执行，这是本方案残留的风险。**
- 工程包模式下工程自带的 `CMakeLists.txt` 可以执行任意命令，后端与工作流的检查不是安全沙箱，代码在无 secret 的 runner 上运行。
- `target` 与 `idf_version` 在后端和工作流里都按白名单/正则校验，再以环境变量传给 shell，避免注入。
- 压缩包密码作为 `workflow_dispatch` 输入传递，能读该 run 的人可以看到它；它只用于防止产物被随意抓取。
- 公开服务上线前建议加 Cloudflare Turnstile、按用户/IP 限流，并限制仓库并发。

## 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| `无法拉取 espressif/idf:xxx` | 版本 tag 不存在；到 Docker Hub 的 `espressif/idf` 查看可用 tag |
| `Target 'xxx' is not supported` / set-target 失败 | 所选 IDF 版本不支持该芯片，换更新的版本 |
| `undefined reference to app_main` | C++ 源文件没写 `extern "C"` |
| `Failed to resolve component` | `idf_component.yml` 中的组件名或版本写错，到 components.espressif.com 查询 |
| `工程包根目录必须包含 CMakeLists.txt` | 重新打包，保证工程根在压缩包根目录（或只有一层顶层文件夹） |
| 产物里没有 `merged-0x0.bin` | 看 CI 日志中 `merged image skipped` 的原因；分段 bin 与 `flash_args.txt` 仍可用 |
