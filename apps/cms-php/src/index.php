<?php

declare(strict_types=1);

use Sitlab\Utils\RoleGrants;
use Sitlab\Utils\SignupSettings;
use Strapi\Core\Strapi;

require_once __DIR__ . '/utils/role-grants.php';
require_once __DIR__ . '/utils/signup-settings.php';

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
        // what a signed-in user may do, and who gets to be one, live in code and config/signup.php
        RoleGrants::ensure($strapi);
        SignupSettings::ensure($strapi);
    },
];
