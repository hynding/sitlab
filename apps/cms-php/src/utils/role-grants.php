<?php

declare(strict_types=1);

namespace Sitlab\Utils;

use Strapi\Core\Strapi;

/**
 * What the Authenticated role may do, as code, so a fresh deploy works without clicking through
 * Settings → Users & Permissions → Roles. Bootstrap switches on every grant below that the role
 * lacks; it never switches one off, so grants added in the admin stay. A grant listed here that is
 * switched off in the admin comes back on the next deploy: remove it here instead.
 *
 * Ownership (ownership.php) keeps each signed-in user to their own documents. The Public role gets
 * nothing: ownership only filters signed-in requests. Upload's `destroy` stays off because files
 * have no owner yet.
 *
 * apps/cms-node/src/utils/role-grants.ts is the same code for Strapi.
 */
final class RoleGrants
{
    private const ROLE = 'plugin::users-permissions.role';
    private const PERMISSION = 'plugin::users-permissions.permission';

    private const OWNED_TYPES = ['story', 'character', 'character-arc', 'plot-line', 'scene', 'source'];
    private const CRUD = ['find', 'findOne', 'create', 'update', 'delete'];

    /** @return list<string> */
    public static function authenticated(): array
    {
        $actions = [];
        foreach (self::OWNED_TYPES as $type) {
            foreach (self::CRUD as $action) {
                $actions[] = "api::{$type}.{$type}.{$action}";
            }
        }
        $actions[] = 'plugin::upload.content-api.upload';

        return $actions;
    }

    /** Creates the missing grants. Returns the actions it added. @return list<string> */
    public static function ensure(Strapi $strapi): array
    {
        // a settled boot already ran this for the same code on the same database (strapi-php
        // versions before settled boots run the whole bootstrap on every boot)
        if (method_exists($strapi, 'bootstrapSettled') && $strapi->bootstrapSettled()) {
            return [];
        }
        $role = $strapi->db()->query(self::ROLE)->findOne(['where' => ['type' => 'authenticated']]);
        if (!is_array($role)) {
            return [];
        }
        $existing = $strapi->db()->query(self::PERMISSION)->findMany(['where' => ['role' => $role['id']]]);
        $have = array_map(static fn (array $p): mixed => $p['action'] ?? null, $existing);
        $added = [];
        foreach (self::authenticated() as $action) {
            if (in_array($action, $have, true)) {
                continue;
            }
            $strapi->db()->query(self::PERMISSION)->create(['data' => ['action' => $action, 'role' => $role['id']]]);
            $added[] = $action;
        }
        if ($added !== []) {
            $strapi->log()->info('Granted the Authenticated role: ' . implode(', ', $added));
        }

        return $added;
    }
}
