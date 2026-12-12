/**
 * What the Authenticated role may do, as code, so a fresh deploy works without clicking through
 * Settings → Users & Permissions → Roles. Bootstrap switches on every grant below that the role
 * lacks; it never switches one off, so grants added in the admin stay. A grant listed here that is
 * switched off in the admin comes back on the next restart: remove it here instead.
 *
 * Ownership (ownership.ts) keeps each signed-in user to their own documents. The Public role gets
 * nothing: ownership only filters signed-in requests. Upload's `destroy` stays off because files
 * have no owner yet.
 *
 * apps/cms-php/src/utils/role-grants.php is the same code for strapi-php.
 */
import type { Core } from '@strapi/strapi';

const ROLE = 'plugin::users-permissions.role';
const PERMISSION = 'plugin::users-permissions.permission';

const OWNED_TYPES = ['story', 'character', 'character-arc', 'plot-line', 'scene', 'source'];
const CRUD = ['find', 'findOne', 'create', 'update', 'delete'];

export const authenticatedGrants = (): string[] => [
  ...OWNED_TYPES.flatMap((type) => CRUD.map((action) => `api::${type}.${type}.${action}`)),
  'plugin::upload.content-api.upload',
];

/** Creates the missing grants. Returns the actions it added. */
export async function ensureRoleGrants(strapi: Core.Strapi): Promise<string[]> {
  const role = await strapi.db.query(ROLE).findOne({ where: { type: 'authenticated' } });
  if (!role) return [];
  const existing = await strapi.db.query(PERMISSION).findMany({ where: { role: role.id } });
  const have = new Set(existing.map((p: { action?: string }) => p.action));
  const added: string[] = [];
  for (const action of authenticatedGrants()) {
    if (have.has(action)) continue;
    await strapi.db.query(PERMISSION).create({ data: { action, role: role.id } });
    added.push(action);
  }
  if (added.length) strapi.log.info(`Granted the Authenticated role: ${added.join(', ')}`);
  return added;
}
