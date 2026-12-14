<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Hooks\Contracts\CharacterArcOwnedLinksMiddleware;
use App\Http\Serializers\CharacterArcSerializer;
use App\Models\CharacterArc;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** A CharacterArc's create or update may only link the caller's own documents (OwnedLinks). */
final class CharacterArcOwnedLinks implements CharacterArcOwnedLinksMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        OwnedLinks::check($request, $request->isMethod('POST') ? 'create' : 'update', CharacterArcSerializer::class, CharacterArc::class);

        return $next($request);
    }
}
