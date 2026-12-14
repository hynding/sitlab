<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Hooks\Contracts\CharacterOwnedLinksMiddleware;
use App\Http\Serializers\CharacterSerializer;
use App\Models\Character;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** A Character's create or update may only link the caller's own documents (OwnedLinks). */
final class CharacterOwnedLinks implements CharacterOwnedLinksMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        OwnedLinks::check($request, $request->isMethod('POST') ? 'create' : 'update', CharacterSerializer::class, Character::class);

        return $next($request);
    }
}
