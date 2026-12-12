/**
 * `global::captcha`: a sign-up (POST /api/auth/local/register) must carry a Cloudflare Turnstile
 * token in the X-Captcha-Token header, checked with Cloudflare before users-permissions sees the
 * request. A header rather than a body field, because register refuses fields it does not know.
 * Off while config/signup.ts has no captchaSecret (local development, the conformance runner).
 *
 * apps/cms-php/src/middlewares/captcha.php is the same code for strapi-php.
 */
import type { Core } from '@strapi/strapi';
import { errors } from '@strapi/utils';

export default (_config: unknown, { strapi }: { strapi: Core.Strapi }) =>
  async (ctx: any, next: () => Promise<void>) => {
    const secret: string = strapi.config.get('signup.captchaSecret', '');
    const prefix = String(strapi.config.get('api.rest.prefix', '/api')).replace(/\/$/, '');
    if (!secret || ctx.method !== 'POST' || ctx.path !== `${prefix}/auth/local/register`) return next();

    const token = String(ctx.get('x-captcha-token') ?? '').trim();
    if (!token) throw new errors.ValidationError('Please complete the captcha.');
    let result: { success?: unknown } | null = null;
    try {
      const res = await strapi.fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ secret, response: token, remoteip: ctx.request.ip }).toString(),
        signal: AbortSignal.timeout(10_000),
      });
      result = (await res.json()) as { success?: unknown };
    } catch (e) {
      strapi.log.error(`Captcha check failed: ${(e as Error).message}`);
    }
    if (result?.success !== true) throw new errors.ValidationError('The captcha was not accepted. Please try again.');
    return next();
  };
