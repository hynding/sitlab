/**
 * Applies config/signup.ts to users-permissions' stored settings on boot, so a deploy needs no
 * clicks in Settings → Users & Permissions: "Enable email confirmation", its redirect URL and the
 * From address of its emails. Config wins: a change made there in the admin is put back.
 *
 * With email confirmation on, a new account is created unconfirmed and cannot sign in, so it gets
 * none of the Authenticated role's grants (role-grants.ts) until its owner clicks the emailed
 * link. Together with the captcha on sign-up, only verified people can edit.
 *
 * apps/cms-php/src/utils/signup-settings.php is the same code for strapi-php.
 */
import { isDeepStrictEqual } from 'node:util';
import type { Core } from '@strapi/strapi';

export async function ensureSignupSettings(strapi: Core.Strapi): Promise<void> {
  const config = strapi.config.get<Record<string, any>>('signup', {});
  const store = strapi.store({ type: 'plugin', name: 'users-permissions' });

  const advanced = ((await store.get({ key: 'advanced' })) ?? {}) as Record<string, any>;
  const wanted = {
    ...advanced,
    email_confirmation: Boolean(config.emailConfirmation),
    email_confirmation_redirection: config.confirmedUrl || (advanced.email_confirmation_redirection ?? null),
  };
  if (!isDeepStrictEqual(wanted, advanced)) await store.set({ key: 'advanced', value: wanted });

  const from: string = config.emailFrom ?? '';
  const email = (await store.get({ key: 'email' })) as Record<string, any> | null;
  if (from && email) {
    const updated = structuredClone(email);
    for (const template of ['email_confirmation', 'reset_password']) {
      if (updated[template]?.options?.from) updated[template].options.from = { name: 'Sitlab', email: from };
    }
    if (!isDeepStrictEqual(updated, email)) await store.set({ key: 'email', value: updated });
  }
}
