# Repository Guidelines

## Project Structure & Module Organization
- `frontend/` – Vue 3 + Vite SPA. UI lives in `src/components/` (`CompileForm.vue` holds the form/status machine, `CodeEditor.vue` wraps CodeMirror 6 for `cpp`, `ini` and `yaml`); app bootstrap in `src/main.ts`, i18n in `src/i18n.ts`, shared styles in `src/style.scss`.
- `functions/[[path]].ts` – Cloudflare Pages Function for `/auth/*` and `/api/*`: OAuth flow, signed session cookie, input validation (target whitelist, IDF version pattern, size limits, `idf_component.yml` source rules), workflow dispatch, status polling, artifact proxying, job-log extraction.
- `scripts/idf-build.sh` – runs inside the `espressif/idf` container: optional `idf.py set-target`, then `idf.py build`.
- `scripts/collect-artifacts.sh` – reads `build/flasher_args.json`, copies every flash segment, writes `flash_args.txt`, and merges `merged-0x0.bin` with esptool (v5 `merge-bin`, v4 `merge_bin` fallback). Runs inside the IDF container in CI.
- `scripts/download-project.py` – downloads `project_url` over HTTP/HTTPS and extracts the archive safely (path traversal / links / size limits); the archive root must contain `CMakeLists.txt`.
- `.github/workflows/idf-compile.yml` – the real build: download `project_url` or decode Base64 inputs and generate the CMake files → validate → pull `espressif/idf:<version>` → restore ccache/component cache → build in container → bundle → encrypt → upload artifact.
- `.dev.vars.example` – template for Wrangler local secrets; copy to `.dev.vars`.

## Build, Test, and Development Commands
- `npm install --prefix frontend`, `npm run typecheck --prefix frontend`, `npm run build --prefix frontend`.
- `npm run dev --prefix frontend` – Vite dev server on `:5173`; pair with `wrangler pages dev frontend/dist --local --port 8787`.
- `bash scripts/verify-bundle.sh` – self-test for `collect-artifacts.sh` against a synthetic `build/` tree and fake esptool binaries.
- `python3 scripts/test-download-project.py` – unit tests for `download-project.py` plus the workflow's Prepare project step (Base64 inputs, generated CMake files, target/version/manifest rejection, zip/tar.gz, limits, path traversal).
- With Docker: `docker run --rm -v "$PWD:/work" -w /work -e IDF_BUILD_TARGET=esp32s3 espressif/idf:v6.0.2 bash scripts/idf-build.sh <project>` reproduces the CI build.

## Coding Style & Naming Conventions
- TypeScript-first Vue components using `<script setup>`, two-space indentation, single quotes.
- PascalCase component filenames, kebab-case for helpers/assets.
- Backend stays a single Pages Function file; Chinese user-facing messages, English logs.
- Keep the target list, IDF version pattern, `main_file` values and `idf_component.yml` forbidden keys identical in `functions/[[path]].ts`, `frontend/src/components/CompileForm.vue` and `.github/workflows/idf-compile.yml`.

## Testing Guidelines
- Run `verify-bundle.sh` and `test-download-project.py` after touching scripts or the Prepare step.
- Manual end-to-end: submit the template build, confirm status polling, failed-build log extraction, artifact download, and refresh persistence.

## Commit & Pull Request Guidelines
- Conventional Commits (`feat`, `fix`, `chore`, `docs`) with concise (<72 char) imperatives.

## Security & Configuration Tips
- Never commit secrets; local values go to `.dev.vars`, production to Cloudflare Pages → Settings → Variables.
- Required env vars: `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `GITHUB_OAUTH_REDIRECT_URI`, `SESSION_SECRET`, `GITHUB_REPO_OWNER`, `GITHUB_REPO_NAME`, `GITHUB_WORKFLOW_ID` (`idf-compile.yml`), `GITHUB_WORKFLOW_REF`, `FRONTEND_URL`, `ALLOWED_ORIGINS`; optional `GITHUB_SERVICE_TOKEN`, `GITHUB_REQUIRE_PRIVATE_REPO`.
- The build runs untrusted code: keep `permissions: contents: read`, `persist-credentials: false`, never pass secrets into the container, and pass `target`/`idf_version` to shell steps only through validated outputs and env vars.
- Web `project_url` submissions stay https-only with private/local hosts rejected; the Actions manual path also allows http.
