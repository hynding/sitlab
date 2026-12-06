<?php

declare(strict_types=1);

namespace Sitlab\Utils;

use Strapi\Core\Strapi;

/**
 * Applies config/signup.php to users-permissions' stored settings on boot, so a deploy needs no
 * clicks in Settings → Users & Permissions: "Enable email confirmation", its redirect URL and the
 * From address of its emails. Config wins: a change made there in the admin is put back.
 *
 * With email confirmation on, a new account is created unconfirmed and cannot sign in, so it gets
 * none of the Authenticated role's grants (role-grants.php) until its owner clicks the emailed
 * link. Together with the captcha on sign-up, only verified people can edit.
 *
 * apps/cms-node/src/utils/signup-settings.ts is the same code for Strapi.
 */
final class SignupSettings
{
    public static function ensure(Strapi $strapi): void
    {
        if (method_exists($strapi, 'bootstrapSettled') && $strapi->bootstrapSettled()) {
            return;
        }
        $config = (array) $strapi->config()->get('signup', []);
        $store = $strapi->store()(['type' => 'plugin', 'name' => 'users-permissions']);

        $advanced = (array) ($store->get(['key' => 'advanced']) ?? []);
        $wanted = [
            ...$advanced,
            'email_confirmation' => (bool) ($config['emailConfirmation'] ?? false),
            'email_confirmation_redirection' => (string) ($config['confirmedUrl'] ?? '') ?: ($advanced['email_confirmation_redirection'] ?? null),
        ];
        if ($wanted != $advanced) {
            $store->set(['key' => 'advanced', 'value' => $wanted]);
        }

        $from = (string) ($config['emailFrom'] ?? '');
        $email = $store->get(['key' => 'email']);
        if ($from !== '' && is_array($email)) {
            $updated = $email;
            foreach (['email_confirmation', 'reset_password'] as $template) {
                if (isset($updated[$template]['options']['from'])) {
                    $updated[$template]['options']['from'] = ['name' => 'Sitlab', 'email' => $from];
                }
            }
            if ($updated != $email) {
                $store->set(['key' => 'email', 'value' => $updated]);
            }
        }
    }
}
