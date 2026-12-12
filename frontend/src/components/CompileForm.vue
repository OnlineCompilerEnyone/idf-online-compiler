<template>
  <section class="panel">
    <section v-if="!sessionLoaded" class="loading-card">
      <p>{{ t('compileForm.loading') }}</p>
    </section>

    <template v-else>
      <section v-if="isAuthenticated && missingScopes.length > 0" class="status warning">
        {{ t('compileForm.missingScopes', { scopes: missingScopes.join(', ') }) }}
      </section>

      <form class="form" @submit.prevent="handleSubmit">
        <div class="source-mode" role="radiogroup" :aria-label="t('compileForm.source.legend')">
          <button
            type="button"
            role="radio"
            :aria-checked="sourceMode === 'files'"
            :class="{ active: sourceMode === 'files' }"
            :disabled="pending"
            @click="sourceMode = 'files'"
          >
            {{ t('compileForm.source.files') }}
          </button>
          <button
            type="button"
            role="radio"
            :aria-checked="sourceMode === 'url'"
            :class="{ active: sourceMode === 'url' }"
            :disabled="pending"
            @click="sourceMode = 'url'"
          >
            {{ t('compileForm.source.url') }}
          </button>
        </div>

        <label class="field">
          <span>{{ t('compileForm.fields.target.label') }}</span>
          <select v-model="target" class="select" :disabled="pending">
            <option v-if="sourceMode === 'url'" value="">
              {{ t('compileForm.fields.target.keep') }}
            </option>
            <option v-for="item in TARGETS" :key="item" :value="item">{{ item }}</option>
          </select>
          <p class="field-hint">{{ t('compileForm.fields.target.hint') }}</p>
        </label>

        <div v-if="sourceMode === 'url'" class="field">
          <label for="project-url">{{ t('compileForm.fields.projectUrl.label') }}</label>
          <input
            id="project-url"
            v-model="projectUrl"
            type="url"
            inputmode="url"
            autocomplete="off"
            autocorrect="off"
            autocapitalize="none"
            spellcheck="false"
            maxlength="2048"
            :placeholder="t('compileForm.fields.projectUrl.placeholder')"
            :disabled="pending"
          />
          <p class="field-hint">{{ t('compileForm.fields.projectUrl.hint') }}</p>
        </div>

        <template v-else>
          <div class="field">
            <div class="field-header">
              <span>main/{{ mainFile }}</span>
              <div class="source-mode small" role="radiogroup" :aria-label="t('compileForm.fields.main.language')">
                <button
                  v-for="name in MAIN_FILES"
                  :key="name"
                  type="button"
                  role="radio"
                  :aria-checked="mainFile === name"
                  :class="{ active: mainFile === name }"
                  :disabled="pending"
                  @click="mainFile = name"
                >
                  {{ name === 'main.c' ? 'C' : 'C++' }}
                </button>
              </div>
            </div>
            <CodeEditor v-model="mainSource" language="cpp" />
            <p class="field-hint">{{ t('compileForm.fields.main.hint') }}</p>
          </div>

          <div class="field">
            <span>{{ t('compileForm.fields.sdkconfig.label') }}</span>
            <CodeEditor v-model="sdkconfig" language="ini" />
            <p class="field-hint">{{ t('compileForm.fields.sdkconfig.hint') }}</p>
          </div>

          <div class="field">
            <span>{{ t('compileForm.fields.manifest.label') }}</span>
            <CodeEditor v-model="manifest" language="yaml" />
            <p class="field-hint">{{ t('compileForm.fields.manifest.hint') }}</p>
          </div>
        </template>

        <label class="field">
          <span>{{ t('compileForm.fields.artifactPassword.label') }}</span>
          <div class="password-input">
            <input
              v-model="artifactPassword"
              type="text"
              inputmode="text"
              autocomplete="off"
              autocorrect="off"
              autocapitalize="none"
              spellcheck="false"
              maxlength="64"
              :placeholder="t('compileForm.fields.artifactPassword.placeholder')"
              :disabled="pending"
            />
            <button
              type="button"
              class="ghost mini"
              :disabled="pending"
              @click="regenerateArtifactPassword"
            >
              {{ t('compileForm.fields.artifactPassword.regenerate') }}
            </button>
          </div>
          <p class="field-hint">
            {{ t('compileForm.fields.artifactPassword.hint') }}
          </p>
        </label>

        <details class="advanced">
          <summary>{{ t('compileForm.advanced.summary') }}</summary>
          <label class="field">
            <span>{{ t('compileForm.fields.idfVersion.label') }}</span>
            <input
              v-model="idfVersion"
              type="text"
              inputmode="text"
              autocomplete="off"
              autocorrect="off"
              autocapitalize="none"
              spellcheck="false"
              maxlength="32"
              :placeholder="t('compileForm.fields.idfVersion.placeholder')"
              :disabled="pending"
            />
            <p class="field-hint">{{ t('compileForm.fields.idfVersion.hint') }}</p>
          </label>
        </details>

        <div class="actions">
          <div class="primary-actions">
            <button :class="{ loading: pending }" :disabled="pending || !canSubmit" type="submit">
              {{ pending ? t('compileForm.actions.submitting') : t('compileForm.actions.submit') }}
            </button>
            <button :disabled="!canReset" class="ghost" type="button" @click="reset">
              {{ t('compileForm.actions.reset') }}
            </button>
          </div>
          <div class="auth-controls">
            <div v-if="isAuthenticated" class="auth-user">
              <img
                v-if="user?.avatarUrl"
                :src="user.avatarUrl"
                :alt="t('compileForm.auth.avatarAlt')"
              />
              <div v-else class="avatar-fallback">
                {{ user?.login?.[0]?.toUpperCase() ?? 'G' }}
              </div>
              <button class="ghost mini" type="button" @click="logout">
                {{ t('compileForm.auth.logout') }}
              </button>
            </div>
            <button
              v-else
              type="button"
              class="ghost mini"
              :class="{ loading: authLoading }"
              :disabled="authLoading"
              @click="login"
            >
              {{ t('compileForm.auth.login') }}
            </button>
          </div>
        </div>
        <p v-if="shouldEncouragePersonal && !isAuthenticated" class="personal-hint">
          {{ t('compileForm.auth.encouragePersonal') }}
        </p>
        <p v-if="submitHint" class="status warning">{{ submitHint }}</p>
        <p v-if="error" class="status error">{{ error }}</p>
      </form>

      <section v-if="requestId" class="status-card">
        <h2>{{ t('compileForm.status.sectionTitle') }}</h2>
        <p><strong>{{ t('compileForm.status.requestId') }}</strong> {{ requestId }}</p>
        <p v-if="runId"><strong>{{ t('compileForm.status.runId') }}</strong> {{ runId }}</p>
        <p>
          <strong>{{ t('compileForm.status.currentStatus') }}</strong>
          <span :class="['badge', statusClass]">
            <span v-if="isStatusLoading" class="badge-spinner" aria-hidden="true"></span>
            {{ displayStatus }}
          </span>
        </p>
        <p v-if="runUrl">
          <strong>{{ t('compileForm.status.runLinkLabel') }}</strong>
          <button class="link-button" type="button" @click.prevent="openRunUrl">
            {{ t('compileForm.status.openRun') }}
          </button>
        </p>
        <p v-if="submittedIdfVersion">
          <strong>{{ t('compileForm.status.idfVersion') }}</strong> {{ submittedIdfVersion }}
        </p>
        <p v-if="submittedTarget">
          <strong>{{ t('compileForm.status.target') }}</strong> {{ submittedTarget }}
        </p>
        <p>
          <strong>{{ t('compileForm.status.artifactPassword') }}</strong>
          <span class="password-display">{{ artifactPassword }}</span>
        </p>
        <p v-if="artifact && artifactUrl">
          <strong>{{ t('compileForm.status.artifact') }}</strong>
          <button
            :disabled="downloadingArtifact"
            :class="['ghost', { loading: downloadingArtifact }]"
            type="button"
            @click="downloadArtifact"
          >
            {{
              downloadingArtifact
                ? t('compileForm.status.downloading')
                : t('compileForm.status.downloadArtifact', { name: artifact.name })
            }}
          </button>
        </p>

        <section v-if="jobLogs" class="error-logs">
          <h3>{{ t('compileForm.status.errorLogs') }}</h3>
          <pre class="log-content">{{ jobLogs }}</pre>
        </section>
        <section v-else-if="loadingLogs" class="error-logs">
          <p class="loading-text">{{ t('compileForm.status.loadingLogs') }}</p>
        </section>
      </section>
    </template>
  </section>
</template>

<script setup lang="ts">
import axios from 'axios';
import { Base64 } from 'js-base64';
import { computed, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import CodeEditor from './CodeEditor.vue';

type TokenSource = 'service' | 'session';

type SessionPayload = {
  authenticated: boolean;
  serviceTokenAvailable?: boolean;
  defaultTokenSource?: TokenSource | null;
  user?: {
    login: string;
    name: string | null;
    avatarUrl: string | null;
    htmlUrl: string | null;
  } | null;
  tokenScopes?: string[];
  missingScopes?: string[];
  repo?: {
    owner: string;
    name: string;
    workflowId: string;
    ref: string;
  } | null;
};

type WorkflowStatus = {
  status: string;
  conclusion: string;
  message: string;
  failedJobId?: number | null;
};

type ArtifactMeta = {
  id: number;
  name: string;
};

type PersistedJobState = {
  requestId: string;
  runId: number | null;
  runUrl: string | null;
  status: WorkflowStatus;
  artifact: ArtifactMeta | null;
  artifactUrl: string | null;
  artifactPassword?: string | null;
  tokenSource: TokenSource | null;
  idfVersion?: string | null;
  target?: string | null;
};

type ApiErrorPayload = {
  message?: string;
  serviceTokenDegraded?: boolean;
};

const { t, te } = useI18n();

const STORAGE_PREFIX = 'idf-online-compiler';
const STORAGE_MAIN_KEY = `${STORAGE_PREFIX}:main-source`;
const STORAGE_MAIN_FILE_KEY = `${STORAGE_PREFIX}:main-file`;
const STORAGE_SDKCONFIG_KEY = `${STORAGE_PREFIX}:sdkconfig-defaults`;
const STORAGE_MANIFEST_KEY = `${STORAGE_PREFIX}:idf-component`;
const STORAGE_TARGET_KEY = `${STORAGE_PREFIX}:target`;
const STORAGE_PROJECT_URL_KEY = `${STORAGE_PREFIX}:project-url`;
const STORAGE_SOURCE_MODE_KEY = `${STORAGE_PREFIX}:source-mode`;
const STORAGE_JOB_KEY = `${STORAGE_PREFIX}:job-state`;
const STORAGE_PASSWORD_KEY = `${STORAGE_PREFIX}:artifact-password`;
const STORAGE_IDF_VERSION_KEY = `${STORAGE_PREFIX}:idf-version`;

const MAX_MAIN_BYTES = 40 * 1024;
const MAX_SDKCONFIG_BYTES = 8 * 1024;
const MAX_MANIFEST_BYTES = 4 * 1024;
const IDF_VERSION_PATTERN =
  /^(v\d+\.\d+(\.\d+)?(-(beta|rc|dev)\d*)?|release-v\d+\.\d+|latest)$/;

const TARGETS = [
  'esp32',
  'esp32s2',
  'esp32s3',
  'esp32c2',
  'esp32c3',
  'esp32c5',
  'esp32c6',
  'esp32c61',
  'esp32h2',
  'esp32p4'
] as const;
const MAIN_FILES = ['main.c', 'main.cpp'] as const;
type MainFile = (typeof MAIN_FILES)[number];
const MAX_PROJECT_URL_LENGTH = 2048;

type SourceMode = 'files' | 'url';

const DEFAULT_TARGET = 'esp32';

const DEFAULT_MAIN = `#include <stdio.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_chip_info.h"
#include "esp_log.h"

static const char *TAG = "app";

void app_main(void)
{
    esp_chip_info_t info;
    esp_chip_info(&info);
    ESP_LOGI(TAG, "Hello from ESP-IDF online compiler!");
    ESP_LOGI(TAG, "%s, %d core(s), revision v%d.%d", CONFIG_IDF_TARGET, info.cores,
             info.revision / 100, info.revision % 100);

    int count = 0;
    while (1) {
        ESP_LOGI(TAG, "tick %d", count++);
        vTaskDelay(pdMS_TO_TICKS(1000));
    }
}
`;

const DEFAULT_SDKCONFIG = `# sdkconfig.defaults（可选），每行一个 CONFIG_xxx=值，例如：
# CONFIG_ESPTOOLPY_FLASHSIZE_4MB=y
# CONFIG_FREERTOS_HZ=1000
`;

const DEFAULT_MANIFEST = `# main/idf_component.yml（可选），只支持 ESP Component Registry 依赖，例如：
# dependencies:
#   espressif/led_strip: "^3"
`;

const client = axios.create({
  withCredentials: true
});

const session = ref<SessionPayload | null>(null);
const sessionLoaded = ref(false);

const mainSource = ref(DEFAULT_MAIN);
const mainFile = ref<MainFile>('main.c');
const sdkconfig = ref(DEFAULT_SDKCONFIG);
const manifest = ref(DEFAULT_MANIFEST);
const target = ref<string>(DEFAULT_TARGET);
const sourceMode = ref<SourceMode>('files');
const projectUrl = ref('');
const idfVersion = ref('');
const runId = ref<number | null>(null);
const requestId = ref<string | null>(null);
const runUrl = ref<string | null>(null);
const artifactUrl = ref<string | null>(null);
const artifact = ref<ArtifactMeta | null>(null);
const artifactPassword = ref('');
const submittedIdfVersion = ref<string | null>(null);
const submittedTarget = ref<string | null>(null);
const pending = ref(false);
const downloadingArtifact = ref(false);
const error = ref<string | null>(null);
const pollTimer = ref<number | null>(null);
const preferPersonalToken = ref(false);
const lastTokenSource = ref<TokenSource | null>(null);
const serviceTokenDegraded = ref(false);
const authLoading = ref(false);
const jobLogs = ref<string | null>(null);
const loadingLogs = ref(false);

const status = reactive<WorkflowStatus>({
  status: '',
  conclusion: '',
  message: '',
  failedJobId: null
});

const isAuthenticated = computed(() => Boolean(session.value?.authenticated));
const user = computed(() => session.value?.user ?? null);
const missingScopes = computed(() => session.value?.missingScopes ?? []);
const serviceTokenAvailable = computed(() => Boolean(session.value?.serviceTokenAvailable));
const canUsePersonalToken = computed(
  () => isAuthenticated.value && missingScopes.value.length === 0
);
const shouldEncouragePersonal = computed(
  () => !serviceTokenAvailable.value || serviceTokenDegraded.value
);
const canSubmit = computed(() => {
  if (preferPersonalToken.value) {
    return canUsePersonalToken.value;
  }
  if (serviceTokenAvailable.value && !serviceTokenDegraded.value) {
    return true;
  }
  return canUsePersonalToken.value;
});
const submitHint = computed(() => {
  if (canSubmit.value || serviceTokenDegraded.value) {
    return null;
  }
  if (!isAuthenticated.value) {
    return t('compileForm.submitHints.loginRequired');
  }
  if (missingScopes.value.length > 0) {
    return t('compileForm.submitHints.missingScopes');
  }
  return null;
});

const canReset = computed(() => {
  if (pending.value) {
    return false;
  }
  if (runId.value || requestId.value) {
    return true;
  }
  return (
    mainSource.value !== DEFAULT_MAIN ||
    mainFile.value !== 'main.c' ||
    sdkconfig.value !== DEFAULT_SDKCONFIG ||
    manifest.value !== DEFAULT_MANIFEST ||
    target.value !== DEFAULT_TARGET ||
    sourceMode.value !== 'files' ||
    projectUrl.value.trim().length > 0
  );
});

const displayStatus = computed(() => {
  if (!status.status) {
    return t('compileForm.statusDisplay.notStarted');
  }
  if (status.status === 'completed') {
    if (status.conclusion) {
      const conclusionKey = `compileForm.statusDisplay.conclusion.${status.conclusion}`;
      if (te(conclusionKey)) {
        return t(conclusionKey);
      }
      return status.conclusion;
    }
    return t('compileForm.statusDisplay.completed');
  }
  const statusKey = `compileForm.statusDisplay.status.${status.status}`;
  if (te(statusKey)) {
    return t(statusKey);
  }
  return status.status;
});

const statusClass = computed(() => {
  if (!status.status) return 'default';
  if (status.status === 'completed') {
    return status.conclusion === 'success' ? 'success' : 'error';
  }
  if (status.status === 'queued') {
    return 'queued';
  }
  if (status.status === 'in_progress') {
    return 'in-progress';
  }
  return 'progress';
});

const isStatusLoading = computed(
  () => status.status === 'queued' || status.status === 'in_progress'
);

function applyServiceTokenDegraded(payload: ApiErrorPayload | undefined) {
  if (payload?.serviceTokenDegraded) {
    serviceTokenDegraded.value = true;
    if (isAuthenticated.value && missingScopes.value.length === 0) {
      preferPersonalToken.value = true;
    }
  }
}

function generateRandomPassword(length = 16): string {
  const characters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  const bucketLength = characters.length;
  if (length <= 0) {
    return '';
  }
  const cryptoObj = typeof globalThis !== 'undefined' ? globalThis.crypto ?? null : null;
  if (cryptoObj && typeof cryptoObj.getRandomValues === 'function') {
    const randomValues = new Uint32Array(length);
    cryptoObj.getRandomValues(randomValues);
    return Array.from(randomValues, (value) => characters[value % bucketLength]).join('');
  }
  let result = '';
  for (let index = 0; index < length; index += 1) {
    const randomIndex = Math.floor(Math.random() * bucketLength);
    result += characters[randomIndex];
  }
  return result;
}

function readStorage(key: string): string | null {
  if (typeof window === 'undefined') {
    return null;
  }
  try {
    return window.localStorage.getItem(key);
  } catch (err) {
    console.warn('Failed to read from localStorage', err);
    return null;
  }
}

function writeStorage(key: string, value: string | null) {
  if (typeof window === 'undefined') {
    return;
  }
  try {
    if (value) {
      window.localStorage.setItem(key, value);
    } else {
      window.localStorage.removeItem(key);
    }
  } catch (err) {
    console.warn('Failed to write to localStorage', err);
  }
}

// 允许写入空字符串（用户主动清空可选文件时，刷新后不应回到默认模板）
function writeStorageRaw(key: string, value: string) {
  if (typeof window === 'undefined') {
    return;
  }
  try {
    window.localStorage.setItem(key, value);
  } catch (err) {
    console.warn('Failed to write to localStorage', err);
  }
}

function persistPassword(value: string) {
  writeStorage(STORAGE_PASSWORD_KEY, value);
}

function restorePassword() {
  const saved = readStorage(STORAGE_PASSWORD_KEY);
  if (saved && /^[A-Za-z0-9]{8,64}$/.test(saved)) {
    artifactPassword.value = saved;
    return;
  }
  artifactPassword.value = generateRandomPassword();
  persistPassword(artifactPassword.value);
}

function restoreDrafts() {
  const savedMain = readStorage(STORAGE_MAIN_KEY);
  const savedMainFile = readStorage(STORAGE_MAIN_FILE_KEY);
  const savedSdkconfig = readStorage(STORAGE_SDKCONFIG_KEY);
  const savedManifest = readStorage(STORAGE_MANIFEST_KEY);
  const savedTarget = readStorage(STORAGE_TARGET_KEY);
  const savedProjectUrl = readStorage(STORAGE_PROJECT_URL_KEY);
  const savedSourceMode = readStorage(STORAGE_SOURCE_MODE_KEY);
  if (savedMain) {
    mainSource.value = savedMain;
  }
  if (savedMainFile && (MAIN_FILES as readonly string[]).includes(savedMainFile)) {
    mainFile.value = savedMainFile as MainFile;
  }
  if (savedSdkconfig !== null) {
    sdkconfig.value = savedSdkconfig;
  }
  if (savedManifest !== null) {
    manifest.value = savedManifest;
  }
  if (savedProjectUrl) {
    projectUrl.value = savedProjectUrl;
  }
  if (savedSourceMode === 'url' || savedSourceMode === 'files') {
    sourceMode.value = savedSourceMode;
  }
  if (savedTarget !== null) {
    if (savedTarget === '' && sourceMode.value === 'url') {
      target.value = '';
    } else if ((TARGETS as readonly string[]).includes(savedTarget)) {
      target.value = savedTarget;
    }
  }
}

function persistDrafts() {
  writeStorage(STORAGE_MAIN_KEY, mainSource.value || null);
  writeStorage(STORAGE_MAIN_FILE_KEY, mainFile.value);
  writeStorageRaw(STORAGE_SDKCONFIG_KEY, sdkconfig.value);
  writeStorageRaw(STORAGE_MANIFEST_KEY, manifest.value);
  writeStorageRaw(STORAGE_TARGET_KEY, target.value);
  writeStorage(STORAGE_PROJECT_URL_KEY, projectUrl.value.trim() || null);
  writeStorage(STORAGE_SOURCE_MODE_KEY, sourceMode.value);
}

let draftTimer: number | null = null;
function scheduleDraftsPersist() {
  if (typeof window === 'undefined') {
    return;
  }
  if (draftTimer !== null) {
    window.clearTimeout(draftTimer);
  }
  draftTimer = window.setTimeout(() => {
    draftTimer = null;
    persistDrafts();
  }, 400);
}

function restoreIdfVersion() {
  const saved = readStorage(STORAGE_IDF_VERSION_KEY);
  if (saved && IDF_VERSION_PATTERN.test(saved)) {
    idfVersion.value = saved;
  }
}

function regenerateArtifactPassword() {
  artifactPassword.value = generateRandomPassword();
}

function openRunUrl() {
  if (!runUrl.value) return;
  window.open(runUrl.value, '_blank', 'noopener,noreferrer');
}

onMounted(() => {
  restoreDrafts();
  restorePassword();
  restoreIdfVersion();
  loadSession();
});

watch([mainSource, mainFile, sdkconfig, manifest, target, projectUrl, sourceMode], () => {
  scheduleDraftsPersist();
});

// 在线编辑必须指定 target；工程包模式可以沿用工程自己的 sdkconfig 配置
watch(sourceMode, (mode) => {
  if (mode === 'files' && !target.value) {
    target.value = DEFAULT_TARGET;
  }
});

watch([artifactPassword, idfVersion], () => {
  persistPassword(artifactPassword.value);
  writeStorage(STORAGE_IDF_VERSION_KEY, idfVersion.value.trim() || null);
  if (requestId.value) {
    persistJobState();
  }
});

watch([isAuthenticated, shouldEncouragePersonal], ([authed, encourage]) => {
  if (encourage && authed && missingScopes.value.length === 0) {
    preferPersonalToken.value = true;
  } else if (!authed) {
    preferPersonalToken.value = false;
  }
});

watch(missingScopes, (scopes) => {
  if (scopes.length > 0) {
    preferPersonalToken.value = false;
  }
});

async function loadSession() {
  sessionLoaded.value = false;
  try {
    const { data } = await client.get<SessionPayload>('/api/session');
    session.value = data;
    serviceTokenDegraded.value = !data.serviceTokenAvailable;
    if (
      !data.serviceTokenAvailable &&
      data.authenticated &&
      (data.missingScopes?.length ?? 0) === 0
    ) {
      preferPersonalToken.value = true;
    } else if (data.serviceTokenAvailable) {
      preferPersonalToken.value = false;
    }
  } catch (err) {
    console.error('Failed to load session', err);
    session.value = { authenticated: false };
    preferPersonalToken.value = false;
    serviceTokenDegraded.value = true;
  } finally {
    sessionLoaded.value = true;
    if (isAuthenticated.value || serviceTokenAvailable.value) {
      await restoreJobState();
    } else {
      clearJobState();
    }
    authLoading.value = false;
  }
}

function login() {
  if (authLoading.value) return;
  authLoading.value = true;
  window.location.href = '/auth/login';
}

function logout() {
  clearJobState();
  window.location.href = '/auth/logout';
}

function byteLength(value: string): number {
  return new TextEncoder().encode(value).length;
}

function hasContent(value: string): boolean {
  return value.split(/\r?\n/).some((line) => {
    const trimmed = line.trim();
    return trimmed.length > 0 && !trimmed.startsWith('#');
  });
}

async function handleSubmit() {
  const trimmedUrl = projectUrl.value.trim();
  const usingUrl = sourceMode.value === 'url';

  if (usingUrl) {
    if (!trimmedUrl) {
      error.value = t('compileForm.errors.projectUrlRequired');
      return;
    }
    if (trimmedUrl.length > MAX_PROJECT_URL_LENGTH) {
      error.value = t('compileForm.errors.projectUrlTooLong');
      return;
    }
    if (!/^https:\/\//i.test(trimmedUrl)) {
      error.value = t('compileForm.errors.projectUrlInvalid');
      return;
    }
    try {
      new URL(trimmedUrl);
    } catch {
      error.value = t('compileForm.errors.projectUrlInvalid');
      return;
    }
  } else {
    if (!mainSource.value.trim()) {
      error.value = t('compileForm.errors.mainRequired', { file: mainFile.value });
      return;
    }
    if (byteLength(mainSource.value) > MAX_MAIN_BYTES) {
      error.value = t('compileForm.errors.mainTooLarge', { file: mainFile.value });
      return;
    }
    if (byteLength(sdkconfig.value) > MAX_SDKCONFIG_BYTES) {
      error.value = t('compileForm.errors.sdkconfigTooLarge');
      return;
    }
    if (byteLength(manifest.value) > MAX_MANIFEST_BYTES) {
      error.value = t('compileForm.errors.manifestTooLarge');
      return;
    }
  }

  const versionToUse = idfVersion.value.trim();
  if (versionToUse && !IDF_VERSION_PATTERN.test(versionToUse)) {
    error.value = t('compileForm.errors.idfVersionInvalid');
    return;
  }
  const targetToUse = usingUrl ? target.value : target.value || DEFAULT_TARGET;

  const wantsPersonalToken =
    preferPersonalToken.value || !serviceTokenAvailable.value || serviceTokenDegraded.value;
  if (wantsPersonalToken) {
    if (!isAuthenticated.value) {
      error.value = t('compileForm.errors.loginRequired');
      return;
    }
    if (!canUsePersonalToken.value) {
      error.value = t('compileForm.errors.missingScopes');
      return;
    }
  } else if (!serviceTokenAvailable.value && !isAuthenticated.value) {
    error.value = t('compileForm.errors.loginRequired');
    return;
  }

  const normalizedPassword = artifactPassword.value.trim();
  if (!normalizedPassword) {
    error.value = t('compileForm.errors.passwordRequired');
    return;
  }
  if (normalizedPassword.length < 8 || normalizedPassword.length > 64) {
    error.value = t('compileForm.errors.passwordLength');
    return;
  }
  if (!/^[A-Za-z0-9]+$/.test(normalizedPassword)) {
    error.value = t('compileForm.errors.passwordCharset');
    return;
  }
  if (normalizedPassword !== artifactPassword.value) {
    artifactPassword.value = normalizedPassword;
  }

  clearPolling();
  requestId.value = null;
  runId.value = null;
  runUrl.value = null;
  artifactUrl.value = null;
  artifact.value = null;
  status.status = '';
  status.conclusion = '';
  status.message = '';
  status.failedJobId = null;
  jobLogs.value = null;
  error.value = null;

  pending.value = true;

  try {
    const payload: {
      encodedMain?: string;
      mainFile?: string;
      encodedSdkconfig?: string;
      encodedManifest?: string;
      projectUrl?: string;
      target?: string;
      artifactPassword: string;
      useUserToken?: boolean;
      idfVersion?: string;
    } = {
      artifactPassword: normalizedPassword
    };

    if (usingUrl) {
      payload.projectUrl = trimmedUrl;
    } else {
      payload.encodedMain = Base64.encode(mainSource.value);
      payload.mainFile = mainFile.value;
      // 只有注释的可选文件不必上传
      if (hasContent(sdkconfig.value)) {
        payload.encodedSdkconfig = Base64.encode(sdkconfig.value);
      }
      if (hasContent(manifest.value)) {
        payload.encodedManifest = Base64.encode(manifest.value);
      }
    }

    if (targetToUse) {
      payload.target = targetToUse;
    }
    if (versionToUse) {
      payload.idfVersion = versionToUse;
    }

    if (wantsPersonalToken && canUsePersonalToken.value) {
      payload.useUserToken = true;
    }

    const headers: Record<string, string> = {
      'Content-Type': 'application/json'
    };
    if (wantsPersonalToken && canUsePersonalToken.value) {
      headers['X-GitHub-Token-Source'] = 'session';
    }

    const { data } = await client.post<{
      requestId: string;
      runId: number | null;
      htmlUrl?: string | null;
      message?: string | null;
      tokenSource?: TokenSource | null;
    }>('/api/compile', payload, { headers });

    requestId.value = data.requestId;
    runId.value = data.runId;
    runUrl.value = data.htmlUrl ?? null;
    submittedIdfVersion.value = versionToUse || null;
    submittedTarget.value = targetToUse || null;
    status.status = 'queued';
    status.conclusion = '';
    status.message = data.message ?? t('compileForm.status.workflowQueued');
    status.failedJobId = null;

    const resolvedSource =
      data.tokenSource ??
      (wantsPersonalToken && canUsePersonalToken.value
        ? 'session'
        : serviceTokenAvailable.value && !serviceTokenDegraded.value
          ? 'service'
          : canUsePersonalToken.value
            ? 'session'
            : null);
    lastTokenSource.value = resolvedSource;

    if (resolvedSource === 'service' && serviceTokenAvailable.value) {
      serviceTokenDegraded.value = false;
      if (!shouldEncouragePersonal.value) {
        preferPersonalToken.value = false;
      }
    } else if (resolvedSource === 'session') {
      serviceTokenDegraded.value = true;
      if (isAuthenticated.value && missingScopes.value.length === 0) {
        preferPersonalToken.value = true;
      }
    }

    persistJobState();
    startPolling();
  } catch (err) {
    console.error('Failed to trigger compilation', err);
    const payload = axios.isAxiosError(err)
      ? (err.response?.data as ApiErrorPayload | undefined)
      : undefined;
    const message = payload?.message ?? t('compileForm.errors.triggerFailed');
    applyServiceTokenDegraded(payload);
    error.value = payload?.serviceTokenDegraded ? null : message;
  } finally {
    pending.value = false;
  }
}

function startPolling() {
  clearPolling();
  pollTimer.value = window.setInterval(async () => {
    try {
      await refreshStatus();
    } catch (err) {
      console.error('Failed to refresh workflow status', err);
      const payload = axios.isAxiosError(err)
        ? (err.response?.data as ApiErrorPayload | undefined)
        : undefined;
      const message = payload?.message ?? t('compileForm.errors.statusFailed');
      applyServiceTokenDegraded(payload);
      error.value = payload?.serviceTokenDegraded ? null : message;
      clearPolling();
    }
  }, 10_000);
}

async function refreshStatus() {
  if (!requestId.value) {
    return;
  }

  const target = runId.value ? String(runId.value) : requestId.value;
  const tokenHeaders =
    (preferPersonalToken.value || serviceTokenDegraded.value) && canUsePersonalToken.value
      ? { 'X-GitHub-Token-Source': 'session' }
      : undefined;

  const { data } = await client.get<{
    runId: number;
    status: string;
    conclusion: string | null;
    htmlUrl: string | null;
    artifactUrl: string | null;
    artifact: ArtifactMeta | null;
    message: string | null;
    failedJobId: number | null;
  }>(`/api/status/${encodeURIComponent(target)}`, {
    headers: tokenHeaders
  });

  runId.value = data.runId ?? runId.value;
  runUrl.value = data.htmlUrl ?? runUrl.value;
  artifactUrl.value = data.artifactUrl ?? null;
  artifact.value = data.artifact ?? null;
  status.status = data.status ?? '';
  status.conclusion = data.conclusion ?? '';
  status.message = data.message ?? '';
  status.failedJobId = data.failedJobId ?? null;

  if (data.status === 'completed') {
    clearPolling();
    if (data.conclusion !== 'success' && data.failedJobId) {
      await fetchJobLogs(data.failedJobId);
    }
  }

  persistJobState();
}

async function downloadArtifact() {
  if (!artifactUrl.value) return;
  downloadingArtifact.value = true;

  try {
    const tokenHeaders =
      (preferPersonalToken.value || serviceTokenDegraded.value) && canUsePersonalToken.value
        ? { 'X-GitHub-Token-Source': 'session' }
        : undefined;
    const response = await client.get<ArrayBuffer>(artifactUrl.value, {
      responseType: 'arraybuffer',
      headers: tokenHeaders
    });
    const blob = new Blob([response.data], { type: 'application/zip' });
    const blobUrl = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = blobUrl;
    link.download = `${artifact.value?.name ?? 'firmware'}.zip`;
    document.body.appendChild(link);
    link.click();
    link.remove();
    window.URL.revokeObjectURL(blobUrl);
    persistJobState();
  } catch (err) {
    console.error('Failed to download artifact', err);
    const payload = axios.isAxiosError(err)
      ? (err.response?.data as ApiErrorPayload | undefined)
      : undefined;
    const message = payload?.message ?? t('compileForm.errors.downloadFailed');
    applyServiceTokenDegraded(payload);
    error.value = payload?.serviceTokenDegraded ? null : message;
  } finally {
    downloadingArtifact.value = false;
  }
}

async function fetchJobLogs(jobId: number) {
  if (loadingLogs.value) return;
  loadingLogs.value = true;
  jobLogs.value = null;

  try {
    const tokenHeaders =
      (preferPersonalToken.value || serviceTokenDegraded.value) && canUsePersonalToken.value
        ? { 'X-GitHub-Token-Source': 'session' }
        : undefined;
    const { data } = await client.get<{ errorLogs: string | null }>(`/api/jobs/${jobId}`, {
      headers: tokenHeaders
    });
    jobLogs.value = data.errorLogs;
  } catch (err) {
    console.error('Failed to fetch job logs', err);
    const payload = axios.isAxiosError(err)
      ? (err.response?.data as ApiErrorPayload | undefined)
      : undefined;
    applyServiceTokenDegraded(payload);
    jobLogs.value = null;
  } finally {
    loadingLogs.value = false;
  }
}

async function restoreJobState() {
  if (requestId.value) {
    return;
  }
  if (typeof window === 'undefined') {
    return;
  }
  if (!isAuthenticated.value && !serviceTokenAvailable.value) {
    clearPersistedJob();
    return;
  }
  try {
    const raw = window.localStorage.getItem(STORAGE_JOB_KEY);
    if (!raw) {
      return;
    }
    const saved = JSON.parse(raw) as Partial<PersistedJobState> | null;
    if (!saved || !saved.requestId) {
      return;
    }

    requestId.value = saved.requestId;
    runId.value = saved.runId ?? null;
    runUrl.value = saved.runUrl ?? null;
    status.status = saved.status?.status ?? '';
    status.conclusion = saved.status?.conclusion ?? '';
    status.message = saved.status?.message ?? '';
    status.failedJobId = saved.status?.failedJobId ?? null;
    artifact.value = saved.artifact ?? null;
    submittedIdfVersion.value = saved.idfVersion ?? null;
    submittedTarget.value = saved.target ?? null;
    lastTokenSource.value = saved.tokenSource ?? null;

    if (saved.tokenSource === 'session') {
      serviceTokenDegraded.value = true;
      if (serviceTokenAvailable.value && canUsePersonalToken.value) {
        preferPersonalToken.value = true;
      }
    } else if (saved.tokenSource === 'service' && serviceTokenAvailable.value) {
      serviceTokenDegraded.value = false;
    }

    if (saved.artifactUrl) {
      artifactUrl.value = saved.artifactUrl;
    } else if (saved.runId != null && saved.artifact) {
      artifactUrl.value = `/api/artifacts/${saved.runId}/${saved.artifact.id}`;
    } else {
      artifactUrl.value = null;
    }
    if (saved.artifactPassword) {
      artifactPassword.value = saved.artifactPassword;
    }

    pending.value = false;
    downloadingArtifact.value = false;
    error.value = null;

    if (status.status && status.status !== 'completed') {
      startPolling();
    } else if (
      status.status === 'completed' &&
      status.conclusion !== 'success' &&
      saved.status?.failedJobId
    ) {
      await fetchJobLogs(saved.status.failedJobId);
    }

    persistJobState();
  } catch (err) {
    console.warn('Failed to restore job state', err);
    clearPersistedJob();
  }
}

function persistJobState() {
  if (typeof window === 'undefined') {
    return;
  }

  if (!requestId.value) {
    clearPersistedJob();
    return;
  }

  const payload: PersistedJobState = {
    requestId: requestId.value,
    runId: runId.value,
    runUrl: runUrl.value,
    status: {
      status: status.status,
      conclusion: status.conclusion,
      message: status.message,
      failedJobId: status.failedJobId ?? null
    },
    artifact: artifact.value ? { ...artifact.value } : null,
    artifactUrl: artifactUrl.value,
    artifactPassword: artifactPassword.value || null,
    tokenSource: lastTokenSource.value ?? null,
    idfVersion: submittedIdfVersion.value,
    target: submittedTarget.value
  };

  try {
    window.localStorage.setItem(STORAGE_JOB_KEY, JSON.stringify(payload));
  } catch (err) {
    console.warn('Failed to persist job state', err);
  }
}

function clearPersistedJob() {
  writeStorage(STORAGE_JOB_KEY, null);
}

function clearPolling() {
  if (pollTimer.value !== null) {
    window.clearInterval(pollTimer.value);
    pollTimer.value = null;
  }
}

function clearJobState() {
  clearPolling();
  requestId.value = null;
  runId.value = null;
  runUrl.value = null;
  artifactUrl.value = null;
  artifact.value = null;
  submittedIdfVersion.value = null;
  submittedTarget.value = null;
  status.status = '';
  status.conclusion = '';
  status.message = '';
  status.failedJobId = null;
  lastTokenSource.value = null;
  error.value = null;
  downloadingArtifact.value = false;
  pending.value = false;
  jobLogs.value = null;
  clearPersistedJob();
}

function reset() {
  clearJobState();
  mainSource.value = DEFAULT_MAIN;
  mainFile.value = 'main.c';
  sdkconfig.value = DEFAULT_SDKCONFIG;
  manifest.value = DEFAULT_MANIFEST;
  target.value = DEFAULT_TARGET;
  sourceMode.value = 'files';
  projectUrl.value = '';
  persistDrafts();
}

onBeforeUnmount(() => {
  clearPolling();
  if (draftTimer !== null) {
    window.clearTimeout(draftTimer);
    draftTimer = null;
  }
});
</script>

<style scoped>
.panel {
  background: rgba(15, 23, 42, 0.8);
  backdrop-filter: blur(8px);
  border: 1px solid rgba(148, 163, 184, 0.3);
  border-radius: 16px;
  padding: 1.5rem;
  box-shadow: 0 10px 30px rgba(15, 15, 80, 0.2);
  display: grid;
  gap: 1.5rem;
}

.loading-card {
  text-align: center;
  padding: 2rem 1rem;
  background: rgba(30, 41, 59, 0.6);
  border-radius: 12px;
  border: 1px solid rgba(148, 163, 184, 0.2);
}

.form {
  display: grid;
  gap: 1.25rem;
}

.source-mode {
  display: inline-flex;
  gap: 0.4rem;
  padding: 0.3rem;
  border-radius: 999px;
  border: 1px solid rgba(148, 163, 184, 0.3);
  background: rgba(15, 23, 42, 0.6);
  justify-self: start;
}

.source-mode button {
  background: transparent;
  border: 1px solid transparent;
  color: #cbd5f5;
  padding: 0.4rem 1.1rem;
  font-size: 0.88rem;
  box-shadow: none;
}

.source-mode button:hover:not(:disabled) {
  transform: none;
  box-shadow: none;
  background: rgba(148, 163, 184, 0.15);
}

.source-mode button.active {
  background: linear-gradient(135deg, #2563eb, #38bdf8);
  color: #0f172a;
}

.field {
  display: grid;
  gap: 0.5rem;
  font-size: 0.95rem;
  color: #e2e8f0;
}

.field-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
}

.source-mode.small button {
  padding: 0.2rem 0.8rem;
  font-size: 0.8rem;
}

.select {
  height: 40px;
  border-radius: 10px;
  border: 1px solid rgba(148, 163, 184, 0.25);
  background: rgba(15, 23, 42, 0.9);
  color: #f8fafc;
  padding: 0 0.75rem;
  font-size: 0.95rem;
}

.select:focus {
  outline: none;
  border-color: #2563eb;
  box-shadow: 0 0 0 2px rgba(37, 99, 235, 0.35);
}

.field-hint {
  margin: 0;
  font-size: 0.8rem;
  color: #94a3b8;
}

.password-input {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}

.password-input input {
  flex: 1;
}

.password-display {
  display: inline-flex;
  align-items: center;
  padding: 0.15rem 0.6rem;
  border-radius: 8px;
  background: rgba(15, 23, 42, 0.7);
  border: 1px solid rgba(148, 163, 184, 0.35);
  color: #e0f2fe;
  font-family: 'JetBrains Mono', 'Fira Code', ui-monospace, SFMono-Regular, Menlo, Monaco,
    Consolas, monospace;
  font-size: 0.85rem;
  letter-spacing: 0.04em;
}

.advanced {
  border: 1px dashed rgba(148, 163, 184, 0.3);
  border-radius: 12px;
  padding: 0.75rem 1rem;
  background: rgba(15, 23, 42, 0.45);
}

.advanced summary {
  cursor: pointer;
  font-size: 0.9rem;
  color: #cbd5f5;
}

.advanced[open] summary {
  margin-bottom: 0.85rem;
}

input:not([type='checkbox']) {
  height: 40px;
  border-radius: 10px;
  border: 1px solid rgba(148, 163, 184, 0.25);
  background: rgba(15, 23, 42, 0.9);
  padding: 0 0.75rem;
  color: #f8fafc;
}

input:not([type='checkbox']):focus {
  outline: none;
  border-color: #2563eb;
  box-shadow: 0 0 0 2px rgba(37, 99, 235, 0.35);
}

.actions {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
  flex-wrap: wrap;
}

.primary-actions {
  display: flex;
  gap: 0.75rem;
  flex-wrap: wrap;
}

.auth-controls {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}

.auth-user {
  display: inline-flex;
  align-items: center;
  gap: 0.6rem;
}

.auth-user img,
.avatar-fallback {
  width: 32px;
  height: 32px;
  border-radius: 50%;
  border: 1px solid rgba(148, 163, 184, 0.4);
}

.avatar-fallback {
  display: flex;
  align-items: center;
  justify-content: center;
  background: rgba(30, 41, 59, 0.8);
  color: #e2e8f0;
  font-weight: 600;
}

button {
  padding: 0.7rem 1.6rem;
  border-radius: 999px;
  border: none;
  background: linear-gradient(135deg, #2563eb, #38bdf8);
  color: #0f172a;
  font-weight: 600;
  cursor: pointer;
  transition: transform 0.15s ease, box-shadow 0.15s ease;
}

button:hover:not(:disabled) {
  transform: translateY(-1px);
  box-shadow: 0 10px 20px rgba(37, 99, 235, 0.25);
}

button:disabled {
  opacity: 0.6;
  cursor: not-allowed;
}

button.loading {
  position: relative;
  padding-right: 2.75rem;
}

button.loading::after {
  content: '';
  position: absolute;
  top: 50%;
  right: 1rem;
  width: 16px;
  height: 16px;
  margin-top: -8px;
  border-radius: 50%;
  border: 2px solid rgba(226, 232, 240, 0.8);
  border-top-color: transparent;
  animation: spin 0.8s linear infinite;
}

.ghost.loading {
  padding-right: 2.4rem;
}

.ghost.mini.loading {
  padding-right: 2rem;
}

.ghost.loading::after {
  border-color: rgba(148, 163, 184, 0.9);
  border-top-color: transparent;
}

.ghost.mini.loading::after {
  right: 0.75rem;
  width: 14px;
  height: 14px;
  margin-top: -7px;
}

.ghost {
  background: transparent;
  border: 1px solid rgba(148, 163, 184, 0.4);
  color: #e2e8f0;
}

.ghost.mini {
  padding: 0.35rem 1rem;
  font-size: 0.82rem;
  border-radius: 999px;
}

.personal-hint {
  margin: 0.5rem 0 0;
  font-size: 0.82rem;
  color: #fef08a;
}

@keyframes spin {
  0% {
    transform: rotate(0deg);
  }
  100% {
    transform: rotate(360deg);
  }
}

.status {
  margin: 0;
  font-size: 0.9rem;
}

.status.error {
  color: #fda4af;
}

.status.info {
  color: #bae6fd;
}

.status.warning {
  color: #fef08a;
}

.status-card .status + .status {
  margin-top: 0.35rem;
}

.status-card {
  background: rgba(30, 41, 59, 0.65);
  padding: 1.25rem;
  border-radius: 12px;
  border: 1px solid rgba(148, 163, 184, 0.2);
}

.status-card h2 {
  margin-top: 0;
}

.status-card p {
  margin: 0.4rem 0;
}

.status-card p:first-of-type {
  margin-top: 0.15rem;
}

.status-card p:last-of-type {
  margin-bottom: 0;
}

.status-card strong {
  margin-right: 0.5rem;
}

.link-button {
  background: none;
  border: none;
  padding: 0;
  color: inherit;
  font: inherit;
  text-decoration: underline;
  cursor: pointer;
}

.link-button:focus-visible {
  outline: 2px solid rgba(56, 189, 248, 0.9);
  outline-offset: 2px;
}

.badge {
  display: inline-flex;
  align-items: center;
  gap: 0.45rem;
  padding: 0.25rem 0.6rem;
  border-radius: 999px;
  font-weight: 600;
  text-transform: uppercase;
  letter-spacing: 0.03em;
  font-size: 0.75rem;
}

.badge-spinner {
  width: 0.85rem;
  height: 0.85rem;
  border-radius: 999px;
  border: 2px solid currentColor;
  border-top-color: transparent;
  animation: spin 0.9s linear infinite;
}

.badge.default {
  background: rgba(148, 163, 184, 0.2);
  color: #cbd5f5;
}

.badge.progress {
  background: rgba(56, 189, 248, 0.2);
  color: #bae6fd;
}

.badge.queued {
  background: rgba(253, 224, 71, 0.2);
  color: #facc15;
}

.badge.in-progress {
  background: rgba(129, 140, 248, 0.25);
  color: #c7d2fe;
}

.badge.success {
  background: rgba(74, 222, 128, 0.2);
  color: #bbf7d0;
}

.badge.error {
  background: rgba(248, 113, 113, 0.2);
  color: #fecaca;
}

.error-logs {
  margin-top: 1.5rem;
  padding: 1rem;
  border-radius: 8px;
  background: rgba(15, 23, 42, 0.8);
  border: 1px solid rgba(248, 113, 113, 0.3);
  max-width: 100%;
  box-sizing: border-box;
  overflow: hidden;
}

.error-logs h3 {
  margin: 0 0 0.75rem;
  font-size: 0.95rem;
  color: #fecaca;
}

.error-logs .loading-text {
  margin: 0;
  color: #94a3b8;
  font-size: 0.9rem;
}

.log-content {
  margin: 0;
  padding: 0.75rem;
  background: rgba(0, 0, 0, 0.4);
  border-radius: 6px;
  color: #f1f5f9;
  font-family: 'JetBrains Mono', 'Fira Code', ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas,
    monospace;
  font-size: 0.8rem;
  line-height: 1.5;
  overflow-x: auto;
  white-space: pre-wrap;
  word-break: break-all;
  max-height: 400px;
  overflow-y: auto;
  max-width: 100%;
  box-sizing: border-box;
}

.log-content::-webkit-scrollbar {
  width: 8px;
  height: 8px;
}

.log-content::-webkit-scrollbar-track {
  background: rgba(15, 23, 42, 0.5);
  border-radius: 4px;
}

.log-content::-webkit-scrollbar-thumb {
  background: rgba(148, 163, 184, 0.5);
  border-radius: 4px;
}

.log-content::-webkit-scrollbar-thumb:hover {
  background: rgba(148, 163, 184, 0.7);
}
</style>
