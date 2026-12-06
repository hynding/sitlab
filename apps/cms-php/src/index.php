<?php

declare(strict_types=1);

use Sitlab\Utils\RoleGrants;
use Strapi\Core\Strapi;

require_once __DIR__ . '/utils/role-grants.php';

return [
    /**
     * A register function that runs before
     * your application is initialized.
     *
     * This gives you an opportunity to extend code.
     */
    'register' => static function (/* Strapi $strapi */): void {
    },

    /**
     * A bootstrap function that runs before
     * your application gets started.
     *
     * This gives you an opportunity to set up your data model,
     * run jobs, or perform some special logic.
     */
    'bootstrap' => static function (Strapi $strapi): void {
        // the Authenticated role's grants live in code (src/utils/role-grants.php)
        RoleGrants::ensure($strapi);
    },
];
