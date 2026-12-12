import { createI18n } from 'vue-i18n';

export const LOCALE_STORAGE_KEY = 'idf-online-compiler:locale';
export const SUPPORTED_LOCALES = ['en', 'zh'] as const;
export type SupportedLocale = (typeof SUPPORTED_LOCALES)[number];

const FALLBACK_LOCALE: SupportedLocale = 'en';

const messages = {
  en: {
    app: {
      title: 'ESP-IDF Online Compiler',
      localeLabel: 'Language',
      locales: {
        en: 'English',
        zh: '中文'
      }
    },
    compileForm: {
      source: {
        legend: 'Compile source',
        files: 'Edit online',
        url: 'Project package URL'
      },
      loading: 'Loading...',
      missingScopes:
        'The current authorization is missing the following scopes: {scopes}. Please sign out and authorize again.',
      fields: {
        projectUrl: {
          label: 'Project Package URL',
          placeholder: 'https://example.com/project.zip',
          hint: 'Downloaded and compiled by GitHub Actions. Use an https zip/tar.gz of a complete ESP-IDF project with CMakeLists.txt at the archive root (≤50 MB); a single top-level folder is unwrapped automatically.'
        },
        target: {
          label: 'Chip target',
          keep: 'Keep project setting (sdkconfig)',
          hint: 'Passed to idf.py set-target. Check that the selected ESP-IDF version supports the chip.'
        },
        main: {
          language: 'Source language',
          hint: 'The only source file of the main component. Implement app_main(); in C++ declare it as extern "C" void app_main(void). CMakeLists.txt files are generated automatically.'
        },
        sdkconfig: {
          label: 'sdkconfig.defaults (optional)',
          hint: 'Kconfig overrides applied on top of the ESP-IDF defaults, one CONFIG_xxx=value per line.'
        },
        manifest: {
          label: 'main/idf_component.yml (optional)',
          hint: 'Dependencies from the ESP Component Registry only; git, path and remote URLs are rejected.'
        },
        artifactPassword: {
          label: 'Archive Password',
          placeholder: 'Auto-generated 16-character alphanumeric value',
          regenerate: 'Regenerate',
          hint: 'You will need this password to unzip the firmware artifact. Use 8-64 alphanumeric characters.'
        },
        idfVersion: {
          label: 'ESP-IDF version',
          placeholder: 'e.g. v5.4.1 (leave empty for v6.0.2)',
          hint: 'Optional. Any espressif/idf Docker image tag: v6.0.2, v5.4, release-v5.5, latest.'
        }
      },
      advanced: {
        summary: 'Advanced options'
      },
      actions: {
        submitting: 'Submitting...',
        submit: 'Start compilation',
        reset: 'Reset'
      },
      auth: {
        avatarAlt: 'User avatar',
        logout: 'Sign out',
        login: 'Authorize with personal GitHub',
        encouragePersonal:
          'The platform GitHub authorization is unavailable right now. Please continue with your personal GitHub.'
      },
      submitHints: {
        loginRequired: 'Please authorize with GitHub before submitting a build.',
        missingScopes:
          'Your GitHub authorization is missing the workflow/public_repo permissions. Please re-authorize.'
      },
      status: {
        sectionTitle: 'Compilation Status',
        requestId: 'Request ID:',
        runId: 'Workflow Run ID:',
        currentStatus: 'Current status:',
        runLinkLabel: 'GitHub Workflow:',
        openRun: 'Open',
        idfVersion: 'ESP-IDF version:',
        target: 'Target:',
        artifactPassword: 'Archive password:',
        artifact: 'Firmware artifact:',
        downloading: 'Downloading...',
        downloadArtifact: 'Download {name}.zip',
        workflowQueued: 'Workflow triggered. Waiting to run...',
        errorLogs: 'Error Logs',
        loadingLogs: 'Loading error logs...'
      },
      statusDisplay: {
        notStarted: 'Not started',
        completed: 'Completed',
        status: {
          queued: 'Queued',
          in_progress: 'In progress',
          waiting: 'Waiting',
          pending: 'Pending',
          requested: 'Requested'
        },
        conclusion: {
          success: 'Succeeded',
          failure: 'Failed',
          cancelled: 'Cancelled',
          timed_out: 'Timed out',
          neutral: 'Neutral',
          skipped: 'Skipped',
          action_required: 'Action required',
          stale: 'Stale',
          startup_failure: 'Startup failure'
        }
      },
      errors: {
        projectUrlRequired: 'Enter the project package URL, or switch back to online editing.',
        projectUrlInvalid: 'The project package URL must be a valid https:// link.',
        projectUrlTooLong: 'The project package URL is too long (max 2048 characters).',
        mainRequired: 'Please provide the main/{file} content.',
        mainTooLarge: 'main/{file} is too large. Keep it under 40KB.',
        sdkconfigTooLarge: 'sdkconfig.defaults is too large. Keep it under 8KB.',
        manifestTooLarge: 'idf_component.yml is too large. Keep it under 4KB.',
        loginRequired: 'Please sign in with GitHub before submitting a build.',
        missingScopes:
          'Your GitHub authorization is missing required permissions. Please re-authorize.',
        idfVersionInvalid:
          'ESP-IDF version must look like v6.0.2, v5.4, release-v5.5 or latest.',
        passwordRequired: 'Set a password for decrypting the artifact.',
        passwordLength: 'The password must be between 8 and 64 characters.',
        passwordCharset: 'The password may only contain letters and numbers.',
        triggerFailed: 'Failed to trigger the workflow. Please try again later.',
        statusFailed: 'Failed to refresh the workflow status.',
        downloadFailed:
          'Failed to download the firmware. Check your permissions or try again later.'
      }
    }
  },
  zh: {
    app: {
      title: 'ESP-IDF 在线编译',
      localeLabel: '语言',
      locales: {
        en: '英语',
        zh: '中文'
      }
    },
    compileForm: {
      source: {
        legend: '编译来源',
        files: '在线编辑',
        url: '工程包 URL'
      },
      loading: '正在加载...',
      missingScopes: '当前授权缺少以下 scope：{scopes}，请退出后重新授权。',
      fields: {
        projectUrl: {
          label: '工程包 URL',
          placeholder: 'https://example.com/project.zip',
          hint: '由 GitHub Actions 下载后编译。使用完整 ESP-IDF 工程的 https zip/tar.gz，压缩包根目录必须有 CMakeLists.txt（≤50MB），只有一个顶层文件夹时会自动展开。'
        },
        target: {
          label: '芯片目标',
          keep: '沿用工程配置（sdkconfig）',
          hint: '传给 idf.py set-target。请确认所选 ESP-IDF 版本支持该芯片。'
        },
        main: {
          language: '源码语言',
          hint: 'main 组件唯一的源文件，需要实现 app_main()；C++ 请写 extern "C" void app_main(void)。两个 CMakeLists.txt 会自动生成。'
        },
        sdkconfig: {
          label: 'sdkconfig.defaults（可选）',
          hint: '在 ESP-IDF 默认配置之上覆盖 Kconfig 选项，每行一个 CONFIG_xxx=值。'
        },
        manifest: {
          label: 'main/idf_component.yml（可选）',
          hint: '只支持 ESP Component Registry 依赖，git、path 与远程地址会被拒绝。'
        },
        artifactPassword: {
          label: '压缩包密码',
          placeholder: '自动生成 16 位字母数字组合',
          regenerate: '重新生成',
          hint: '下载固件产物后需要该密码才能解压，建议使用 8-64 位字母或数字组合。'
        },
        idfVersion: {
          label: 'ESP-IDF 版本',
          placeholder: '例如 v5.4.1（留空使用 v6.0.2）',
          hint: '可选。填写 espressif/idf Docker 镜像 tag：v6.0.2、v5.4、release-v5.5、latest。'
        }
      },
      advanced: {
        summary: '高级选项'
      },
      actions: {
        submitting: '正在提交...',
        submit: '提交编译',
        reset: '重置'
      },
      auth: {
        avatarAlt: '用户头像',
        logout: '退出',
        login: '个人 GitHub 授权',
        encouragePersonal: '平台 GitHub 授权当前不可用，请使用个人 GitHub 授权继续编译。'
      },
      submitHints: {
        loginRequired: '请先完成 GitHub 授权后再提交编译。',
        missingScopes: '当前 GitHub 授权缺少 workflow/public_repo 权限，请重新授权后再试。'
      },
      status: {
        sectionTitle: '编译状态',
        requestId: '请求 ID:',
        runId: 'Workflow Run ID:',
        currentStatus: '当前状态:',
        runLinkLabel: 'GitHub Workflow:',
        openRun: '打开',
        idfVersion: 'ESP-IDF 版本:',
        target: '芯片目标:',
        artifactPassword: '解压密码:',
        artifact: '固件产物:',
        downloading: '下载中...',
        downloadArtifact: '下载 {name}.zip',
        workflowQueued: 'Workflow 已触发，等待运行...',
        errorLogs: '错误日志',
        loadingLogs: '正在获取错误日志...'
      },
      statusDisplay: {
        notStarted: '尚未开始',
        completed: '完成',
        status: {
          queued: '排队中',
          in_progress: '编译中',
          waiting: '等待中',
          pending: '待处理',
          requested: '已请求'
        },
        conclusion: {
          success: '成功',
          failure: '失败',
          cancelled: '已取消',
          timed_out: '超时',
          neutral: '中性',
          skipped: '已跳过',
          action_required: '需要人工处理',
          stale: '已过期',
          startup_failure: '启动失败'
        }
      },
      errors: {
        projectUrlRequired: '请填写工程包 URL，或切换回在线编辑。',
        projectUrlInvalid: '工程包 URL 必须是合法的 https:// 链接。',
        projectUrlTooLong: '工程包 URL 过长，最多 2048 个字符。',
        mainRequired: '请填写 main/{file} 内容。',
        mainTooLarge: 'main/{file} 内容过大，请控制在 40KB 以内。',
        sdkconfigTooLarge: 'sdkconfig.defaults 内容过大，请控制在 8KB 以内。',
        manifestTooLarge: 'idf_component.yml 内容过大，请控制在 4KB 以内。',
        loginRequired: '请先完成 GitHub 授权后再提交编译。',
        missingScopes: '当前 GitHub 授权缺少必要权限，请重新授权后再试。',
        idfVersionInvalid: 'ESP-IDF 版本格式不正确，应形如 v6.0.2、v5.4、release-v5.5 或 latest。',
        passwordRequired: '请设置用于解压产物的密码。',
        passwordLength: '密码长度需在 8 到 64 个字符之间。',
        passwordCharset: '密码仅支持字母与数字。',
        triggerFailed: '触发编译失败，请稍后重试。',
        statusFailed: '刷新编译状态失败。',
        downloadFailed: '下载固件失败，请检查权限或稍后重试。'
      }
    }
  }
};

function detectInitialLocale(): SupportedLocale {
  if (typeof window === 'undefined') {
    return FALLBACK_LOCALE;
  }
  try {
    const stored = window.localStorage.getItem(LOCALE_STORAGE_KEY);
    if (stored && SUPPORTED_LOCALES.includes(stored as SupportedLocale)) {
      return stored as SupportedLocale;
    }
  } catch (err) {
    console.warn('Failed to restore locale', err);
  }
  const navigatorLang =
    typeof navigator !== 'undefined' ? navigator.language ?? '' : '';
  return navigatorLang.toLowerCase().startsWith('zh') ? 'zh' : FALLBACK_LOCALE;
}

export function persistLocale(locale: SupportedLocale) {
  if (typeof window === 'undefined') {
    return;
  }
  try {
    window.localStorage.setItem(LOCALE_STORAGE_KEY, locale);
  } catch (err) {
    console.warn('Failed to persist locale', err);
  }
}

export const i18n = createI18n({
  legacy: false,
  locale: detectInitialLocale(),
  fallbackLocale: FALLBACK_LOCALE,
  messages
});
