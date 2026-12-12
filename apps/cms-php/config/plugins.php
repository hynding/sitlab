<?php

declare(strict_types=1);

use Strapi\Utils\EnvHelper;

$allowedMediaTypes = [
    'image/*',
    'video/*',
    'audio/*',
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.*',
    'text/plain',
    'text/csv',
];

$deniedTypes = [
    'image/svg+xml',
    'application/vnd.microsoft.portable-executable',
    'application/x-msdownload',
    'application/x-msdos-program',
    'application/x-executable',
    'application/x-dosexec',
    'application/x-sh',
    'text/x-shellscript',
    'application/x-mach-binary',
];

return static fn (EnvHelper $env): array => [
    // hynding/strapi-php bundles these and enables them by default; the Node app doesn't have them, and
    // under FastCGI their bootstrap runs on every request (GraphQL alone ~180 ms)
    'graphql' => ['enabled' => false],
    'documentation' => ['enabled' => false],
    'sentry' => ['enabled' => false],
    'users-permissions' => [
        'config' => [
            'jwtManagement' => 'refresh',
            'sessions' => [
                'httpOnly' => true,
            ],
        ],
    ],
    // SMTP when SMTP_HOST is set (DreamHost: smtp.dreamhost.com, 465, a mailbox's address and
    // password); otherwise the bundled default, sendmail
    ...($env('SMTP_HOST', '') !== '' ? ['email' => [
        'config' => [
            'provider' => 'nodemailer',
            'providerOptions' => [
                'host' => $env('SMTP_HOST'),
                'port' => $env->int('SMTP_PORT', 465),
                'secure' => $env->int('SMTP_PORT', 465) === 465,
                'auth' => ['user' => $env('SMTP_USERNAME', ''), 'pass' => $env('SMTP_PASSWORD', '')],
            ],
            'settings' => [
                'defaultFrom' => $env('EMAIL_FROM', ''),
                'defaultReplyTo' => $env('EMAIL_FROM', ''),
            ],
        ],
    ]] : []),
    'upload' => [
        'config' => [
            'security' => [
                'allowedTypes' => $allowedMediaTypes,
                'deniedTypes' => $deniedTypes,
            ],
        ],
    ],
];
