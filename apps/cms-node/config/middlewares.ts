import type { Core } from '@strapi/strapi';

const config: Core.Config.Middlewares = [
  'strapi::logger',
  'strapi::errors',
  'strapi::security',
  {
    name: 'strapi::cors',
    // X-Captcha-Token: the PWA's sign-up sends its Turnstile token there (src/middlewares/captcha.ts)
    config: { headers: ['Content-Type', 'Authorization', 'Origin', 'Accept', 'X-Captcha-Token'] },
  },
  'strapi::poweredBy',
  'strapi::query',
  'strapi::body',
  'strapi::session',
  'global::captcha',
  'strapi::favicon',
  'strapi::public',
];

export default config;
