<?php

declare(strict_types=1);

use Strapi\Utils\EnvHelper;

/**
 * Who may sign up from the PWA, and how they prove it (src/middlewares/captcha.php,
 * src/utils/signup-settings.php). Left empty, as in local development, sign-ups need neither.
 */
return static fn (EnvHelper $env): array => [
    // Cloudflare Turnstile secret key: POST /api/auth/local/register then needs a passed captcha
    'captchaSecret' => $env('TURNSTILE_SECRET_KEY', ''),
    // new accounts cannot sign in (and so get no permissions) until they click the emailed link
    'emailConfirmation' => $env->bool('SIGNUP_EMAIL_CONFIRMATION', false),
    // where that link lands once confirmed, e.g. https://dev.sitlab.dev/#/signin?confirmed
    'confirmedUrl' => $env('SIGNUP_CONFIRMED_URL', ''),
    // the From address of the confirmation and password-reset emails
    'emailFrom' => $env('EMAIL_FROM', ''),
];
