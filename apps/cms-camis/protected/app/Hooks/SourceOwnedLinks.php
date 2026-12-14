<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Hooks\Contracts\SourceOwnedLinksMiddleware;
use App\Http\Serializers\SourceSerializer;
use App\Models\Source;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** A Source's create or update may only link the caller's own documents (OwnedLinks). */
final class SourceOwnedLinks implements SourceOwnedLinksMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        OwnedLinks::check($request, $request->isMethod('POST') ? 'create' : 'update', SourceSerializer::class, Source::class);

        return $next($request);
    }
}
