<?php

declare(strict_types=1);

use Strapi\Core\Strapi;
use Strapi\Types\Core\Context;
use Strapi\Utils\Errors\ValidationError;

/**
 * `global::captcha`: a sign-up (POST /api/auth/local/register) must carry a Cloudflare Turnstile
 * token in the X-Captcha-Token header, checked with Cloudflare before users-permissions sees the
 * request. A header rather than a body field, because register refuses fields it does not know.
 * Off while config/signup.php has no captchaSecret (local development, the conformance runner).
 *
 * apps/cms-node/src/middlewares/captcha.ts is the same code for Strapi.
 */
return static function (array $config, Strapi $strapi): callable {
    return static function (Context $ctx, callable $next) use ($strapi): void {
        $secret = (string) $strapi->config()->get('signup.captchaSecret', '');
        $prefix = rtrim((string) $strapi->config()->get('api.rest.prefix', '/api'), '/');
        if ($secret === '' || $ctx->method() !== 'POST' || $ctx->path() !== "{$prefix}/auth/local/register") {
            $next();

            return;
        }

        $token = trim((string) $ctx->header('x-captcha-token'));
        if ($token === '') {
            throw new ValidationError('Please complete the captcha.');
        }
        try {
            $res = $strapi->fetch()('https://challenges.cloudflare.com/turnstile/v0/siteverify', [
                'method' => 'POST',
                'headers' => ['Content-Type' => 'application/x-www-form-urlencoded'],
                'body' => http_build_query(['secret' => $secret, 'response' => $token, 'remoteip' => $ctx->ip()]),
                'timeout' => 10,
            ]);
            $result = json_decode($res['body'], true);
        } catch (\Throwable $e) {
            $strapi->log()->error('Captcha check failed: ' . $e->getMessage());
            $result = null;
        }
        if (!is_array($result) || ($result['success'] ?? false) !== true) {
            throw new ValidationError('The captcha was not accepted. Please try again.');
        }

        $next();
    };
};
