/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_CMS_PHP_URL?: string
  readonly VITE_CMS_NODE_URL?: string
  readonly VITE_CMS_CAMIS_URL?: string
  readonly VITE_CMS_DEFAULT?: 'php' | 'node' | 'camis'
  readonly VITE_CMS_PHP_TOKEN?: string
  readonly VITE_CMS_NODE_TOKEN?: string
  readonly VITE_CMS_CAMIS_TOKEN?: string
  /** Cloudflare Turnstile site key for the sign-up captcha (none: no captcha, for local development). */
  readonly VITE_TURNSTILE_SITE_KEY?: string
  /** Wikipedia language edition the research panel searches (default en). */
  readonly VITE_RESEARCH_LANG?: string
}
