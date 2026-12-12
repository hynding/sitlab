import type { Core } from '@strapi/strapi';
import { ensureRoleGrants } from './utils/role-grants';
import { ensureSignupSettings } from './utils/signup-settings';

export default {
  /**
   * An asynchronous register function that runs before
   * your application is initialized.
   *
   * This gives you an opportunity to extend code.
   */
  register(/* { strapi }: { strapi: Core.Strapi } */) {},

  /**
   * An asynchronous bootstrap function that runs before
   * your application gets started.
   *
   * This gives you an opportunity to set up your data model,
   * run jobs, or perform some special logic.
   */
  async bootstrap({ strapi }: { strapi: Core.Strapi }) {
    // what a signed-in user may do, and who gets to be one, live in code and config/signup.ts
    await ensureRoleGrants(strapi);
    await ensureSignupSettings(strapi);
  },
};
